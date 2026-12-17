import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openmoduler/app_state.dart';
import 'package:openmoduler/model/catalog.dart';
import 'package:openmoduler/model/library.dart';
import 'package:openmoduler/model/setlist_file.dart';
import 'package:openmoduler/protocol/fake_pedal.dart';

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

  const fast = SyncTiming(diskSave: Duration(milliseconds: 5), pedalSave: Duration(milliseconds: 20), liveGap: Duration(milliseconds: 1));
  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 120));

  test('libreria: crea, rinomina, riapre, duplica, importa, elimina', () async {
    final dir = Directory.systemTemp.createTempSync('om');
    final lib = SetlistLibrary(Directory('${dir.path}/Setlist'));
    final s = AppState(catalog, library: lib, timing: fast);
    await s.init(); // libreria vuota: la setlist di esempio
    expect(s.entries.map((e) => e.name), ['TOUR 2026']);
    s.setSetlistName('BAND 1');
    s.setTitle('Prova salvataggio');
    await settle();
    expect(s.dirty, isFalse);
    expect(s.fileName, 'BAND 1.omset'); // il file segue il nome
    await s.newSetlist();
    s.setSetlistName('BAND 2');
    await s.flushSave();
    expect(s.entries.map((e) => e.name), ['BAND 1', 'BAND 2']);
    await s.openEntry(s.entries.first.path);
    expect(s.song.title, 'Prova salvataggio');
    expect(s.setlist.songs.length, 20);
    await s.duplicateSetlist();
    expect(s.entries.length, 3);
    final out = '${dir.path}/fuori.omset';
    await s.exportFile(out);
    await s.importFile(out);
    expect(s.entries.length, 4);
    await s.deleteCurrent(); // quella importata
    await s.openEntry(s.entries.firstWhere((e) => e.name == 'BAND 1 COPIA').path);
    await s.deleteCurrent();
    expect(s.entries.map((e) => e.name), ['BAND 1', 'BAND 2']);
    // all'avvio si riapre l'ultima modificata
    final again = AppState(catalog, library: lib, timing: fast);
    await again.init();
    expect(again.entries.length, 2);
    dir.deleteSync(recursive: true);
  });

  test('pedale: altra setlist, carica con sovrascrittura, poi dal vivo', () async {
    final dir = Directory.systemTemp.createTempSync('om');
    final lib = SetlistLibrary(Directory('${dir.path}/Setlist'));
    final s = AppState(catalog, library: lib, timing: fast);
    await s.init();
    final pedal = FakePedal(catalog: catalog, setlist: demoSetlist(catalog), latency: const Duration(milliseconds: 1));
    await s.connectSimulated(fake: pedal);
    expect(s.connected, isTrue);
    expect(s.catalogSource, contains('pedale'));
    expect(s.linked, isTrue); // stessa setlist di esempio
    expect(s.pedalLibraryPath, s.filePath);

    // un'altra setlist: non è sul pedale, le modifiche restano qui
    await s.newSetlist();
    s.setSetlistName('BAND 2');
    expect(s.linked, isFalse);
    s.setTitle('Solo qui');
    await settle();
    expect(pedal.setlist.songs.length, 20);
    // carica: sovrascrive
    expect(await s.loadOntoPedal(), isTrue);
    expect(pedal.setlist.name, 'BAND 2');
    expect(pedal.setlist.songs.single.title, 'Solo qui');
    expect(s.linked, isTrue);

    // dal vivo: un parametro si sente subito (copia di lavoro), poi viene salvato sul pedale
    s.selectSlot(0);
    s.setSlotFx('TRM');
    s.setParam('rate', 9.5);
    await Future<void>.delayed(const Duration(milliseconds: 8));
    expect(pedal.currentWork.slots[0]!.params['rate'], 9.5);
    await settle();
    expect(pedal.setlist.songs[0].slots[0]!.fx, 'TRM');
    expect(pedal.setlist.songs[0].slots[0]!.params['rate'], 9.5);
    expect(pedal.dirty, isFalse);

    // brani aggiunti: la setlist viene ricaricata tutta; scegliere un brano qui lo fa suonare al pedale
    s.addSong();
    await settle();
    expect(pedal.setlist.songs.length, 2);
    s.selectSong(0);
    await settle();
    expect(pedal.current, 0);
    // footswitch sul pedale: l'app segue
    pedal.pressNext();
    await settle();
    expect(s.songIndex, 1);
    // encoder sul pedale: la modifica arriva qui
    s.selectSlot(0);
    s.setSlotFx('DLY');
    await settle();
    pedal.turnKnob(0, 'time', 640);
    await settle();
    expect(s.song.slots[0]!.params['time'], 640);

    // volume generale: arriva al pedale e lo STATO lo riporta
    expect(s.hasMaster, isTrue);
    s.setMaster(-6);
    s.setMaster(-7); // trascinando: conta l'ultimo
    await settle();
    expect(pedal.masterDb, -7);
    expect(s.pedalState!.masterDb, -7);
    expect(s.masterDb, -7);
    s.setMaster(50);
    await settle();
    expect(pedal.masterDb, 12);

    // un'altra setlist della libreria: il pedale non la segue più
    await s.openEntry(s.entries.firstWhere((e) => e.name == 'TOUR 2026').path);
    expect(s.linked, isFalse);
    s.setTitle('Non va al pedale');
    await settle();
    expect(pedal.setlist.name, 'BAND 2');
    await s.disconnect();
    expect(s.connected, isFalse);
    dir.deleteSync(recursive: true);
  });
}
