import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openmoduler/catalog/firmware_parser.dart';
import 'package:openmoduler/model/catalog.dart';

void main() {
  final asset = File('assets/catalog.json');

  test('assets/catalog.json è aggiornato rispetto al firmware', () {
    final fresh = '${const JsonEncoder.withIndent('  ').convert(parseFirmwareCatalog('../firmware'))}\n';
    expect(asset.readAsStringSync(), fresh,
        reason: 'rigenera con: dart run tool/gen_catalog.dart');
  });

  test('il catalogo contiene i moduli di modules.def, in ordine', () {
    final c = Catalog.fromJson(jsonDecode(asset.readAsStringSync()) as Map<String, dynamic>);
    final def = File('../firmware/src/fx/modules/modules.def').readAsStringSync();
    final n = RegExp(r'^OM_MODULE\(', multiLine: true).allMatches(def).length;
    expect(c.modules.length, n);
    expect(c.cpuBase, 10);
    expect(c.cpuMax, 100);
    expect(c.slots, 8);
    for (final m in c.modules) {
      expect(m.id, matches(RegExp(r'^[A-Z0-9]{3}$')));
      expect(m.params, isNotEmpty);
      expect(m.params.length, lessThanOrEqualTo(6));
      for (final p in m.params) {
        expect(p.min, lessThanOrEqualTo(p.def));
        expect(p.def, lessThanOrEqualTo(p.max));
        expect(p.snap(p.def), p.def, reason: '${m.id}.${p.key}: default fuori passo');
      }
    }
  });

  test('il parser legge un modulo scritto da altri (esempio di MODULI.md)', () {
    const src = '''
      namespace { const char* const kModes[] = {"SOFT", "HARD"};
      constexpr Param kParams[] = {
        // chiave, NOME, unità, min, max, passo, default, decimali, opzioni, numero opzioni
        {"gain", "GAIN", "dB", 0, 20, 0.5f, 6, 1, nullptr, 0},
        {"mode", "MODE", "", 0, 1, 1, 0, 0, kModes, 2},
      }; }
      extern const ModuleInfo kInfo_Boost = Describe<Boost>("BST", "BOOST", "BST", 0xE04040, 1, kParams);
    ''';
    final m = ModuleDef.fromJson(parseModuleSource('Boost', src));
    expect(m.id, 'BST');
    expect(m.color, 0xE04040);
    expect(m.cost, 1);
    expect(m.params[0].step, 0.5);
    expect(m.params[0].dec, 1);
    expect(m.params[1].options, ['SOFT', 'HARD']);
  });

  test('ParamDef: passo, limiti e formato come sul pedale', () {
    const p = ParamDef(key: 'rate', name: 'RATE', unit: 'Hz', min: 0.05, max: 5, step: 0.05, def: 0.8, dec: 2);
    expect(p.snap(0.83), 0.85);
    expect(p.snap(100), 5);
    expect(p.snap(-1), 0.05);
    expect(p.formatWithUnit(0.8), '0.80 Hz');
    const s = ParamDef(key: 'shape', name: 'SHAPE', unit: '', min: 0, max: 2, step: 1, def: 0, dec: 0, options: ['SINE', 'TRI', 'SQUARE']);
    expect(s.snap(7), 2);
    expect(s.format(1), 'TRI');
  });
}
