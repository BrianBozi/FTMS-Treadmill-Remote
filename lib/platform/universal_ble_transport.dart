import 'dart:async';
import 'dart:typed_data';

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
  final _services = <String, GattCharacteristics>{};
  Future<void>? _pendingDisconnect;
  bool get isClosed => _disconnected.isCompleted;

  @override
  Future<void> get disconnected => _disconnected.future;

  @override
  Future<GattCharacteristics?> discoverService(String serviceUuid) async {
    _services.remove(serviceUuid);
    final services = await _discoverFreshServices();
    final matches = services
        .where((service) => service.uuid == serviceUuid)
        .toList();
    if (matches.isEmpty) return null;
    if (matches.length > 1) throw GattFailure.ambiguous;

    // Reads address a characteristic by UUID, so duplicates cannot be resolved.
    final properties = <String, Set<GattProperty>>{};
    for (final characteristic in matches.single.characteristics) {
      final uuid = characteristic.uuid;
      if (properties.containsKey(uuid)) throw GattFailure.ambiguous;
      properties[uuid] = _supportedProperties(characteristic);
    }
    final characteristics = Map<String, Set<GattProperty>>.unmodifiable(
      properties,
    );
    _services[serviceUuid] = characteristics;
    return characteristics;
  }

  // The plugin shares in-flight discoveries by device ID across connections.
  // Wait for any previous request to settle, then ask again for this session.
  static final _discoveryFinished = <String, Future<void>>{};

  Future<List<BleService>> _discoverFreshServices() async {
    final previous = _discoveryFinished[deviceId];
    final finished = Completer<void>();
    _discoveryFinished[deviceId] = finished.future;
    try {
      if (previous != null) await previous;
      return await _whileConnected(
        () => UniversalBle.discoverServices(deviceId, timeout: _gattTimeout),
        GattFailure.discoveryFailed,
      );
    } finally {
      if (_discoveryFinished[deviceId] == finished.future) {
        _discoveryFinished.remove(deviceId);
      }
      finished.complete();
    }
  }

  @override
  Future<Uint8List> readCharacteristic(
    String serviceUuid,
    String characteristicUuid,
  ) {
    return _whileConnected(
      () => UniversalBle.read(
        deviceId,
        serviceUuid,
        characteristicUuid,
        timeout: _gattTimeout,
      ),
      GattFailure.readFailed,
    );
  }

  final _listeners = <(String, String), StreamSubscription<Uint8List>>{};
  final _confirmedIndications = <(String, String)>{};

  @override
  Future<CancelGattSubscription> subscribe(
    String serviceUuid,
    String characteristicUuid, {
    required GattUpdateMode mode,
    required void Function(Uint8List) onValue,
  }) async {
    _requireOpenSession();
    final key = (serviceUuid, characteristicUuid);
    if (_listeners.containsKey(key)) throw GattFailure.subscriptionFailed;
    if (mode == GattUpdateMode.indication) {
      // Core Bluetooth chooses notifications when both properties are present.
      final properties = _services[serviceUuid]?[characteristicUuid];
      if (properties == null ||
          !properties.contains(GattProperty.indicate) ||
          properties.contains(GattProperty.notify)) {
        throw GattFailure.indicationsUnconfirmed;
      }
    }

    final listener = UniversalBle.characteristicValueStream(
      deviceId,
      characteristicUuid,
      serviceId: serviceUuid,
    ).listen(onValue);
    _listeners[key] = listener;
    final enable = switch (mode) {
      GattUpdateMode.notification => UniversalBle.subscribeNotifications,
      GattUpdateMode.indication => UniversalBle.subscribeIndications,
    };
    try {
      await _whileConnected(
        () => enable(
          deviceId,
          serviceUuid,
          characteristicUuid,
          timeout: _gattTimeout,
        ),
        GattFailure.subscriptionFailed,
      );
      if (mode == GattUpdateMode.indication) _confirmedIndications.add(key);
    } catch (_) {
      _listeners.remove(key);
      await listener.cancel();
      rethrow;
    }

    return () async {
      if (_listeners[key] != listener) return;
      _confirmedIndications.remove(key);
      _listeners.remove(key);
      await listener.cancel();
      if (isClosed || _pendingDisconnect != null) return;
      await _whileConnected(
        () => UniversalBle.unsubscribe(
          deviceId,
          serviceUuid,
          characteristicUuid,
          timeout: _gattTimeout,
        ),
        GattFailure.subscriptionFailed,
      );
    };
  }

  @override
  Future<void> writeCharacteristic(
    String serviceUuid,
    String characteristicUuid,
    Uint8List value, {
    required GattWriteMode mode,
  }) async {
    _requireOpenSession();
    if (!_confirmedIndications.contains((serviceUuid, characteristicUuid))) {
      throw GattFailure.indicationsRequired;
    }
    final properties = _services[serviceUuid]?[characteristicUuid];
    if (properties?.contains(mode.requiredProperty) != true) {
      throw GattFailure.writeFailed;
    }
    await _whileConnected(
      () => UniversalBle.write(
        deviceId,
        serviceUuid,
        characteristicUuid,
        value,
        withoutResponse: mode == GattWriteMode.withoutResponse,
        timeout: _gattTimeout,
      ),
      GattFailure.writeFailed,
    );
  }

  static const _gattTimeout = Duration(seconds: 10);

  void _requireOpenSession() {
    if (isClosed || _pendingDisconnect != null) {
      throw GattFailure.disconnected;
    }
  }

  Future<T> _whileConnected<T>(
    Future<T> Function() operation,
    GattFailure failure,
  ) async {
    _requireOpenSession();
    try {
      final result = await operation();
      // The same device ID may already belong to a different session.
      _requireOpenSession();
      return result;
    } on TimeoutException {
      throw GattFailure.timedOut;
    } on UniversalBleException catch (error) {
      if (error.code == UniversalBleErrorCode.deviceDisconnected) {
        markClosed();
        throw GattFailure.disconnected;
      }
      if (error.code == UniversalBleErrorCode.operationTimeout) {
        throw GattFailure.timedOut;
      }
      throw failure;
    }
  }

  void markClosed() {
    if (_disconnected.isCompleted) return;
    for (final listener in _listeners.values) {
      unawaited(listener.cancel());
    }
    _listeners.clear();
    _confirmedIndications.clear();
    _services.clear();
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

Set<GattProperty> _supportedProperties(BleCharacteristic characteristic) {
  final properties = characteristic.properties;
  return Set.unmodifiable({
    if (properties.contains(CharacteristicProperty.read)) GattProperty.read,
    if (properties.contains(CharacteristicProperty.notify)) GattProperty.notify,
    if (properties.contains(CharacteristicProperty.indicate))
      GattProperty.indicate,
    if (properties.contains(CharacteristicProperty.write))
      GattProperty.writeWithResponse,
    if (properties.contains(CharacteristicProperty.writeWithoutResponse))
      GattProperty.writeWithoutResponse,
  });
}
