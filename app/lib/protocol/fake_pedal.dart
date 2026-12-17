// Pedale simulato: parla il protocollo SysEx come farà il firmware, ma in memoria.
// Serve ai test e a provare l'app finché il firmware non ha l'USB MIDI.
// È anche il riferimento per chi implementerà il protocollo sul Daisy.
import 'dart:async';
import 'dart:typed_data';

import '../model/catalog.dart';
import '../model/setlist.dart';
import 'messages.dart';
import 'sysex.dart';
import 'transport.dart';

class FakePedal implements MidiTransport {
  FakePedal({
    required this.catalog,
    required this.setlist,
    this.firmware = 'simulato 0.5',
    this.latency = const Duration(milliseconds: 2),
    this.maxSongs = Limits.maxSongs,
  });

  final Catalog catalog; // i moduli "compilati" in questo pedale
  Setlist setlist; // la setlist "in flash"
  final String firmware;
  final Duration latency;
  final int maxSongs;

  int current = 0;
  bool bypass = false;

  /// Copia di lavoro del brano attuale (come Ui::work_ nel firmware); null = uguale al salvato.
  Song? work;
  int edits = 0;
  int masterDb = 0;
  bool get dirty => work != null;
  Song get currentWork => work ?? setlist.songs[current];

  /// Per i test: se vero, il pedale non risponde più.
  bool mute = false;

  /// Quante volte la setlist è stata scritta in flash.
  int flashWrites = 0;

  final _out = StreamController<Uint8List>.broadcast();
  String? _wName;
  List<Song?>? _wSongs;

  @override
  String get name => 'Pedale simulato';

  @override
  Stream<Uint8List> get incoming => _out.stream;

  @override
  Future<void> close() async {}

  @override
  Future<void> send(Uint8List sysex) async {
    if (mute) return;
    final Frame f;
    try {
      f = decodeFrame(sysex);
    } on ProtocolError {
      return; // il firmware ignora i SysEx non validi: l'app andrà in timeout
    }
    final reply = _handle(f);
    final state = _stateAfter;
    _stateAfter = false;
    Future.delayed(latency, () {
      if (_out.isClosed) return;
      _out.add(encodeFrame(reply));
      if (state) _emitState(); // come il firmware: STATO dopo la risposta, se è cambiato qualcosa
    });
  }

  /// Simula FS2 sul pedale: brano successivo, con messaggio di STATO spontaneo.
  void pressNext() {
    if (current < setlist.songs.length - 1) current++;
    work = null;
    _emitState();
  }

  /// Simula una modifica con l'encoder sul pedale (come la MANOPOLA): cambia il primo parametro.
  void turnKnob(int slot, String key, double v) {
    work ??= setlist.songs[current].copy();
    work!.slots[slot]!.params[key] = v;
    edits = (edits + 1) & 0xFF;
    _emitState();
  }

  bool _stateAfter = false;

  void _emitState() {
    final st = PedalState(song: current, bypass: bypass, dirty: dirty, scene: 0, edits: edits, masterDb: masterDb);
    _out.add(encodeFrame(Frame(Cmd.state, 0, st.encode())));
  }

  Frame _ack(Frame f, int status) => Frame(Cmd.ack, f.seq, Uint8List.fromList([status]));
  Frame _data(Frame f, Uint8List d) => Frame(f.cmd | Cmd.reply, f.seq, d);

  Frame _handle(Frame f) {
    try {
      switch (f.cmd) {
        case Cmd.hello:
          return _data(
              f,
              PedalInfo(
                protocol: kProtocolVersion,
                firmware: firmware,
                slots: catalog.slots,
                maxSongs: maxSongs,
                cpuBase: catalog.cpuBase,
                cpuMax: catalog.cpuMax,
                moduleCount: catalog.modules.length,
                songCount: setlist.songs.length,
                masterMin: -30,
                masterMax: 12,
              ).encode());
        case Cmd.getModule:
          final i = ByteReader(f.payload).u8();
          if (i >= catalog.modules.length) return _ack(f, Status.badIndex);
          return _data(f, encodeModule(i, catalog.modules[i]));
        case Cmd.getSetlist:
          return _data(f, encodeSetlistHeader(setlist.name, setlist.songs.length, current));
        case Cmd.getSong:
          final i = ByteReader(f.payload).u8();
          if (i >= setlist.songs.length) return _ack(f, Status.badIndex);
          return _data(f, encodeSong(i, setlist.songs[i], catalog));
        case Cmd.writeBegin:
          final (name, count, _) = decodeSetlistHeader(f.payload);
          if (count == 0 || count > maxSongs) return _ack(f, Status.tooMany);
          _wName = name;
          _wSongs = List<Song?>.filled(count, null);
          return _ack(f, Status.ok);
        case Cmd.writeSong:
          final w = _wSongs;
          if (w == null) return _ack(f, Status.noWrite);
          final (i, s, st) = _readSong(f.payload);
          if (st != Status.ok) return _ack(f, st);
          if (i >= w.length) return _ack(f, Status.badIndex);
          w[i] = s;
          return _ack(f, Status.ok);
        case Cmd.writeCommit:
          final w = _wSongs;
          if (w == null || w.any((s) => s == null)) return _ack(f, Status.noWrite);
          setlist = Setlist(name: _wName!, songs: w.cast<Song>());
          _wSongs = null;
          flashWrites++;
          if (current >= setlist.songs.length) current = 0; // come il firmware: resta sul brano
          work = null;
          _stateAfter = true;
          return _ack(f, Status.ok);
        case Cmd.writeAbort:
          _wSongs = null;
          return _ack(f, Status.ok);
        case Cmd.putSong:
          final (i, s, st) = _readSong(f.payload);
          if (st != Status.ok) return _ack(f, st);
          if (i >= setlist.songs.length) return _ack(f, Status.badIndex);
          setlist.songs[i] = s!;
          if (i == current) work = null;
          flashWrites++;
          _stateAfter = true;
          return _ack(f, Status.ok);
        case Cmd.setParam:
          // come il firmware: solo il brano attuale, solo la copia di lavoro (non salvata)
          final r = ByteReader(f.payload);
          final si = r.u8(), sl = r.u8(), pi = r.u8();
          final v = r.f32();
          if (si != current || sl >= catalog.slots) return _ack(f, Status.badIndex);
          final w = work ??= setlist.songs[current].copy();
          final slot = w.slots[sl];
          final m = slot == null ? null : catalog.byId(slot.fx);
          if (m == null || pi >= m.params.length) return _ack(f, Status.badIndex);
          slot!.params[m.params[pi].key] = m.params[pi].snap(v);
          return _ack(f, Status.ok);
        case Cmd.selectSong:
          final i = ByteReader(f.payload).u8();
          if (i >= setlist.songs.length) return _ack(f, Status.badIndex);
          current = i;
          work = null;
          _stateAfter = true;
          return _ack(f, Status.ok);
        case Cmd.liveSong:
          final (i, s, st) = _readSong(f.payload);
          if (st != Status.ok) return _ack(f, st);
          if (i >= setlist.songs.length) return _ack(f, Status.badIndex);
          current = i;
          setlist.songs[i]
            ..title = s!.title
            ..bpm = s.bpm;
          work = s;
          _stateAfter = true;
          return _ack(f, Status.ok);
        case Cmd.setMaster:
          final b = ByteReader(f.payload).u8();
          masterDb = (b >= 0x80 ? b - 0x100 : b).clamp(-30, 12);
          _stateAfter = true;
          return _ack(f, Status.ok);
        case Cmd.getLive:
          return _data(f, encodeSong(current, currentWork, catalog));
        default:
          return _ack(f, Status.unknownCommand);
      }
    } on ProtocolError {
      return _ack(f, Status.badFormat);
    }
  }

  (int, Song?, int) _readSong(Uint8List d) {
    // prima controlla gli id: decodeSong conserverebbe anche quelli sconosciuti
    final r = ByteReader(d);
    final idx = r.u8();
    r.str();
    r.u16();
    final n = r.u8();
    if (n != catalog.slots) return (idx, null, Status.badFormat);
    for (var i = 0; i < n; i++) {
      final id = r.id3();
      r.u8();
      final np = r.u8();
      for (var k = 0; k < np; k++) {
        r.f32();
      }
      if (id == null) continue;
      final m = catalog.byId(id);
      if (m == null) return (idx, null, Status.unknownModule);
      if (np != m.params.length) return (idx, null, Status.badFormat);
    }
    final (i, s) = decodeSong(d, catalog);
    s.title = clipText(s.title, Limits.maxTitle);
    if (s.cpu(catalog) > catalog.cpuMax) return (i, null, Status.cpuOver);
    return (i, s, Status.ok);
  }
}
