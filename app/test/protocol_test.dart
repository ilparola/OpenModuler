import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:openmoduler/model/catalog.dart';
import 'package:openmoduler/model/setlist.dart';
import 'package:openmoduler/model/setlist_file.dart';
import 'package:openmoduler/protocol/fake_pedal.dart';
import 'package:openmoduler/protocol/messages.dart';
import 'package:openmoduler/protocol/pedal_client.dart';
import 'package:openmoduler/protocol/sysex.dart';

void main() {
  final c = Catalog.fromJson(jsonDecode(File('assets/catalog.json').readAsStringSync()) as Map<String, dynamic>);

  test('pack7/unpack7: tutti i byte e tutte le lunghezze', () {
    for (var n = 0; n < 30; n++) {
      final d = Uint8List.fromList([for (var i = 0; i < n; i++) (i * 37 + 200) & 0xFF]);
      final p = pack7(d);
      expect(p.every((b) => b < 0x80), isTrue);
      expect(p.length, n + (n + 6) ~/ 7);
      expect(unpack7(p), d);
    }
  });

  test('frame: esempio del protocollo, byte per byte', () {
    // HELLO con seq 1 (docs/PROTOCOLLO.md)
    expect(encodeFrame(Frame(Cmd.hello, 1, Uint8List(0))), [0xF0, 0x7D, 0x4F, 0x4D, 0x01, 0x01, 0x01, 0x01, 0xF7]);
    final f = decodeFrame(encodeFrame(Frame(0x14, 9, Uint8List.fromList([0, 255, 128, 7]))));
    expect(f.cmd, 0x14);
    expect(f.seq, 9);
    expect(f.payload, [0, 255, 128, 7]);
  });

  test('frame rovinato: checksum, intestazione, versione', () {
    final ok = encodeFrame(Frame(Cmd.getSong, 3, Uint8List.fromList([2])));
    final bad = Uint8List.fromList(ok)..[ok.length - 3] ^= 1;
    expect(() => decodeFrame(bad), throwsA(isA<ProtocolError>()));
    final other = Uint8List.fromList(ok)..[1] = 0x41;
    expect(() => decodeFrame(other), throwsA(isA<ProtocolError>()));
  });

  test('SysexAssembler: messaggi spezzati e byte estranei', () {
    final a = SysexAssembler();
    final m1 = encodeFrame(Frame(1, 1, Uint8List(0)));
    final m2 = encodeFrame(Frame(2, 2, Uint8List.fromList([5])));
    final stream = [0x90, 60, 100, ...m1, 0xF8, ...m2];
    final got = <Uint8List>[];
    for (var i = 0; i < stream.length; i += 3) {
      got.addAll(a.add(stream.sublist(i, (i + 3).clamp(0, stream.length))));
    }
    expect(got, [m1, m2]);
  });

  test('ogni modulo e ogni brano stanno in un messaggio', () {
    for (var i = 0; i < c.modules.length; i++) {
      final b = encodeModule(i, c.modules[i]);
      expect(b.length, lessThan(kMaxPayloadBytes));
      final (idx, m) = decodeModule(b);
      expect(idx, i);
      expect(jsonEncode(m.toJson()), jsonEncode(c.modules[i].toJson()));
    }
    final full = Song(title: 'X' * 40, bpm: 300, slots: [for (var i = 0; i < 8; i++) Slot.fresh(c.byId('DLY')!)]);
    expect(encodeFrame(Frame(Cmd.writeSong, 1, encodeSong(0, full, c))).length, lessThanOrEqualTo(kMaxSysexBytes));
  });

  group('con il pedale simulato', () {
    late FakePedal pedal;
    late PedalClient client;

    setUp(() {
      pedal = FakePedal(catalog: c, setlist: demoSetlist(c));
      client = PedalClient(pedal, timeout: const Duration(milliseconds: 200));
    });
    tearDown(() => client.close());

    test('HELLO e catalogo letto dal pedale = catalogo del firmware', () async {
      final info = await client.hello();
      expect(info.moduleCount, c.modules.length);
      expect(info.songCount, 20);
      final cat = await client.readCatalog(info);
      expect(jsonEncode(cat.toJson()), jsonEncode(c.toJson()));
    });

    test('lettura della setlist identica a quella del pedale', () async {
      final s = await client.readSetlist(c);
      expect(encodeSetlist(s, c), encodeSetlist(pedal.setlist, c));
    });

    test('scrittura della setlist: arriva tutta e va in flash una volta', () async {
      final s = demoSetlist(c)
        ..name = 'NUOVA'
        ..songs.removeRange(3, 20);
      s.songs[0].slots[5] = Slot.fresh(c.byId('PHA')!)..params['stages'] = 3;
      var last = 0;
      await client.writeSetlist(s, c, progress: (d, t) => last = d);
      expect(last, 3);
      expect(pedal.flashWrites, 1);
      expect(encodeSetlist(await client.readSetlist(c), c), encodeSetlist(s, c));
    });

    test('il pedale rifiuta un effetto che non ha, la setlist resta quella di prima', () async {
      final before = encodeSetlist(pedal.setlist, c);
      final small = Catalog(cpuBase: 10, cpuMax: 100, slots: 8, modules: c.modules.where((m) => m.id != 'OCT').toList());
      final p2 = FakePedal(catalog: small, setlist: demoSetlist(small));
      final cl2 = PedalClient(p2, timeout: const Duration(milliseconds: 200));
      // l'app usa il catalogo completo: il brano "Sotto zero" ha l'OCTAVER
      await expectLater(cl2.writeSetlist(demoSetlist(c), c),
          throwsA(isA<PedalError>().having((e) => e.status, 'status', Status.unknownModule)));
      expect(p2.flashWrites, 0);
      await cl2.close();
      expect(encodeSetlist(pedal.setlist, c), before);
    });

    test('la setlist con CPU oltre il limite non parte nemmeno', () async {
      final rev = c.byId('REV')!;
      final s = Setlist(name: 'X', songs: [Song(title: 'A', bpm: 100, slots: [for (var i = 0; i < 8; i++) Slot.fresh(rev)])]);
      await expectLater(client.writeSetlist(s, c), throwsA(isA<PedalError>()));
      expect(pedal.flashWrites, 0);
    });

    test('PUT_SONG, SET_PARAM, SELECT_SONG', () async {
      final song = Song(title: 'Solo', bpm: 99, slots: List<Slot?>.filled(8, null))..slots[2] = Slot.fresh(c.byId('TRM')!);
      await client.putSong(4, song, c);
      expect(pedal.setlist.songs[4].title, 'Solo');
      // SET_PARAM solo sul brano attuale e nella copia di lavoro (non salvata), come il firmware
      await expectLater(client.setParam(4, 2, 0, 7.33), throwsA(isA<PedalError>()));
      await client.selectSong(4);
      expect(pedal.current, 4);
      await client.setParam(4, 2, 0, 7.33); // RATE: passo 0.1
      expect(pedal.currentWork.slots[2]!.params['rate'], 7.3);
      expect(pedal.dirty, isTrue);
      expect(pedal.setlist.songs[4].slots[2]!.params['rate'], 5);
      // LIVE_SONG + GET_LIVE
      await client.liveSong(4, song.copy()..bpm = 140, c);
      final (i, live) = await client.readLive(c);
      expect((i, live.bpm), (4, 140));
      await expectLater(client.selectSong(50), throwsA(isA<PedalError>()));
    });

    test('stato spontaneo dal pedale', () async {
      final next = client.states.first;
      pedal.pressNext();
      expect((await next).song, 1);
    });

    test('pedale muto: errore di timeout, niente blocchi', () async {
      pedal.mute = true;
      await expectLater(client.hello(), throwsA(isA<PedalError>().having((e) => e.message, 'm', contains('non risponde'))));
    });
  });
}
