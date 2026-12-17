import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_treadmill_data.dart';

void main() {
  test('0x2584 with 18 bytes never supplies a standard speed measurement', () {
    // The report recorded flags and length only. Field values are synthetic.
    final packet = Uint8List(18)..setAll(0, [0x84, 0x25, 0x24, 0x03]);
    final data = decodeTreadmillData(packet);
    expect(data.instantaneousSpeedHundredthsKmh, isNull);
    expect(data.unverifiedSpeedHundredthsKmh, 804);
  });

  test('0x2584 truncated to the standard length cannot become trusted', () {
    for (final length in [4, 15, 17, 19]) {
      final packet = Uint8List(length)..setAll(0, [0x84, 0x25]);
      expect(() => decodeTreadmillData(packet), throwsFormatException);
    }
  });

  test('the 0x2584 exception does not relax standard length checks', () {
    final standard = Uint8List(15)..setAll(0, [0x84, 0x05, 0xc0, 0]);
    final data = decodeTreadmillData(standard);
    expect(data.instantaneousSpeedHundredthsKmh, 192);
    expect(data.unverifiedSpeedHundredthsKmh, isNull);

    for (final flags in [0x0584, 0x2585, 0x4584]) {
      final packet = Uint8List(18);
      ByteData.sublistView(packet).setUint16(0, flags, Endian.little);
      expect(() => decodeTreadmillData(packet), throwsFormatException);
    }
  });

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
