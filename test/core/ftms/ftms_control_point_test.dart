import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_control_point.dart';

void main() {
  test('decodes the recorded Request Control response', () {
    final response = decodeControlPointResponse(
      Uint8List.fromList([0x80, 0x00, 0x01]),
    );

    expect(
      (response.requestOpcode, response.result),
      (0x00, FtmsControlPointResult.success),
    );
  });

  test('decodes the recorded Stop response without parameters', () {
    final response = decodeControlPointResponse(
      Uint8List.fromList([0x80, 0x08, 0x01]),
    );

    expect(response.requestOpcode, 0x08);
    expect(response.result, FtmsControlPointResult.success);
    expect(response.parameters, isEmpty);
  });

  const rejectionResults = {
    0x02: FtmsControlPointResult.opcodeNotSupported,
    0x03: FtmsControlPointResult.invalidParameter,
    0x04: FtmsControlPointResult.operationFailed,
    0x05: FtmsControlPointResult.controlNotPermitted,
    0xff: FtmsControlPointResult.unknown,
  };
  for (final entry in rejectionResults.entries) {
    test('classifies response result ${entry.value.name}', () {
      final response = decodeControlPointResponse(
        Uint8List.fromList([0x80, 0x02, entry.key]),
      );

      expect((response.resultCode, response.result), (entry.key, entry.value));
    });
  }

  test('retains a snapshot of optional response parameters', () {
    final packet = Uint8List.fromList([
      0x80,
      0x13,
      0x01,
      0xe8,
      0x03,
      0x14,
      0x05,
    ]);
    final response = decodeControlPointResponse(packet);
    packet[3] = 0;

    expect(response.parameters, orderedEquals([0xe8, 0x03, 0x14, 0x05]));
  });

  test('rejects malformed response frames', () {
    for (final packet in [
      Uint8List(0),
      Uint8List.fromList([0x80, 0x00]),
      Uint8List.fromList([0x07, 0x00, 0x01]),
      Uint8List(21)..[0] = 0x80,
    ]) {
      expect(() => decodeControlPointResponse(packet), throwsFormatException);
    }
  });
}
