// Disegna la finestra dell'app con i font veri e la salva in build/screens/*.png.
// Controlla anche che a 1440x900 e alla dimensione minima (1100x700) non ci siano overflow.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:openmoduler/app_state.dart';
import 'package:openmoduler/main.dart';
import 'package:openmoduler/model/catalog.dart';
import 'package:openmoduler/model/library.dart';
import 'package:openmoduler/model/setlist_file.dart';
import 'package:openmoduler/protocol/fake_pedal.dart';

Future<void> _loadFonts() async {
  final inter = FontLoader('Inter');
  for (final w in ['SemiBold', 'Bold', 'ExtraBold']) {
    inter.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Inter-$w.ttf').readAsBytesSync())));
  }
  await inter.load();
  final root = Platform.environment['FLUTTER_ROOT'];
  final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
  }
}

Future<void> _shot(WidgetTester tester, Size size, String name, AppState state, [Future<void> Function()? act]) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(RepaintBoundary(key: key, child: OpenModulerApp(state: state)));
  await tester.pump(const Duration(milliseconds: 100));
  if (act != null) await act();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.runAsync(() async {
    final b = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final img = await b.toImage();
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    Directory('build/screens').createSync(recursive: true);
    File('build/screens/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  final catalog = Catalog.fromJson(jsonDecode(File('assets/catalog.json').readAsStringSync()) as Map<String, dynamic>);
  setUpAll(_loadFonts);

  testWidgets('finestra 1440x900', (t) async {
    await _shot(t, const Size(1440, 900), 'app-1440', AppState(catalog));
  });

  testWidgets('finestra minima 1100x700, titolo lungo, slot vuoto', (t) async {
    final s = AppState(catalog)..selectSong(16)..selectSlot(5);
    await _shot(t, const Size(1100, 700), 'app-1100', s);
  });

  testWidgets('finestra minima con effetto selezionato', (t) async {
    final s = AppState(catalog)..selectSong(2)..selectSlot(0);
    await _shot(t, const Size(1100, 700), 'app-1100-effetto', s);
  });

  testWidgets('BANCO, phaser con opzioni', (t) async {
    final s = AppState(catalog)..selectSong(2)..selectSlot(0);
    await _shot(t, const Size(1440, 900), 'app-banco', s, () async {
      await t.tap(find.text('BANCO'));
    });
  });

  // libreria con tre band e pedale simulato collegato
  Future<AppState> withPedal(WidgetTester t, {required bool other}) async {
    late AppState s;
    await t.runAsync(() async {
      final dir = Directory.systemTemp.createTempSync('om');
      final lib = SetlistLibrary(Directory('${dir.path}/Setlist'));
      s = AppState(catalog, library: lib);
      await s.init();
      s.setSetlistName('BAND 1');
      await s.flushSave();
      for (final n in ['BAND 2', 'PROVE MARTEDÌ']) {
        await s.duplicateSetlist();
        s.setSetlistName(n);
        await s.flushSave();
      }
      await s.openEntry(s.entries.firstWhere((e) => e.name == 'BAND 1').path);
      final pedal = FakePedal(catalog: catalog, setlist: demoSetlist(catalog)..name = 'BAND 1');
      await s.connectSimulated(fake: pedal);
      if (other) await s.openEntry(s.entries.firstWhere((e) => e.name == 'BAND 2').path);
      s.selectSong(2);
      s.selectSlot(0);
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    return s;
  }

  testWidgets('libreria, pedale collegato, dal vivo', (t) async {
    final s = await withPedal(t, other: false);
    expect(s.linked, isTrue);
    await _shot(t, const Size(1440, 900), 'app-dal-vivo', s);
  });

  testWidgets('pedale con un\'altra setlist: avviso, finestra minima', (t) async {
    final s = await withPedal(t, other: true);
    expect(s.linked, isFalse);
    await _shot(t, const Size(1100, 700), 'app-altra-setlist', s);
  });
}
