// Libreria delle setlist: una cartella di file .omset (una setlist per band, per le prove...).
// Di solito Documenti/OpenModuler/Setlist; i file si possono copiare, mandare per mail, mettere in un cloud.
import 'dart:io';

import 'catalog.dart';
import 'setlist.dart';
import 'setlist_file.dart';

class LibraryEntry {
  const LibraryEntry({required this.path, required this.name, required this.songs, required this.modified, this.error});
  final String path;
  final String name; // nome della setlist (dentro il file), o il nome del file se illeggibile
  final int songs;
  final DateTime modified;
  final String? error;

  String get fileName => path.split(Platform.pathSeparator).last;
}

class SetlistLibrary {
  SetlistLibrary(this.dir);
  final Directory dir;

  /// Le setlist della cartella, in ordine di nome.
  List<LibraryEntry> list(Catalog c) {
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final out = <LibraryEntry>[];
    for (final f in dir.listSync().whereType<File>()) {
      if (!f.path.toLowerCase().endsWith('.$kSetlistExtension')) continue;
      final mod = f.statSync().modified;
      try {
        final s = decodeSetlist(f.readAsStringSync(), c);
        out.add(LibraryEntry(path: f.path, name: s.name, songs: s.songs.length, modified: mod));
      } catch (e) {
        final n = f.uri.pathSegments.last;
        out.add(LibraryEntry(path: f.path, name: n, songs: 0, modified: mod, error: '$e'));
      }
    }
    out.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return out;
  }

  /// Un percorso libero per una setlist chiamata [name] ("BAND 2" → BAND 2.omset, BAND 2 (2).omset...).
  String freePath(String name) {
    var base = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '').trim();
    if (base.isEmpty) base = 'setlist';
    var p = '${dir.path}${Platform.pathSeparator}$base.$kSetlistExtension';
    for (var i = 2; File(p).existsSync(); i++) {
      p = '${dir.path}${Platform.pathSeparator}$base ($i).$kSetlistExtension';
    }
    return p;
  }

  Setlist load(String path, Catalog c) => decodeSetlist(File(path).readAsStringSync(), c);

  /// Scrittura sicura: prima un file temporaneo, poi lo sostituisce (niente file a metà se si spegne).
  Future<void> save(String path, Setlist s, Catalog c) async {
    if (!dir.existsSync()) await dir.create(recursive: true);
    final tmp = File('$path.tmp');
    await tmp.writeAsString(encodeSetlist(s, c), flush: true);
    await tmp.rename(path);
  }

  /// Rinomina il file per seguire il nome della setlist. Restituisce il nuovo percorso.
  String rename(String path, String name) {
    final want = freePath(name);
    if (_sameBase(path, name)) return path;
    File(path).renameSync(want);
    return want;
  }

  bool _sameBase(String path, String name) {
    final cur = File(path).uri.pathSegments.last;
    final base = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '').trim();
    return cur == '$base.$kSetlistExtension';
  }

  void delete(String path) => File(path).deleteSync();
}

/// Stessa setlist? Confronta tutto quello che finisce sul pedale; i numeri a meno degli arrotondamenti
/// del pedale (che li tiene in float a 32 bit).
bool sameSetlist(Setlist a, Setlist b, Catalog c) {
  if (a.name.trim() != b.name.trim() || a.songs.length != b.songs.length) return false;
  for (var i = 0; i < a.songs.length; i++) {
    if (!sameSong(a.songs[i], b.songs[i], c)) return false;
  }
  return true;
}

bool sameSong(Song a, Song b, Catalog c) {
  if (a.title != b.title || a.bpm != b.bpm || a.slots.length != b.slots.length) return false;
  for (var k = 0; k < a.slots.length; k++) {
    final x = a.slots[k], y = b.slots[k];
    if ((x == null) != (y == null)) return false;
    if (x == null || y == null) continue;
    if (x.fx != y.fx || x.on != y.on) return false;
    final m = c.byId(x.fx);
    for (final p in m?.params ?? const <ParamDef>[]) {
      final u = x.params[p.key] ?? p.def, v = y.params[p.key] ?? p.def;
      if ((u - v).abs() > 1e-4 * (p.max - p.min).abs() + 1e-6) return false;
    }
  }
  return true;
}
