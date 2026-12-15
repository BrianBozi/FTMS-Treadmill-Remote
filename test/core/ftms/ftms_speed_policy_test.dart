import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_commands.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_speed_policy.dart';
import 'package:ftms_treadmill_remote/core/ftms/ftms_speed_range.dart';

void main() {
  test('preserves the reported maximum and limits targets to whole steps', () {
    final policy = _linkerPolicy();

    expect(policy.reportedRange.maximumHundredthsKmh, 804);
    expect(policy.maximumSteppedTargetHundredthsKmh, 800);
    expect(policy.allowsTarget(160), isTrue);
    expect(policy.allowsTarget(800), isTrue);
    expect(policy.allowsTarget(804), isFalse);
  });

  test('offers the next higher and lower target by the reported increment', () {
    final policy = _linkerPolicy();

    expect(policy.nextHigherTarget(160), 192);
    expect(policy.nextLowerTarget(192), 160);
  });

  test('rejects an unusable speed range', () {
    expect(
      () => _policyFor([0xa0, 0x00, 0x24, 0x03, 0x00, 0x00]),
      throwsFormatException,
      reason: 'a zero increment cannot define steps',
    );
    expect(
      () => _policyFor([0x24, 0x03, 0xa0, 0x00, 0x20, 0x00]),
      throwsFormatException,
      reason: 'the reported minimum exceeds the maximum',
    );
  });

  test('converts integer wire speeds to km/h and MPH for display', () {
    expect(speedForDisplay(804, FtmsSpeedUnit.kilometersPerHour), 8.04);
    expect(
      speedForDisplay(160, FtmsSpeedUnit.milesPerHour),
      closeTo(0.99419391, 0.00000001),
    );
  });

  test('rejects targets outside the reported range or between steps', () {
    final policy = _linkerPolicy();

    expect(policy.allowsTarget(128), isFalse);
    expect(policy.allowsTarget(193), isFalse);
    expect(policy.allowsTarget(832), isFalse);
  });

  test('rejects the lowest signed integer before checking increments', () {
    final lowestSignedInteger = int.parse('-9223372036854775808');

    expect(_linkerPolicy().allowsTarget(lowestSignedInteger), isFalse);
  });

  test('stops stepping at the lowest and highest permitted targets', () {
    final policy = _linkerPolicy();

    expect(policy.nextHigherTarget(768), 800);
    expect(policy.nextHigherTarget(800), isNull);
    expect(policy.nextLowerTarget(160), isNull);
  });

  test('declines to step from a target outside the permitted increments', () {
    final policy = _linkerPolicy();

    expect(policy.nextHigherTarget(193), isNull);
    expect(policy.nextLowerTarget(804), isNull);
  });

  test(
    'anchors the steps to the reported minimum on a different treadmill',
    () {
      // Synthetic range of 1.30 to 2.80 km/h with 0.25 km/h increments.
      final policy = _policyFor([0x82, 0x00, 0x18, 0x01, 0x19, 0x00]);

      expect(policy.nextHigherTarget(130), 155);
      expect(policy.allowsTarget(150), isFalse);
      expect(policy.nextHigherTarget(255), 280);
    },
  );

  test('permits only the minimum when the range is shorter than one step', () {
    final policy = _policyFor([0x40, 0x01, 0x49, 0x01, 0x10, 0x00]);

    expect(policy.maximumSteppedTargetHundredthsKmh, 320);
    expect(policy.allowsTarget(320), isTrue);
    expect(policy.nextHigherTarget(320), isNull);
  });

  test(
    'one increase from the Linker minimum encodes as the recorded target',
    () {
      final target = _linkerPolicy().nextHigherTarget(160);

      expect(encodeTargetSpeed(target!), orderedEquals([0x02, 0xc0, 0x00]));
    },
  );
}

FtmsSpeedPolicy _linkerPolicy() {
  return _policyFor([0xa0, 0x00, 0x24, 0x03, 0x20, 0x00]);
}

FtmsSpeedPolicy _policyFor(List<int> packet) {
  return FtmsSpeedPolicy(decodeSupportedSpeedRange(Uint8List.fromList(packet)));
}
