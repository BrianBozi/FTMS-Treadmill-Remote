import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/core/ble/ble_transport.dart';
import 'package:ftms_treadmill_remote/platform/universal_ble_transport.dart';
import 'package:universal_ble/universal_ble.dart';

class _ConnectionRadio extends UniversalBlePlatform {
  final links = <String, BleConnectionState>{};

  bool keepConnectionPending = false;
  bool ignoreDisconnectRequests = false;
  int disconnectCount = 0;
  UniversalBleErrorCode? failure;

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
