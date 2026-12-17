import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/core/ble/ble_transport.dart';
import 'package:ftms_treadmill_remote/core/ble/treadmill_discovery.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_uuids.dart';

import '../../support/in_memory_ble_transport.dart';

void main() {
  test(
    'preferred search shows only FTMS advertisements regardless of name',
    () async {
      final scanner = InMemoryBleTransport([
        BleAdvertisement(deviceId: 'unverified', name: 'Linker'),
        BleAdvertisement(deviceId: 'pad', serviceUuids: {FtmsUuids.service}),
      ]);

      final results = await discoverTreadmills(scanner).last;

      expect(results.map((device) => device.deviceId), ['pad']);
    },
  );

  test(
    'broader scan ranks FTMS first and merges partial repeat packets by ID',
    () async {
      final scanner = InMemoryBleTransport([
        BleAdvertisement(deviceId: 'other', name: 'Linker'),
        BleAdvertisement(deviceId: 'pad', serviceUuids: {FtmsUuids.service}),
        BleAdvertisement(deviceId: 'pad', name: 'Linker'),
        BleAdvertisement(deviceId: 'other'),
      ]);

      final results = await discoverTreadmills(scanner, broad: true).last;

      expect(results.map((device) => device.deviceId), ['pad', 'other']);
      expect(results.first.serviceUuids, contains(FtmsUuids.service));
      expect(results.map((device) => device.name), ['Linker', 'Linker']);
    },
  );
}
