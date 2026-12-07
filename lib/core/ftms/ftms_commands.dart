import 'dart:typed_data';

/// Encodes the FTMS Request Control procedure.
Uint8List encodeRequestControl() => Uint8List.fromList([0x00]);

/// Encodes the FTMS Start or Resume procedure.
Uint8List encodeStart() => Uint8List.fromList([0x07]);

/// Encodes the FTMS Stop or Pause procedure with the Stop parameter.
Uint8List encodeStop() => Uint8List.fromList([0x08, 0x01]);

/// Encodes a target speed in integer hundredths of km/h.
///
/// The caller validates the speed against the treadmill's supported range.
Uint8List encodeTargetSpeed(int hundredthsKmh) {
  RangeError.checkValueInInterval(hundredthsKmh, 0, 0xffff, 'hundredthsKmh');
  final command = ByteData(3)
    ..setUint8(0, 0x02)
    ..setUint16(1, hundredthsKmh, Endian.little);
  return command.buffer.asUint8List();
}
