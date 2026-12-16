// Livello SysEx del protocollo app ↔ pedale (docs/PROTOCOLLO.md).
//
//   F0 7D 4F 4D <ver> <cmd> <seq> <dati a 7 bit ...> <chk> F7
//
// 7D = ID "non commerciale" della MIDI Association; 4F 4D = "OM".
// I dati sono byte a 8 bit impacchettati a gruppi di 7 → 8 (vedi pack7).
import 'dart:convert';
import 'dart:typed_data';

const int kSysexStart = 0xF0;
const int kSysexEnd = 0xF7;
const List<int> kHeader = [0x7D, 0x4F, 0x4D];
const int kProtocolVersion = 1;

/// Lunghezza massima di un messaggio SysEx completo (buffer del pedale).
const int kMaxSysexBytes = 512;

/// Byte grezzi massimi in un messaggio (dopo l'impacchettamento stanno sotto kMaxSysexBytes).
const int kMaxPayloadBytes = 384;

class ProtocolError implements Exception {
  ProtocolError(this.message);
  final String message;
  @override
  String toString() => message;
}

class Frame {
  const Frame(this.cmd, this.seq, this.payload);
  final int cmd; // 0x00..0x7F
  final int seq; // 0..127; 0 = messaggio spontaneo del pedale
  final Uint8List payload; // byte a 8 bit (già spacchettati)

  @override
  String toString() => 'Frame(cmd=0x${cmd.toRadixString(16)}, seq=$seq, ${payload.length} byte)';
}

/// 8 → 7 bit: ogni gruppo di (fino a) 7 byte diventa 1 byte con i bit alti + i 7 byte senza bit alto.
/// Il bit i del primo byte è il bit 7 del byte i del gruppo.
Uint8List pack7(List<int> data) {
  final out = BytesBuilder(copy: false);
  for (var i = 0; i < data.length; i += 7) {
    final n = (data.length - i).clamp(0, 7);
    var msb = 0;
    for (var k = 0; k < n; k++) {
      if (data[i + k] & 0x80 != 0) msb |= 1 << k;
    }
    out.addByte(msb);
    for (var k = 0; k < n; k++) {
      out.addByte(data[i + k] & 0x7F);
    }
  }
  return out.toBytes();
}

Uint8List unpack7(List<int> data) {
  final out = BytesBuilder(copy: false);
  for (var i = 0; i < data.length; i += 8) {
    final msb = data[i];
    final n = (data.length - i - 1).clamp(0, 7);
    if (n == 0) throw ProtocolError('dati a 7 bit troncati');
    for (var k = 0; k < n; k++) {
      out.addByte(data[i + 1 + k] | ((msb >> k) & 1) << 7);
    }
  }
  return out.toBytes();
}

/// XOR di tutti i byte dalla versione all'ultimo byte di dati, a 7 bit.
int checksum(List<int> bytes) => bytes.fold(0, (a, b) => a ^ b) & 0x7F;

Uint8List encodeFrame(Frame f) {
  if (f.payload.length > kMaxPayloadBytes) {
    throw ProtocolError('messaggio troppo lungo: ${f.payload.length} byte (massimo $kMaxPayloadBytes)');
  }
  final body = <int>[kProtocolVersion, f.cmd & 0x7F, f.seq & 0x7F, ...pack7(f.payload)];
  return Uint8List.fromList([kSysexStart, ...kHeader, ...body, checksum(body), kSysexEnd]);
}

/// Decodifica un SysEx completo (F0 ... F7). Lancia ProtocolError se non è valido.
Frame decodeFrame(List<int> m) {
  if (m.length < 9 || m.first != kSysexStart || m.last != kSysexEnd) throw ProtocolError('SysEx incompleto');
  for (var i = 0; i < kHeader.length; i++) {
    if (m[1 + i] != kHeader[i]) throw ProtocolError('SysEx di un altro dispositivo');
  }
  final body = m.sublist(4, m.length - 2);
  if (body.any((b) => b > 0x7F)) throw ProtocolError('byte non valido dentro il SysEx');
  if (checksum(body) != m[m.length - 2]) throw ProtocolError('checksum errato');
  if (body[0] != kProtocolVersion) throw ProtocolError('versione del protocollo ${body[0]} non supportata');
  return Frame(body[1], body[2], unpack7(body.sublist(3)));
}

/// Divide un flusso MIDI grezzo in messaggi SysEx completi (utile per i trasporti che
/// consegnano i byte a pezzi, come USB MIDI a pacchetti da 3 byte).
class SysexAssembler {
  SysexAssembler({this.onText});

  /// Righe di testo fuori dai SysEx (il log del pedale sulla seriale USB).
  final void Function(String line)? onText;
  final _buf = <int>[];
  final _text = <int>[];
  bool _in = false;

  /// Restituisce i messaggi completati da [bytes]. I byte fuori dai SysEx (note, clock, log) non sono messaggi.
  List<Uint8List> add(List<int> bytes) {
    final out = <Uint8List>[];
    for (final b in bytes) {
      if (!_in && b != kSysexStart && onText != null) {
        if (b == 0x0A) {
          final line = utf8.decode(_text, allowMalformed: true).trimRight();
          _text.clear();
          if (line.isNotEmpty) onText!(line);
        } else if (_text.length < 400) {
          _text.add(b);
        }
        continue;
      }
      if (b == kSysexStart) {
        _buf
          ..clear()
          ..add(b);
        _in = true;
      } else if (_in) {
        if (b >= 0xF8) continue; // real-time (clock) può stare in mezzo a un SysEx
        _buf.add(b);
        if (b == kSysexEnd) {
          out.add(Uint8List.fromList(_buf));
          _in = false;
        } else if (b & 0x80 != 0 || _buf.length > kMaxSysexBytes) {
          _in = false; // status inatteso o troppo lungo: messaggio scartato
        }
      }
    }
    return out;
  }
}
