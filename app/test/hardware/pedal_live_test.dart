// Prova col pedale VERO collegato via USB (si salta se non c'è):
//   OM_PEDALE=1 flutter test test/hardware
// Carica una setlist di prova, prova le modifiche dal vivo e alla fine rimette quella di prima.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:openmoduler/app_state.dart';
import 'package:openmoduler/model/catalog.dart';
import 'package:openmoduler/model/library.dart';
import 'package:openmoduler/protocol/serial_transport.dart';

void main() {
  final wanted = Platform.environment['OM_PEDALE'] == '1';
  final daisy = wanted ? SerialTransport.ports().where((p) => p.isDaisy).firstOrNull : null;
  final catalog = Catalog.fromJson(jsonDecode(File('assets/catalog.json').readAsStringSync()) as Map<String, dynamic>);
  Future<void> wait([int ms = 300]) => Future<void>.delayed(Duration(milliseconds: ms));

  test('libreria → pedale, dal vivo, poi ripristino', () async {
    final dir = Directory.systemTemp.createTempSync('om');
    final s = AppState(catalog, library: SetlistLibrary(Directory('${dir.path}/Setlist')));
    await s.init();
    await s.connect(port: daisy!.name);
    expect(s.connected, isTrue, reason: s.pedalStatus);
    final original = s.pedalSetlist!.copy();
    final t0 = DateTime.now();
    try {
      // la setlist di prova: 3 brani
      await s.newSetlist();
      s.setSetlistName('PROVA APP');
      s.setTitle('Uno');
      s.addSong();
      s.setTitle('Due');
      s.addSong();
      s.setTitle('Tre');
      expect(s.linked, isFalse);
      expect(await s.loadOntoPedal(), isTrue, reason: s.pedalStatus);
      expect(s.linked, isTrue);

      // dal vivo: scelgo il brano 2 e ci metto un tremolo
      s.selectSong(1);
      await wait();
      expect(s.pedalSong, 1);
      s.selectSlot(0);
      s.setSlotFx('TRM');
      for (var v = 2.0; v <= 9.0; v += 0.5) {
        s.setParam('rate', v); // come trascinare lo slider
        await wait(16);
      }
      await wait(1800); // pausa: salvataggio sul pedale
      expect(s.syncing, isFalse);
      final back = await s.client!.readSong(1, s.catalog);
      expect(back.$2.slots[0]!.fx, 'TRM');
      expect(back.$2.slots[0]!.params['rate'], closeTo(9.0, 1e-4));
      expect(s.pedalState!.dirty, isFalse);

      // volume generale
      s.setMaster(-4);
      await wait();
      expect(s.pedalState!.masterDb, -4);
      s.setMaster(0);
      await wait();
      expect(s.pedalState!.masterDb, 0);

      // un brano in più: la setlist sul pedale si aggiorna da sola
      s.addSong();
      s.setTitle('Quattro');
      await wait(2000);
      final ps = await s.client!.readSetlist(s.catalog);
      expect(ps.songs.map((x) => x.title), ['Uno', 'Due', 'Quattro', 'Tre']);
      expect(s.pedalSong, 2);
      stdout.writeln('dal vivo OK in ${DateTime.now().difference(t0).inMilliseconds} ms; log: ${s.pedalLog.take(6).join(' | ')}');
    } finally {
      // rimette la setlist che c'era
      final keep = s.setlist;
      s.setlist = original;
      expect(await s.loadOntoPedal(), isTrue, reason: s.pedalStatus);
      s.setlist = keep;
      await s.disconnect();
      dir.deleteSync(recursive: true);
    }
  }, skip: !wanted ? 'solo con OM_PEDALE=1' : (daisy == null ? 'pedale non collegato' : false), timeout: const Timeout(Duration(seconds: 60)));
}
