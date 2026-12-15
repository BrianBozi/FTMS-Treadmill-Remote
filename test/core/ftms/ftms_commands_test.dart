import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_commands.dart';

void main() {
  test('encodes the recorded Request Control command', () {
    expect(encodeRequestControl(), orderedEquals([0x00]));
  });

  test('encodes the recorded Start command', () {
    expect(encodeStart(), orderedEquals([0x07]));
  });

  test('encodes the recorded Stop command', () {
    expect(encodeStop(), orderedEquals([0x08, 0x01]));
  });

  test('encodes the recorded 1.92 km/h target speed command', () {
    expect(encodeTargetSpeed(192), orderedEquals([0x02, 0xc0, 0x00]));
  });

  test('preserves both bytes of the target speed in little-endian order', () {
    expect(encodeTargetSpeed(0x0123), orderedEquals([0x02, 0x23, 0x01]));
  });

  test('encodes the unsigned 16-bit field endpoints', () {
    expect(encodeTargetSpeed(0), orderedEquals([0x02, 0x00, 0x00]));
    expect(encodeTargetSpeed(0xffff), orderedEquals([0x02, 0xff, 0xff]));
  });

  test('rejects target speeds outside the unsigned 16-bit field', () {
    expect(() => encodeTargetSpeed(-1), throwsRangeError);
    expect(() => encodeTargetSpeed(0x10000), throwsRangeError);
  });
}
