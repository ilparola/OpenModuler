// Lettura/scrittura del file di setlist (.omset, JSON) e setlist di esempio.
import 'dart:convert';

import 'catalog.dart';
import 'setlist.dart';

const String kSetlistExtension = 'omset';

String encodeSetlist(Setlist s, Catalog c) => '${const JsonEncoder.withIndent('  ').convert(s.toJson(c))}\n';

/// Legge un file di setlist. Lancia FormatException con un messaggio in italiano.
Setlist decodeSetlist(String text, Catalog c) {
  final Object? j;
  try {
    j = jsonDecode(text);
  } on FormatException catch (e) {
    throw FormatException('Il file non è un JSON valido: ${e.message}');
  }
  if (j is! Map<String, dynamic>) throw const FormatException('Il file non contiene una setlist.');
  try {
    final s = Setlist.fromJson(j, nslots: c.slots);
    s.normalize(c);
    return s;
  } on TypeError catch (e) {
    throw FormatException('Campo con un tipo sbagliato nel file ($e).');
  }
}

/// Setlist di esempio: la stessa di simulator/setlist.js e firmware/src/ui/demo_setlist.h.
/// Gli effetti che il catalogo non ha vengono saltati (slot vuoto), come fa il firmware.
Setlist demoSetlist(Catalog c) {
  Slot? s(String id, [bool on = true, Map<String, double> p = const {}]) {
    final m = c.byId(id);
    if (m == null) return null;
    final sl = Slot.fresh(m)..on = on;
    sl.params.addAll(p);
    sl.normalize(c);
    return sl;
  }

  Song song(String t, int bpm, List<Slot?> xs) {
    final slots = List<Slot?>.filled(c.slots, null);
    for (var i = 0; i < xs.length && i < c.slots; i++) {
      slots[i] = xs[i];
    }
    return Song(title: t, bpm: bpm, slots: slots);
  }

  return Setlist(name: 'TOUR 2026', songs: [
    song('Luce lenta', 72, [s('CHO', true, {'rate': 0.6}), s('DLY', true, {'time': 625, 'mix': 22}), s('REV', true, {'decay': 3.2})]),
    song('Ferro e vento', 128, [s('TRM', true, {'rate': 8.5, 'shape': 2}), s('DLY', false, {'time': 352}), s('REV', true, {'mix': 15})]),
    song('Notte blu', 96, [s('PHA'), s('DLY', true, {'time': 470, 'fb': 45}), s('DLY', false, {'time': 156, 'mix': 18}), s('REV')]),
    song('Sotto zero', 140, [s('OCT', true, {'sub': 80, 'dry': 60}), s('CHO', false)]),
    song('Il porto', 84, [s('VIB', true, {'rate': 4.2}), s('REV', true, {'decay': 5.5, 'mix': 30})]),
    song('Corrente alternata', 116, [s('TRM', false), s('DLY', false), s('REV', false)]),
    song('Polvere', 90, [s('CHO', true, {'depth': 70}), s('PHA', false), s('DLY', true, {'time': 500}), s('REV')]),
    song('Finale', 120, [s('OCT', false), s('DLY', true, {'time': 375, 'fb': 60, 'mix': 35}), s('REV', true, {'decay': 6})]),
    song('Vetro', 100, [s('CHO'), s('REV')]),
    song('Strade bianche', 132, [s('TRM', true, {'rate': 6}), s('DLY', true, {'time': 455})]),
    song('Marea', 76, [s('VIB'), s('DLY', true, {'time': 790, 'fb': 50}), s('REV', true, {'decay': 7})]),
    song('Cemento', 150, [s('OCT', true, {'sub': 90})]),
    song('Aprile', 88, [s('PHA', true, {'rate': 0.3}), s('REV')]),
    song('Fuoco lento', 64, [s('TRM', true, {'rate': 3}), s('REV', true, {'mix': 30})]),
    song('Radio notturna', 110, [s('CHO'), s('DLY', true, {'time': 545}), s('REV')]),
    song('Senza nome', 124, [s('DLY', true, {'time': 242, 'mix': 30})]),
    song('Il ritorno della luce sul mare', 80, [s('VIB'), s('CHO', false), s('DLY', true, {'time': 750}), s('REV', true, {'decay': 8})]),
    song('Elettrico', 138, [s('PHA'), s('OCT', false), s('DLY', false)]),
    song('Ninna nanna', 60, [s('TRM', true, {'rate': 2}), s('REV', true, {'decay': 9, 'mix': 40})]),
    song('Chiusura', 120, [s('DLY', true, {'time': 500, 'fb': 70, 'mix': 40}), s('REV')]),
  ]);
}
