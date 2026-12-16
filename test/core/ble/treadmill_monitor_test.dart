import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/core/ble/ble_transport.dart';
import 'package:ftms_treadmill_remote/core/ble/treadmill_capabilities.dart';
import 'package:ftms_treadmill_remote/core/ble/treadmill_monitor.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_commands.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_machine_status.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_uuids.dart';

import '../../support/in_memory_ble_transport.dart';

void main() {
  late InMemoryBleTransport transport;
  late BleSession session;

  Future<TreadmillMonitor> connect({Set<GattProperty>? controlPoint}) async {
    final service = InMemoryService({
      FtmsUuids.treadmillData: {GattProperty.notify},
      FtmsUuids.machineStatus: {GattProperty.notify},
      FtmsUuids.controlPoint: ?controlPoint,
    });
    transport = InMemoryBleTransport(
      [BleAdvertisement(deviceId: 'pad')],
      servicesByDevice: {
        'pad': {FtmsUuids.service: service},
      },
    );
    session = await transport.connect('pad');
    addTearDown(session.disconnect);
    final capabilities = await discoverTreadmillCapabilities(session);
    return TreadmillMonitor(session, capabilities);
  }

  test(
    'disconnect clears readings and stale callbacks cannot affect a new link',
    () async {
      final monitor = await connect(
        controlPoint: {
          GattProperty.indicate,
          GattProperty.writeWithoutResponse,
        },
      );
      await monitor.start();
      transport.emit(FtmsUuids.service, FtmsUuids.treadmillData, [
        0,
        0,
        0xa0,
        0,
      ]);
      transport.dropConnection();
      await session.disconnected;
      expect(monitor.lastSpeedHundredthsKmh, isNull);
      expect(monitor.controlPoint, SubscriptionStatus.unavailable);

      final next = await transport.connect('pad');
      final current = TreadmillMonitor(
        next,
        await discoverTreadmillCapabilities(next),
      );
      await current.start();
      await monitor.close();
      transport.emit(FtmsUuids.service, FtmsUuids.treadmillData, [
        0,
        0,
        0xc0,
        0,
      ]);
      expect(monitor.lastSpeedHundredthsKmh, isNull);
      expect(current.lastSpeedHundredthsKmh, 192);
      await next.disconnect();
    },
  );

  test('closing during setup prevents later subscriptions', () async {
    final monitor = await connect(
      controlPoint: {GattProperty.indicate, GattProperty.writeWithResponse},
    );
    final starting = monitor.start();
    await monitor.close();
    await starting;
    expect(monitor.controlPoint, SubscriptionStatus.unavailable);
    transport.emit(FtmsUuids.service, FtmsUuids.treadmillData, [0, 0, 0xc0, 0]);
    expect(monitor.lastSpeedHundredthsKmh, isNull);
  });

  test(
    'unconfirmed indications block writes while telemetry remains live',
    () async {
      final monitor = await connect(
        controlPoint: {
          GattProperty.notify,
          GattProperty.indicate,
          GattProperty.writeWithResponse,
        },
      );
      await monitor.start();
      expect(monitor.controlPoint, SubscriptionStatus.unconfirmed);
      await expectLater(
        monitor.writeControlPoint(encodeRequestControl()),
        throwsA(GattFailure.indicationsRequired),
      );
      transport.emit(FtmsUuids.service, FtmsUuids.treadmillData, [
        0,
        0,
        0xc0,
        0,
      ]);
      expect(monitor.lastSpeedHundredthsKmh, 192);
      expect(transport.writes, isEmpty);
      await monitor.close();
    },
  );

  test(
    'malformed updates are isolated and the next valid packet recovers',
    () async {
      final monitor = await connect(
        controlPoint: {GattProperty.indicate, GattProperty.writeWithResponse},
      );
      await monitor.start();
      transport.emit(FtmsUuids.service, FtmsUuids.controlPoint, [0x80]);
      transport.emit(FtmsUuids.service, FtmsUuids.treadmillData, [0]);
      expect(monitor.hasInvalidPacket(FtmsUuids.treadmillData), isTrue);
      expect(monitor.lastResponse, isNull);
      transport.emit(FtmsUuids.service, FtmsUuids.treadmillData, [0, 0, 1, 0]);
      expect(monitor.lastSpeedHundredthsKmh, 1);
      expect(monitor.hasInvalidPacket(FtmsUuids.treadmillData), isFalse);
      expect(monitor.hasInvalidPacket(FtmsUuids.controlPoint), isTrue);
      await monitor.close();
    },
  );

  for (final (writeProperties, expectedMode) in [
    (
      {GattProperty.writeWithResponse, GattProperty.writeWithoutResponse},
      GattWriteMode.withResponse,
    ),
    ({GattProperty.writeWithoutResponse}, GattWriteMode.withoutResponse),
  ]) {
    test(
      'selects $expectedMode and keeps writes separate from FTMS replies',
      () async {
        final monitor = await connect(
          controlPoint: {GattProperty.indicate, ...writeProperties},
        );
        await expectLater(
          monitor.writeControlPoint(encodeRequestControl()),
          throwsA(GattFailure.indicationsRequired),
        );
        await monitor.start();
        expect(monitor.controlPoint, SubscriptionStatus.active);
        expect(transport.writes, isEmpty);

        await monitor.writeControlPoint(encodeRequestControl());
        expect(transport.writes.single.mode, expectedMode);
        expect(transport.writes.single.value, [0]);
        expect(monitor.lastResponse, isNull);

        transport.emit(FtmsUuids.service, FtmsUuids.controlPoint, [0x80, 0, 1]);
        expect(monitor.lastResponse?.requestOpcode, 0);
        expect(monitor.lastResponse?.resultCode, 1);
        await monitor.close();
      },
    );
  }

  test(
    'telemetry distinguishes absent and zero speed from a target change',
    () async {
      final monitor = await connect();
      await monitor.start();
      expect(monitor.treadmillData, SubscriptionStatus.active);
      expect(monitor.controlPoint, SubscriptionStatus.unavailable);
      transport.emit(FtmsUuids.service, FtmsUuids.treadmillData, [1, 0]);
      expect(monitor.lastSpeedHundredthsKmh, isNull);

      transport.emit(FtmsUuids.service, FtmsUuids.treadmillData, [0, 0, 0, 0]);
      transport.emit(FtmsUuids.service, FtmsUuids.machineStatus, [5, 0xc0, 0]);
      expect(
        monitor.lastStatus?.event,
        FtmsMachineStatusEvent.targetSpeedChanged,
      );
      expect(monitor.lastSpeedHundredthsKmh, 0);
      await monitor.close();
    },
  );
}
