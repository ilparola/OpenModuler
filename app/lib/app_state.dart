// Stato dell'app: catalogo, setlist in modifica, file, connessione al pedale.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'model/catalog.dart';
import 'model/setlist.dart';
import 'model/setlist_file.dart';
import 'protocol/fake_pedal.dart';
import 'protocol/messages.dart';
import 'protocol/pedal_client.dart';

Future<Catalog> loadBundledCatalog() async =>
    Catalog.fromJson(jsonDecode(await rootBundle.loadString('assets/catalog.json')) as Map<String, dynamic>);

class AppState extends ChangeNotifier {
  AppState(this.catalog) : setlist = demoSetlist(catalog);

  /// Catalogo in uso: quello incluso nell'app (generato dal firmware) o quello letto dal pedale.
  Catalog catalog;
  String catalogSource = 'firmware incluso nell\'app';

  Setlist setlist;
  int songIndex = 0;
  int? slotIndex = 0;
  String? filePath;
  bool dirty = false;

  // ---- pedale
  PedalClient? client;
  PedalInfo? pedalInfo;
  bool busy = false;
  String? pedalStatus;
  int? pedalSong; // brano corrente sul pedale (dai messaggi di STATO)

  Song get song => setlist.songs[songIndex];
  Slot? get slot => slotIndex == null ? null : song.slots[slotIndex!];
  bool get connected => client != null;
  String get fileName => filePath == null ? 'senza nome.$kSetlistExtension' : filePath!.split(Platform.pathSeparator).last;

  void _changed({bool edit = true}) {
    if (edit) dirty = true;
    notifyListeners();
  }

  // ------------------------------------------------------------ setlist e brani
  void newSetlist() {
    setlist = Setlist(name: 'NUOVA SETLIST', songs: [Song(title: 'Brano 1', bpm: 120, nslots: catalog.slots)]);
    filePath = null;
    songIndex = 0;
    slotIndex = 0;
    dirty = false;
    notifyListeners();
  }

  void loadDemo() {
    setlist = demoSetlist(catalog);
    filePath = null;
    songIndex = 0;
    slotIndex = 0;
    dirty = true;
    notifyListeners();
  }

  void setSetlistName(String v) {
    setlist.name = clipText(v, Limits.maxSetlistName);
    _changed();
  }

  void selectSong(int i) {
    songIndex = i.clamp(0, setlist.songs.length - 1);
    _changed(edit: false);
  }

  bool get canAddSong => setlist.songs.length < Limits.maxSongs;

  void addSong() {
    if (!canAddSong) return;
    setlist.songs.insert(songIndex + 1, Song(title: 'Brano ${setlist.songs.length + 1}', bpm: song.bpm, nslots: catalog.slots));
    songIndex++;
    slotIndex = 0;
    _changed();
  }

  void duplicateSong() {
    if (!canAddSong) return;
    final c = song.copy()..title = clipText('${song.title} (copia)', Limits.maxTitle);
    setlist.songs.insert(songIndex + 1, c);
    songIndex++;
    _changed();
  }

  void deleteSong() {
    if (setlist.songs.length <= 1) return;
    setlist.songs.removeAt(songIndex);
    songIndex = songIndex.clamp(0, setlist.songs.length - 1);
    _changed();
  }

  /// Per ReorderableListView: [newIndex] è già quello "dopo la rimozione" se viene da onReorder corretto.
  void moveSong(int oldIndex, int newIndex) {
    if (newIndex > oldIndex) newIndex--;
    final cur = song;
    final s = setlist.songs.removeAt(oldIndex);
    setlist.songs.insert(newIndex, s);
    songIndex = setlist.songs.indexOf(cur);
    _changed();
  }

  void setTitle(String v) {
    song.title = clipText(v, Limits.maxTitle);
    _changed();
  }

  void setBpm(int v) {
    song.bpm = v.clamp(Limits.minBpm, Limits.maxBpm);
    _changed();
  }

  // ------------------------------------------------------------ slot
  void selectSlot(int? i) {
    slotIndex = i;
    _changed(edit: false);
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
      song.slots[i] = null;
    } else if (cur?.fx != fxId) {
      if (!canUse(fxId)) return; // come la LISTA del pedale: niente preset oltre il budget CPU
      final m = catalog.byId(fxId)!;
      song.slots[i] = Slot.fresh(m)..on = cur?.on ?? true;
    }
    _changed();
  }

  void setSlotOn(bool on) {
    slot?.on = on;
    _changed();
  }

  void setParam(String key, double v) {
    final s = slot;
    final p = s == null ? null : catalog.byId(s.fx)?.param(key);
    if (s == null || p == null) return;
    s.params[key] = p.snap(v);
    _changed();
    _liveParam(s, key);
  }

  void resetSlot() {
    final s = slot;
    final m = s == null ? null : catalog.byId(s.fx);
    if (m == null) return;
    for (final p in m.params) {
      s!.params[p.key] = p.def;
    }
    _changed();
  }

  /// Trascinamento nella catena: scambia due slot.
  void swapSlots(int a, int b) {
    if (a == b) return;
    final t = song.slots[a];
    song.slots[a] = song.slots[b];
    song.slots[b] = t;
    slotIndex = b;
    _changed();
  }

  // ------------------------------------------------------------ file
  Future<void> openFile(String path) async {
    final text = await File(path).readAsString();
    setlist = decodeSetlist(text, catalog);
    if (setlist.songs.isEmpty) setlist.songs.add(Song(title: 'Brano 1', bpm: 120, nslots: catalog.slots));
    filePath = path;
    songIndex = 0;
    slotIndex = 0;
    dirty = false;
    notifyListeners();
  }

  Future<void> saveFile(String path) async {
    await File(path).writeAsString(encodeSetlist(setlist, catalog));
    filePath = path;
    dirty = false;
    notifyListeners();
  }

  // ------------------------------------------------------------ pedale
  Future<T?> _pedal<T>(String what, Future<T> Function(PedalClient c) f) async {
    final c = client;
    if (c == null || busy) return null;
    busy = true;
    pedalStatus = what;
    notifyListeners();
    try {
      return await f(c);
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  /// Per ora c'è solo il pedale simulato: il firmware non ha ancora l'USB MIDI.
  Future<void> connectSimulated() async {
    await disconnect();
    final pedal = FakePedal(catalog: catalog, setlist: demoSetlist(catalog), latency: const Duration(milliseconds: 8));
    client = PedalClient(pedal);
    client!.states.listen((s) {
      pedalSong = s.song;
      notifyListeners();
    });
    try {
      await _pedal('Connessione…', (c) async {
        pedalInfo = await c.hello();
        final cat = await c.readCatalog(pedalInfo!, progress: (d, t) {
          pedalStatus = 'Lettura dei moduli $d/$t…';
          notifyListeners();
        });
        _useCatalog(cat, 'pedale (${pedal.name})');
      });
      pedalStatus = 'Connesso: ${pedal.name}, firmware ${pedalInfo!.firmware}, ${catalog.modules.length} moduli.';
    } catch (e) {
      pedalStatus = 'Connessione non riuscita: $e';
      await disconnect(keepStatus: true);
    }
    notifyListeners();
  }

  void _useCatalog(Catalog c, String source) {
    catalog = c;
    catalogSource = source;
    setlist.normalize(c);
  }

  Future<void> disconnect({bool keepStatus = false}) async {
    final c = client;
    client = null;
    pedalInfo = null;
    pedalSong = null;
    if (!keepStatus) pedalStatus = null;
    if (c != null) await c.close();
    notifyListeners();
  }

  Future<void> readFromPedal() async {
    try {
      final s = await _pedal('Lettura della setlist…', (c) => c.readSetlist(catalog, progress: (d, t) {
            pedalStatus = 'Lettura dei brani $d/$t…';
            notifyListeners();
          }));
      if (s == null) return;
      setlist = s;
      if (setlist.songs.isEmpty) setlist.songs.add(Song(title: 'Brano 1', bpm: 120, nslots: catalog.slots));
      filePath = null;
      songIndex = 0;
      slotIndex = 0;
      dirty = true;
      pedalStatus = 'Setlist letta dal pedale: ${s.songs.length} brani.';
    } catch (e) {
      pedalStatus = 'Lettura non riuscita: $e';
    }
    notifyListeners();
  }

  Future<void> sendToPedal() async {
    try {
      await _pedal('Invio della setlist…', (c) => c.writeSetlist(setlist, catalog, progress: (d, t) {
            pedalStatus = 'Invio dei brani $d/$t…';
            notifyListeners();
          }));
      pedalStatus = 'Setlist inviata e salvata sul pedale (${setlist.songs.length} brani).';
    } catch (e) {
      pedalStatus = 'Invio non riuscito: $e';
    }
    notifyListeners();
  }

  /// Ritocco dal vivo: se il pedale è collegato e sta suonando questo brano, il valore arriva subito.
  void _liveParam(Slot s, String key) {
    final c = client;
    if (c == null || busy || pedalSong != songIndex) return;
    final m = catalog.byId(s.fx);
    final pi = m?.params.indexWhere((p) => p.key == key) ?? -1;
    if (pi < 0) return;
    c.setParam(songIndex, slotIndex!, pi, s.params[key]!).catchError((Object e) {
      pedalStatus = 'Ritocco non arrivato: $e';
      notifyListeners();
    });
  }

  Future<void> playOnPedal() async {
    try {
      await _pedal('Cambio brano…', (c) => c.putSong(songIndex, song, catalog).then((_) => c.selectSong(songIndex)));
      pedalSong = songIndex;
      pedalStatus = 'Il pedale suona "${song.title}": i ritocchi arrivano dal vivo.';
    } on PedalError catch (e) {
      pedalStatus = 'Non riuscito: $e${e.status == Status.badIndex ? ' Invia prima la setlist.' : ''}';
    } catch (e) {
      pedalStatus = 'Non riuscito: $e';
    }
    notifyListeners();
  }

  @override
  void dispose() {
    client?.close();
    super.dispose();
  }
}
