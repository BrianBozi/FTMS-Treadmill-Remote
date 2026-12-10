import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_treadmill_data.dart';

void main() {
  test('decodes speed from a packet with pace and heart-rate fields', () {
    final telemetry = decodeTreadmillData(
      // Flags 0x0120, speed 804, two-byte pace, one-byte heart rate.
      Uint8List.fromList([0x20, 0x01, 0x24, 0x03, 0xe0, 0x00, 0x72]),
    );

    expect(
      (telemetry.hasMoreData, telemetry.instantaneousSpeedHundredthsKmh),
      (false, 804),
    );
  });

  test('leaves live speed absent in an earlier fragment', () {
    // Flags 0x0101 include More Data and Heart Rate.
    final telemetry = decodeTreadmillData(
      Uint8List.fromList([0x01, 0x01, 0x72]),
    );

    expect(
      (telemetry.hasMoreData, telemetry.instantaneousSpeedHundredthsKmh),
      (true, null),
    );
  });

  test('retains an explicitly measured zero speed', () {
    final telemetry = decodeTreadmillData(
      Uint8List.fromList([0x00, 0x00, 0x00, 0x00]),
    );

    expect(telemetry.instantaneousSpeedHundredthsKmh, 0);
  });

  test('accounts for distance, energy, and force/power field groups', () {
    final telemetry = decodeTreadmillData(
      Uint8List.fromList([
        0x84, 0x10, // Flags for distance, energy, and force/power.
        0x01, 0x01, // Live speed.
        0x36, 0x00, 0x01, // Total distance.
        0x10, 0x00, 0x2e, 0x00, 0x03, // Energy fields.
        0x03, 0x00, 0x04, 0x00, // Force and power.
      ]),
    );

    expect(telemetry.instantaneousSpeedHundredthsKmh, 257);
  });

  test('rejects incomplete and inconsistent telemetry records', () {
    for (final packet in [
      [0x00],
      [0x00, 0x00, 0x00],
      [0x20, 0x01, 0x24, 0x03, 0xe0, 0x00],
      [0x00, 0x00, 0x00, 0x00, 0x01],
    ]) {
      expect(
        () => decodeTreadmillData(Uint8List.fromList(packet)),
        throwsFormatException,
      );
    }
  });
}
