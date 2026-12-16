import 'dart:async';

import 'package:ftms_treadmill_remote/core/ble/ble_transport.dart';

/// Each scan replays one finite sequence of advertisements.
final class InMemoryBleTransport implements BleTransport {
  InMemoryBleTransport(this.advertisements);

  final List<BleAdvertisement> advertisements;
  _InMemorySession? _session;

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
    final session = _InMemorySession(deviceId);
    _session = session;
    return session;
  }
}

final class _InMemorySession implements BleSession {
  _InMemorySession(this.deviceId);

  @override
  final String deviceId;

  final _closed = Completer<void>();

  bool get isOpen => !_closed.isCompleted;

  @override
  Future<void> get disconnected => _closed.future;

  void close() {
    if (isOpen) _closed.complete();
  }

  @override
  Future<void> disconnect() async => close();
}
