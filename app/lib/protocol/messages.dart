// Comandi e contenuto dei messaggi (docs/PROTOCOLLO.md). Numeri little-endian, float IEEE-754 a 32 bit,
// testi = 1 byte di lunghezza + caratteri (ASCII/UTF-8, massimo 32 byte).
import 'dart:convert';
import 'dart:typed_data';

import '../model/catalog.dart';
import '../model/setlist.dart';
import 'sysex.dart';

/// Codici dei comandi. Richieste app → pedale: 0x01..0x3F. Risposte: richiesta | 0x40.
abstract final class Cmd {
  static const hello = 0x01;
  static const getModule = 0x02;
  static const getSetlist = 0x03;
  static const getSong = 0x04;
  static const writeBegin = 0x10;
  static const writeSong = 0x11;
  static const writeCommit = 0x12;
  static const writeAbort = 0x13;
  static const putSong = 0x14;
  static const setParam = 0x15;
  static const selectSong = 0x16;
  static const liveSong = 0x17;
  static const getLive = 0x18;
  static const setMaster = 0x19; // volume generale in dB (i8)

  static const reply = 0x40; // risposta con dati = richiesta | 0x40
  static const state = 0x60; // spontaneo: stato del pedale cambiato
  static const ack = 0x7E; // esito senza dati: status (0 = OK)
}

/// Esiti di ACK.
abstract final class Status {
  static const ok = 0;
  static const badFormat = 1;
  static const badIndex = 2;
  static const unknownModule = 3;
  static const cpuOver = 4;
  static const noWrite = 5;
  static const flash = 6;
  static const unknownCommand = 7;
  static const tooMany = 8;

  static String describe(int s) => switch (s) {
        ok => 'OK',
        badFormat => 'messaggio non valido',
        badIndex => 'indice fuori dai limiti',
        unknownModule => 'effetto non presente nel pedale',
        cpuOver => 'CPU del preset oltre il limite',
        noWrite => 'scrittura della setlist non iniziata',
        flash => 'errore di scrittura in flash',
        unknownCommand => 'comando non supportato dal firmware',
        tooMany => 'troppi brani',
        _ => 'errore $s',
      };
}

class ByteWriter {
  final _b = BytesBuilder();
  void u8(int v) => _b.addByte(v & 0xFF);
  void u16(int v) => _b.add([v & 0xFF, (v >> 8) & 0xFF]);
  void f32(double v) => _b.add((ByteData(4)..setFloat32(0, v, Endian.little)).buffer.asUint8List());
  void str(String s) {
    var b = utf8.encode(s);
    if (b.length > 32) b = b.sublist(0, 32);
    u8(b.length);
    _b.add(b);
  }

  void id3(String? id) => _b.add(id == null ? [0, 0, 0] : ascii.encode(id.padRight(3).substring(0, 3)));
  Uint8List bytes() => _b.toBytes();
}

class ByteReader {
  ByteReader(this._d);
  final Uint8List _d;
  int _i = 0;

  void _need(int n) {
    if (_i + n > _d.length) throw ProtocolError('messaggio più corto del previsto');
  }

  int u8() {
    _need(1);
    return _d[_i++];
  }

  int u16() {
    _need(2);
    final v = _d[_i] | _d[_i + 1] << 8;
    _i += 2;
    return v;
  }

  double f32() {
    _need(4);
    final v = ByteData.sublistView(_d, _i, _i + 4).getFloat32(0, Endian.little);
    _i += 4;
    return v;
  }

  String str() {
    final n = u8();
    _need(n);
    final s = utf8.decode(_d.sublist(_i, _i + n), allowMalformed: true);
    _i += n;
    return s;
  }

  String? id3() {
    _need(3);
    final b = _d.sublist(_i, _i + 3);
    _i += 3;
    return b.every((x) => x == 0) ? null : ascii.decode(b, allowInvalid: true);
  }

  bool get done => _i >= _d.length;
}

/// Risposta a HELLO.
class PedalInfo {
  const PedalInfo({
    required this.protocol,
    required this.firmware,
    required this.slots,
    required this.maxSongs,
    required this.cpuBase,
    required this.cpuMax,
    required this.moduleCount,
    required this.songCount,
    this.masterMin,
    this.masterMax,
  });
  final int protocol, slots, maxSongs, cpuBase, cpuMax, moduleCount, songCount;
  final String firmware;

  /// Limiti del volume generale in dB; null se il firmware non permette di regolarlo dall'app.
  final int? masterMin, masterMax;
  bool get hasMaster => masterMin != null && masterMax != null;

  Uint8List encode() => (ByteWriter()
        ..u8(protocol)
        ..str(firmware)
        ..u8(slots)
        ..u8(maxSongs)
        ..u8(cpuBase)
        ..u8(cpuMax)
        ..u8(moduleCount)
        ..u8(songCount)
        ..u8((masterMin ?? 0) & 0xFF)
        ..u8((masterMax ?? 0) & 0xFF))
      .bytes();

  factory PedalInfo.decode(Uint8List d) {
    final r = ByteReader(d);
    return PedalInfo(
      protocol: r.u8(),
      firmware: r.str(),
      slots: r.u8(),
      maxSongs: r.u8(),
      cpuBase: r.u8(),
      cpuMax: r.u8(),
      moduleCount: r.u8(),
      songCount: r.u8(),
      masterMin: r.done ? null : _i8(r.u8()),
      masterMax: r.done ? null : _i8(r.u8()),
    );
  }
}

// ---------------------------------------------------------------- MODULO (risposta a GET_MODULE)
Uint8List encodeModule(int index, ModuleDef m) {
  final w = ByteWriter()
    ..u8(index)
    ..id3(m.id)
    ..str(m.name)
    ..str(m.abbr)
    ..u8(m.color >> 16)
    ..u8(m.color >> 8)
    ..u8(m.color)
    ..u8(m.cost)
    ..u8(m.params.length);
  for (final p in m.params) {
    w
      ..str(p.key)
      ..str(p.name)
      ..str(p.unit)
      ..f32(p.min)
      ..f32(p.max)
      ..f32(p.step)
      ..f32(p.def)
      ..u8(p.dec)
      ..u8(p.options?.length ?? 0);
    for (final o in p.options ?? const <String>[]) {
      w.str(o);
    }
  }
  return w.bytes();
}

/// I float a 32 bit non sono esatti (0.05 → 0.0500000007): si arrotondano a 6 cifre.
double _clean(double v) => double.parse(v.toStringAsPrecision(7));

(int, ModuleDef) decodeModule(Uint8List d) {
  final r = ByteReader(d);
  final index = r.u8();
  final id = r.id3() ?? (throw ProtocolError('modulo senza id'));
  final name = r.str(), abbr = r.str();
  final color = r.u8() << 16 | r.u8() << 8 | r.u8();
  final cost = r.u8();
  final np = r.u8();
  final params = <ParamDef>[];
  for (var i = 0; i < np; i++) {
    final key = r.str(), pname = r.str(), unit = r.str();
    final min = _clean(r.f32()), max = _clean(r.f32()), step = _clean(r.f32()), def = _clean(r.f32());
    final dec = r.u8();
    final nopts = r.u8();
    final opts = nopts == 0 ? null : [for (var k = 0; k < nopts; k++) r.str()];
    params.add(ParamDef(key: key, name: pname, unit: unit, min: min, max: max, step: step, def: def, dec: dec, options: opts));
  }
  return (index, ModuleDef(id: id, name: name, abbr: abbr, color: color, cost: cost, params: params));
}

// ---------------------------------------------------------------- SETLIST (risposta a GET_SETLIST, WRITE_BEGIN)
Uint8List encodeSetlistHeader(String name, int count, [int current = 0]) => (ByteWriter()
      ..str(name)
      ..u8(count)
      ..u8(current))
    .bytes();

(String, int, int) decodeSetlistHeader(Uint8List d) {
  final r = ByteReader(d);
  return (r.str(), r.u8(), r.done ? 0 : r.u8());
}

// ---------------------------------------------------------------- BRANO (SONG, WRITE_SONG, PUT_SONG)
/// I parametri viaggiano come float nell'ordine del modulo nel catalogo del PEDALE.
Uint8List encodeSong(int index, Song s, Catalog c) {
  final w = ByteWriter()
    ..u8(index)
    ..str(s.title)
    ..u16(s.bpm)
    ..u8(s.slots.length);
  for (final sl in s.slots) {
    if (sl == null) {
      w
        ..id3(null)
        ..u8(0)
        ..u8(0);
      continue;
    }
    final m = c.byId(sl.fx);
    if (m == null) throw ProtocolError('il pedale non ha l\'effetto "${sl.fx}"');
    w
      ..id3(sl.fx)
      ..u8(sl.on ? 1 : 0)
      ..u8(m.params.length);
    for (final p in m.params) {
      w.f32(sl.params[p.key] ?? p.def);
    }
  }
  return w.bytes();
}

(int, Song) decodeSong(Uint8List d, Catalog c) {
  final r = ByteReader(d);
  final index = r.u8();
  final title = r.str();
  final bpm = r.u16();
  final n = r.u8();
  final slots = List<Slot?>.filled(c.slots, null);
  for (var i = 0; i < n; i++) {
    final id = r.id3();
    final flags = r.u8();
    final np = r.u8();
    final vals = [for (var k = 0; k < np; k++) _clean(r.f32())];
    if (id == null || i >= c.slots) continue;
    final m = c.byId(id);
    final params = <String, double>{};
    for (var k = 0; k < np; k++) {
      params[m != null && k < m.params.length ? m.params[k].key : 'p$k'] = vals[k];
    }
    slots[i] = Slot(fx: id, on: flags & 1 != 0, params: params)..normalize(c);
  }
  return (index, Song(title: title, bpm: bpm, slots: slots));
}

// ---------------------------------------------------------------- SET_PARAM (ritocco dal vivo, non salvato)
Uint8List encodeSetParam(int song, int slot, int param, double value) => (ByteWriter()
      ..u8(song)
      ..u8(slot)
      ..u8(param)
      ..f32(value))
    .bytes();

// ---------------------------------------------------------------- STATO (spontaneo)
int _i8(int b) => b >= 0x80 ? b - 0x100 : b;

class PedalState {
  const PedalState({
    required this.song,
    required this.bypass,
    required this.dirty,
    required this.scene,
    this.edits = 0,
    this.masterDb,
  });

  /// Volume generale in dB (null con un firmware che non lo riporta).
  final int? masterDb;
  final int song, scene;
  final bool bypass, dirty;

  /// Contatore (0..255) delle modifiche fatte con l'encoder sul pedale: se cambia, l'app rilegge (GET_LIVE).
  final int edits;

  Uint8List encode() => (ByteWriter()
        ..u8(song)
        ..u8((bypass ? 1 : 0) | (dirty ? 2 : 0))
        ..u8(scene)
        ..u8(edits)
        ..u8((masterDb ?? 0) & 0xFF))
      .bytes();

  factory PedalState.decode(Uint8List d) {
    final r = ByteReader(d);
    final song = r.u8(), f = r.u8(), scene = r.u8();
    final edits = r.done ? 0 : r.u8();
    final master = r.done ? null : _i8(r.u8());
    return PedalState(song: song, bypass: f & 1 != 0, dirty: f & 2 != 0, scene: scene, edits: edits, masterDb: master);
  }
}
