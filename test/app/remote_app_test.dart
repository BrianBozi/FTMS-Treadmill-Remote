import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/app/remote_app.dart';
import 'package:ftms_treadmill_remote/core/ble/ble_transport.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_uuids.dart';

import '../support/in_memory_ble_transport.dart';

Future<void> _scanAllDevices(
  WidgetTester tester,
  BleTransport transport,
) async {
  await tester.pumpWidget(RemoteApp(transport: transport));
  await tester.tap(find.text('Scan all nearby devices'));
  await tester.pumpAndSettle();
}

Future<void> _tapConnect(WidgetTester tester) async {
  await tester.tap(find.text('Connect'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'preview subscribes and separates measured speed from status without writes',
    (tester) async {
      const service = InMemoryService({
        FtmsUuids.treadmillData: {GattProperty.notify},
        FtmsUuids.machineStatus: {GattProperty.notify},
        FtmsUuids.controlPoint: {
          GattProperty.writeWithoutResponse,
          GattProperty.indicate,
        },
      });
      final transport = InMemoryBleTransport(
        [BleAdvertisement(deviceId: 'pad')],
        servicesByDevice: const {
          'pad': {FtmsUuids.service: service},
        },
      );
      await _scanAllDevices(tester, transport);
      await _tapConnect(tester);
      expect(find.text('Indications confirmed'), findsOneWidget);
      expect(find.text('Awaiting speed'), findsOneWidget);

      transport.emit(FtmsUuids.service, FtmsUuids.treadmillData, [
        0,
        0,
        0xc0,
        0,
      ]);
      transport.emit(FtmsUuids.service, FtmsUuids.machineStatus, [5, 0xa0, 0]);
      await tester.pumpAndSettle();
      expect(find.text('1.92 km/h'), findsOneWidget);
      expect(find.text('Target set to 1.60 km/h'), findsOneWidget);
      expect(transport.writes, isEmpty);
      await tester.tap(find.text('Disconnect'));
      await tester.pumpAndSettle();
      expect(find.text('1.92 km/h'), findsNothing);
    },
  );

  testWidgets(
    'a telemetry-only device can report average speed without target support',
    (tester) async {
      const treadmill = InMemoryService(
        {
          FtmsUuids.treadmillData: {GattProperty.notify},
          FtmsUuids.feature: {GattProperty.read},
        },
        values: {
          FtmsUuids.feature: [1, 0, 0, 0, 0, 0, 0, 0],
        },
      );
      final transport = InMemoryBleTransport(
        [BleAdvertisement(deviceId: 'pad')],
        servicesByDevice: const {
          'pad': {FtmsUuids.service: treadmill},
        },
      );
      await _scanAllDevices(tester, transport);
      await _tapConnect(tester);
      expect(find.text('Treadmill telemetry only'), findsOneWidget);
      expect(find.text('Average speed'), findsOneWidget);
      expect(find.text('Unavailable'), findsOneWidget);
      expect(find.text('Disconnect'), findsOneWidget);
    },
  );

  testWidgets(
    'a broad scan discovers FTMS after connection and clears it on link loss',
    (tester) async {
      const treadmill = InMemoryService(
        {
          FtmsUuids.treadmillData: {GattProperty.notify},
          FtmsUuids.controlPoint: {
            GattProperty.writeWithResponse,
            GattProperty.indicate,
          },
          FtmsUuids.feature: {GattProperty.read},
          FtmsUuids.supportedSpeedRange: {GattProperty.read},
        },
        values: {
          FtmsUuids.feature: [1, 0, 0, 0, 1, 0, 0, 0],
          FtmsUuids.supportedSpeedRange: [0xa0, 0, 0x24, 0x03, 0x20, 0],
        },
      );
      final transport = InMemoryBleTransport(
        [BleAdvertisement(deviceId: 'pad')],
        servicesByDevice: const {
          'pad': {FtmsUuids.service: treadmill},
        },
      );
      await _scanAllDevices(tester, transport);
      await _tapConnect(tester);

      expect(find.text('FTMS control point detected'), findsOneWidget);
      expect(find.text('1.60–8.04 km/h'), findsOneWidget);
      expect(find.text('0.32 km/h'), findsOneWidget);
      expect(find.text('8.00 km/h'), findsOneWidget);
      expect(find.text('Disconnect'), findsOneWidget);
      expect(find.text('Start'), findsNothing);

      transport.dropConnection();
      await tester.pumpAndSettle();
      expect(find.text('1.60–8.04 km/h'), findsNothing);
      expect(find.text('Connect'), findsOneWidget);
    },
  );

  testWidgets('leaving the preview releases its connection', (tester) async {
    final transport = InMemoryBleTransport([BleAdvertisement(deviceId: 'pad')]);
    await _scanAllDevices(tester, transport);
    await _tapConnect(tester);
    expect(find.text('Connected'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    final nextSession = await transport.connect('pad');
    await nextSession.disconnect();
  });

  testWidgets('uncertain cleanup only offers a disconnect retry', (
    tester,
  ) async {
    final transport = InMemoryBleTransport([BleAdvertisement(deviceId: 'pad')]);
    final pendingSession = await transport.connect('pad');
    final failure = BleDisconnectUnconfirmed(pendingSession);
    await _scanAllDevices(tester, _FailedConnection(failure));
    await _tapConnect(tester);

    expect(find.text('Connected'), findsNothing);
    expect(find.text('Scan for treadmills'), findsNothing);
    await tester.tap(find.text('Retry disconnect'));
    await tester.pumpAndSettle();
    expect(find.text('Disconnected'), findsOneWidget);
  });

  testWidgets('a timeout restores selection and explains how to retry', (
    tester,
  ) async {
    await _scanAllDevices(
      tester,
      _FailedConnection(BleConnectionFailure.timedOut),
    );
    await _tapConnect(tester);
    expect(find.textContaining('Connection timed out'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);
  });

  testWidgets('a dropped link requires manual reconnection', (tester) async {
    final transport = InMemoryBleTransport([BleAdvertisement(deviceId: 'pad')]);
    await _scanAllDevices(tester, transport);
    await _tapConnect(tester);
    transport.dropConnection();
    await tester.pumpAndSettle();

    expect(find.textContaining('Connection lost'), findsOneWidget);
    expect(find.text('Connected'), findsNothing);
    await _tapConnect(tester);
    expect(find.text('Connected'), findsOneWidget);
  });

  testWidgets(
    'only the chosen same-name device opens and the user can disconnect',
    (tester) async {
      final transport = InMemoryBleTransport([
        BleAdvertisement(deviceId: 'pad-1111', name: 'Linker'),
        BleAdvertisement(deviceId: 'pad-2222', name: 'Linker'),
      ]);
      await _scanAllDevices(tester, transport);

      expect(find.textContaining('1111'), findsOneWidget);
      expect(find.textContaining('2222'), findsOneWidget);
      expect(find.text('Connected'), findsNothing);
      await tester.tap(find.text('Connect').last);
      await tester.pumpAndSettle();

      expect(find.text('Connected'), findsOneWidget);
      expect(find.textContaining('2222'), findsOneWidget);
      expect(find.textContaining('1111'), findsNothing);
      expect(find.text('Scan for treadmills'), findsNothing);
      await tester.tap(find.text('Disconnect'));
      await tester.pumpAndSettle();
      expect(find.text('Disconnected'), findsOneWidget);
      expect(find.text('Scan for treadmills'), findsOneWidget);
    },
  );

  testWidgets('permission denial points to settings instead of an empty list', (
    tester,
  ) async {
    await tester.pumpWidget(RemoteApp(transport: _PermissionDeniedTransport()));
    await tester.tap(find.text('Scan for treadmills'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Allow Bluetooth access'), findsOneWidget);
    expect(find.textContaining('No devices found'), findsNothing);
    expect(find.text('Scan for treadmills'), findsOneWidget);
  });

  testWidgets('discovery starts on demand and broadening is explicit', (
    tester,
  ) async {
    final transport = InMemoryBleTransport([
      BleAdvertisement(deviceId: 'a', name: 'Linker'),
      BleAdvertisement(
        deviceId: 'b',
        name: 'Pad',
        serviceUuids: {FtmsUuids.service},
      ),
    ]);
    await tester.pumpWidget(RemoteApp(transport: transport));

    expect(find.text('FTMS Treadmill Remote'), findsOneWidget);
    expect(find.text('Pad'), findsNothing);
    await tester.tap(find.text('Scan for treadmills'));
    await tester.pumpAndSettle();
    expect(find.text('Pad'), findsOneWidget);
    expect(find.text('Linker'), findsNothing);

    await tester.tap(find.text('Scan all nearby devices'));
    await tester.pumpAndSettle();
    expect(find.text('Linker'), findsOneWidget);
    expect(find.text('Pad'), findsOneWidget);
    expect(find.text('FTMS advertised'), findsOneWidget);
  });
}

class _FailedConnection implements BleTransport {
  _FailedConnection(this.failure);

  final Exception failure;

  @override
  Stream<BleAdvertisement> scan({String? serviceUuid}) =>
      Stream.value(BleAdvertisement(deviceId: 'pad'));

  @override
  Future<BleSession> connect(String deviceId) async => throw failure;
}

class _PermissionDeniedTransport implements BleTransport {
  @override
  Stream<BleAdvertisement> scan({String? serviceUuid}) =>
      Stream.error(BleScanFailure.permissionDenied);

  @override
  Future<BleSession> connect(String deviceId) =>
      throw StateError('Unexpected connection');
}
