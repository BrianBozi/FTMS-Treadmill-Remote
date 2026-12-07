import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_machine_status.dart';

void main() {
  test('decodes a target speed change reported by the treadmill', () {
    final status = decodeMachineStatus(Uint8List.fromList([0x05, 0x24, 0x03]));

    expect(
      (status.event, status.targetSpeedHundredthsKmh),
      (FtmsMachineStatusEvent.targetSpeedChanged, 804),
    );
  });

  const events = [
    ([0x01], FtmsMachineStatusEvent.reset),
    ([0x02, 0x01], FtmsMachineStatusEvent.stoppedByUser),
    ([0x02, 0x02], FtmsMachineStatusEvent.pausedByUser),
    ([0x03], FtmsMachineStatusEvent.stoppedBySafetyKey),
    ([0x04], FtmsMachineStatusEvent.startedOrResumed),
    ([0xff], FtmsMachineStatusEvent.controlPermissionLost),
    ([0x02, 0x07], FtmsMachineStatusEvent.unknown),
  ];
  for (final (packet, event) in events) {
    test('decodes the ${event.name} machine status', () {
      final status = decodeMachineStatus(Uint8List.fromList(packet));

      expect(status.event, event);
      expect(status.targetSpeedHundredthsKmh, isNull);
    });
  }

  test('preserves the opcode and parameters for an unhandled status', () {
    final status = decodeMachineStatus(Uint8List.fromList([0x06, 0xfd, 0xff]));

    expect(status.event, FtmsMachineStatusEvent.unknown);
    expect(status.opcode, 0x06);
    expect(status.parameters, orderedEquals([0xfd, 0xff]));
  });

  test('rejects malformed status frames for known opcodes', () {
    for (final packet in [
      <int>[],
      [0x02],
      [0x05, 0x24],
      [0x03, 0x00],
    ]) {
      expect(
        () => decodeMachineStatus(Uint8List.fromList(packet)),
        throwsFormatException,
      );
    }
  });
}
