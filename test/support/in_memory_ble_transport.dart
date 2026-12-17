import 'dart:async';
import 'dart:typed_data';

import 'package:ftms_treadmill_remote/core/ble/ble_transport.dart';

typedef SimulatedWrite = ({GattWriteMode mode, Uint8List value});

class InMemoryService {
  const InMemoryService(
    this.characteristics, {
    this.values = const {},
    this.discoveryFailure,
  });

  final GattFailure? discoveryFailure;
  final GattCharacteristics characteristics;
  final Map<String, List<int>> values;
}

/// Each scan replays one finite sequence of advertisements.
final class InMemoryBleTransport implements BleTransport {
  InMemoryBleTransport(this.advertisements, {this.servicesByDevice = const {}});

  final Map<String, Map<String, InMemoryService>> servicesByDevice;

  final List<BleAdvertisement> advertisements;
  final writes = <SimulatedWrite>[];
  _InMemorySession? _session;

  void emit(String serviceUuid, String characteristicUuid, List<int> bytes) {
    _session?.listeners[(serviceUuid, characteristicUuid)]?.call(
      Uint8List.fromList(bytes),
    );
  }

  /// Simulates link loss initiated outside the app.
  void dropConnection() => _session?.close();

  @override
  Stream<BleAdvertisement> scan({String? serviceUuid}) =>
      Stream.fromIterable(advertisements).where(
        (device) =>
            serviceUuid == null || device.serviceUuids.contains(serviceUuid),
      );

  @override
  Future<BleSession> connect(String deviceId) async {
    if (_session?.isOpen ?? false) {
      throw StateError('Disconnect the current device first');
    }
    if (!advertisements.any((device) => device.deviceId == deviceId)) {
      throw const BleDeviceUnavailable();
    }
    final session = _InMemorySession(
      deviceId,
      servicesByDevice[deviceId] ?? const {},
      writes,
    );
    _session = session;
    return session;
  }
}

final class _InMemorySession implements BleSession {
  _InMemorySession(this.deviceId, this.services, this.writes);
  final List<SimulatedWrite> writes;

  final Map<String, InMemoryService> services;

  @override
  Future<GattCharacteristics?> discoverService(String serviceUuid) async {
    if (!isOpen) throw GattFailure.disconnected;
    final service = services[serviceUuid];
    if (service?.discoveryFailure case final failure?) throw failure;
    return service?.characteristics;
  }

  @override
  Future<Uint8List> readCharacteristic(
    String serviceUuid,
    String characteristicUuid,
  ) async {
    if (!isOpen) throw GattFailure.disconnected;
    final value = services[serviceUuid]?.values[characteristicUuid];
    if (value == null) throw GattFailure.readFailed;
    return Uint8List.fromList(value);
  }

  @override
  final String deviceId;

  final listeners = <(String, String), void Function(Uint8List)>{};
  final _confirmedIndications = <(String, String)>{};

  @override
  Future<CancelGattSubscription> subscribe(
    String serviceUuid,
    String characteristicUuid, {
    required GattUpdateMode mode,
    required void Function(Uint8List) onValue,
  }) async {
    if (!isOpen) throw GattFailure.disconnected;
    final key = (serviceUuid, characteristicUuid);
    final properties =
        services[serviceUuid]?.characteristics[characteristicUuid];
    final requiredProperty = mode == GattUpdateMode.notification
        ? GattProperty.notify
        : GattProperty.indicate;
    if (mode == GattUpdateMode.indication &&
        properties?.contains(GattProperty.notify) == true) {
      throw GattFailure.indicationsUnconfirmed;
    }
    if (listeners.containsKey(key) ||
        properties?.contains(requiredProperty) != true) {
      throw GattFailure.subscriptionFailed;
    }
    listeners[key] = onValue;
    if (mode == GattUpdateMode.indication) _confirmedIndications.add(key);
    return () async {
      if (listeners[key] != onValue) return;
      listeners.remove(key);
      _confirmedIndications.remove(key);
    };
  }

  @override
  Future<void> writeCharacteristic(
    String serviceUuid,
    String characteristicUuid,
    Uint8List value, {
    required GattWriteMode mode,
  }) async {
    if (!isOpen) throw GattFailure.disconnected;
    if (!_confirmedIndications.contains((serviceUuid, characteristicUuid))) {
      throw GattFailure.indicationsRequired;
    }
    final properties =
        services[serviceUuid]?.characteristics[characteristicUuid];
    if (properties?.contains(mode.requiredProperty) != true) {
      throw GattFailure.writeFailed;
    }
    writes.add((mode: mode, value: Uint8List.fromList(value)));
  }

  final _closed = Completer<void>();

  bool get isOpen => !_closed.isCompleted;

  @override
  Future<void> get disconnected => _closed.future;

  void close() {
    listeners.clear();
    _confirmedIndications.clear();
    if (isOpen) _closed.complete();
  }

  @override
  Future<void> disconnect() async => close();
}
