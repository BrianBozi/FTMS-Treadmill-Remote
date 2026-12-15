/// A scan result. Only the platform-scoped ID identifies the peripheral.
final class BleAdvertisement {
  BleAdvertisement({
    required this.deviceId,
    this.name,
    Set<String> serviceUuids = const {},
  }) : serviceUuids = Set.unmodifiable(serviceUuids);

  final String deviceId;
  final String? name;

  /// Canonical, lowercase UUIDs. A peripheral may omit services here.
  final Set<String> serviceUuids;
}

abstract interface class BleTransport {
  /// Listen to start a scan. Cancel the subscription to stop it.
  Stream<BleAdvertisement> scan();

  /// Opens the selected device. Throws [StateError] if a session is active.
  /// Throws [BleDeviceUnavailable] if the device is no longer reachable.
  Future<BleSession> connect(String deviceId);
}

final class BleDeviceUnavailable implements Exception {
  const BleDeviceUnavailable();

  @override
  String toString() => 'The selected Bluetooth device is unavailable.';
}

/// One connection to a peripheral, scoped to this session even on reconnect.
abstract interface class BleSession {
  String get deviceId;

  /// Completes on either local disconnect or link loss.
  Future<void> get disconnected;

  /// Safe to repeat, including after link loss or a subsequent connection.
  Future<void> disconnect();
}
