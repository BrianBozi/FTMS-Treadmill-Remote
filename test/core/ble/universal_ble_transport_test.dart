import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/core/ble/ble_transport.dart';
import 'package:ftms_treadmill_remote/core/ble/treadmill_capabilities.dart';
import 'package:ftms_treadmill_remote/core/ble/treadmill_monitor.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_uuids.dart';
import 'package:ftms_treadmill_remote/platform/universal_ble_transport.dart';
import 'package:universal_ble/universal_ble.dart';

List<BleService> _treadmillServices() => [
  BleService('1826', [
    BleCharacteristic('2ACD', [CharacteristicProperty.notify], []),
    BleCharacteristic('2AD9', [
      CharacteristicProperty.indicate,
      CharacteristicProperty.write,
      CharacteristicProperty.writeWithoutResponse,
    ], []),
  ]),
];

class _ConnectionRadio extends UniversalBlePlatform {
  UniversalBleErrorCode? indicationFailure;
  UniversalBleErrorCode? writeFailure;
  final links = <String, BleConnectionState>{};
  Future<List<BleService>>? pendingDiscovery;
  List<BleService> services = [];
  final readResult = Completer<Uint8List>();
  final subscriptionChanges = <BleInputProperty>[];
  final writes = <BleOutputProperty>[];
  Completer<void>? confirmation;

  @override
  Future<void> writeValue(
    String deviceId,
    String service,
    String characteristic,
    Uint8List value,
    BleOutputProperty mode,
  ) async {
    writes.add(mode);
    if (writeFailure case final code?) {
      throw UniversalBleException(code: code, message: 'Write failed');
    }
  }

  @override
  Future<void> setNotifiable(
    String deviceId,
    String service,
    String characteristic,
    BleInputProperty mode,
  ) async {
    subscriptionChanges.add(mode);
    if (mode == BleInputProperty.indication && indicationFailure != null) {
      throw UniversalBleException(
        code: indicationFailure!,
        message: 'Indication failed',
      );
    }
    if (mode == BleInputProperty.indication) await confirmation?.future;
    if (mode == BleInputProperty.notification) {
      updateCharacteristicValue(
        deviceId,
        characteristic,
        Uint8List(0),
        null,
        serviceId: '180D',
      );
      updateCharacteristicValue(
        deviceId,
        characteristic,
        Uint8List.fromList([0, 0, 0xa0, 0]),
        null,
        serviceId: service,
      );
    }
  }

  bool keepConnectionPending = false;
  bool ignoreDisconnectRequests = false;
  int disconnectCount = 0;
  UniversalBleErrorCode? failure;

  @override
  Future<Uint8List> readValue(
    String deviceId,
    String service,
    String characteristic, {
    Duration? timeout,
  }) => readResult.future;

  @override
  Future<List<BleService>> discoverServices(
    String deviceId,
    bool withDescriptors, {
    DiscoverServicesPlatformConfig? platformConfig,
  }) => pendingDiscovery ?? Future.value(services);

  @override
  Future<AvailabilityState> getBluetoothAvailabilityState() async =>
      AvailabilityState.poweredOn;

  @override
  Future<void> connect(
    String deviceId, {
    Duration? connectionTimeout,
    bool autoConnect = false,
    ConnectionPlatformConfig? platformConfig,
  }) async {
    if (failure case final code?) {
      updateConnection(deviceId, false, 'Connection error', code);
      return;
    }
    if (keepConnectionPending) {
      links[deviceId] = BleConnectionState.connecting;
      return;
    }
    links[deviceId] = BleConnectionState.connected;
    updateConnection(deviceId, true);
  }

  @override
  Future<BleConnectionState> getConnectionState(String deviceId) async =>
      links[deviceId] ?? BleConnectionState.disconnected;

  @override
  Future<void> disconnect(String deviceId) async {
    disconnectCount++;
    if (ignoreDisconnectRequests) return;
    links.remove(deviceId);
    updateConnection(deviceId, false);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _ConnectionRadio radio;
  late BleTransport transport;
  setUp(() {
    radio = _ConnectionRadio();
    UniversalBle.setInstance(radio);
    transport = UniversalBleTransport();
  });

  for (final (code, expectedStatus) in [
    (UniversalBleErrorCode.operationTimeout, SubscriptionStatus.timedOut),
    (UniversalBleErrorCode.failed, SubscriptionStatus.failed),
  ]) {
    test(
      'failed indication setup ($code) keeps data but blocks control',
      () async {
        radio.services = _treadmillServices();
        radio.indicationFailure = code;
        final session = await transport.connect('pad');
        final monitor = TreadmillMonitor(
          session,
          await discoverTreadmillCapabilities(session),
        );
        await monitor.start();
        expect(monitor.controlPoint, expectedStatus);
        expect(monitor.lastSpeedHundredthsKmh, 160);
        await expectLater(
          monitor.writeControlPoint(Uint8List(1)),
          throwsA(GattFailure.indicationsRequired),
        );
        expect(radio.writes, isEmpty);
        await session.disconnect();
      },
    );
  }

  test('an ambiguous write timeout never resends in the other mode', () async {
    radio.services = _treadmillServices();
    radio.writeFailure = UniversalBleErrorCode.operationTimeout;
    final session = await transport.connect('pad');
    final monitor = TreadmillMonitor(
      session,
      await discoverTreadmillCapabilities(session),
    );
    await monitor.start();
    await expectLater(
      monitor.writeControlPoint(Uint8List(1)),
      throwsA(GattFailure.timedOut),
    );
    expect(radio.writes, [BleOutputProperty.withResponse]);
    expect(monitor.lastResponse, isNull);
    await session.disconnect();
  });

  test(
    'a dual-mode control point cannot prove an indication on Apple',
    () async {
      final session = await transport.connect('pad');
      radio.services = [
        BleService('1826', [
          BleCharacteristic('2AD9', [
            CharacteristicProperty.indicate,
            CharacteristicProperty.notify,
            CharacteristicProperty.write,
          ], []),
        ]),
      ];
      await session.discoverService(FtmsUuids.service);
      await expectLater(
        session.subscribe(
          FtmsUuids.service,
          FtmsUuids.controlPoint,
          mode: GattUpdateMode.indication,
          onValue: (_) {},
        ),
        throwsA(GattFailure.indicationsUnconfirmed),
      );
      expect(radio.subscriptionChanges, isEmpty);
      await session.disconnect();
    },
  );

  test('rejects a write mode missing from the discovered properties', () async {
    final session = await transport.connect('pad');
    radio.services = [
      BleService('1826', [
        BleCharacteristic('2AD9', [
          CharacteristicProperty.indicate,
          CharacteristicProperty.writeWithoutResponse,
        ], []),
      ]),
    ];
    await session.discoverService(FtmsUuids.service);
    final cancel = await session.subscribe(
      FtmsUuids.service,
      FtmsUuids.controlPoint,
      mode: GattUpdateMode.indication,
      onValue: (_) {},
    );
    await expectLater(
      session.writeCharacteristic(
        FtmsUuids.service,
        FtmsUuids.controlPoint,
        Uint8List(1),
        mode: GattWriteMode.withResponse,
      ),
      throwsA(GattFailure.writeFailed),
    );
    expect(radio.writes, isEmpty);
    await cancel();
    await session.disconnect();
  });

  for (final mode in GattWriteMode.values) {
    test(
      'writes using $mode only after the indication subscription completes',
      () async {
        final session = await transport.connect('pad');
        final confirmation = Completer<void>();
        radio.services = [
          BleService('1826', [
            BleCharacteristic('2AD9', [
              CharacteristicProperty.indicate,
              CharacteristicProperty.write,
              CharacteristicProperty.writeWithoutResponse,
            ], []),
          ]),
        ];
        await session.discoverService(FtmsUuids.service);
        radio.confirmation = confirmation;
        final subscription = session.subscribe(
          FtmsUuids.service,
          FtmsUuids.controlPoint,
          mode: GattUpdateMode.indication,
          onValue: (_) {},
        );
        Future<void> write() => session.writeCharacteristic(
          FtmsUuids.service,
          FtmsUuids.controlPoint,
          Uint8List.fromList([0]),
          mode: mode,
        );

        await expectLater(write(), throwsA(GattFailure.indicationsRequired));
        confirmation.complete();
        final cancel = await subscription;
        await write();
        expect(radio.writes, [
          mode == GattWriteMode.withResponse
              ? BleOutputProperty.withResponse
              : BleOutputProperty.withoutResponse,
        ]);
        await cancel();
        await expectLater(write(), throwsA(GattFailure.indicationsRequired));
        await session.disconnect();
      },
    );
  }

  test(
    'listens before enabling service-scoped updates and cancels once',
    () async {
      final session = await transport.connect('pad');
      final packets = <Uint8List>[];
      final cancel = await session.subscribe(
        FtmsUuids.service,
        FtmsUuids.treadmillData,
        mode: GattUpdateMode.notification,
        onValue: packets.add,
      );
      await Future<void>.delayed(Duration.zero);
      expect(packets.single, [0, 0, 0xa0, 0]);
      await cancel();
      await cancel();
      expect(radio.subscriptionChanges, [
        BleInputProperty.notification,
        BleInputProperty.disabled,
      ]);
      await session.disconnect();
    },
  );

  test(
    'reconnecting while discovery is pending obtains a fresh service list',
    () async {
      final oldSession = await transport.connect('pad');
      final oldServices = Completer<List<BleService>>();
      radio.pendingDiscovery = oldServices.future;
      final oldDiscovery = oldSession.discoverService(FtmsUuids.service);
      final rejected = expectLater(
        oldDiscovery,
        throwsA(GattFailure.disconnected),
      );
      await oldSession.disconnect();

      final newSession = await transport.connect('pad');
      radio.pendingDiscovery = null;
      radio.services = [
        BleService('1826', [
          BleCharacteristic('2ACD', [CharacteristicProperty.notify], []),
        ]),
      ];
      final freshDiscovery = newSession.discoverService(FtmsUuids.service);
      oldServices.complete([]);
      await rejected;
      expect(await freshDiscovery, {
        FtmsUuids.treadmillData: {GattProperty.notify},
      });
      await newSession.disconnect();
    },
  );

  for (final (code, expected) in [
    (UniversalBleErrorCode.operationTimeout, GattFailure.timedOut),
    (UniversalBleErrorCode.readNotPermitted, GattFailure.readFailed),
    (UniversalBleErrorCode.deviceDisconnected, GattFailure.disconnected),
  ]) {
    test('reports $code without exposing plugin exceptions', () async {
      final session = await transport.connect('pad');
      final read = session.readCharacteristic(
        FtmsUuids.service,
        FtmsUuids.feature,
      );
      radio.readResult.completeError(
        UniversalBleException(code: code, message: 'read failed'),
      );
      await expectLater(read, throwsA(expected));
      await session.disconnect();
    });
  }

  test(
    'ambiguous service or characteristic IDs never combine permissions',
    () async {
      final session = await transport.connect('pad');
      final control = BleCharacteristic('2AD9', [
        CharacteristicProperty.indicate,
      ], []);
      radio.services = [
        BleService('1826', [control]),
        BleService('1826', []),
      ];
      await expectLater(
        session.discoverService(FtmsUuids.service),
        throwsA(GattFailure.ambiguous),
      );
      radio.services = [
        BleService('1826', [control, control]),
      ];
      await expectLater(
        session.discoverService(FtmsUuids.service),
        throwsA(GattFailure.ambiguous),
      );
      await session.disconnect();
    },
  );

  test(
    'a read belongs to its original session even across reconnection',
    () async {
      final first = await transport.connect('pad');
      final pending = first.readCharacteristic(
        FtmsUuids.service,
        FtmsUuids.feature,
      );
      await first.disconnect();
      final second = await transport.connect('pad');
      radio.readResult.complete(Uint8List.fromList([1, 2]));

      await expectLater(pending, throwsA(GattFailure.disconnected));
      await expectLater(
        first.discoverService(FtmsUuids.service),
        throwsA(GattFailure.disconnected),
      );
      expect(
        await second.readCharacteristic(FtmsUuids.service, FtmsUuids.feature),
        [1, 2],
      );
      await second.disconnect();
    },
  );

  test('discovery scopes control properties to the selected service', () async {
    radio.services = [
      BleService('180D', [
        BleCharacteristic('2AD9', [CharacteristicProperty.write], []),
      ]),
      BleService('1826', [
        BleCharacteristic('2AD9', [
          CharacteristicProperty.writeWithoutResponse,
          CharacteristicProperty.indicate,
        ], []),
      ]),
    ];
    final session = await transport.connect('pad');
    final properties = await session.discoverService(FtmsUuids.service);

    expect(properties, {
      FtmsUuids.controlPoint: {
        GattProperty.writeWithoutResponse,
        GattProperty.indicate,
      },
    });
    expect(
      await session.discoverService('0000180f-0000-1000-8000-00805f9b34fb'),
      isNull,
    );
    await session.disconnect();
  });

  test('concurrent disconnect requests share one native operation', () async {
    final session = await transport.connect('pad');
    await Future.wait([session.disconnect(), session.disconnect()]);
    expect(radio.disconnectCount, 1);
  });

  test(
    'Bluetooth turning off ends the session even without a link event',
    () async {
      final session = await transport.connect('pad');
      radio.links.clear();
      radio.updateAvailability(AvailabilityState.poweredOff);
      await session.disconnected.timeout(const Duration(seconds: 1));
      final nextSession = await transport.connect('other');
      await nextSession.disconnect();
    },
  );

  test('unconfirmed disconnect keeps the session reserved for retry', () async {
    final shortTimeoutTransport = UniversalBleTransport(
      disconnectTimeout: Duration.zero,
    );
    final session = await shortTimeoutTransport.connect('pad');
    radio.ignoreDisconnectRequests = true;
    await expectLater(
      session.disconnect(),
      throwsA(isA<BleDisconnectUnconfirmed>()),
    );
    await expectLater(shortTimeoutTransport.connect('other'), throwsStateError);
    radio.ignoreDisconnectRequests = false;
    await session.disconnect();
    await session.disconnected;
    expect(radio.links, isEmpty);
  });

  for (final (code, expectedFailure) in [
    (UniversalBleErrorCode.deviceNotFound, isA<BleDeviceUnavailable>()),
    (
      UniversalBleErrorCode.connectionTimeout,
      equals(BleConnectionFailure.timedOut),
    ),
    (
      UniversalBleErrorCode.bluetoothUnauthorized,
      equals(BleConnectionFailure.permissionDenied),
    ),
    (
      UniversalBleErrorCode.bluetoothNotEnabled,
      equals(BleConnectionFailure.poweredOff),
    ),
    (
      UniversalBleErrorCode.connectionFailed,
      equals(BleConnectionFailure.failed),
    ),
  ]) {
    test('translates $code and releases the failed attempt', () async {
      radio.failure = code;
      await expectLater(transport.connect('pad'), throwsA(expectedFailure));
      radio.failure = null;
      final session = await transport.connect('pad');
      await session.disconnect();
    });
  }

  test(
    'timeout cancels the pending native link before a manual retry',
    () async {
      final shortTimeoutTransport = UniversalBleTransport(
        connectTimeout: Duration.zero,
      );
      radio.keepConnectionPending = true;
      await expectLater(
        shortTimeoutTransport.connect('pad'),
        throwsA(BleConnectionFailure.timedOut),
      );
      expect(radio.links, isEmpty);
      radio.keepConnectionPending = false;
      final retry = await shortTimeoutTransport.connect('pad');
      await retry.disconnect();
    },
  );

  test(
    'an old session cannot close a new connection after link loss',
    () async {
      final previousSession = await transport.connect('pad');
      await radio.disconnect('pad');
      await previousSession.disconnected;
      final currentSession = await transport.connect('pad');
      await previousSession.disconnect();
      expect(radio.links['pad'], BleConnectionState.connected);
      await currentSession.disconnect();
    },
  );

  test('only one connection can be pending or active', () async {
    final pending = transport.connect('pad');
    await expectLater(transport.connect('other'), throwsStateError);
    final session = await pending;
    await expectLater(transport.connect('other'), throwsStateError);
    expect(radio.links.keys, ['pad']);
    await session.disconnect();
    final nextSession = await transport.connect('other');
    await nextSession.disconnect();
  });

  test('opens only the selected link and waits for disconnect', () async {
    final session = await transport.connect('pad');
    expect(session.deviceId, 'pad');
    expect(radio.links, {'pad': BleConnectionState.connected});
    await session.disconnect();
    await session.disconnected;
    expect(radio.links, isEmpty);
  });
}
