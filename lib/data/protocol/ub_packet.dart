import 'dart:typed_data';

const int kStx = 0x02;
const int kEtx = 0x03;
const int kHeaderSize = 7;
const int kTrailerSize = 3;

class UbProtocolException implements Exception {
  final String message;
  const UbProtocolException(this.message);

  @override
  String toString() => 'UbProtocolException: $message';
}

class UbPacket {
  final int sequence;
  final int version;
  final int cmdMajor;
  final int cmdMinor;
  final Uint8List body;
  final int crcReceived;
  final int crcComputed;
  final String crcStatus;

  const UbPacket({
    required this.sequence,
    required this.version,
    required this.cmdMajor,
    required this.cmdMinor,
    required this.body,
    required this.crcReceived,
    required this.crcComputed,
    required this.crcStatus,
  });

  String get cmdHex =>
      '${cmdMajor.toRadixString(16).padLeft(2, '0')}/${cmdMinor.toRadixString(16).padLeft(2, '0')}';
}

/// Standard CRC-16/MODBUS (polynomial 0xA001, initial value 0xFFFF).
int crc16Modbus(Uint8List data) {
  var crc = 0xFFFF;
  for (final byte in data) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      if ((crc & 0x0001) != 0) {
        crc = (crc >> 1) ^ 0xA001;
      } else {
        crc >>= 1;
      }
    }
  }
  return crc & 0xFFFF;
}

/// Frames a UB Smart Bus binary packet:
/// `[7B LE header] + [body] + [2B CRC16/MODBUS LE] + [1B ETX (0x03)]`.
Uint8List buildPacket({
  required int cmdMajor,
  required int cmdMinor,
  Uint8List? body,
  int sequence = 1,
  int version = 2,
}) {
  final payloadBody = body ?? Uint8List(0);
  final out = Uint8List(kHeaderSize + payloadBody.length + kTrailerSize);
  final view = ByteData.sublistView(out);

  out[0] = kStx;
  out[1] = sequence & 0xFF;
  out[2] = version & 0xFF;
  out[3] = cmdMajor & 0xFF;
  out[4] = cmdMinor & 0xFF;
  view.setUint16(5, payloadBody.length, Endian.little);

  out.setRange(kHeaderSize, kHeaderSize + payloadBody.length, payloadBody);

  final crc = crc16Modbus(
    Uint8List.sublistView(out, 0, kHeaderSize + payloadBody.length),
  );
  view.setUint16(kHeaderSize + payloadBody.length, crc, Endian.little);
  out[kHeaderSize + payloadBody.length + 2] = kEtx;
  return out;
}

/// Validates and parses a complete binary frame from `app.uscc.mn:63002`.
UbPacket parsePacket(Uint8List raw, {bool allowZeroCrc = true}) {
  if (raw.length < kHeaderSize + kTrailerSize) {
    throw UbProtocolException('Packet too short: ${raw.length} bytes');
  }
  final view = ByteData.sublistView(raw);
  final stx = raw[0];
  final seq = raw[1];
  final ver = raw[2];
  final major = raw[3];
  final minor = raw[4];
  final bodyLen = view.getUint16(5, Endian.little);

  if (stx != kStx) {
    throw UbProtocolException('Invalid STX: 0x${stx.toRadixString(16)}');
  }
  if (ver < 1 || ver > 5) {
    throw UbProtocolException('Unexpected protocol version: $ver');
  }
  final expectedTotal = kHeaderSize + bodyLen + kTrailerSize;
  if (raw.length != expectedTotal) {
    throw UbProtocolException(
      'Length mismatch: expected $expectedTotal, received ${raw.length}',
    );
  }

  final crcReceived = view.getUint16(kHeaderSize + bodyLen, Endian.little);
  final etx = raw[kHeaderSize + bodyLen + 2];
  if (etx != kEtx) {
    throw UbProtocolException('Invalid ETX: 0x${etx.toRadixString(16)}');
  }

  final crcComputed = crc16Modbus(
    Uint8List.sublistView(raw, 0, kHeaderSize + bodyLen),
  );
  final String crcStatus;
  if (crcReceived == crcComputed) {
    crcStatus = 'valid';
  } else if (crcReceived == 0 && allowZeroCrc) {
    crcStatus = 'omitted_zero';
  } else {
    throw UbProtocolException(
      'CRC mismatch: rx=0x${crcReceived.toRadixString(16)} '
      'calc=0x${crcComputed.toRadixString(16)}',
    );
  }

  return UbPacket(
    sequence: seq,
    version: ver,
    cmdMajor: major,
    cmdMinor: minor,
    body: Uint8List.fromList(raw.sublist(kHeaderSize, kHeaderSize + bodyLen)),
    crcReceived: crcReceived,
    crcComputed: crcComputed,
    crcStatus: crcStatus,
  );
}
