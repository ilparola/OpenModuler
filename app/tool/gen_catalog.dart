// Genera app/assets/catalog.json dai moduli effetto del firmware.
//
//   cd app
//   dart run tool/gen_catalog.dart            # scrive assets/catalog.json
//   dart run tool/gen_catalog.dart --check    # esce con errore se il file non è aggiornato
//
// Opzioni: --firmware <cartella> (predefinita: ../firmware), --out <file>.
import 'dart:convert';
import 'dart:io';

import 'package:openmoduler/catalog/firmware_parser.dart';

void main(List<String> args) {
  String opt(String name, String def) {
    final i = args.indexOf(name);
    return i >= 0 && i + 1 < args.length ? args[i + 1] : def;
  }

  final firmware = opt('--firmware', '../firmware');
  final out = File(opt('--out', 'assets/catalog.json'));
  final Map<String, dynamic> catalog;
  try {
    catalog = parseFirmwareCatalog(firmware);
  } on FirmwareParseError catch (e) {
    stderr.writeln(e);
    exit(1);
  }
  final text = '${const JsonEncoder.withIndent('  ').convert(catalog)}\n';

  if (args.contains('--check')) {
    if (!out.existsSync() || out.readAsStringSync() != text) {
      stderr.writeln('${out.path} non è aggiornato: esegui dart run tool/gen_catalog.dart');
      exit(1);
    }
    stdout.writeln('${out.path} aggiornato (${(catalog['moduli'] as List).length} moduli).');
    return;
  }
  out.parent.createSync(recursive: true);
  out.writeAsStringSync(text);
  final ids = (catalog['moduli'] as List).map((m) => m['id']).join(', ');
  stdout.writeln('Scritto ${out.path}: ${(catalog['moduli'] as List).length} moduli ($ids).');
}
