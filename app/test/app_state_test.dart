import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openmoduler/app_state.dart';
import 'package:openmoduler/model/catalog.dart';

void main() {
  final catalog = Catalog.fromJson(jsonDecode(File('assets/catalog.json').readAsStringSync()) as Map<String, dynamic>);

  test('modifiche: effetto, parametri, scambio slot, brani', () {
    final s = AppState(catalog)..selectSong(0)..selectSlot(4);
    s.setSlotFx('TRM');
    expect(s.slot!.params, {'rate': 5, 'depth': 60, 'shape': 0});
    s.setParam('rate', 99);
    expect(s.slot!.params['rate'], 15);
    s.swapSlots(4, 0);
    expect(s.song.slots[0]!.fx, 'TRM');
    expect(s.song.slots[4]!.fx, 'CHO');
    // base 10 + CHO 4 + DLY 2 + REV 24 + TRM 1 + 2 REV = 89 %: il terzo riverbero non entra
    for (final i in [5, 6, 7]) {
      s.selectSlot(i);
      s.setSlotFx('REV');
    }
    expect(s.song.cpu(catalog), 89);
    expect(s.song.slots[7], isNull);
    s.selectSlot(3);
    expect(s.canUse('REV'), isFalse);
    expect(s.canUse('DLY'), isTrue);
    s.moveSong(0, 3);
    expect(s.setlist.songs[2].title, 'Luce lenta');
    expect(s.songIndex, 2);
    expect(s.dirty, isTrue);
  });

  test('salva e riapri il file', () async {
    final dir = Directory.systemTemp.createTempSync('om');
    final path = '${dir.path}/prova.omset';
    final s = AppState(catalog)..setTitle('Prova salvataggio');
    await s.saveFile(path);
    expect(s.dirty, isFalse);
    final t = AppState(catalog)..newSetlist();
    await t.openFile(path);
    expect(t.song.title, 'Prova salvataggio');
    expect(t.setlist.songs.length, 20);
    dir.deleteSync(recursive: true);
  });

  test('pedale simulato: connetti, invia, leggi', () async {
    final s = AppState(catalog);
    await s.connectSimulated();
    expect(s.connected, isTrue);
    expect(s.catalogSource, contains('pedale'));
    s.setTitle('Inviato');
    await s.sendToPedal();
    expect(s.pedalStatus, contains('inviata'));
    s.newSetlist();
    await s.readFromPedal();
    expect(s.song.title, 'Inviato');
    await s.disconnect();
    expect(s.connected, isFalse);
  });
}
