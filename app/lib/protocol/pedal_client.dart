// Lato app del protocollo: richieste al pedale e attesa delle risposte (docs/PROTOCOLLO.md).
import 'dart:async';
import 'dart:typed_data';

import '../model/catalog.dart';
import '../model/setlist.dart';
import 'messages.dart';
import 'sysex.dart';
import 'transport.dart';

class PedalError implements Exception {
  PedalError(this.message, [this.status]);
  final String message;
  final int? status;
  @override
  String toString() => message;
}

typedef Progress = void Function(int done, int total);

class PedalClient {
  PedalClient(this.transport, {this.timeout = const Duration(seconds: 2)}) {
    _sub = transport.incoming.listen(_onMessage);
  }

  final MidiTransport transport;
  final Duration timeout;
  late final StreamSubscription<Uint8List> _sub;
  final _pending = <int, Completer<Frame>>{};
  final _states = StreamController<PedalState>.broadcast();
  int _seq = 0;

  /// Stato inviato spontaneamente dal pedale (cambio brano, bypass...).
  Stream<PedalState> get states => _states.stream;

  void _onMessage(Uint8List m) {
    final Frame f;
    try {
      f = decodeFrame(m);
    } on ProtocolError {
      return; // messaggio rovinato o di un altro dispositivo: la richiesta andrà in timeout
    }
    if (f.seq == 0) {
      if (f.cmd == Cmd.state) {
        try {
          _states.add(PedalState.decode(f.payload));
        } on ProtocolError {
          // ignorato
        }
      }
      return;
    }
    _pending.remove(f.seq)?.complete(f);
  }

  /// Invia [cmd] e aspetta la risposta. Lancia PedalError se il pedale risponde con un errore o tace.
  Future<Frame> request(int cmd, [Uint8List? payload]) async {
    _seq = _seq % 127 + 1; // 1..127: lo 0 è dei messaggi spontanei
    final seq = _seq;
    final c = Completer<Frame>();
    _pending[seq] = c;
    await transport.send(encodeFrame(Frame(cmd, seq, payload ?? Uint8List(0))));
    final Frame f;
    try {
      f = await c.future.timeout(timeout);
    } on TimeoutException {
      _pending.remove(seq);
      throw PedalError('Il pedale non risponde (comando 0x${cmd.toRadixString(16).padLeft(2, '0')}).');
    }
    if (f.cmd == Cmd.ack) {
      final st = f.payload.isEmpty ? Status.badFormat : f.payload[0];
      if (st != Status.ok) throw PedalError('Il pedale ha rifiutato: ${Status.describe(st)}.', st);
    } else if (f.cmd != (cmd | Cmd.reply)) {
      throw PedalError('Risposta inattesa dal pedale (0x${f.cmd.toRadixString(16)}).');
    }
    return f;
  }

  Future<PedalInfo> hello() async {
    final f = await request(Cmd.hello);
    final info = PedalInfo.decode(f.payload);
    if (info.protocol != kProtocolVersion) {
      throw PedalError('Il pedale usa il protocollo ${info.protocol}, l\'app il $kProtocolVersion: aggiorna l\'app o il firmware.');
    }
    return info;
  }

  /// Il catalogo dei moduli che il firmware del pedale contiene davvero.
  Future<Catalog> readCatalog(PedalInfo info, {Progress? progress}) async {
    final modules = <ModuleDef>[];
    for (var i = 0; i < info.moduleCount; i++) {
      final f = await request(Cmd.getModule, Uint8List.fromList([i]));
      final (idx, m) = decodeModule(f.payload);
      if (idx != i) throw PedalError('Modulo $idx ricevuto al posto del $i.');
      modules.add(m);
      progress?.call(i + 1, info.moduleCount);
    }
    return Catalog(cpuBase: info.cpuBase, cpuMax: info.cpuMax, slots: info.slots, modules: modules);
  }

  /// Il brano [index] com'è salvato sul pedale.
  Future<(int, Song)> readSong(int index, Catalog c) async =>
      decodeSong((await request(Cmd.getSong, Uint8List.fromList([index]))).payload, c);

  Future<Setlist> readSetlist(Catalog c, {Progress? progress}) async {
    final (name, count, _) = decodeSetlistHeader((await request(Cmd.getSetlist)).payload);
    final songs = <Song>[];
    for (var i = 0; i < count; i++) {
      final f = await request(Cmd.getSong, Uint8List.fromList([i]));
      final (idx, s) = decodeSong(f.payload, c);
      if (idx != i) throw PedalError('Brano $idx ricevuto al posto del $i.');
      songs.add(s);
      progress?.call(i + 1, count);
    }
    return Setlist(name: name, songs: songs);
  }

  /// Sostituisce tutta la setlist. Il pedale la salva in flash solo al COMMIT finale:
  /// se qualcosa va storto a metà, resta la setlist di prima.
  Future<void> writeSetlist(Setlist s, Catalog c, {Progress? progress}) async {
    final problems = s.problems(c);
    if (problems.isNotEmpty) throw PedalError('La setlist non si può inviare:\n${problems.join('\n')}');
    await request(Cmd.writeBegin, encodeSetlistHeader(s.name, s.songs.length));
    try {
      for (var i = 0; i < s.songs.length; i++) {
        await request(Cmd.writeSong, encodeSong(i, s.songs[i], c));
        progress?.call(i + 1, s.songs.length);
      }
      await request(Cmd.writeCommit);
    } catch (_) {
      try {
        await request(Cmd.writeAbort);
      } catch (_) {
        // il pedale scarta comunque la scrittura incompleta
      }
      rethrow;
    }
  }

  /// Sostituisce e salva il preset di un solo brano.
  Future<void> putSong(int index, Song s, Catalog c) => request(Cmd.putSong, encodeSong(index, s, c));

  /// Cambia un parametro dal vivo, senza salvare (si sente subito sul pedale).
  Future<void> setParam(int song, int slot, int param, double value) =>
      request(Cmd.setParam, encodeSetParam(song, slot, param, value));

  /// Sostituisce la copia di lavoro del brano [index] (lo seleziona se serve): si sente subito,
  /// il pedale mostra "NON SALVATO". Niente flash: per salvare c'è [putSong].
  Future<void> liveSong(int index, Song s, Catalog c) => request(Cmd.liveSong, encodeSong(index, s, c));

  /// La copia di lavoro del brano attuale sul pedale (con le modifiche fatte con l'encoder).
  Future<(int, Song)> readLive(Catalog c) async => decodeSong((await request(Cmd.getLive)).payload, c);

  /// Volume generale in dB (non fa parte dei preset). Il pedale lo limita ai suoi valori.
  Future<void> setMaster(int db) => request(Cmd.setMaster, Uint8List.fromList([db & 0xFF]));

  /// Porta il pedale sul brano [index].
  Future<void> selectSong(int index) => request(Cmd.selectSong, Uint8List.fromList([index]));

  Future<void> close() async {
    await _sub.cancel();
    for (final c in _pending.values) {
      c.completeError(PedalError('Connessione chiusa.'));
    }
    _pending.clear();
    await _states.close();
    await transport.close();
  }
}
