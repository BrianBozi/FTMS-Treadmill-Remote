import 'dart:async';

import 'package:universal_ble/universal_ble.dart';

import '../core/ble/ble_transport.dart';
import 'universal_ble_scanner.dart';

final class UniversalBleTransport implements BleTransport {
  UniversalBleTransport({
    this.connectTimeout = const Duration(seconds: 15),
    this.disconnectTimeout = const Duration(seconds: 5),
  });

  final Duration connectTimeout;
  final Duration disconnectTimeout;
  _PeripheralSession? _reservedSession;

  @override
  Stream<BleAdvertisement> scan({String? serviceUuid}) =>
      const UniversalBleScanner().scan(serviceUuid: serviceUuid);

  @override
  Future<BleSession> connect(String deviceId) async {
    if (_reservedSession != null) {
      throw StateError('Disconnect the current device first');
    }

    final session = _PeripheralSession(deviceId, disconnectTimeout);
    _reservedSession = session;

    try {
      await UniversalBle.connect(deviceId, timeout: connectTimeout);
      if (session.isClosed) throw BleConnectionFailure.failed;
    } catch (error) {
      final failure = _connectionError(error);
      // A timeout can leave a native connection request pending.
      if (failure == BleConnectionFailure.timedOut) {
        await session.disconnect();
      }
      session.markClosed();
      throw failure;
    } finally {
      _releaseWhenClosed(session);
    }
    return session;
  }

  // A timed-out attempt still owns its slot if the disconnect was unconfirmed.
  void _releaseWhenClosed(_PeripheralSession session) {
    if (session.isClosed) {
      _reservedSession = null;
      return;
    }
    unawaited(session.disconnected.then((_) => _reservedSession = null));
  }
}

Exception _connectionError(Object error) {
  if (error is BleConnectionFailure) return error;
  if (error is TimeoutException) return BleConnectionFailure.timedOut;
  if (error is! UniversalBleException) return BleConnectionFailure.failed;
  return switch (error.code) {
    UniversalBleErrorCode.connectionTimeout ||
    UniversalBleErrorCode.operationTimeout => BleConnectionFailure.timedOut,
    UniversalBleErrorCode.deviceNotFound => const BleDeviceUnavailable(),
    UniversalBleErrorCode.bluetoothUnauthorized ||
    UniversalBleErrorCode.bluetoothNotAllowed =>
      BleConnectionFailure.permissionDenied,
    UniversalBleErrorCode.bluetoothNotEnabled =>
      BleConnectionFailure.poweredOff,
    _ => BleConnectionFailure.failed,
  };
}

final class _PeripheralSession implements BleSession {
  _PeripheralSession(this.deviceId, this._disconnectTimeout) {
    _linkChanges = UniversalBle.connectionStream(deviceId).listen((connected) {
      if (!connected) markClosed();
    });
    _adapterChanges = UniversalBle.availabilityStream.listen((state) {
      if (state == AvailabilityState.poweredOff ||
          state == AvailabilityState.resetting ||
          state == AvailabilityState.unauthorized) {
        markClosed();
      }
    });
  }

  @override
  final String deviceId;
  final Duration _disconnectTimeout;
  late final StreamSubscription<bool> _linkChanges;
  late final StreamSubscription<AvailabilityState> _adapterChanges;
  final _disconnected = Completer<void>();
  Future<void>? _pendingDisconnect;
  bool get isClosed => _disconnected.isCompleted;

  @override
  Future<void> get disconnected => _disconnected.future;

  void markClosed() {
    if (_disconnected.isCompleted) return;
    unawaited(_linkChanges.cancel());
    unawaited(_adapterChanges.cancel());
    _disconnected.complete();
  }

  @override
  Future<void> disconnect() {
    if (isClosed) return disconnected;
    return _pendingDisconnect ??= _requestDisconnect().whenComplete(
      () => _pendingDisconnect = null,
    );
  }

  Future<void> _requestDisconnect() async {
    // The plugin can return normally even when the native disconnect failed.
    try {
      await UniversalBle.disconnect(
        deviceId,
        timeout: _disconnectTimeout,
      ).timeout(_disconnectTimeout);
    } on Exception {
      // A link-loss event may already have confirmed closure.
    }
    if (!isClosed) throw BleDisconnectUnconfirmed(this);
  }
}
