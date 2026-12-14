// Livello di trasporto astratto: porta messaggi SysEx completi tra app e pedale.
//
// Implementazioni:
//   - FakePedal (fake_pedal.dart): pedale simulato in memoria, per i test e per provare l'app;
//   - (da fare) USB MIDI: con un pacchetto MIDI per desktop (CoreMIDI, ALSA, WinMM) che apra la
//     porta "OpenModuler" e passi i byte a SysexAssembler.
import 'dart:typed_data';

abstract class MidiTransport {
  /// Nome mostrato nell'interfaccia ("Pedale simulato", "OpenModuler (USB)").
  String get name;

  /// Messaggi SysEx completi in arrivo dal pedale (F0 ... F7).
  Stream<Uint8List> get incoming;

  /// Invia un messaggio SysEx completo.
  Future<void> send(Uint8List sysex);

  Future<void> close();
}
