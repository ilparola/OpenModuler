// Modello dati della setlist e formato del file .omset (JSON). Vedi docs/FORMATO-FILE.md.
//
// Setlist → brani (titolo, BPM) → preset di 8 slot → slot (effetto, ON/OFF, parametri).
// Gli effetti sono identificati dall'id stabile a 3 lettere del catalogo ("DLY").
// Un effetto che il catalogo non conosce (modulo di un altro firmware) NON si perde:
// lo slot resta com'è, con i suoi parametri, e viene riscritto identico nel file.
import 'catalog.dart';

const String kSetlistFormat = 'openmoduler-setlist';
const int kSetlistFormatVersion = 1;

/// Limiti (docs/DESIGN.md §5): il display mostra 2 cifre per i brani, titoli fino a 32 caratteri (il protocollo ne trasporta al massimo 32).
class Limits {
  static const int maxSongs = 99;
  static const int maxTitle = 32;
  static const int maxSetlistName = 24;
  static const int minBpm = 20;
  static const int maxBpm = 300;
}

class Slot {
  Slot({required this.fx, this.on = true, Map<String, double>? params}) : params = params ?? {};

  /// Slot nuovo con i valori di default (newSlot in simulator/ui.js).
  factory Slot.fresh(ModuleDef m) => Slot(fx: m.id, on: true, params: {for (final p in m.params) p.key: p.def});

  String fx; // id del modulo
  bool on;
  final Map<String, double> params; // chiave → valore

  Slot copy() => Slot(fx: fx, on: on, params: Map.of(params));

  /// Completa i parametri mancanti, porta i valori nei limiti. Non tocca i moduli sconosciuti.
  void normalize(Catalog c) {
    final m = c.byId(fx);
    if (m == null) return;
    final known = {for (final p in m.params) p.key};
    params.removeWhere((k, _) => !known.contains(k));
    for (final p in m.params) {
      params[p.key] = p.snap(params[p.key] ?? p.def);
    }
  }

  factory Slot.fromJson(Map<String, dynamic> j) {
    final fx = j['effetto'];
    if (fx is! String || fx.isEmpty) throw const FormatException('slot senza "effetto"');
    final raw = (j['parametri'] as Map?) ?? const {};
    return Slot(
      fx: fx,
      on: j['on'] as bool? ?? true,
      params: {
        for (final e in raw.entries)
          if (e.value is num) e.key as String: (e.value as num).toDouble(),
      },
    );
  }

  /// I parametri seguono l'ordine del catalogo (se il modulo è noto), così il file è stabile.
  Map<String, dynamic> toJson([Catalog? c]) {
    final m = c?.byId(fx);
    final keys = m != null ? m.params.map((p) => p.key).where(params.containsKey) : params.keys;
    return {
      'effetto': fx,
      'on': on,
      'parametri': {for (final k in keys) k: jsonNum(params[k]!)},
    };
  }
}

class Song {
  Song({required this.title, required this.bpm, List<Slot?>? slots, int nslots = 8})
      : slots = slots ?? List<Slot?>.filled(nslots, null);

  String title;
  int bpm;
  final List<Slot?> slots; // sempre `Catalog.slots` elementi (8); null = vuoto

  Song copy() => Song(title: title, bpm: bpm, slots: slots.map((s) => s?.copy()).toList());

  /// CPU stimata come sul pedale: base + costo di ogni slot occupato (anche se OFF).
  /// I moduli sconosciuti non sono contati.
  int cpu(Catalog c) => c.cpuBase + slots.fold(0, (a, s) => a + (s == null ? 0 : (c.byId(s.fx)?.cost ?? 0)));

  /// CPU se lo slot [i] diventasse [fxId] (null = vuoto): serve alla scelta dell'effetto.
  int cpuWith(Catalog c, int i, String? fxId) {
    final saved = slots[i];
    slots[i] = fxId == null ? null : Slot(fx: fxId);
    final v = cpu(c);
    slots[i] = saved;
    return v;
  }

  bool get anyOn => slots.any((s) => s != null && s.on);

  factory Song.fromJson(Map<String, dynamic> j, {int nslots = 8}) {
    final raw = (j['slot'] as List?) ?? const [];
    if (raw.length > nslots) throw FormatException('"${j['titolo']}": ${raw.length} slot, massimo $nslots');
    final slots = List<Slot?>.filled(nslots, null);
    for (var i = 0; i < raw.length; i++) {
      final s = raw[i];
      if (s != null) slots[i] = Slot.fromJson(s as Map<String, dynamic>);
    }
    return Song(
      title: (j['titolo'] ?? '') as String,
      bpm: (j['bpm'] as num?)?.round() ?? 120,
      slots: slots,
    );
  }

  Map<String, dynamic> toJson([Catalog? c]) => {
        'titolo': title,
        'bpm': bpm,
        'slot': slots.map((s) => s?.toJson(c)).toList(),
      };
}

class Setlist {
  Setlist({required this.name, List<Song>? songs}) : songs = songs ?? [];

  String name;
  final List<Song> songs;

  Setlist copy() => Setlist(name: name, songs: songs.map((s) => s.copy()).toList());

  /// Porta titoli, BPM e parametri nei limiti del pedale.
  void normalize(Catalog c) {
    name = clipText(name, Limits.maxSetlistName);
    for (final s in songs) {
      s.title = clipText(s.title, Limits.maxTitle);
      s.bpm = s.bpm.clamp(Limits.minBpm, Limits.maxBpm);
      for (final sl in s.slots) {
        sl?.normalize(c);
      }
    }
  }

  /// Problemi che il pedale rifiuterebbe (o che l'utente deve sapere). Lista vuota = tutto a posto.
  List<String> problems(Catalog c) {
    final out = <String>[];
    if (songs.isEmpty) out.add('La setlist non ha brani.');
    if (songs.length > Limits.maxSongs) out.add('Troppi brani: ${songs.length} (massimo ${Limits.maxSongs}).');
    for (var i = 0; i < songs.length; i++) {
      final s = songs[i];
      final n = '${i + 1}. ${s.title.isEmpty ? '(senza titolo)' : s.title}';
      if (s.title.trim().isEmpty) out.add('$n: titolo vuoto.');
      final cpu = s.cpu(c);
      if (cpu > c.cpuMax) out.add('$n: CPU $cpu % oltre il ${c.cpuMax} %.');
      for (var k = 0; k < s.slots.length; k++) {
        final sl = s.slots[k];
        if (sl != null && c.byId(sl.fx) == null) out.add('$n: slot ${k + 1} usa "${sl.fx}", che questo firmware non ha.');
      }
    }
    return out;
  }

  factory Setlist.fromJson(Map<String, dynamic> j, {int nslots = 8}) {
    if (j['formato'] != kSetlistFormat) {
      throw const FormatException('Non è un file di setlist OpenModuler (manca "formato": "$kSetlistFormat").');
    }
    final v = (j['versione'] as num?)?.toInt() ?? 0;
    if (v < 1 || v > kSetlistFormatVersion) {
      throw FormatException('Versione del file $v non supportata (questa app legge fino alla $kSetlistFormatVersion).');
    }
    return Setlist(
      name: (j['nome'] ?? '') as String,
      songs: ((j['brani'] as List?) ?? const []).map((s) => Song.fromJson(s as Map<String, dynamic>, nslots: nslots)).toList(),
    );
  }

  Map<String, dynamic> toJson([Catalog? c]) => {
        'formato': kSetlistFormat,
        'versione': kSetlistFormatVersion,
        'nome': name,
        'brani': songs.map((s) => s.toJson(c)).toList(),
      };
}

String clipText(String s, int max) => s.length <= max ? s : s.substring(0, max);
