import 'dart:typed_data';

enum FtmsMachineStatusEvent {
  reset,
  stoppedByUser,
  pausedByUser,
  stoppedBySafetyKey,
  startedOrResumed,
  targetSpeedChanged,
  controlPermissionLost,
  unknown,
}

/// A status event reported by the machine. Live belt speed comes from telemetry.
final class FtmsMachineStatus {
  const FtmsMachineStatus._({
    required this.opcode,
    required this.event,
    required this.targetSpeedHundredthsKmh,
    required this.parameters,
  });

  final int opcode;
  final FtmsMachineStatusEvent event;
  final int? targetSpeedHundredthsKmh;
  final Uint8List parameters;
}

/// Decodes treadmill-related status events and retains other opcodes as unknown.
FtmsMachineStatus decodeMachineStatus(Uint8List packet) {
  if (packet.isEmpty) {
    throw const FormatException('Missing FTMS machine status opcode');
  }

  final opcode = packet[0];
  final expectedLength = switch (opcode) {
    0x01 || 0x03 || 0x04 || 0xff => 1,
    0x02 => 2,
    0x05 => 3,
    _ => null,
  };
  if (expectedLength != null && packet.length != expectedLength) {
    throw const FormatException('Invalid FTMS machine status length');
  }

  final event = switch (opcode) {
    0x01 => FtmsMachineStatusEvent.reset,
    0x02 => switch (packet[1]) {
      0x01 => FtmsMachineStatusEvent.stoppedByUser,
      0x02 => FtmsMachineStatusEvent.pausedByUser,
      _ => FtmsMachineStatusEvent.unknown,
    },
    0x03 => FtmsMachineStatusEvent.stoppedBySafetyKey,
    0x04 => FtmsMachineStatusEvent.startedOrResumed,
    0x05 => FtmsMachineStatusEvent.targetSpeedChanged,
    0xff => FtmsMachineStatusEvent.controlPermissionLost,
    _ => FtmsMachineStatusEvent.unknown,
  };

  return FtmsMachineStatus._(
    opcode: opcode,
    event: event,
    targetSpeedHundredthsKmh: event == FtmsMachineStatusEvent.targetSpeedChanged
        ? ByteData.sublistView(packet).getUint16(1, Endian.little)
        : null,
    parameters: packet.sublist(1).asUnmodifiableView(),
  );
}
