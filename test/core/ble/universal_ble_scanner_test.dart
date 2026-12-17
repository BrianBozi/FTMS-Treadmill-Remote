import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/core/ble/ble_transport.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_uuids.dart';
import 'package:ftms_treadmill_remote/platform/universal_ble_scanner.dart';
import 'package:universal_ble/universal_ble.dart';

class _ScanRadio extends UniversalBlePlatform {
  AvailabilityState state = AvailabilityState.poweredOn;
  bool scanInProgress = false;
  ScanFilter? filter;
  final scanStarted = Completer<void>();
  bool hasBluetoothPermission = true;

  @override
  Future<bool> hasPermissions({bool withAndroidFineLocation = false}) async =>
      hasBluetoothPermission;

  @override
  Future<void> requestPermissions({
    bool withAndroidFineLocation = false,
  }) async {
    if (!hasBluetoothPermission) {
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
    scanInProgress = true;
    filter = scanFilter;
    if (!scanStarted.isCompleted) scanStarted.complete();
    updateScanResult(
      BleDevice(deviceId: 'pad', name: 'Linker', services: ['1826']),
    );
  }

  @override
  Future<void> stopScan() async => scanInProgress = false;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _ScanRadio radio;
  final BleScanner scanner = UniversalBleScanner();
  setUp(() {
    radio = _ScanRadio();
    UniversalBle.setInstance(radio);
  });

  test('the scan deadline releases the radio even with results', () async {
    const zeroDurationScanner = UniversalBleScanner(
      scanDuration: Duration.zero,
    );
    expect(await zeroDurationScanner.scan().toList(), hasLength(1));
    expect(radio.scanInProgress, isFalse);
  });

  test('a broad rescan can rediscover the same treadmill', () async {
    const scanner = UniversalBleScanner(scanDuration: Duration.zero);
    final filtered = await scanner
        .scan(serviceUuid: FtmsUuids.service)
        .toList();
    expect(filtered.single.deviceId, 'pad');
    expect(radio.filter?.withServices, [FtmsUuids.service]);

    final nearby = await scanner.scan().toList();
    expect(radio.filter, isNull);
    expect(nearby.single.deviceId, 'pad');
    expect(radio.scanInProgress, isFalse);
  });

  test('another listener cannot take over the active platform scan', () async {
    final first = scanner.scan().listen((_) {});
    await radio.scanStarted.future;
    try {
      await expectLater(
        UniversalBleScanner().scan().first,
        throwsA(BleScanFailure.busy),
      );
      expect(radio.scanInProgress, isTrue);
    } finally {
      await first.cancel();
    }
  });

  test(
    'turning Bluetooth off ends a broad scan and releases the radio',
    () async {
      final result = scanner.scan().toList();
      await radio.scanStarted.future;
      expect(radio.filter, isNull);
      radio.updateAvailability(AvailabilityState.poweredOff);
      await expectLater(
        result.timeout(const Duration(seconds: 2)),
        throwsA(BleScanFailure.poweredOff),
      );
      expect(radio.scanInProgress, isFalse);
    },
  );

  for (final (state, expectedFailure) in [
    (AvailabilityState.poweredOff, BleScanFailure.poweredOff),
    (AvailabilityState.unauthorized, BleScanFailure.permissionDenied),
    (AvailabilityState.unsupported, BleScanFailure.unsupported),
    (AvailabilityState.resetting, BleScanFailure.unavailable),
    (AvailabilityState.unknown, BleScanFailure.unavailable),
  ]) {
    test('reports $state before starting the radio', () async {
      radio.state = state;
      await expectLater(scanner.scan().first, throwsA(expectedFailure));
      expect(radio.scanStarted.isCompleted, isFalse);
    });
  }

  test('denied permission is distinct from an empty search', () async {
    radio.hasBluetoothPermission = false;
    await expectLater(
      scanner.scan(),
      emitsInOrder([emitsError(BleScanFailure.permissionDenied), emitsDone]),
    );
    expect(radio.scanStarted.isCompleted, isFalse);
  });

  test(
    'listening starts a filtered scan and taking one result stops it',
    () async {
      final scan = scanner.scan(serviceUuid: FtmsUuids.service);
      expect(radio.scanInProgress, isFalse);
      final result = await scan.first;
      expect(radio.filter?.withServices, [FtmsUuids.service]);
      expect(result.deviceId, 'pad');
      expect(result.name, 'Linker');
      expect(result.serviceUuids, {FtmsUuids.service});
      expect(radio.scanInProgress, isFalse);
    },
  );
}
