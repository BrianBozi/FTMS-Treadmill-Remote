import 'package:flutter/services.dart';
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

void _observeClipboard(WidgetTester tester, ValueChanged<String> onCopy) {
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'Clipboard.setData') {
      onCopy(call.arguments['text'] as String);
    }
    return null;
  });
  addTearDown(
    () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
}

void main() {
  testWidgets('18-byte 0x2584 reports show an unverified speed separately', (
    tester,
  ) async {
    const service = InMemoryService({
      FtmsUuids.treadmillData: {GattProperty.notify},
    });
    final transport = InMemoryBleTransport(
      [BleAdvertisement(deviceId: 'pad')],
      servicesByDevice: const {
        'pad': {FtmsUuids.service: service},
      },
    );
    await _scanAllDevices(tester, transport);
    await _tapConnect(tester);

    // The third Mac report gave the count and last candidate only. Vary the
    // synthetic readings to check that the copy includes the latest value.
    const reportedCount = 1512;
    final nonzero = [0x84, 0x25, 0xc0, 0, ...List.filled(14, 0)];
    final zero = [0x84, 0x25, ...List.filled(16, 0)];
    for (var i = 0; i < reportedCount - 1; i++) {
      transport.emit(FtmsUuids.service, FtmsUuids.treadmillData, nonzero);
    }
    await tester.pumpAndSettle();
    expect(find.text('1.92 km/h'), findsOneWidget);
    transport.emit(FtmsUuids.service, FtmsUuids.treadmillData, zero);
    await tester.pumpAndSettle();

    expect(
      find.text('1512 received, 0 invalid, 1512 unverified'),
      findsOneWidget,
    );
    expect(find.text('Unverified speed'), findsOneWidget);
    expect(find.text('Flags 0x2584, 18 bytes'), findsOneWidget);
    expect(find.text('Unverified sample (UTC)'), findsOneWidget);
    expect(find.text('0.00 km/h'), findsOneWidget);
    expect(find.text('Last measured speed'), findsNothing);
    expect(find.text('Speed received (UTC)'), findsNothing);

    String? copied;
    _observeClipboard(tester, (text) => copied = text);
    await tester.ensureVisible(find.text('Copy diagnostics'));
    await tester.tap(find.text('Copy diagnostics'));
    await tester.pumpAndSettle();
    expect(copied, contains('Unverified speed: 0.00 km/h'));
    expect(copied, contains('Unverified layout: Flags 0x2584, 18 bytes'));
    expect(
      copied,
      contains(
        'Treadmill data (2ACD): 1512 received, 0 invalid, 1512 unverified',
      ),
    );
    expect(copied, isNot(contains('Last measured speed')));
    expect(copied, isNot(contains('Last rejected 2ACD')));
    expect(transport.writes, isEmpty);
  });

  testWidgets('rejected treadmill data explains why speed is unavailable', (
    tester,
  ) async {
    // Reconstruct the read values from the owner's December 16 Mac report.
    const service = InMemoryService(
      {
        FtmsUuids.treadmillData: {GattProperty.notify},
        FtmsUuids.machineStatus: {GattProperty.notify},
        FtmsUuids.controlPoint: {
          GattProperty.indicate,
          GattProperty.writeWithoutResponse,
        },
        FtmsUuids.feature: {GattProperty.read},
        FtmsUuids.supportedSpeedRange: {GattProperty.read},
      },
      values: {
        FtmsUuids.feature: [0x45, 0x56, 0, 0, 0x05, 0, 0, 0],
        FtmsUuids.supportedSpeedRange: [0xa0, 0, 0x24, 0x03, 0x20, 0],
      },
    );
    final transport = InMemoryBleTransport(
      [BleAdvertisement(deviceId: 'pad')],
      servicesByDevice: const {
        'pad': {FtmsUuids.service: service},
      },
    );
    await _scanAllDevices(tester, transport);
    await _tapConnect(tester);

    // Recreate the Mac report's counts with synthetic packets. The first
    // report did not include the actual flags from the treadmill.
    for (var i = 0; i < 4; i++) {
      transport.emit(FtmsUuids.service, FtmsUuids.treadmillData, [2, 0, 0, 0]);
    }
    await tester.pumpAndSettle();
    expect(find.text('4 received, 4 invalid (latest invalid)'), findsOneWidget);
    expect(find.text('0x00005645'), findsOneWidget);
    expect(find.text('0x00000005'), findsOneWidget);
    expect(find.text('Reported supported'), findsOneWidget);
    expect(find.text('Indications confirmed'), findsOneWidget);
    expect(find.text('Awaiting speed'), findsOneWidget);
    expect(transport.writes, isEmpty);
    expect(
      find.text('Flags 0x0002 require 6 bytes, received 4'),
      findsOneWidget,
    );
  });

  testWidgets(
    'copy diagnostics captures this session without device identifiers',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(375, 667));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      String? copied;
      _observeClipboard(tester, (text) => copied = text);
      const service = InMemoryService(
        {
          FtmsUuids.treadmillData: {GattProperty.notify},
          FtmsUuids.controlPoint: {
            GattProperty.indicate,
            GattProperty.writeWithoutResponse,
          },
          FtmsUuids.supportedSpeedRange: {GattProperty.read},
        },
        values: {
          FtmsUuids.supportedSpeedRange: [0xa0, 0, 0x24, 0x03, 0x20, 0],
        },
      );
      const customUuid = '12345678-1111-2222-3333-123456789012';
      final transport = InMemoryBleTransport(
        [
          BleAdvertisement(
            deviceId: 'private-id',
            name: 'Private name',
            serviceUuids: const {FtmsUuids.service, customUuid},
          ),
        ],
        servicesByDevice: const {
          'private-id': {FtmsUuids.service: service},
        },
      );
      await _scanAllDevices(tester, transport);
      await _tapConnect(tester);
      transport.emit(FtmsUuids.service, FtmsUuids.treadmillData, [0]);
      transport.emit(FtmsUuids.service, FtmsUuids.treadmillData, [
        0,
        0,
        0xa0,
        0,
      ]);
      await tester.pumpAndSettle();
      expect(copied, isNull);
      await tester.ensureVisible(find.text('Copy diagnostics'));
      await tester.tap(find.text('Copy diagnostics'));
      await tester.pumpAndSettle();

      expect(copied, contains('Scan: All nearby devices'));
      expect(copied, contains('Advertised services: 1826'));
      expect(copied, contains('Speed received (UTC)'));
      expect(copied, contains('Control point: Indications confirmed'));
      expect(copied, contains('Write mode: Without response'));
      expect(copied, contains('Reported range: 1.60–8.04 km/h'));
      expect(copied, contains('Last measured speed: 1.60 km/h'));
      expect(copied, contains('Treadmill data (2ACD): 2 received, 1 invalid'));
      expect(
        copied,
        contains(
          'Last rejected 2ACD: Incomplete flags (need 2 bytes, received 1)',
        ),
      );
      expect(copied, contains('Control point (2AD9): 0 received, 0 invalid'));
      expect(copied, isNot(contains('Private name')));
      expect(copied, isNot(contains('private-id')));
      expect(copied, isNot(contains('ate-id')));
      expect(copied, isNot(contains(customUuid)));
      expect(transport.writes, isEmpty);
    },
  );

  testWidgets('diagnostics separate advertised services from FTMS discovery', (
    tester,
  ) async {
    const service = InMemoryService({
      FtmsUuids.treadmillData: {GattProperty.notify},
      FtmsUuids.controlPoint: {
        GattProperty.indicate,
        GattProperty.writeWithResponse,
      },
    });
    final transport = InMemoryBleTransport(
      [
        BleAdvertisement(
          deviceId: 'pad',
          serviceUuids: const {'0000180d-0000-1000-8000-00805f9b34fb'},
        ),
      ],
      servicesByDevice: const {
        'pad': {FtmsUuids.service: service},
      },
    );
    await _scanAllDevices(tester, transport);
    await _tapConnect(tester);

    expect(find.text('Advertised services'), findsOneWidget);
    expect(find.text('180D'), findsOneWidget);
    expect(find.text('FTMS control point detected'), findsOneWidget);
    expect(find.text('Control point (2AD9)'), findsWidgets);
    expect(find.text('Indicate, Write with response'), findsOneWidget);
    expect(transport.writes, isEmpty);
  });

  testWidgets('diagnostics preserve scan details after discovery times out', (
    tester,
  ) async {
    final transport = InMemoryBleTransport(
      [
        BleAdvertisement(deviceId: 'pad', serviceUuids: {FtmsUuids.service}),
      ],
      servicesByDevice: const {
        'pad': {
          FtmsUuids.service: InMemoryService(
            {},
            discoveryFailure: GattFailure.timedOut,
          ),
        },
      },
    );
    await tester.pumpWidget(RemoteApp(transport: transport));
    await tester.tap(find.text('Scan for treadmills'));
    await tester.pumpAndSettle();
    await _tapConnect(tester);
    expect(find.text('FTMS advertisements'), findsOneWidget);
    expect(find.text('1826'), findsOneWidget);
    expect(find.textContaining('FTMS discovery timed out'), findsOneWidget);
    expect(find.text('Copy diagnostics'), findsOneWidget);
    expect(find.text('Packets this session'), findsNothing);
    await tester.tap(find.text('Disconnect'));
    await tester.pumpAndSettle();
    expect(find.text('Copy diagnostics'), findsNothing);
  });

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

  for (final (failure, expectedMessage) in [
    (BleScanFailure.permissionDenied, 'Allow Bluetooth access for this app'),
    (BleScanFailure.poweredOff, 'Turn on Bluetooth, then scan again.'),
  ]) {
    testWidgets('a scan blocked by $failure explains how to retry', (
      tester,
    ) async {
      await tester.pumpWidget(RemoteApp(transport: _FailedScan(failure)));
      await tester.tap(find.text('Scan for treadmills'));
      await tester.pumpAndSettle();

      expect(find.textContaining(expectedMessage), findsOneWidget);
      expect(find.textContaining('No devices found'), findsNothing);
      expect(find.text('Scan for treadmills'), findsOneWidget);
    });
  }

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

class _FailedScan implements BleTransport {
  _FailedScan(this.failure);

  final BleScanFailure failure;

  @override
  Stream<BleAdvertisement> scan({String? serviceUuid}) => Stream.error(failure);

  @override
  Future<BleSession> connect(String deviceId) =>
      throw StateError('Unexpected connection');
}
