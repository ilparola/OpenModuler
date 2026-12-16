// Prova da riga di comando col pedale vero sulla seriale USB (solo macOS/Linux):
//   dart run tool/pedal_probe.dart [/dev/cu.usbmodemXXXX]
// Legge info, catalogo e setlist, poi prova una modifica dal vivo e la annulla.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:openmoduler/protocol/pedal_client.dart';
import 'package:openmoduler/protocol/sysex.dart';
import 'package:openmoduler/protocol/transport.dart';

class TtyTransport implements MidiTransport {
  TtyTransport(this.path);
  final String path;
  late final RandomAccessFile _w;
  late final StreamSubscription<List<int>> _sub;
  final _in = StreamController<Uint8List>.broadcast();
  final _asm = SysexAssembler(onText: (l) => stdout.writeln('  [log] $l'));

  Future<void> open() async {
    await Process.run('stty', [Platform.isMacOS ? '-f' : '-F', path, 'raw', '-echo']);
    _w = await File(path).open(mode: FileMode.writeOnly);
    _sub = File(path).openRead().listen((d) {
      for (final m in _asm.add(d)) {
        _in.add(m);
      }
    });
  }

  @override
  String get name => path;
  @override
  Stream<Uint8List> get incoming => _in.stream;
  @override
  Future<void> send(Uint8List sysex) async {
    await _w.writeFrom(sysex);
    await _w.flush();
  }

  @override
  Future<void> close() async {
    await _sub.cancel();
    await _w.close();
  }
}

Future<void> main(List<String> args) async {
  final path = args.isNotEmpty
      ? args.first
      : Directory('/dev').listSync().map((e) => e.path).firstWhere((p) => p.contains('cu.usbmodem'));
  final t = TtyTransport(path);
  await t.open();
  final c = PedalClient(t);
  final sw = Stopwatch()..start();
  final info = await c.hello();
  stdout.writeln('HELLO: fw ${info.firmware}, ${info.slots} slot, ${info.moduleCount} moduli, ${info.songCount} brani (${sw.elapsedMilliseconds} ms)');
  final cat = await c.readCatalog(info);
  stdout.writeln('Catalogo: ${cat.modules.map((m) => '${m.id}(${m.params.length})').join(' ')} (${sw.elapsedMilliseconds} ms)');
  final sl = await c.readSetlist(cat);
  stdout.writeln('Setlist "${sl.name}": ${sl.songs.length} brani (${sw.elapsedMilliseconds} ms)');
  for (final s in sl.songs.take(3)) {
    stdout.writeln('  ${s.title} ${s.bpm} BPM · ${s.slots.where((x) => x != null).map((x) => x!.fx).join(' ')}');
  }
  final states = <String>[];
  final sub = c.states.listen((s) => states.add('brano ${s.song} dirty=${s.dirty} modifiche=${s.edits}'));
  await c.selectSong(1);
  await Future<void>.delayed(const Duration(milliseconds: 100));
  final song = sl.songs[1].copy()..bpm = 99;
  await c.liveSong(1, song, cat);
  await Future<void>.delayed(const Duration(milliseconds: 100));
  final (i, live) = await c.readLive(cat);
  stdout.writeln('Dal vivo: brano $i ${live.title} ${live.bpm} BPM');
  await c.selectSong(0); // annulla la modifica non salvata
  await Future<void>.delayed(const Duration(milliseconds: 200));
  stdout.writeln('STATO ricevuti: $states');
  await sub.cancel();
  await c.close();
  stdout.writeln('OK in ${sw.elapsedMilliseconds} ms');
  exit(0);
}
