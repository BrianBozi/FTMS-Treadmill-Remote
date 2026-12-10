import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_speed_range.dart';

void main() {
  test('preserves the recorded speed limits and increment', () {
    final range = decodeSupportedSpeedRange(
      Uint8List.fromList([0xa0, 0x00, 0x24, 0x03, 0x20, 0x00]),
    );

    expect(
      (
        range.minimumHundredthsKmh,
        range.maximumHundredthsKmh,
        range.incrementHundredthsKmh,
      ),
      (160, 804, 32),
    );
  });

  test('reads byte views using the view offsets', () {
    final buffer = Uint8List.fromList([
      0xff,
      0x00,
      0x01,
      0x00,
      0x03,
      0x08,
      0x00,
      0xff,
    ]);
    final range = decodeSupportedSpeedRange(
      Uint8List.sublistView(buffer, 1, 7),
    );

    expect(
      (
        range.minimumHundredthsKmh,
        range.maximumHundredthsKmh,
        range.incrementHundredthsKmh,
      ),
      (256, 768, 8),
    );
  });

  test('rejects speed ranges with missing or extra bytes', () {
    expect(
      () => decodeSupportedSpeedRange(Uint8List(5)),
      throwsFormatException,
    );
    expect(
      () => decodeSupportedSpeedRange(Uint8List(7)),
      throwsFormatException,
    );
  });
}
