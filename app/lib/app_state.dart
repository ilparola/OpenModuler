// Stato dell'app: catalogo, libreria di setlist, setlist aperta, collegamento al pedale.
//
// "Dal vivo": quando sul pedale c'è la setlist aperta qui, il pedale la segue in tempo reale.
//   - Le modifiche al brano attuale si sentono subito (LIVE_SONG) e dopo un attimo di pausa
//     vengono salvate anche sul pedale (PUT_SONG); brani aggiunti, tolti o spostati ricaricano
//     la setlist intera (WRITE_*).
//   - Scegliere un brano qui lo fa suonare al pedale; cambiarlo coi footswitch lo seleziona qui.
//   - Le modifiche fatte con l'encoder sul pedale tornano qui (STATO → GET_LIVE).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'model/catalog.dart';
import 'model/library.dart';
import 'model/setlist.dart';
import 'model/setlist_file.dart';
import 'protocol/fake_pedal.dart';
import 'protocol/messages.dart';
import 'protocol/pedal_client.dart';
import 'protocol/serial_transport.dart';
import 'protocol/transport.dart';

Future<Catalog> loadBundledCatalog() async =>
    Catalog.fromJson(jsonDecode(await rootBundle.loadString('assets/catalog.json')) as Map<String, dynamic>);

/// Tempi della sincronizzazione col pedale (più corti nei test).
class SyncTiming {
  const SyncTiming({
    this.diskSave = const Duration(milliseconds: 600),
    this.pedalSave = const Duration(milliseconds: 1200),
    this.liveGap = const Duration(milliseconds: 30),
  });
  final Duration diskSave; // pausa prima di scrivere il file
  final Duration pedalSave; // pausa prima di salvare sulla flash del pedale
  final Duration liveGap; // tra due invii dal vivo (trascinando uno slider)
}

class AppState extends ChangeNotifier {
  AppState(this.catalog, {this.library, this.timing = const SyncTiming()}) : setlist = demoSetlist(catalog);

  /// Catalogo in uso: quello incluso nell'app (generato dal firmware) o quello letto dal pedale.
  Catalog catalog;
  String catalogSource = 'firmware incluso nell\'app';
  final SyncTiming timing;

  // ---- libreria e setlist aperta
  final SetlistLibrary? library;
  List<LibraryEntry> entries = [];
  Setlist setlist;
  String? filePath; // file della libreria (o esterno) della setlist aperta
  bool dirty = false; // modifiche non ancora scritte sul file
  int songIndex = 0;
  int? slotIndex = 0;
  Timer? _saveTimer;

  // ---- pedale
  PedalClient? client;
  MidiTransport? _transport;
  PedalInfo? pedalInfo;
  String? pedalName;
  bool busy = false;
  String? pedalStatus;
  PedalState? pedalState;
  Setlist? pedalSetlist; // quello che c'è sul pedale (letto alla connessione, aggiornato a ogni invio)
  String? pedalLibraryPath; // la setlist della libreria uguale a quella del pedale, se c'è
  final List<String> pedalLog = [];
  StreamSubscription<PedalState>? _stateSub;
  StreamSubscription<String>? _logSub;
  Timer? _scanTimer;
  final Set<String> _failedPorts = {};

  // ---- sincronizzazione dal vivo
  Future<void> _queue = Future.value();
  final Set<Song> _songsToSave = {};
  bool _structural = false; // brani aggiunti/tolti/spostati o nome cambiato: va ricaricata tutta
  Timer? _syncTimer;
  bool _liveDirty = false, _liveBusy = false;
  final Set<int> _pedalEdited = {}; // brani cambiati dall'encoder del pedale e non ancora salvati là

  Song get song => setlist.songs[songIndex];
  Slot? get slot => slotIndex == null ? null : song.slots[slotIndex!];
  bool get connected => client != null;
  int? get pedalSong => pedalState?.song;
  String get fileName => filePath == null ? 'senza nome.$kSetlistExtension' : filePath!.split(Platform.pathSeparator).last;

  /// Il pedale ha la setlist aperta qui: le modifiche arrivano dal vivo.
  bool linked = false;
  bool get syncing => _structural || _songsToSave.isNotEmpty;

  // ------------------------------------------------------------ libreria
  /// All'avvio: apre l'ultima setlist modificata, o crea quella di esempio se la libreria è vuota.
  Future<void> init() async {
    final lib = library;
    if (lib == null) return;
    refreshLibrary();
    if (entries.isEmpty) {
      final p = lib.freePath(setlist.name);
      await lib.save(p, setlist, catalog);
      refreshLibrary();
      filePath = p;
    } else {
      final last = entries.where((e) => e.error == null).toList()..sort((a, b) => b.modified.compareTo(a.modified));
      if (last.isNotEmpty) _load(last.first.path);
    }
    notifyListeners();
  }

  void refreshLibrary() {
    final lib = library;
    if (lib == null) return;
    entries = lib.list(catalog);
    _matchPedal();
  }

  void _load(String path) {
    final s = (library ?? SetlistLibrary(File(path).parent)).load(path, catalog);
    if (s.songs.isEmpty) s.songs.add(Song(title: 'Brano 1', bpm: 120, nslots: catalog.slots));
    _open(s, path);
  }

  void _open(Setlist s, String? path) {
    _cancelSync();
    setlist = s;
    filePath = path;
    songIndex = 0;
    slotIndex = 0;
    dirty = false;
    _checkLinked();
    if (linked && pedalSong != null && pedalSong! < setlist.songs.length) songIndex = pedalSong!;
  }

  /// Apre un'altra setlist della libreria (quella aperta è già salvata).
  Future<void> openEntry(String path) async {
    await flushSave();
    try {
      _load(path);
      if (connected) pedalStatus = linked ? 'Dal vivo: sul pedale c\'è questa setlist.' : null;
    } catch (e) {
      pedalStatus = 'Impossibile aprire ${path.split(Platform.pathSeparator).last}: $e';
    }
    notifyListeners();
  }

  Future<void> newSetlist() => _create(Setlist(name: 'NUOVA SETLIST', songs: [Song(title: 'Brano 1', bpm: 120, nslots: catalog.slots)]));

  Future<void> newFromDemo() => _create(demoSetlist(catalog)..name = 'ESEMPIO');

  Future<void> duplicateSetlist() =>
      _create(setlist.copy()..name = clipText('${setlist.name} COPIA', Limits.maxSetlistName));

  Future<void> _create(Setlist s) async {
    await flushSave();
    final lib = library;
    String? p;
    if (lib != null) {
      p = lib.freePath(s.name);
      await lib.save(p, s, catalog);
    }
    _open(s, p);
    refreshLibrary();
    notifyListeners();
  }

  /// Elimina dalla libreria la setlist aperta e apre un'altra (o una nuova).
  Future<void> deleteCurrent() async {
    final lib = library, p = filePath;
    _cancelSync();
    _saveTimer?.cancel();
    dirty = false;
    if (lib != null && p != null && File(p).existsSync()) lib.delete(p);
    refreshLibrary();
    final rest = entries.where((e) => e.error == null).toList();
    if (rest.isEmpty) {
      await newSetlist();
    } else {
      _load(rest.first.path);
      notifyListeners();
    }
  }

  /// Importa un file .omset nella libreria e lo apre.
  Future<void> importFile(String path) async {
    final s = decodeSetlist(await File(path).readAsString(), catalog);
    if (s.songs.isEmpty) s.songs.add(Song(title: 'Brano 1', bpm: 120, nslots: catalog.slots));
    await _create(s);
  }

  /// Esporta la setlist aperta in un file (per mandarla a qualcuno, o come copia).
  Future<void> exportFile(String path) => File(path).writeAsString(encodeSetlist(setlist, catalog));

  /// Scrive subito il file (prima di aprire altro o di chiudere).
  Future<void> flushSave() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    if (!dirty) return;
    final p = filePath;
    if (p == null) {
      final lib = library;
      if (lib == null) return;
      filePath = lib.freePath(setlist.name);
    }
    try {
      var path = filePath!;
      final lib = library;
      if (lib != null && File(path).parent.path == lib.dir.path && File(path).existsSync()) {
        path = lib.rename(path, setlist.name); // il file segue il nome della setlist
        filePath = path;
      }
      await (lib ?? SetlistLibrary(File(path).parent)).save(path, setlist, catalog);
      dirty = false;
      refreshLibrary();
    } catch (e) {
      pedalStatus = 'Salvataggio non riuscito: $e';
    }
    notifyListeners();
  }

  // ------------------------------------------------------------ modifiche
  /// [current]: cambia solo il brano attuale (va al pedale dal vivo); [structural]: cambia la lista.
  void _edited({bool current = true, bool structural = false}) {
    dirty = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(timing.diskSave, flushSave);
    if (linked) {
      if (structural) {
        _structural = true;
      } else if (current) {
        _songsToSave.add(song);
        _pedalEdited.remove(songIndex);
        _pushLive();
      }
      _syncTimer?.cancel();
      _syncTimer = Timer(timing.pedalSave, () => _syncNow());
    }
    notifyListeners();
  }

  void setSetlistName(String v) {
    setlist.name = clipText(v, Limits.maxSetlistName);
    _edited(structural: true);
  }

  void selectSong(int i) {
    final n = i.clamp(0, setlist.songs.length - 1);
    if (n == songIndex) return notifyListeners();
    songIndex = n;
    if (linked && !_structural) {
      final idx = n;
      _enqueue('', (c) async {
        await _saveSongs(c); // prima salva il brano lasciato
        await c.selectSong(idx);
      });
    }
    notifyListeners();
  }

  bool get canAddSong => setlist.songs.length < Limits.maxSongs;

  void addSong() {
    if (!canAddSong) return;
    setlist.songs.insert(songIndex + 1, Song(title: 'Brano ${setlist.songs.length + 1}', bpm: song.bpm, nslots: catalog.slots));
    songIndex++;
    slotIndex = 0;
    _edited(structural: true);
  }

  void duplicateSong() {
    if (!canAddSong) return;
    final c = song.copy()..title = clipText('${song.title} (copia)', Limits.maxTitle);
    setlist.songs.insert(songIndex + 1, c);
    songIndex++;
    _edited(structural: true);
  }

  void deleteSong() {
    if (setlist.songs.length <= 1) return;
    setlist.songs.removeAt(songIndex);
    songIndex = songIndex.clamp(0, setlist.songs.length - 1);
    _edited(structural: true);
  }

  /// Per ReorderableListView: [newIndex] è quello "prima della rimozione".
  void moveSong(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex--;
    if (newIndex == oldIndex) return;
    final cur = song;
    final s = setlist.songs.removeAt(oldIndex);
    setlist.songs.insert(newIndex, s);
    songIndex = setlist.songs.indexOf(cur);
    _edited(structural: true);
  }

  void setTitle(String v) {
    song.title = clipText(v, Limits.maxTitle);
    _edited();
  }

  void setBpm(int v) {
    song.bpm = v.clamp(Limits.minBpm, Limits.maxBpm);
    _edited();
  }

  // ------------------------------------------------------------ slot
  void selectSlot(int? i) {
    slotIndex = i;
    notifyListeners();
  }

  /// CPU che avrebbe il brano mettendo [fxId] nello slot selezionato.
  int cpuWith(String? fxId) => song.cpuWith(catalog, slotIndex!, fxId);

  bool canUse(String fxId) => slot?.fx == fxId || cpuWith(fxId) <= catalog.cpuMax;

  /// Come la LISTA del pedale: nuovo effetto con i default, ON/OFF dello slot conservato.
  void setSlotFx(String? fxId) {
    final i = slotIndex;
    if (i == null) return;
    final cur = song.slots[i];
    if (fxId == null) {
      if (cur == null) return;
      song.slots[i] = null;
    } else if (cur?.fx != fxId) {
      if (!canUse(fxId)) return; // come la LISTA del pedale: niente preset oltre il budget CPU
      final m = catalog.byId(fxId)!;
      song.slots[i] = Slot.fresh(m)..on = cur?.on ?? true;
    } else {
      return;
    }
    _edited();
  }

  void setSlotOn(bool on) {
    if (slot == null || slot!.on == on) return;
    slot!.on = on;
    _edited();
  }

  void setParam(String key, double v) {
    final s = slot;
    final p = s == null ? null : catalog.byId(s.fx)?.param(key);
    if (s == null || p == null) return;
    final nv = p.snap(v);
    if (s.params[key] == nv) return;
    s.params[key] = nv;
    _edited();
  }

  void resetSlot() {
    final s = slot;
    final m = s == null ? null : catalog.byId(s.fx);
    if (m == null) return;
    for (final p in m.params) {
      s!.params[p.key] = p.def;
    }
    _edited();
  }

  /// Trascinamento nella catena: scambia due slot.
  void swapSlots(int a, int b) {
    if (a == b) return;
    final t = song.slots[a];
    song.slots[a] = song.slots[b];
    song.slots[b] = t;
    slotIndex = b;
    _edited();
  }

  // ------------------------------------------------------------ pedale: connessione
  /// Cerca il pedale sulle porte USB ogni 2 secondi e si collega da solo quando compare.
  void startAutoConnect() {
    _scanTimer ??= Timer.periodic(const Duration(seconds: 2), (_) => _scan());
    _scan();
  }

  void _scan() {
    if (connected || busy) return;
    List<PortInfo> ports;
    try {
      ports = SerialTransport.ports();
    } catch (_) {
      return; // libreria seriale non disponibile
    }
    _failedPorts.removeWhere((p) => !ports.any((x) => x.name == p)); // staccato: si riprova
    final p = ports.where((x) => x.isDaisy && !_failedPorts.contains(x.name)).firstOrNull;
    if (p != null) connect(port: p.name);
  }

  /// Le porte seriali presenti (per scegliere a mano).
  List<PortInfo> ports() {
    try {
      return SerialTransport.ports();
    } catch (_) {
      return const [];
    }
  }

  /// Collega il pedale sulla seriale USB ([port], o il primo Daisy trovato).
  Future<void> connect({String? port}) async {
    if (connected || busy) return;
    final list = ports();
    final name = port ?? list.where((p) => p.isDaisy).firstOrNull?.name;
    if (name == null) {
      pedalStatus = list.isEmpty
          ? 'Nessun pedale trovato: collegalo con il cavo USB del Daisy.'
          : 'Nessun pedale trovato tra le porte USB (${list.map((p) => p.name).join(', ')}).';
      notifyListeners();
      return;
    }
    final SerialTransport t;
    try {
      t = await SerialTransport.open(name);
    } catch (e) {
      _failedPorts.add(name);
      pedalStatus = '$e';
      notifyListeners();
      return;
    }
    _logSub = t.log.listen(_addLog);
    t.onLost = () {
      if (_transport == t) disconnect(keepStatus: true, status: 'Pedale scollegato.');
    };
    final ok = await _attach(t, name.split('/').last);
    if (!ok) _failedPorts.add(name);
  }

  /// Pedale simulato in memoria (per provare l'app senza il pedale).
  Future<void> connectSimulated({FakePedal? fake}) async {
    if (connected || busy) return;
    final pedal = fake ?? FakePedal(catalog: catalog, setlist: demoSetlist(catalog), latency: const Duration(milliseconds: 8));
    await _attach(pedal, 'pedale simulato');
  }

  void _addLog(String l) {
    pedalLog.add(l);
    if (pedalLog.length > 300) pedalLog.removeRange(0, pedalLog.length - 300);
  }

  Future<bool> _attach(MidiTransport t, String label) async {
    _transport = t;
    final c = client = PedalClient(t);
    _stateSub = c.states.listen(_onState);
    busy = true;
    pedalStatus = 'Connessione a $label…';
    notifyListeners();
    try {
      final info = pedalInfo = await c.hello();
      final cat = await c.readCatalog(info, progress: (d, n) {
        pedalStatus = 'Lettura dei moduli $d/$n…';
        notifyListeners();
      });
      _useCatalog(cat, 'pedale ($label)');
      pedalSetlist = await c.readSetlist(catalog, progress: (d, n) {
        pedalStatus = 'Lettura della setlist del pedale $d/$n…';
        notifyListeners();
      });
      pedalName = label;
      busy = false;
      _matchPedal();
      _checkLinked();
      if (linked && pedalSong != null && pedalSong! < setlist.songs.length) songIndex = pedalSong!;
      pedalStatus = 'Connesso: $label, firmware ${info.firmware}. '
          '${linked ? 'Dal vivo: le modifiche arrivano subito al pedale.' : 'Sul pedale c\'è "${pedalSetlist!.name}".'}';
      notifyListeners();
      return true;
    } catch (e) {
      busy = false;
      await disconnect(keepStatus: true, status: 'Connessione non riuscita ($label): $e');
      return false;
    }
  }

  void _useCatalog(Catalog c, String source) {
    catalog = c;
    catalogSource = source;
    setlist.normalize(c);
  }

  Future<void> disconnect({bool keepStatus = false, String? status}) async {
    final c = client;
    client = null;
    _cancelSync();
    await _stateSub?.cancel();
    await _logSub?.cancel();
    _stateSub = null;
    _logSub = null;
    _transport = null;
    pedalInfo = null;
    pedalState = null;
    pedalSetlist = null;
    pedalLibraryPath = null;
    pedalName = null;
    linked = false;
    busy = false;
    pedalStatus = status ?? (keepStatus ? pedalStatus : null);
    notifyListeners();
    if (c != null) await c.close();
  }

  void _checkLinked() {
    final p = pedalSetlist;
    linked = connected && p != null && sameSetlist(p, setlist, catalog);
  }

  void _matchPedal() {
    final p = pedalSetlist, lib = library;
    pedalLibraryPath = null;
    if (p == null || lib == null) return;
    if (linked && filePath != null) {
      pedalLibraryPath = filePath;
      return;
    }
    for (final e in entries) {
      if (e.error != null || e.songs != p.songs.length) continue;
      try {
        if (sameSetlist(lib.load(e.path, catalog), p, catalog)) {
          pedalLibraryPath = e.path;
          return;
        }
      } catch (_) {}
    }
  }

  // ------------------------------------------------------------ pedale: comandi
  /// Esegue le richieste al pedale una alla volta, nell'ordine.
  Future<T?> _enqueue<T>(String what, Future<T> Function(PedalClient c) f) {
    final done = Completer<T?>();
    _queue = _queue.then((_) async {
      final c = client;
      if (c == null) return done.complete(null);
      if (what.isNotEmpty) {
        busy = true;
        pedalStatus = what;
        notifyListeners();
      }
      try {
        done.complete(await f(c));
      } catch (e) {
        pedalStatus = 'Pedale: $e';
        done.complete(null);
      } finally {
        if (what.isNotEmpty) busy = false;
        notifyListeners();
      }
    });
    return done.future;
  }

  /// Sostituisce la setlist del pedale con quella aperta (sovrascrive!) e la salva là.
  Future<bool> loadOntoPedal() async {
    _cancelSync();
    final sent = setlist.copy();
    final n = sent.songs.length;
    final ok = await _enqueue('Caricamento sul pedale…', (c) async {
      await c.writeSetlist(sent, catalog, progress: (d, t) {
        pedalStatus = 'Caricamento sul pedale: brano $d/$t…';
        notifyListeners();
      });
      await c.selectSong(songIndex.clamp(0, n - 1));
      return true;
    });
    if (ok != true) return false;
    pedalSetlist = sent;
    _checkLinked();
    _matchPedal();
    pedalStatus = 'Sul pedale ora c\'è "${sent.name}" ($n brani), salvata in flash. Dal vivo.';
    notifyListeners();
    return true;
  }

  /// Mette nella libreria la setlist del pedale e la apre.
  Future<void> importFromPedal() async {
    final p = pedalSetlist;
    if (p == null) return;
    final fresh = await _enqueue('Lettura della setlist del pedale…', (c) => c.readSetlist(catalog));
    final s = (fresh ?? p).copy();
    pedalSetlist = s.copy();
    await _create(s);
    pedalStatus = 'Setlist "${s.name}" del pedale salvata nella libreria.';
    notifyListeners();
  }

  /// Salva nella libreria una copia della setlist del pedale, senza aprirla (prima di sovrascriverla).
  Future<void> savePedalCopy() async {
    final p = pedalSetlist, lib = library;
    if (p == null || lib == null) return;
    await lib.save(lib.freePath(p.name), p, catalog);
    refreshLibrary();
    notifyListeners();
  }

  void _cancelSync() {
    _syncTimer?.cancel();
    _syncTimer = null;
    _songsToSave.clear();
    _structural = false;
    _pedalEdited.clear();
  }

  /// Dopo una pausa nelle modifiche: salva sul pedale quello che è cambiato.
  Future<void> _syncNow() {
    _syncTimer?.cancel();
    _syncTimer = null;
    if (!linked) return Future.value();
    return _enqueue('', (c) async {
      if (_structural) {
        _structural = false;
        _songsToSave.clear();
        final sent = setlist.copy();
        await c.writeSetlist(sent, catalog);
        await c.selectSong(songIndex.clamp(0, sent.songs.length - 1));
        pedalSetlist = sent;
      } else {
        await _saveSongs(c);
      }
    });
  }

  Future<void> _saveSongs(PedalClient c) async {
    final todo = _songsToSave.toList();
    _songsToSave.clear();
    for (final s in todo) {
      final i = setlist.songs.indexOf(s);
      if (i < 0) continue;
      await c.putSong(i, s, catalog);
      final ps = pedalSetlist;
      if (ps != null && i < ps.songs.length) ps.songs[i] = s.copy();
    }
  }

  /// Invia il brano attuale al pedale, al massimo ogni [SyncTiming.liveGap] (si sente subito, non salvato).
  void _pushLive() {
    _liveDirty = true;
    if (_liveBusy || _structural) return;
    _liveBusy = true;
    () async {
      while (_liveDirty && linked && !_structural) {
        _liveDirty = false;
        final c = client;
        if (c == null) break;
        try {
          await c.liveSong(songIndex, song, catalog);
        } catch (e) {
          pedalStatus = 'Modifica dal vivo non arrivata: $e';
          notifyListeners();
        }
        await Future<void>.delayed(timing.liveGap);
      }
      _liveBusy = false;
    }();
  }

  // ------------------------------------------------------------ volume generale
  int? _masterWant; // valore scelto nell'app e non ancora confermato dallo STATO
  bool _masterBusy = false;

  /// Il pedale permette di regolare il volume generale dall'app (firmware 0.5.1 o più recente).
  bool get hasMaster => connected && (pedalInfo?.hasMaster ?? false);
  int get masterDb => _masterWant ?? pedalState?.masterDb ?? 0;
  int get masterMin => pedalInfo?.masterMin ?? -30;
  int get masterMax => pedalInfo?.masterMax ?? 12;

  /// Volume generale del pedale in dB (come girare l'encoder in LIVE). Non fa parte dei preset.
  void setMaster(int db) {
    if (!hasMaster) return;
    _masterWant = db.clamp(masterMin, masterMax);
    notifyListeners();
    if (_masterBusy) return;
    _masterBusy = true;
    () async {
      int? sent;
      while (_masterWant != null && _masterWant != sent && client != null) {
        sent = _masterWant;
        try {
          await client!.setMaster(sent!);
        } catch (e) {
          pedalStatus = 'Volume non arrivato: $e';
        }
        await Future<void>.delayed(timing.liveGap);
      }
      _masterBusy = false;
      // da qui in poi vale quello che dice il pedale (STATO)
      if (_masterWant == sent) _masterWant = null;
      notifyListeners();
    }();
  }

  /// Salva subito sul pedale le modifiche in attesa.
  Future<void> flushPedal() => _syncNow();

  void _onState(PedalState st) {
    final prev = pedalState;
    pedalState = st;
    if (linked) {
      // il pedale ha cambiato brano (footswitch): lo segue anche l'app
      if (prev != null && st.song != prev.song) {
        // modifiche fatte con l'encoder e non salvate sul pedale: il pedale le ha scartate
        final lost = prev.song;
        if (_pedalEdited.remove(lost) && !_songsToSave.any((s) => setlist.songs.indexOf(s) == lost)) {
          _enqueue('', (c) async {
            final (_, s) = await c.readSong(lost, catalog);
            if (lost < setlist.songs.length) {
              setlist.songs[lost] = s;
              dirty = true;
              _saveTimer?.cancel();
              _saveTimer = Timer(timing.diskSave, flushSave);
            }
          });
        }
        if (st.song < setlist.songs.length && st.song != songIndex && !_structural) songIndex = st.song;
      }
      // modifiche con l'encoder sul pedale: le rilegge
      if (prev != null && st.edits != prev.edits) {
        _enqueue('', (c) async {
          final (i, s) = await c.readLive(catalog);
          if (!linked || i >= setlist.songs.length || _structural) return;
          final cur = setlist.songs[i];
          if (sameSong(cur, s, catalog)) return;
          cur
            ..title = s.title
            ..bpm = s.bpm;
          for (var k = 0; k < cur.slots.length && k < s.slots.length; k++) {
            cur.slots[k] = s.slots[k];
          }
          if (pedalState?.dirty ?? false) {
            _pedalEdited.add(i);
          } else {
            _pedalEdited.remove(i); // SALVA sul pedale
            final ps = pedalSetlist;
            if (ps != null && i < ps.songs.length) ps.songs[i] = cur.copy();
          }
          dirty = true;
          _saveTimer?.cancel();
          _saveTimer = Timer(timing.diskSave, flushSave);
        });
      }
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _scanTimer?.cancel();
    _saveTimer?.cancel();
    _syncTimer?.cancel();
    client?.close();
    super.dispose();
  }
}
