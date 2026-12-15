import 'dart:typed_data';

/// Procedure outcomes returned by the Fitness Machine Control Point.
enum FtmsControlPointResult {
  success,
  opcodeNotSupported,
  invalidParameter,
  operationFailed,
  controlNotPermitted,
  unknown,
}

final class FtmsControlPointResponse {
  const FtmsControlPointResponse._({
    required this.requestOpcode,
    required this.resultCode,
    required this.parameters,
  });

  final int requestOpcode;
  final int resultCode;
  final Uint8List parameters;

  FtmsControlPointResult get result => switch (resultCode) {
    0x01 => FtmsControlPointResult.success,
    0x02 => FtmsControlPointResult.opcodeNotSupported,
    0x03 => FtmsControlPointResult.invalidParameter,
    0x04 => FtmsControlPointResult.operationFailed,
    0x05 => FtmsControlPointResult.controlNotPermitted,
    _ => FtmsControlPointResult.unknown,
  };
}

/// Reads the procedure's response header and preserves any response parameters.
FtmsControlPointResponse decodeControlPointResponse(Uint8List packet) {
  // The response has a three-byte header and up to 17 parameter bytes.
  if (packet.length < 3 || packet.length > 20) {
    throw const FormatException('Invalid FTMS control point response length');
  }
  if (packet[0] != 0x80) {
    throw const FormatException('Expected an FTMS response opcode of 0x80');
  }

  return FtmsControlPointResponse._(
    requestOpcode: packet[1],
    resultCode: packet[2],
    parameters: packet.sublist(3).asUnmodifiableView(),
  );
}
