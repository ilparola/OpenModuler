// Anteprima del display tondo GC9A01 (240×240): porting di simulator/gfx.js e delle
// schermate LIVE e BANCO di simulator/ui.js. Coordinate in pixel del display (centro 120,120),
// angoli in gradi con 0 = ore 12, senso orario. Le costanti sono quelle di ui.js e firmware/src/ui/model.h.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../model/catalog.dart';
import '../model/setlist.dart';

/// Colori (C in ui.js).
abstract final class DC {
  static const bg = Color(0xFF000000);
  static const fg = Color(0xFFFFFFFF);
  static const dim = Color(0xFF8A8F98);
  static const dark = Color(0xFF3A3F47);
  static const panel = Color(0xFF16191E);
  static const bypass = Color(0xFFFF3B30);
  static const ok = Color(0xFF35D07F);
  static const warn = Color(0xFFFFB020);
  static const black = Color(0xFF000000);
}

/// Layout (L in ui.js).
abstract final class DL {
  static const ringR = 98.0, slotR = 15.0, slotSelR = 19.0, slotA0 = -140.0, slotA1 = 140.0;
  static const exitY = 208.0, exitW = 56.0, exitH = 24.0;
}

/// Font (FONTS in gfx.js): px e peso di Inter.
enum DFont {
  xs(10, FontWeight.w700),
  s(12, FontWeight.w600),
  m(14, FontWeight.w700),
  l(18, FontWeight.w800),
  xl(24, FontWeight.w800),
  xxl(40, FontWeight.w800),
  huge(64, FontWeight.w800);

  const DFont(this.px, this.weight);
  final double px;
  final FontWeight weight;
}

const _scenes = ['A', 'B', 'C', 'D'];

Color fxColor(int rgb) => Color(0xFF000000 | rgb);

Color shade(Color c, double k) => Color.fromARGB(
      255,
      ((c.r * 255).round() * k).round(),
      ((c.g * 255).round() * k).round(),
      ((c.b * 255).round() * k).round(),
    );

/// Le 7 primitive di gfx.js su un Canvas di Flutter.
class Gfx {
  Gfx(this.canvas);
  final Canvas canvas;
  static final _tp = <String, TextPainter>{};

  void clear(Color c) => canvas.drawRect(const Rect.fromLTWH(0, 0, 240, 240), Paint()..color = c);
  void circle(double x, double y, double r, Color c) => canvas.drawCircle(Offset(x, y), r, Paint()..color = c);
  void ring(double x, double y, double r, double w, Color c) => canvas.drawCircle(
      Offset(x, y),
      r,
      Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeWidth = w);
  void arc(double x, double y, double r, double w, double a0, double a1, Color c, {bool round = true}) {
    if (a1 <= a0) return;
    canvas.drawArc(
        Rect.fromCircle(center: Offset(x, y), radius: r),
        (a0 - 90) * math.pi / 180,
        (a1 - a0) * math.pi / 180,
        false,
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..strokeCap = round ? StrokeCap.round : StrokeCap.butt);
  }

  void rrect(double x, double y, double w, double h, double r, Color c, {bool fill = true, double lw = 1}) {
    final p = Paint()..color = c;
    if (!fill) {
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = lw;
    }
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)), p);
  }

  void tri(double x1, double y1, double x2, double y2, double x3, double y3, Color c) => canvas.drawPath(
      Path()
        ..moveTo(x1, y1)
        ..lineTo(x2, y2)
        ..lineTo(x3, y3)
        ..close(),
      Paint()..color = c);

  TextPainter _layout(String s, DFont f, Color c) {
    final key = '${f.name}|${c.toARGB32()}|$s';
    return _tp.putIfAbsent(key, () {
      if (_tp.length > 400) _tp.clear();
      return TextPainter(
        text: TextSpan(
          text: s,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: f.px,
            fontWeight: f.weight,
            color: c,
            height: 1.0,
            leadingDistribution: TextLeadingDistribution.even,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
    });
  }

  /// Testo centrato in (x, y) come textAlign "center" + textBaseline "middle" del canvas web.
  void text(String s, double x, double y, DFont f, Color c) {
    final tp = _layout(s, f, c);
    tp.paint(canvas, Offset(x - tp.width / 2, y - tp.height / 2));
  }

  double textWidth(String s, DFont f) => _layout(s, f, DC.fg).width;

  (double, double) polar(double r, double a, [double cx = 120, double cy = 120]) {
    final t = a * math.pi / 180;
    return (cx + r * math.sin(t), cy - r * math.cos(t));
  }
}

enum DisplayMode { live, banco }

/// Cosa mostrare: uno stato "fermo" del pedale, ricavato dal brano in modifica.
class DisplayState {
  const DisplayState({
    required this.catalog,
    required this.song,
    required this.songIndex,
    required this.songCount,
    this.mode = DisplayMode.live,
    this.sel = 0,
    this.manualBypass = false,
    this.dirty = false,
    this.scene = 0,
  });

  final Catalog catalog;
  final Song song;
  final int songIndex, songCount;
  final DisplayMode mode;
  final int sel; // slot selezionato nel BANCO (8 = ESCI)
  final bool manualBypass, dirty;
  final int scene;
}

class DisplayPainter extends CustomPainter {
  DisplayPainter(this.st, this.beat) : super(repaint: beat);

  final DisplayState st;
  final ValueNotifier<bool> beat; // puntino del tempo acceso

  int get _nslots => st.song.slots.length;
  bool get _bypassed => st.manualBypass || !st.song.anyOn;
  double _slotAngle(int i) => DL.slotA0 + i * (DL.slotA1 - DL.slotA0) / (_nslots - 1);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 240, size.height / 240);
    canvas.clipPath(Path()..addOval(const Rect.fromLTWH(0, 0, 240, 240)));
    final g = Gfx(canvas)..clear(DC.bg);
    switch (st.mode) {
      case DisplayMode.live:
        _drawLive(g);
      case DisplayMode.banco:
        _drawBanco(g);
    }
    canvas.restore();
  }

  void _drawSlots(Gfx g, bool highlight) {
    for (var i = 0; i < _nslots; i++) {
      final s = st.song.slots[i];
      final (x, y) = g.polar(DL.ringR, _slotAngle(i));
      final isSel = highlight && st.sel == i;
      final r = isSel ? DL.slotSelR : DL.slotR;
      final dimOthers = highlight && !isSel;
      final m = s == null ? null : st.catalog.byId(s.fx);
      if (s == null) {
        if (isSel) {
          g.ring(x, y, r, 2, DC.fg);
          g.text('+', x, y, DFont.m, DC.fg);
        } else {
          g.circle(x, y, 3, DC.dark);
        }
        continue;
      }
      // modulo che il catalogo non conosce: grigio con "?"
      final col = m == null ? DC.dim : fxColor(m.color);
      final abbr = m?.abbr ?? '?';
      final active = s.on && !_bypassed && m != null;
      if (active) {
        g.circle(x, y, r, dimOthers ? shade(col, 0.45) : col);
        g.text(abbr, x, y + 1, DFont.xs, DC.black);
      } else {
        g.circle(x, y, r, DC.panel);
        g.ring(x, y, r - 1, 2, dimOthers ? shade(col, 0.3) : shade(col, s.on ? 0.55 : 0.75));
        g.text(abbr, x, y + 1, DFont.xs, dimOthers ? DC.dark : DC.dim);
      }
      if (isSel) g.ring(x, y, r - 1.5, 3, DC.fg);
    }
  }

  List<String> _wrap(Gfx g, String text, DFont font, double maxW) {
    final words = text.split(' ');
    final lines = <String>[];
    var cur = '';
    for (final w in words) {
      final t = cur.isEmpty ? w : '$cur $w';
      if (g.textWidth(t, font) <= maxW || cur.isEmpty) {
        cur = t;
      } else {
        lines.add(cur);
        cur = w;
      }
    }
    if (cur.isNotEmpty) lines.add(cur);
    if (lines.length <= 2) return lines;
    var last = '${lines[1]} ${lines.sublist(2).join(' ')}';
    while (last.length > 1 && g.textWidth('$last…', font) > maxW) {
      last = last.substring(0, last.length - 1).trimRight();
    }
    return [lines[0], '$last…'];
  }

  void _drawLive(Gfx g) {
    final sg = st.song;
    _drawSlots(g, false);
    if (_bypassed) g.ring(120, 120, 117, 3, DC.bypass);
    g.text('${(st.songIndex + 1).toString().padLeft(2, '0')} / ${st.songCount}', 120, 64, DFont.s, DC.dim);
    final up = sg.title.toUpperCase();
    bool fits(DFont f, double w) => !_wrap(g, up, f, w).any((ln) => ln.endsWith('…'));
    final tf = fits(DFont.xl, 150) ? DFont.xl : DFont.l;
    final lines = _wrap(g, up, tf, tf == DFont.xl ? 150 : 164);
    final lh = tf == DFont.xl ? 26.0 : 21.0;
    final y0 = lines.length == 1 ? 112.0 : 112 - lh / 2;
    for (var i = 0; i < lines.length; i++) {
      g.text(lines[i], 120, y0 + i * lh, tf, DC.fg);
    }
    final info = '${sg.bpm} BPM · SC. ${_scenes[st.scene]}';
    final bw = g.textWidth(info, DFont.m);
    g.circle(120 - bw / 2 - 8, 156, 4, beat.value ? DC.fg : DC.dark);
    g.text(info, 120 + 4, 156, DFont.m, DC.dim);
    if (_bypassed) {
      g.text(st.manualBypass ? 'BYPASS' : 'BYPASS · NESSUN FX', 120, 182, st.manualBypass ? DFont.m : DFont.xs, DC.bypass);
    } else if (st.dirty) {
      g.text('● NON SALVATO', 120, 182, DFont.xs, DC.warn);
    }
  }

  void _drawExit(Gfx g, bool sel) {
    const x = 120 - DL.exitW / 2, y = DL.exitY - DL.exitH / 2;
    if (sel) {
      g.rrect(x, y, DL.exitW, DL.exitH, 12, DC.fg);
      g.text('ESCI', 120, DL.exitY + 1, DFont.s, DC.black);
    } else {
      g.rrect(x, y, DL.exitW, DL.exitH, 12, DC.dark, fill: false, lw: 2);
      g.text('ESCI', 120, DL.exitY + 1, DFont.s, DC.dim);
    }
  }

  void _drawBanco(Gfx g) {
    _drawSlots(g, true);
    final esci = st.sel >= _nslots;
    _drawExit(g, esci);
    g.text('BANCO', 120, 60, DFont.s, DC.dim);
    if (esci) {
      g.text('ESCI', 120, 108, DFont.xl, DC.fg);
      g.text(st.dirty ? 'modifiche da salvare' : 'torna a LIVE', 120, 136, DFont.s, st.dirty ? DC.warn : DC.dim);
    } else {
      final s = st.song.slots[st.sel];
      if (s == null) {
        g.text('VUOTO', 120, 108, DFont.xl, DC.dim);
        g.text('click: aggiungi', 120, 136, DFont.s, DC.dim);
      } else {
        final m = st.catalog.byId(s.fx);
        final name = m?.name ?? s.fx;
        g.text(name, 120, 106, name.length > 8 ? DFont.l : DFont.xl, m == null ? DC.dim : fxColor(m.color));
        final on = s.on;
        g.rrect(100, 124, 40, 20, 10, on ? DC.ok : DC.panel);
        if (!on) g.rrect(100, 124, 40, 20, 10, DC.dark, fill: false, lw: 2);
        g.text(on ? 'ON' : 'OFF', 120, 135, DFont.s, on ? DC.black : DC.dim);
      }
      g.text('SLOT ${st.sel + 1}/$_nslots', 120, 160, DFont.xs, DC.dim);
    }
    final c = st.song.cpu(st.catalog);
    g.text('CPU $c%', 120, 176, DFont.xs, c > 85 ? DC.warn : DC.dark);
  }

  @override
  bool shouldRepaint(DisplayPainter old) => true;
}

/// Il display con la cornice, il puntino del tempo che lampeggia al BPM del brano.
class RoundDisplay extends StatefulWidget {
  const RoundDisplay({super.key, required this.state, this.size = 240});
  final DisplayState state;
  final double size;

  @override
  State<RoundDisplay> createState() => _RoundDisplayState();
}

class _RoundDisplayState extends State<RoundDisplay> with SingleTickerProviderStateMixin {
  final _beat = ValueNotifier(false);
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  void _tick(Duration t) {
    final period = 60000 / widget.state.song.bpm.clamp(1, 1000);
    _beat.value = (t.inMilliseconds % period) < 90; // come ui.js: acceso per 90 ms
  }

  @override
  void dispose() {
    _ticker.dispose();
    _beat.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return Container(
      width: s + 24,
      height: s + 24,
      padding: const EdgeInsets.all(12),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3A3D42), Color(0xFF15171A)]),
        boxShadow: [BoxShadow(color: Colors.black54, blurRadius: 16, offset: Offset(0, 6))],
      ),
      child: RepaintBoundary(child: CustomPaint(size: Size.square(s), painter: DisplayPainter(widget.state, _beat))),
    );
  }
}
