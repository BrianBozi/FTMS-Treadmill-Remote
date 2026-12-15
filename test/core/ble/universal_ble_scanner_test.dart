import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/core/ble/ble_transport.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_uuids.dart';
import 'package:ftms_treadmill_remote/platform/universal_ble_scanner.dart';
import 'package:universal_ble/universal_ble.dart';

class _Radio extends UniversalBlePlatform {
  AvailabilityState state = AvailabilityState.poweredOn;
  bool scanning = false;
  ScanFilter? filter;
  final started = Completer<void>();
  bool authorized = true;

  @override
  Future<bool> hasPermissions({bool withAndroidFineLocation = false}) async =>
      authorized;

  @override
  Future<void> requestPermissions({
    bool withAndroidFineLocation = false,
  }) async {
    if (!authorized) {
      throw UniversalBleException(
        code: UniversalBleErrorCode.bluetoothUnauthorized,
        message: 'Denied',
      );
    }
  }

  @override
  Future<AvailabilityState> getBluetoothAvailabilityState() async => state;

  @override
  Future<void> startScan({
    ScanFilter? scanFilter,
    PlatformConfig? platformConfig,
  }) async {
    scanning = true;
    filter = scanFilter;
    started.complete();
    updateScanResult(
      BleDevice(deviceId: 'pad', name: 'Linker', services: ['1826']),
    );
  }

  @override
  Future<void> stopScan() async => scanning = false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Radio radio;
  final BleScanner scanner = UniversalBleScanner();
  setUp(() {
    radio = _Radio();
    UniversalBle.setInstance(radio);
  });

  test('the scan deadline releases the radio even with results', () async {
    const quickScan = UniversalBleScanner(scanDuration: Duration.zero);
    expect(await quickScan.scan().toList(), hasLength(1));
    expect(radio.scanning, isFalse);
  });

  test('another listener cannot take over the active platform scan', () async {
    final first = scanner.scan().listen((_) {});
    await radio.started.future;
    try {
      await expectLater(
        UniversalBleScanner().scan().first,
        throwsA(BleScanFailure.busy),
      );
      expect(radio.scanning, isTrue);
    } finally {
      await first.cancel();
    }
  });

  test(
    'turning Bluetooth off ends a broad scan and releases the radio',
    () async {
      final result = scanner.scan().toList();
      await radio.started.future;
      expect(radio.filter, isNull);
      radio.updateAvailability(AvailabilityState.poweredOff);
      await expectLater(
        result.timeout(const Duration(seconds: 2)),
        throwsA(BleScanFailure.poweredOff),
      );
      expect(radio.scanning, isFalse);
    },
  );

  for (final (state, problem) in [
    (AvailabilityState.poweredOff, BleScanFailure.poweredOff),
    (AvailabilityState.unauthorized, BleScanFailure.permissionDenied),
    (AvailabilityState.unsupported, BleScanFailure.unsupported),
    (AvailabilityState.resetting, BleScanFailure.unavailable),
    (AvailabilityState.unknown, BleScanFailure.unavailable),
  ]) {
    test('reports $state before starting the radio', () async {
      radio.state = state;
      await expectLater(scanner.scan().first, throwsA(problem));
      expect(radio.started.isCompleted, isFalse);
    });
  }

  test('denied permission is distinct from an empty search', () async {
    radio.authorized = false;
    await expectLater(
      scanner.scan(),
      emitsInOrder([emitsError(BleScanFailure.permissionDenied), emitsDone]),
    );
    expect(radio.started.isCompleted, isFalse);
  });

  test(
    'listening starts a filtered scan and taking one result stops it',
    () async {
      final scan = scanner.scan(serviceUuid: FtmsUuids.service);
      expect(radio.scanning, isFalse);
      final result = await scan.first;
      expect(radio.filter?.withServices, [FtmsUuids.service]);
      expect(result.deviceId, 'pad');
      expect(result.name, 'Linker');
      expect(result.serviceUuids, {FtmsUuids.service});
      expect(radio.scanning, isFalse);
    },
  );
}
