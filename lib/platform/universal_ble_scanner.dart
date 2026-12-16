import 'dart:async';

import 'package:universal_ble/universal_ble.dart';

import '../core/ble/ble_transport.dart';

final class UniversalBleScanner implements BleScanner {
  const UniversalBleScanner({this.scanDuration = const Duration(seconds: 10)});

  final Duration scanDuration;

  @override
  Stream<BleAdvertisement> scan({String? serviceUuid}) {
    final filter = serviceUuid == null
        ? null
        : ScanFilter(withServices: [serviceUuid]);
    return _Scan(scanDuration, filter).results;
  }
}

/// Owns the subscriptions and timer for one scan, from listen to cancellation.
final class _Scan {
  _Scan(this.duration, this.filter) {
    _results.onListen = _start;
    _results.onCancel = _stop;
  }

  // The plugin shares a single native scan across all scanner instances.
  static _Scan? _activeScan;

  final Duration duration;
  final ScanFilter? filter;
  final _results = StreamController<BleAdvertisement>();
  StreamSubscription<BleDevice>? _advertisements;
  StreamSubscription<AvailabilityState>? _adapterChanges;
  Timer? _deadline;
  Future<void>? _startup;

  Stream<BleAdvertisement> get results => _results.stream;
  bool get _acceptingResults => _results.hasListener && !_results.isClosed;

  void _start() {
    if (_activeScan != null) {
      _fail(BleScanFailure.busy);
      return;
    }
    _activeScan = this;
    _startup = _startWhenReady().catchError((Object error) {
      _fail(_scanFailure(error));
    });
  }

  Future<void> _startWhenReady() async {
    if (!await UniversalBle.hasPermissions()) {
      if (!_acceptingResults) return;
      await UniversalBle.requestPermissions();
    }
    if (!_acceptingResults) return;

    _checkAdapter(await UniversalBle.getBluetoothAvailabilityState());
    if (!_acceptingResults) return;

    // Attach listeners first so even immediate advertisements are captured.
    _adapterChanges = UniversalBle.availabilityStream.listen(_checkAdapter);
    _advertisements = UniversalBle.scanStream.listen(_publishAdvertisement);
    await UniversalBle.startScan(scanFilter: filter);
    if (_acceptingResults) {
      _deadline = Timer(duration, _results.close);
    }
  }

  void _publishAdvertisement(BleDevice device) {
    if (!_acceptingResults) return;
    _results.add(
      BleAdvertisement(
        deviceId: device.deviceId,
        name: device.name,
        serviceUuids: device.services.toSet(),
      ),
    );
  }

  void _checkAdapter(AvailabilityState state) {
    switch (state) {
      case AvailabilityState.poweredOn:
        return;
      case AvailabilityState.poweredOff:
        _fail(BleScanFailure.poweredOff);
      case AvailabilityState.unauthorized:
        _fail(BleScanFailure.permissionDenied);
      case AvailabilityState.unsupported:
        _fail(BleScanFailure.unsupported);
      case AvailabilityState.resetting:
      case AvailabilityState.unknown:
        _fail(BleScanFailure.unavailable);
    }
  }

  void _fail(BleScanFailure failure) {
    if (!_acceptingResults) return;
    _results.addError(failure);
    unawaited(_results.close());
  }

  Future<void> _stop() async {
    if (_activeScan != this) return;
    _deadline?.cancel();
    try {
      // Cancellation during a permission prompt needs no native stop.
      if (_advertisements == null) return;
      await _adapterChanges?.cancel();
      await _advertisements?.cancel();
      await _startup;
      await UniversalBle.stopScan();
    } finally {
      _activeScan = null;
    }
  }
}

BleScanFailure _scanFailure(Object error) {
  if (error is! UniversalBleException) return BleScanFailure.failed;
  return switch (error.code) {
    UniversalBleErrorCode.bluetoothUnauthorized ||
    UniversalBleErrorCode.bluetoothNotAllowed =>
      BleScanFailure.permissionDenied,
    UniversalBleErrorCode.notSupported => BleScanFailure.unsupported,
    UniversalBleErrorCode.bluetoothNotEnabled => BleScanFailure.poweredOff,
    UniversalBleErrorCode.bluetoothNotAvailable => BleScanFailure.unavailable,
    _ => BleScanFailure.failed,
  };
}
