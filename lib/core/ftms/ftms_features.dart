import 'dart:typed_data';

/// The two independent bitfields in Fitness Machine Feature (2ACC).
final class FtmsFeatures {
  const FtmsFeatures._(this.machineFlags, this.targetFlags);

  final int machineFlags;
  final int targetFlags;

  bool get reportsAverageSpeed => (machineFlags & 0x01) != 0;
  bool get supportsSpeedTarget => (targetFlags & 0x01) != 0;
}

FtmsFeatures decodeFtmsFeatures(Uint8List packet) {
  if (packet.length != 8) {
    throw const FormatException('Expected an eight-byte FTMS feature value');
  }
  final data = ByteData.sublistView(packet);
  return FtmsFeatures._(
    data.getUint32(0, Endian.little),
    data.getUint32(4, Endian.little),
  );
}
