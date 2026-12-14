// Legge i moduli effetto dai sorgenti del firmware e produce il catalogo (JSON).
//
// Fonte unica: firmware/src/fx/modules/modules.def (elenco e ordine) e i file
// firmware/src/fx/modules/*.cpp (ModuleInfo e Param), più firmware/src/ui/model.h
// (budget CPU e numero di slot). Puro Dart, senza Flutter: lo usano tool/gen_catalog.dart
// e i test.
import 'dart:io';

class FirmwareParseError implements Exception {
  FirmwareParseError(this.message);
  final String message;
  @override
  String toString() => 'Errore nel leggere il firmware: $message';
}

/// Versione del formato del catalogo (campo "formato_versione").
const int kCatalogFormatVersion = 1;

/// Genera il catalogo a partire dalla cartella `firmware/`.
Map<String, dynamic> parseFirmwareCatalog(String firmwareDir) {
  final modDir = '$firmwareDir/src/fx/modules';
  final defFile = File('$modDir/modules.def');
  if (!defFile.existsSync()) {
    throw FirmwareParseError('manca ${defFile.path}');
  }
  final names = RegExp(r'^\s*OM_MODULE\(\s*(\w+)\s*\)', multiLine: true)
      .allMatches(_stripComments(defFile.readAsStringSync()))
      .map((m) => m.group(1)!)
      .toList();

  // tutti i .cpp della cartella: il modulo X è quello che definisce kInfo_X
  final sources = <String, String>{};
  for (final f in Directory(modDir).listSync().whereType<File>()) {
    if (f.path.endsWith('.cpp')) {
      sources[f.uri.pathSegments.last] = _stripComments(f.readAsStringSync());
    }
  }

  final modules = <Map<String, dynamic>>[];
  for (final name in names) {
    final entry = sources.entries.firstWhere(
      (e) => e.value.contains('kInfo_$name'),
      orElse: () => throw FirmwareParseError('nessun file definisce kInfo_$name'),
    );
    modules.add(parseModuleSource(name, entry.value, entry.key));
  }

  final ids = <String>{};
  for (final m in modules) {
    if (!ids.add(m['id'] as String)) {
      throw FirmwareParseError('id duplicato: ${m['id']}');
    }
  }

  final model = _stripComments(File('$firmwareDir/src/ui/model.h').readAsStringSync());
  int constInt(String name) {
    final m = RegExp('\\b$name\\s*=\\s*(\\d+)').firstMatch(model);
    if (m == null) throw FirmwareParseError('manca $name in model.h');
    return int.parse(m.group(1)!);
  }

  return {
    'formato': 'openmoduler-catalogo',
    'formato_versione': kCatalogFormatVersion,
    'origine': 'firmware/src/fx/modules (generato da app/tool/gen_catalog.dart)',
    'cpu_base': constInt('kCpuBase'),
    'cpu_max': constInt('kCpuMax'),
    'slot': constInt('kSlots'),
    'moduli': modules,
  };
}

/// Estrae un modulo dal sorgente C++ (già senza commenti).
Map<String, dynamic> parseModuleSource(String name, String src, [String file = '?']) {
  final info = RegExp(
    r'kInfo_' + name + r'\s*=\s*Describe\s*<\s*\w+\s*>\s*\(([^;]*)\)\s*;',
  ).firstMatch(src);
  if (info == null) throw FirmwareParseError('$file: Describe<...>(...) di kInfo_$name non trovato');
  final args = _splitArgs(info.group(1)!);
  if (args.length != 6) throw FirmwareParseError('$file: Describe ha ${args.length} argomenti invece di 6');

  final id = _str(args[0], file);
  if (!RegExp(r'^[A-Z0-9]{3}$').hasMatch(id)) {
    throw FirmwareParseError('$file: id "$id" non valido (3 caratteri maiuscoli)');
  }
  final paramsName = args[5].trim();
  final paramsBody = RegExp(r'\b' + RegExp.escape(paramsName) + r'\s*\[\s*\]\s*=\s*\{(.*?)\}\s*;', dotAll: true)
      .firstMatch(src);
  if (paramsBody == null) throw FirmwareParseError('$file: array $paramsName non trovato');

  final params = <Map<String, dynamic>>[];
  for (final m in RegExp(r'\{([^{}]*)\}').allMatches(paramsBody.group(1)!)) {
    final a = _splitArgs(m.group(1)!);
    if (a.length != 10) throw FirmwareParseError('$file: Param con ${a.length} campi invece di 10');
    final optsName = a[8].trim();
    List<String>? opts;
    if (optsName != 'nullptr') {
      final om = RegExp(r'\b' + RegExp.escape(optsName) + r'\s*\[\s*\]\s*=\s*\{(.*?)\}\s*;', dotAll: true)
          .firstMatch(src);
      if (om == null) throw FirmwareParseError('$file: opzioni $optsName non trovate');
      opts = _splitArgs(om.group(1)!).where((s) => s.trim().isNotEmpty).map((s) => _str(s, file)).toList();
    }
    final p = <String, dynamic>{
      'key': _str(a[0], file),
      'name': _str(a[1], file),
      'unit': _str(a[2], file),
      'min': _num(a[3]),
      'max': _num(a[4]),
      'step': _num(a[5]),
      'def': _num(a[6]),
      'dec': _num(a[7]).toInt(),
    };
    if (opts != null) p['options'] = opts;
    params.add(p);
  }

  final color = args[3].trim().toLowerCase();
  if (!color.startsWith('0x')) throw FirmwareParseError('$file: colore $color non esadecimale');
  return {
    'id': id,
    'name': _str(args[1], file),
    'abbr': _str(args[2], file),
    'color': '#${color.substring(2).toUpperCase().padLeft(6, '0')}',
    'cost': _num(args[4]).toInt(),
    'params': params,
  };
}

String _stripComments(String s) => s
    .replaceAll(RegExp(r'/\*.*?\*/', dotAll: true), '')
    .replaceAll(RegExp(r'//[^\n]*'), '');

// divide "a, "b,c", 3" sulle virgole fuori dalle stringhe e dalle parentesi
List<String> _splitArgs(String s) {
  final out = <String>[];
  var depth = 0, inStr = false, cur = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final c = s[i];
    if (inStr) {
      cur.write(c);
      if (c == '\\' && i + 1 < s.length) {
        cur.write(s[++i]);
      } else if (c == '"') {
        inStr = false;
      }
      continue;
    }
    if (c == '"') inStr = true;
    if (c == '(' || c == '{' || c == '[') depth++;
    if (c == ')' || c == '}' || c == ']') depth--;
    if (c == ',' && depth == 0) {
      out.add(cur.toString());
      cur = StringBuffer();
    } else {
      cur.write(c);
    }
  }
  if (cur.toString().trim().isNotEmpty) out.add(cur.toString());
  return out;
}

String _str(String s, String file) {
  final m = RegExp(r'^\s*"((?:[^"\\]|\\.)*)"\s*$').firstMatch(s);
  if (m == null) throw FirmwareParseError('$file: atteso un testo tra virgolette, trovato "${s.trim()}"');
  return m.group(1)!.replaceAll(r'\"', '"').replaceAll(r'\\', '\\');
}

num _num(String s) {
  final t = s.trim().replaceAll(RegExp(r'[fFuUlL]+$'), '');
  final v = num.tryParse(t);
  if (v == null) throw FirmwareParseError('numero non valido: "${s.trim()}"');
  // 2 resta int, 0.2 resta double: il JSON rimane leggibile
  return v is double && v == v.roundToDouble() && !t.contains('.') ? v.toInt() : v;
}
