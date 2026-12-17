import 'dart:async';
import 'dart:typed_data';

import '../ftms/ftms_control_point.dart';
import '../ftms/ftms_machine_status.dart';
import '../ftms/ftms_treadmill_data.dart';
import '../ftms/ftms_uuids.dart';
import 'ble_transport.dart';
import 'treadmill_capabilities.dart';

enum SubscriptionStatus {
  unavailable,
  pending,
  active,
  unconfirmed,
  timedOut,
  failed,
}

typedef PacketCounts = ({int received, int invalid});

typedef UnverifiedSpeedSample = ({
  int hundredthsKmh,
  DateTime receivedAt,
  int flags,
  int packetLength,
});

/// One set of FTMS subscriptions for the lifetime of a connected treadmill.
final class TreadmillMonitor {
  TreadmillMonitor(this._session, this.capabilities, {this.onChanged});

  final BleSession _session;
  final TreadmillCapabilities capabilities;
  final void Function()? onChanged;
  final _cancelSubscriptions = <CancelGattSubscription>[];
  Future<void>? _startup;
  Future<void>? _shutdown;
  bool _closed = false;
  final _states = <String, SubscriptionStatus>{};
  final _invalidPackets = <String>{};
  final _packetCounts = <String, PacketCounts>{};
  String? _lastTreadmillDataError;
  ({int hundredthsKmh, DateTime receivedAt})? _lastSpeed;
  UnverifiedSpeedSample? _lastUnverifiedSpeed;
  int _unverifiedSpeedCount = 0;
  FtmsMachineStatus? _lastStatus;
  FtmsControlPointResponse? _lastResponse;

  int? get lastSpeedHundredthsKmh => _lastSpeed?.hundredthsKmh;
  DateTime? get lastSpeedReceivedAt => _lastSpeed?.receivedAt;
  UnverifiedSpeedSample? get lastUnverifiedSpeed => _lastUnverifiedSpeed;
  int get unverifiedSpeedCount => _unverifiedSpeedCount;
  String? get lastTreadmillDataError => _lastTreadmillDataError;
  FtmsMachineStatus? get lastStatus => _lastStatus;
  FtmsControlPointResponse? get lastResponse => _lastResponse;
  bool hasInvalidPacket(String uuid) => _invalidPackets.contains(uuid);
  PacketCounts packetCounts(String uuid) =>
      _packetCounts[uuid] ?? (received: 0, invalid: 0);

  SubscriptionStatus _state(String uuid) =>
      _states[uuid] ?? SubscriptionStatus.unavailable;
  SubscriptionStatus get treadmillData => _state(FtmsUuids.treadmillData);
  SubscriptionStatus get machineStatus => _state(FtmsUuids.machineStatus);
  SubscriptionStatus get controlPoint => _state(FtmsUuids.controlPoint);

  Future<void> start() {
    if (_closed) throw StateError('This monitor has closed');
    return _startup ??= _startSubscriptions();
  }

  Future<void> _startSubscriptions() async {
    unawaited(_session.disconnected.then((_) => close()));
    if (capabilities.profile == TreadmillProfile.noFtms ||
        capabilities.profile == TreadmillProfile.noTreadmillData) {
      return;
    }

    await _subscribe(
      FtmsUuids.treadmillData,
      GattUpdateMode.notification,
      _recordMeasuredSpeed,
    );
    if (capabilities
        .propertiesOf(FtmsUuids.machineStatus)
        .contains(GattProperty.notify)) {
      await _subscribe(
        FtmsUuids.machineStatus,
        GattUpdateMode.notification,
        (packet) => _lastStatus = decodeMachineStatus(packet),
      );
    }
    if (capabilities.controlWriteMode != null) {
      await _subscribe(
        FtmsUuids.controlPoint,
        GattUpdateMode.indication,
        (packet) => _lastResponse = decodeControlPointResponse(packet),
      );
    }
  }

  void _recordMeasuredSpeed(Uint8List packet) {
    final data = decodeTreadmillData(packet);
    if (data.unverifiedSpeedHundredthsKmh case final candidate?) {
      _unverifiedSpeedCount++;
      _lastUnverifiedSpeed = (
        hundredthsKmh: candidate,
        receivedAt: DateTime.now().toUtc(),
        flags: data.flags,
        packetLength: packet.length,
      );
      return;
    }
    final speed = data.instantaneousSpeedHundredthsKmh;
    if (speed == null) return;
    _lastSpeed = (hundredthsKmh: speed, receivedAt: DateTime.now().toUtc());
  }

  /// GATT completion does not establish FTMS acceptance. Never retry a write.
  Future<void> writeControlPoint(Uint8List command) async {
    final mode = capabilities.controlWriteMode;
    if (mode == null || controlPoint != SubscriptionStatus.active) {
      throw GattFailure.indicationsRequired;
    }
    await _session.writeCharacteristic(
      FtmsUuids.service,
      FtmsUuids.controlPoint,
      command,
      mode: mode,
    );
  }

  Future<void> _subscribe(
    String uuid,
    GattUpdateMode mode,
    void Function(Uint8List) onValue,
  ) async {
    if (_closed) return;
    _states[uuid] = SubscriptionStatus.pending;
    onChanged?.call();
    try {
      final cancel = await _session.subscribe(
        FtmsUuids.service,
        uuid,
        mode: mode,
        onValue: (packet) => _receivePacket(uuid, packet, onValue),
      );
      _cancelSubscriptions.add(cancel);
      if (!_closed) _states[uuid] = SubscriptionStatus.active;
    } on GattFailure catch (failure) {
      if (_closed) return;
      _states[uuid] = switch (failure) {
        GattFailure.indicationsUnconfirmed => SubscriptionStatus.unconfirmed,
        GattFailure.timedOut => SubscriptionStatus.timedOut,
        _ => SubscriptionStatus.failed,
      };
    }
    if (!_closed) onChanged?.call();
  }

  void _receivePacket(
    String uuid,
    Uint8List packet,
    void Function(Uint8List) decode,
  ) {
    if (_closed) return;
    final previous = packetCounts(uuid);
    var invalid = previous.invalid;
    try {
      decode(packet);
      _invalidPackets.remove(uuid);
    } on FormatException catch (error) {
      invalid++;
      _invalidPackets.add(uuid);
      if (uuid == FtmsUuids.treadmillData) {
        // Keep the last rejection for the report, even after a valid sample.
        _lastTreadmillDataError = error.message;
      }
    }
    _packetCounts[uuid] = (received: previous.received + 1, invalid: invalid);
    onChanged?.call();
  }

  Future<void> close() => _shutdown ??= _close();

  Future<void> _close() async {
    _closed = true;
    _states.clear();
    _invalidPackets.clear();
    _packetCounts.clear();
    _lastTreadmillDataError = null;
    _lastSpeed = null;
    _lastUnverifiedSpeed = null;
    _unverifiedSpeedCount = 0;
    _lastStatus = null;
    _lastResponse = null;
    // Include the cancellation handle from an enable request still in flight.
    await _startup;
    for (final cancel in _cancelSubscriptions) {
      try {
        await cancel();
      } on GattFailure {
        // The local listener is detached even if the peripheral has gone away.
      }
    }
    _cancelSubscriptions.clear();
  }
}
