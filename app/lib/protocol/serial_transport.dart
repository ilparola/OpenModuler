// Trasporto vero: il pedale sulla seriale USB (CDC) del Daisy, la stessa del log e di `make flash`.
// Solo dart:io, niente librerie native: la porta si apre come un file. Per una seriale USB la
// velocità non conta; su macOS e Linux la si mette in modalità "raw" con stty.
// I messaggi sono i SysEx di docs/PROTOCOLLO.md; le righe di testo del log arrivano a parte su [log].
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'sysex.dart';
import 'transport.dart';

/// Una porta seriale che potrebbe essere il pedale.
class PortInfo {
  const PortInfo(this.name, this.description, this.isDaisy);
  final String name; // "/dev/cu.usbmodem3552337834331", "/dev/ttyACM0", "COM5"
  final String description;
  final bool isDaisy; // USB 0483:5740 (STMicroelectronics, la seriale del Daisy)
}

class SerialTransport implements MidiTransport {
  SerialTransport._(this.port, this._file);

  final String port;
  final RandomAccessFile _file;
  StreamSubscription<List<int>>? _sub;
  final _in = StreamController<Uint8List>.broadcast();
  final _log = StreamController<String>.broadcast();
  late final _asm = SysexAssembler(onText: (l) {
    if (!_log.isClosed) _log.add(l);
  });
  bool _closed = false;

  @override
  String get name => 'OpenModuler (USB ${port.split('/').last})';

  /// Chiamata se la porta smette di funzionare (cavo staccato).
  void Function()? onLost;

  /// Righe del log del pedale (CPU, eventi, salvataggi).
  Stream<String> get log => _log.stream;

  /// Le porte seriali USB presenti, il pedale per primo.
  static List<PortInfo> ports() {
    final out = <PortInfo>[];
    if (Platform.isMacOS) {
      final names = _list('/dev', (n) => n.startsWith('cu.usbmodem'));
      if (names.isNotEmpty) {
        // il nome della porta contiene il numero di serie USB: lo si cerca tra i Daisy collegati
        final serials = _macDaisySerials();
        for (final n in names) {
          final daisy = serials.any((s) => n.contains(s));
          out.add(PortInfo(n, daisy ? 'Daisy Seed' : 'seriale USB', daisy));
        }
      }
    } else if (Platform.isLinux) {
      for (final n in _list('/dev', (n) => n.startsWith('ttyACM'))) {
        final base = n.split('/').last;
        final vid = _read('/sys/class/tty/$base/device/../idVendor');
        final pid = _read('/sys/class/tty/$base/device/../idProduct');
        final daisy = vid == '0483' && pid == '5740';
        out.add(PortInfo(n, daisy ? 'Daisy Seed' : (_read('/sys/class/tty/$base/device/../product') ?? 'seriale USB'), daisy));
      }
    } else if (Platform.isWindows) {
      final daisy = _winDaisyPorts();
      for (final n in _winPorts()) {
        out.add(PortInfo(n, daisy.contains(n) ? 'Daisy Seed' : 'seriale', daisy.contains(n)));
      }
    }
    out.sort((a, b) => (b.isDaisy ? 1 : 0) - (a.isDaisy ? 1 : 0));
    return out;
  }

  static List<String> _list(String dir, bool Function(String) want) {
    try {
      return Directory(dir).listSync().map((e) => e.path).where((p) => want(p.split('/').last)).toList()..sort();
    } catch (_) {
      return const [];
    }
  }

  static String? _read(String path) {
    try {
      return File(path).readAsStringSync().trim();
    } catch (_) {
      return null;
    }
  }

  static List<String> _macDaisySerials() {
    try {
      final r = Process.runSync('ioreg', ['-r', '-c', 'IOUSBHostDevice', '-l']);
      final out = <String>[];
      String? serial;
      var vid = 0, pid = 0;
      void flush() {
        if (vid == 0x0483 && pid == 0x5740 && serial != null) out.add(serial!);
        serial = null;
        vid = pid = 0;
      }

      for (final line in (r.stdout as String).split('\n')) {
        if (line.contains('+-o ')) flush();
        final m = RegExp(r'"(idVendor|idProduct|USB Serial Number)" = "?([^"]*)"?').firstMatch(line);
        if (m == null) continue;
        switch (m.group(1)) {
          case 'idVendor':
            vid = int.tryParse(m.group(2)!.trim()) ?? 0;
          case 'idProduct':
            pid = int.tryParse(m.group(2)!.trim()) ?? 0;
          default:
            serial = m.group(2);
        }
      }
      flush();
      return out;
    } catch (_) {
      return const [];
    }
  }

  static List<String> _winPorts() {
    try {
      final r = Process.runSync('reg', ['query', r'HKLM\HARDWARE\DEVICEMAP\SERIALCOMM']);
      return RegExp(r'REG_SZ\s+(COM\d+)').allMatches(r.stdout as String).map((m) => m.group(1)!).toList();
    } catch (_) {
      return const [];
    }
  }

  static Set<String> _winDaisyPorts() {
    try {
      final r = Process.runSync('reg', ['query', r'HKLM\SYSTEM\CurrentControlSet\Enum\USB\VID_0483&PID_5740', '/s', '/v', 'PortName']);
      return RegExp(r'PortName\s+REG_SZ\s+(COM\d+)').allMatches(r.stdout as String).map((m) => m.group(1)!).toSet();
    } catch (_) {
      return const {};
    }
  }

  /// Apre la porta. Lancia un'eccezione con un messaggio in italiano se non si può.
  static Future<SerialTransport> open(String port) async {
    final path = Platform.isWindows ? '\\\\.\\$port' : port;
    if (!Platform.isWindows) {
      final r = await Process.run('stty', [Platform.isMacOS ? '-f' : '-F', port, 'raw', '-echo', '115200']);
      if (r.exitCode != 0) throw StateError('Impossibile configurare $port: ${(r.stderr as String).trim()}');
    }
    final RandomAccessFile f;
    try {
      f = await File(path).open(mode: FileMode.writeOnly);
    } on FileSystemException catch (e) {
      throw StateError('Impossibile aprire $port: ${e.osError?.message ?? e.message}');
    }
    final t = SerialTransport._(port, f);
    t._sub = File(path).openRead().listen((data) {
      for (final m in t._asm.add(data)) {
        if (!t._in.isClosed) t._in.add(m);
      }
    }, onError: (Object e) {
      if (!t._log.isClosed) t._log.add('Errore della seriale: $e');
      t._lost();
    }, onDone: t._lost);
    return t;
  }

  void _lost() {
    if (!_closed) onLost?.call();
  }

  @override
  Stream<Uint8List> get incoming => _in.stream;

  @override
  Future<void> send(Uint8List sysex) async {
    try {
      await _file.writeFrom(sysex);
      await _file.flush();
    } on FileSystemException catch (e) {
      _lost();
      throw StateError('Invio sulla seriale non riuscito: ${e.osError?.message ?? e.message}');
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    // la lettura in corso si sblocca al prossimo byte (il pedale scrive il log ogni 5 s): non si aspetta
    unawaited(_sub?.cancel());
    try {
      await _file.close();
    } catch (_) {}
    await _in.close();
    await _log.close();
  }
}
