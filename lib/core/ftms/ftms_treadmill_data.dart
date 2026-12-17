import 'dart:typed_data';

/// The flags and live belt-speed reading in one Treadmill Data notification.
final class FtmsTreadmillData {
  const FtmsTreadmillData._(
    this.flags, {
    this.instantaneousSpeedHundredthsKmh,
    this.unverifiedSpeedHundredthsKmh,
  });

  final int flags;
  final int? instantaneousSpeedHundredthsKmh;

  /// Diagnostic only. The field position is unconfirmed on this packet layout.
  final int? unverifiedSpeedHundredthsKmh;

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
    throw FormatException(
      'Incomplete flags (need 2 bytes, received ${packet.length})',
    );
  }

  final data = ByteData.sublistView(packet);
  final flags = data.getUint16(0, Endian.little);

  // The Mac capture sets reserved bit 13 and includes three unexplained bytes.
  // Only inspect the standard speed position for this exact observed layout.
  if (flags == 0x2584) {
    if (packet.length != 18) {
      throw FormatException(
        'Unrecognized length for flags 0x2584 (received ${packet.length} bytes)',
      );
    }
    return FtmsTreadmillData._(
      flags,
      unverifiedSpeedHundredthsKmh: data.getUint16(2, Endian.little),
    );
  }

  final hasSpeed = (flags & 0x01) == 0;
  var expectedLength = hasSpeed ? 4 : 2;
  for (var index = 0; index < _optionalFieldSizes.length; index++) {
    if ((flags & (1 << (index + 1))) != 0) {
      expectedLength += _optionalFieldSizes[index];
    }
  }
  if (packet.length != expectedLength) {
    final hexFlags = flags.toRadixString(16).padLeft(4, '0').toUpperCase();
    throw FormatException(
      'Flags 0x$hexFlags require $expectedLength bytes, received ${packet.length}',
    );
  }

  return FtmsTreadmillData._(
    flags,
    instantaneousSpeedHundredthsKmh: hasSpeed
        ? data.getUint16(2, Endian.little)
        : null,
  );
}
