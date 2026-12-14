// Catalogo dei moduli effetto: l'app non conosce nessun effetto per nome.
// Tutto (id, nome, sigla, colore, costo CPU, parametri) arriva da qui: oggi da
// assets/catalog.json (generato dal firmware), domani dal pedale via USB (PROTOCOLLO.md).
import 'dart:math' as math;

class ParamDef {
  const ParamDef({
    required this.key,
    required this.name,
    required this.unit,
    required this.min,
    required this.max,
    required this.step,
    required this.def,
    required this.dec,
    this.options,
  });

  final String key; // chiave nei preset ("time")
  final String name; // nome sul display ("TIME")
  final String unit; // "ms", "%", "" ...
  final double min, max, step, def;
  final int dec; // decimali mostrati
  final List<String>? options; // parametro a scelta: il valore è l'indice

  bool get isChoice => options != null;

  /// Porta un valore nei limiti e sul passo, come fa l'encoder del pedale.
  double snap(double v) {
    if (v.isNaN) return def;
    if (isChoice) return v.round().clamp(0, options!.length - 1).toDouble();
    final s = step > 0 ? (v / step).round() * step : v;
    final c = s.clamp(min, max).toDouble();
    return double.parse(c.toStringAsFixed(6)); // niente 0.30000000000000004
  }

  /// Testo del valore come sul display (senza unità).
  String format(double v) => isChoice ? options![v.round().clamp(0, options!.length - 1)] : v.toStringAsFixed(dec);

  /// Testo con unità ("420 ms").
  String formatWithUnit(double v) => isChoice || unit.isEmpty ? format(v) : '${format(v)} $unit';

  /// Posizione 0..1 (arco della MANOPOLA).
  double fraction(double v) {
    if (isChoice) return options!.length <= 1 ? 0 : v / (options!.length - 1);
    return max == min ? 0 : ((v - min) / (max - min)).clamp(0.0, 1.0);
  }

  /// Numero di scatti dell'encoder tra min e max.
  int get steps => isChoice ? options!.length - 1 : math.max(1, ((max - min) / step).round());

  factory ParamDef.fromJson(Map<String, dynamic> j) => ParamDef(
        key: j['key'] as String,
        name: j['name'] as String,
        unit: (j['unit'] ?? '') as String,
        min: (j['min'] as num).toDouble(),
        max: (j['max'] as num).toDouble(),
        step: (j['step'] as num).toDouble(),
        def: (j['def'] as num).toDouble(),
        dec: (j['dec'] as num?)?.toInt() ?? 0,
        options: (j['options'] as List?)?.cast<String>(),
      );

  Map<String, dynamic> toJson() => {
        'key': key,
        'name': name,
        'unit': unit,
        'min': _n(min),
        'max': _n(max),
        'step': _n(step),
        'def': _n(def),
        'dec': dec,
        if (options != null) 'options': options,
      };
}

class ModuleDef {
  const ModuleDef({
    required this.id,
    required this.name,
    required this.abbr,
    required this.color,
    required this.cost,
    required this.params,
  });

  final String id; // 3 caratteri, stabile ("DLY")
  final String name; // "DELAY"
  final String abbr; // sigla nell'icona dello slot
  final int color; // 0xRRGGBB
  final int cost; // % CPU stimata
  final List<ParamDef> params;

  ParamDef? param(String key) {
    for (final p in params) {
      if (p.key == key) return p;
    }
    return null;
  }

  factory ModuleDef.fromJson(Map<String, dynamic> j) => ModuleDef(
        id: j['id'] as String,
        name: j['name'] as String,
        abbr: (j['abbr'] ?? j['id']) as String,
        color: parseColor(j['color']),
        cost: (j['cost'] as num).toInt(),
        params: (j['params'] as List).map((p) => ParamDef.fromJson(p as Map<String, dynamic>)).toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'abbr': abbr,
        'color': '#${color.toRadixString(16).toUpperCase().padLeft(6, '0')}',
        'cost': cost,
        'params': params.map((p) => p.toJson()).toList(),
      };
}

class Catalog {
  Catalog({required this.cpuBase, required this.cpuMax, required this.slots, required this.modules});

  final int cpuBase; // % usata da UI, USB, I/O
  final int cpuMax; // budget massimo
  final int slots; // slot per preset (8)
  final List<ModuleDef> modules; // nell'ordine della LISTA del pedale

  late final Map<String, ModuleDef> _byId = {for (final m in modules) m.id: m};
  ModuleDef? byId(String id) => _byId[id];

  factory Catalog.fromJson(Map<String, dynamic> j) {
    if (j['formato'] != null && j['formato'] != 'openmoduler-catalogo') {
      throw FormatException('Non è un catalogo OpenModuler (formato "${j['formato']}")');
    }
    return Catalog(
      cpuBase: (j['cpu_base'] as num?)?.toInt() ?? 10,
      cpuMax: (j['cpu_max'] as num?)?.toInt() ?? 100,
      slots: (j['slot'] as num?)?.toInt() ?? 8,
      modules: (j['moduli'] as List).map((m) => ModuleDef.fromJson(m as Map<String, dynamic>)).toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'formato': 'openmoduler-catalogo',
        'formato_versione': 1,
        'cpu_base': cpuBase,
        'cpu_max': cpuMax,
        'slot': slots,
        'moduli': modules.map((m) => m.toJson()).toList(),
      };
}

int parseColor(Object? c) {
  if (c is int) return c;
  final s = (c as String).replaceFirst('#', '').replaceFirst(RegExp('^0x', caseSensitive: false), '');
  return int.parse(s, radix: 16);
}

/// Numero per il JSON: intero se non ha decimali (420 invece di 420.0).
num _n(double v) => v == v.roundToDouble() && v.abs() < 1e15 ? v.toInt() : v;
num jsonNum(double v) => _n(v);
