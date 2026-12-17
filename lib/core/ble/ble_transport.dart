import 'dart:typed_data';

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

enum BleScanFailure implements Exception {
  busy,
  permissionDenied,
  poweredOff,
  unsupported,
  unavailable,
  failed,
}

abstract interface class BleScanner {
  /// Listen to start a scan, optionally limited to an advertised service.
  /// Cancel the subscription to stop it.
  Stream<BleAdvertisement> scan({String? serviceUuid});
}

enum BleConnectionFailure implements Exception {
  timedOut,
  permissionDenied,
  poweredOff,
  failed,
}

/// The native link may still be open. Keep this session for manual cleanup.
final class BleDisconnectUnconfirmed implements Exception {
  const BleDisconnectUnconfirmed(this.session);

  final BleSession session;
}

abstract interface class BleTransport implements BleScanner {
  /// Opens the selected device. Throws [StateError] if a session is active.
  /// Throws [BleDeviceUnavailable] if the device is no longer reachable.
  /// Other failures raise [BleConnectionFailure]. If canceling a timed-out
  /// attempt cannot be confirmed, [BleDisconnectUnconfirmed] retains the link.
  Future<BleSession> connect(String deviceId);
}

final class BleDeviceUnavailable implements Exception {
  const BleDeviceUnavailable();

  @override
  String toString() => 'The selected Bluetooth device is unavailable.';
}

enum GattFailure implements Exception {
  disconnected,
  ambiguous,
  timedOut,
  discoveryFailed,
  readFailed,
  subscriptionFailed,
  indicationsRequired,
  indicationsUnconfirmed,
  writeFailed,
}

enum GattWriteMode {
  withResponse(GattProperty.writeWithResponse),
  withoutResponse(GattProperty.writeWithoutResponse);

  const GattWriteMode(this.requiredProperty);
  final GattProperty requiredProperty;
}

enum GattUpdateMode { notification, indication }

typedef CancelGattSubscription = Future<void> Function();

enum GattProperty {
  read,
  notify,
  indicate,
  writeWithResponse,
  writeWithoutResponse,
}

/// Characteristic properties keyed by canonical UUID within one service.
typedef GattCharacteristics = Map<String, Set<GattProperty>>;

/// One connection to a peripheral, scoped to this session even on reconnect.
abstract interface class BleSession {
  String get deviceId;

  /// Returns null when the service is absent from the connected peripheral.
  Future<GattCharacteristics?> discoverService(String serviceUuid);

  Future<Uint8List> readCharacteristic(
    String serviceUuid,
    String characteristicUuid,
  );

  /// Listens before enabling updates. Completion confirms the platform request.
  /// The returned cancellation function is scoped to this session.
  Future<CancelGattSubscription> subscribe(
    String serviceUuid,
    String characteristicUuid, {
    required GattUpdateMode mode,
    required void Function(Uint8List) onValue,
  });

  /// Requires a supported mode and confirmed indications on this characteristic.
  /// Completion covers the GATT write only. A separate FTMS response may follow.
  Future<void> writeCharacteristic(
    String serviceUuid,
    String characteristicUuid,
    Uint8List value, {
    required GattWriteMode mode,
  });

  /// Completes on either local disconnect or link loss.
  Future<void> get disconnected;

  /// Safe to repeat, including after link loss or a subsequent connection.
  /// Throws [BleDisconnectUnconfirmed] if closure cannot be verified.
  Future<void> disconnect();
}
