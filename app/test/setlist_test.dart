import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openmoduler/model/catalog.dart';
import 'package:openmoduler/model/setlist.dart';
import 'package:openmoduler/model/setlist_file.dart';

void main() {
  final c = Catalog.fromJson(jsonDecode(File('assets/catalog.json').readAsStringSync()) as Map<String, dynamic>);

  test('setlist di esempio: 20 brani, CPU come sul pedale', () {
    final s = demoSetlist(c);
    expect(s.songs.length, 20);
    // Luce lenta: CHO 4 + DLY 2 + REV 24 + base 10
    expect(s.songs[0].cpu(c), 40);
    expect(s.problems(c), isEmpty);
    expect(s.songs[1].slots[0]!.params['shape'], 2);
  });

  test('JSON: salva e ricarica senza perdite', () {
    final s = demoSetlist(c);
    final text = encodeSetlist(s, c);
    final back = decodeSetlist(text, c);
    expect(encodeSetlist(back, c), text);
    final j = jsonDecode(text) as Map<String, dynamic>;
    expect(j['formato'], 'openmoduler-setlist');
    expect(j['versione'], 1);
    final slot0 = (j['brani'] as List)[0]['slot'][0] as Map<String, dynamic>;
    expect(slot0['effetto'], 'CHO');
    expect(slot0['parametri'], {'rate': 0.6, 'depth': 50, 'mix': 50});
    expect(((j['brani'] as List)[0]['slot'] as List).length, 8);
  });

  test('caricamento: parametri mancanti → default, fuori limiti → nei limiti', () {
    const text = '''{"formato":"openmoduler-setlist","versione":1,"nome":"T","brani":[
      {"titolo":"A","bpm":1000,"slot":[{"effetto":"DLY","on":false,"parametri":{"time":2501,"xx":3}}]}]}''';
    final s = decodeSetlist(text, c);
    final sl = s.songs[0].slots[0]!;
    expect(sl.on, false);
    expect(sl.params, {'time': 2000, 'fb': 35, 'mix': 25, 'tone': 60});
    expect(s.songs[0].bpm, Limits.maxBpm);
    expect(s.songs[0].slots.length, 8);
  });

  test('un effetto sconosciuto (modulo di un altro firmware) resta nel file', () {
    const text = '''{"formato":"openmoduler-setlist","versione":1,"nome":"T","brani":[
      {"titolo":"A","bpm":100,"slot":[null,{"effetto":"BST","on":true,"parametri":{"gain":6.5}}]}]}''';
    final s = decodeSetlist(text, c);
    expect(s.songs[0].slots[1]!.fx, 'BST');
    expect(s.problems(c).single, contains('BST'));
    final again = jsonDecode(encodeSetlist(s, c)) as Map<String, dynamic>;
    expect((again['brani'] as List)[0]['slot'][1], {'effetto': 'BST', 'on': true, 'parametri': {'gain': 6.5}});
  });

  test('file non validi: messaggi chiari', () {
    expect(() => decodeSetlist('ciao', c), throwsA(isA<FormatException>()));
    expect(() => decodeSetlist('{"nome":"x"}', c),
        throwsA(isA<FormatException>().having((e) => e.message, 'msg', contains('formato'))));
    expect(() => decodeSetlist('{"formato":"openmoduler-setlist","versione":9,"brani":[]}', c),
        throwsA(isA<FormatException>().having((e) => e.message, 'msg', contains('Versione'))));
  });

  test('CPU: oltre il limite è un problema, cpuWith non cambia il brano', () {
    final rev = c.byId('REV')!;
    final song = Song(title: 'Pieno', bpm: 120, slots: [for (var i = 0; i < 8; i++) i < 3 ? Slot.fresh(rev) : null]);
    expect(song.cpu(c), 10 + 3 * 24);
    expect(song.cpuWith(c, 3, 'REV'), 10 + 4 * 24);
    expect(song.slots[3], isNull);
    song.slots[3] = Slot.fresh(rev);
    expect(Setlist(name: 'x', songs: [song]).problems(c).single, contains('CPU'));
  });
}
