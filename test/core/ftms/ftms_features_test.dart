import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_features.dart';

void main() {
  test('rejects truncated or oversized feature values', () {
    for (final length in [0, 4, 7, 9]) {
      expect(
        () => decodeFtmsFeatures(Uint8List(length)),
        throwsFormatException,
      );
    }
  });

  test('speed targeting belongs to the second little-endian feature field', () {
    final features = decodeFtmsFeatures(
      Uint8List.fromList([0x02, 0x01, 0, 0, 0x01, 0, 0, 0x80]),
    );

    expect(features.machineFlags, 0x102);
    expect(features.targetFlags, 0x80000001);
    expect(features.supportsSpeedTarget, isTrue);
    expect(features.reportsAverageSpeed, isFalse);

    final machineOnly = decodeFtmsFeatures(
      Uint8List.fromList([1, 0, 0, 0, 0, 0, 0, 0]),
    );
    expect(machineOnly.supportsSpeedTarget, isFalse);
    expect(machineOnly.reportsAverageSpeed, isTrue);
  });
}
