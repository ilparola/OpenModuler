// Genera le icone dell'app dal logo (../logo.webp convertito in assets/brand/logo_src.png):
//   dart run tool/gen_icons.dart
// Ritaglia il simbolo al centro e lo mette su un quadrato scuro arrotondato.
import 'dart:io';
import 'dart:math' as math;

import 'package:image/image.dart' as img;

void main() {
  final src = img.decodePng(File('assets/brand/logo_src.png').readAsBytesSync())!;
  // il simbolo sta circa in 360..660 su 1024: margine attorno, quadrato centrato
  final s = src.width / 1024;
  final mark = img.copyCrop(src, x: (300 * s).round(), y: (298 * s).round(), width: (424 * s).round(), height: (424 * s).round());

  img.Image icon(int size, {required bool rounded}) {
    final big = 1024;
    final out = img.Image(width: big, height: big, numChannels: 4);
    // macOS: quadrato arrotondato 824 al centro (griglia Apple); Windows/Linux: un po' più grande
    final box = rounded ? 824 : 960;
    final off = (big - box) ~/ 2;
    final r = box * 0.225;
    for (var y = 0; y < big; y++) {
      for (var x = 0; x < big; x++) {
        final dx = math.max(0.0, math.max(off + r - x, x - (off + box - r)));
        final dy = math.max(0.0, math.max(off + r - y, y - (off + box - r)));
        final d = math.sqrt(dx * dx + dy * dy) - r;
        final inside = x >= off && x < off + box && y >= off && y < off + box;
        final a = !inside ? 0.0 : (d <= -0.5 ? 1.0 : (d >= 0.5 ? 0.0 : 0.5 - d));
        if (a <= 0) continue;
        // fondo: grigio quasi nero con una leggera luce in alto
        final t = (y - off) / box;
        final g = (22 - 12 * t).round();
        out.setPixelRgba(x, y, g, g + 1, g + 4, (a * 255).round());
      }
    }
    final m = img.copyResize(mark, width: (box * 0.86).round(), interpolation: img.Interpolation.cubic);
    final mo = (big - m.width) ~/ 2;
    // il simbolo su fondo nero: si somma (le linee luminose restano, il nero sparisce)
    for (var y = 0; y < m.height; y++) {
      for (var x = 0; x < m.width; x++) {
        final p = m.getPixel(x, y);
        final q = out.getPixel(x + mo, y + mo);
        if (q.a == 0) continue;
        out.setPixelRgba(x + mo, y + mo, math.min(255, q.r + p.r).toInt(), math.min(255, q.g + p.g).toInt(),
            math.min(255, q.b + p.b).toInt(), q.a.toInt());
      }
    }
    return size == big ? out : img.copyResize(out, width: size, interpolation: img.Interpolation.average);
  }

  final mac = icon(1024, rounded: true);
  for (final n in [16, 32, 64, 128, 256, 512, 1024]) {
    File('macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$n.png')
        .writeAsBytesSync(img.encodePng(n == 1024 ? mac : img.copyResize(mac, width: n, interpolation: img.Interpolation.average)));
  }
  final square = icon(1024, rounded: false);
  final ico = img.IcoEncoder().encodeImages([
    for (final n in [16, 24, 32, 48, 64, 128, 256]) img.copyResize(square, width: n, interpolation: img.Interpolation.average),
  ]);
  File('windows/runner/resources/app_icon.ico').writeAsBytesSync(ico);
  // Linux: la finestra usa assets/brand/icon.png (linux/runner/my_application.cc)
  // per l'app (barra in alto) e per i README
  File('assets/brand/icon.png').writeAsBytesSync(img.encodePng(img.copyResize(square, width: 128, interpolation: img.Interpolation.average)));
  File('docs/icona.png').writeAsBytesSync(img.encodePng(img.copyResize(mac, width: 256, interpolation: img.Interpolation.average)));
  final full = img.copyResize(src, width: 512, interpolation: img.Interpolation.average);
  File('../docs/logo.png').writeAsBytesSync(img.encodePng(full));
  stdout.writeln('Icone scritte: macOS (7), Windows (.ico), assets/brand/icon.png, docs/icona.png, ../docs/logo.png');
}
