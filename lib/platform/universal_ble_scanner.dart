import 'dart:async';

import 'package:universal_ble/universal_ble.dart';

import '../core/ble/ble_transport.dart';

final class UniversalBleScanner implements BleScanner {
  const UniversalBleScanner({this.scanDuration = const Duration(seconds: 10)});

  final Duration scanDuration;

  // The plugin exposes one process-wide scan and result stream.
  static bool _scanning = false;

  @override
  Stream<BleAdvertisement> scan({String? serviceUuid}) {
    final results = StreamController<BleAdvertisement>();
    StreamSubscription<BleDevice>? devices;
    StreamSubscription<AvailabilityState>? availability;
    Future<void>? starting;
    Timer? deadline;

    void fail(BleScanFailure failure) {
      if (!results.hasListener || results.isClosed) return;
      results.addError(failure);
      unawaited(results.close());
    }

    void checkState(AvailabilityState state) {
      switch (state) {
        case AvailabilityState.poweredOn:
          return;
        case AvailabilityState.poweredOff:
          fail(BleScanFailure.poweredOff);
        case AvailabilityState.unauthorized:
          fail(BleScanFailure.permissionDenied);
        case AvailabilityState.unsupported:
          fail(BleScanFailure.unsupported);
        case AvailabilityState.resetting:
        case AvailabilityState.unknown:
          fail(BleScanFailure.unavailable);
      }
    }

    Future<void> start() async {
      if (!await UniversalBle.hasPermissions()) {
        if (!results.hasListener) return;
        await UniversalBle.requestPermissions();
      }
      if (!results.hasListener) return;
      checkState(await UniversalBle.getBluetoothAvailabilityState());
      if (!results.hasListener || results.isClosed) return;
      availability = UniversalBle.availabilityStream.listen(checkState);
      devices = UniversalBle.scanStream.listen((device) {
        if (results.isClosed || !results.hasListener) return;
        results.add(
          BleAdvertisement(
            deviceId: device.deviceId,
            name: device.name,
            serviceUuids: device.services.toSet(),
          ),
        );
      });
      await UniversalBle.startScan(
        scanFilter: serviceUuid == null
            ? null
            : ScanFilter(withServices: [serviceUuid]),
      );
      if (results.hasListener && !results.isClosed) {
        deadline = Timer(scanDuration, results.close);
      }
    }

    results.onListen = () {
      if (_scanning) {
        fail(BleScanFailure.busy);
        return;
      }
      _scanning = true;
      starting = start().catchError((Object error) {
        fail(switch (error) {
          UniversalBleException(
            code: UniversalBleErrorCode.bluetoothUnauthorized ||
                UniversalBleErrorCode.bluetoothNotAllowed,
          ) =>
            BleScanFailure.permissionDenied,
          UniversalBleException(code: UniversalBleErrorCode.notSupported) =>
            BleScanFailure.unsupported,
          UniversalBleException(
            code: UniversalBleErrorCode.bluetoothNotEnabled,
          ) =>
            BleScanFailure.poweredOff,
          UniversalBleException(
            code: UniversalBleErrorCode.bluetoothNotAvailable,
          ) =>
            BleScanFailure.unavailable,
          _ => BleScanFailure.failed,
        });
      });
    };
    results.onCancel = () async {
      if (starting == null) return;
      deadline?.cancel();
      try {
        if (devices == null) return;
        await availability?.cancel();
        await devices?.cancel();
        await starting;
        await UniversalBle.stopScan();
      } finally {
        _scanning = false;
      }
    };
    return results.stream;
  }
}
