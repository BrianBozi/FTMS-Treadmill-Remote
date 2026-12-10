import 'dart:typed_data';

/// The treadmill's reported range and increment in hundredths of km/h.
final class FtmsSupportedSpeedRange {
  const FtmsSupportedSpeedRange._({
    required this.minimumHundredthsKmh,
    required this.maximumHundredthsKmh,
    required this.incrementHundredthsKmh,
  });

  final int minimumHundredthsKmh;
  final int maximumHundredthsKmh;
  final int incrementHundredthsKmh;
}

/// Reads the six-byte range without applying the device's speed policy.
FtmsSupportedSpeedRange decodeSupportedSpeedRange(Uint8List packet) {
  if (packet.length != 6) {
    throw const FormatException('Expected a six-byte FTMS speed range');
  }

  final data = ByteData.sublistView(packet);
  return FtmsSupportedSpeedRange._(
    minimumHundredthsKmh: data.getUint16(0, Endian.little),
    maximumHundredthsKmh: data.getUint16(2, Endian.little),
    incrementHundredthsKmh: data.getUint16(4, Endian.little),
  );
}
