import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/core/ble/ble_transport.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_uuids.dart';

import '../../support/in_memory_ble_transport.dart';

void main() {
  test(
    'scan keeps same-name devices distinct even without a service list',
    () async {
      final BleTransport transport = InMemoryBleTransport([
        BleAdvertisement(
          deviceId: 'first',
          name: 'Linker',
          serviceUuids: {FtmsUuids.service},
        ),
        BleAdvertisement(deviceId: 'second', name: 'Linker'),
      ]);

      final devices = await transport.scan().toList();

      expect(devices.map((device) => device.deviceId), ['first', 'second']);
      expect(devices.first.serviceUuids, {FtmsUuids.service});
      expect(devices.last.serviceUuids, isEmpty);
    },
  );

  test('opens the selected peripheral and reports disconnection', () async {
    final BleTransport transport = InMemoryBleTransport([
      BleAdvertisement(deviceId: 'first', name: 'Linker'),
      BleAdvertisement(deviceId: 'second', name: 'Linker'),
    ]);
    final selected = await transport.scan().last;
    final session = await transport.connect(selected.deviceId);

    expect(session.deviceId, 'second');
    await session.disconnect();
    await expectLater(session.disconnected, completes);
  });

  test('a second connection must wait until the first is closed', () async {
    final BleTransport transport = InMemoryBleTransport([
      BleAdvertisement(deviceId: 'first'),
      BleAdvertisement(deviceId: 'second'),
    ]);
    final firstSession = await transport.connect('first');

    await expectLater(transport.connect('second'), throwsStateError);
    await firstSession.disconnect();
    final secondSession = await transport.connect('second');
    expect(secondSession.deviceId, 'second');
    await secondSession.disconnect();
  });

  test(
    'reports an unavailable selection without occupying the session',
    () async {
      final BleTransport transport = InMemoryBleTransport([
        BleAdvertisement(deviceId: 'nearby'),
      ]);

      await expectLater(
        transport.connect('gone'),
        throwsA(isA<BleDeviceUnavailable>()),
      );
      final session = await transport.connect('nearby');
      await session.disconnect();
    },
  );

  test('link loss allows reconnect and stale cleanup leaves it open', () async {
    final adapter = InMemoryBleTransport([BleAdvertisement(deviceId: 'pad')]);
    final BleTransport transport = adapter;
    final firstSession = await transport.connect('pad');

    adapter.dropConnection();
    await firstSession.disconnected;
    final reconnectedSession = await transport.connect('pad');
    await firstSession.disconnect();

    await expectLater(transport.connect('pad'), throwsStateError);
    await reconnectedSession.disconnect();
  });
}
