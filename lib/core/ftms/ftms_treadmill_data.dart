import 'dart:typed_data';

/// The flags and live belt-speed reading in one Treadmill Data notification.
final class FtmsTreadmillData {
  const FtmsTreadmillData._(this.flags, this.instantaneousSpeedHundredthsKmh);

  final int flags;
  final int? instantaneousSpeedHundredthsKmh;

  bool get hasMoreData => (flags & 0x01) != 0;
}

// Sizes of optional field groups for consecutive flag bits 1 through 12.
const _optionalFieldSizes = [
  2, // Average speed.
  3, // Total distance.
  4, // Inclination and ramp angle.
  4, // Positive and negative elevation gain.
  2, // Instantaneous pace.
  2, // Average pace.
  5, // Total energy, energy per hour, and energy per minute.
  1, // Heart rate.
  1, // Metabolic equivalent.
  2, // Elapsed time.
  2, // Remaining time.
  4, // Force on belt and power output.
];

/// Decodes the live speed and validates the fields advertised by the flags.
///
/// Earlier fragments in a split record omit live speed. Their speed is null.
FtmsTreadmillData decodeTreadmillData(Uint8List packet) {
  if (packet.length < 2) {
    throw const FormatException('Missing FTMS Treadmill Data flags');
  }

  final data = ByteData.sublistView(packet);
  final flags = data.getUint16(0, Endian.little);
  final hasSpeed = (flags & 0x01) == 0;
  var expectedLength = hasSpeed ? 4 : 2;
  for (var index = 0; index < _optionalFieldSizes.length; index++) {
    if ((flags & (1 << (index + 1))) != 0) {
      expectedLength += _optionalFieldSizes[index];
    }
  }
  if (packet.length != expectedLength) {
    throw FormatException(
      'FTMS Treadmill Data flags require $expectedLength bytes, '
      'got ${packet.length}',
    );
  }

  return FtmsTreadmillData._(
    flags,
    hasSpeed ? data.getUint16(2, Endian.little) : null,
  );
}
