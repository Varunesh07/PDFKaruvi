import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Renders PDF Karuvi's original app icon:
/// muted PDF red rounded tile + folded-corner document + subtle tool notch/gear mark.
img.Image renderIcon(int size, {bool withBackground = true}) {
  final scale = 4;
  final s = size * scale;
  final canvas = img.Image(width: s, height: s, numChannels: 4);
  img.fill(canvas, color: img.ColorRgba8(0, 0, 0, 0));

  final red = img.ColorRgba8(179, 58, 58, 255); // #B33A3A muted PDF red
  final darkRed = img.ColorRgba8(138, 39, 39, 255); // #8A2727
  final white = img.ColorRgba8(250, 250, 251, 255); // #FAFAFB
  final fold = img.ColorRgba8(226, 210, 210, 255); // soft tinted fold

  if (withBackground) {
    _fillRoundedRect(canvas, 0, 0, s, s, (s * 0.21).round(), red);
    // Subtle inner bevel highlight border
    _strokeRoundedRect(
      canvas,
      (s * 0.025).round(),
      (s * 0.025).round(),
      (s * 0.95).round(),
      (s * 0.95).round(),
      (s * 0.19).round(),
      (s * 0.012).round().clamp(1, 20),
      img.ColorRgba8(255, 255, 255, 32),
    );
  }

  // Document body with top-right folded corner
  final docL = (s * 0.23).round();
  final docT = (s * 0.15).round();
  final docR = (s * 0.77).round();
  final docB = (s * 0.85).round();
  final cut = (s * 0.17).round();
  final docRadius = (s * 0.045).round();

  for (var y = docT; y < docB; y++) {
    for (var x = docL; x < docR; x++) {
      // Top-right corner clip for fold
      if (x > docR - cut && y < docT + cut) {
        if ((x - (docR - cut)) + (docT + cut - y) > cut) continue;
      }
      // Corner rounding check (TL, BL, BR)
      if (!_inRoundedBox(x, y, docL, docT, docR, docB, docRadius, skipTopRight: true)) {
        continue;
      }
      canvas.setPixel(x, y, withBackground ? white : red);
    }
  }

  // Folded corner triangle
  for (var y = docT; y < docT + cut; y++) {
    for (var x = docR - cut; x < docR; x++) {
      if ((x - (docR - cut)) <= (y - docT)) {
        canvas.setPixel(x, y, withBackground ? fold : darkRed);
      }
    }
  }

  // Horizontal content bars on document (suggesting organized pages)
  final barColor = withBackground ? img.ColorRgba8(179, 58, 58, 60) : white;
  final barAccent = withBackground ? red : white;
  _fillRoundedRect(
    canvas,
    (s * 0.31).round(),
    (s * 0.31).round(),
    (s * 0.22).round(),
    (s * 0.045).round(),
    (s * 0.015).round(),
    barAccent,
  );
  _fillRoundedRect(
    canvas,
    (s * 0.31).round(),
    (s * 0.405).round(),
    (s * 0.36).round(),
    (s * 0.036).round(),
    (s * 0.015).round(),
    barColor,
  );
  _fillRoundedRect(
    canvas,
    (s * 0.31).round(),
    (s * 0.475).round(),
    (s * 0.28).round(),
    (s * 0.036).round(),
    (s * 0.015).round(),
    barColor,
  );

  // Subtle precision gear / tool emblem in lower-right corner of the document
  final gx = (s * 0.63).round();
  final gy = (s * 0.67).round();
  final outerR = s * 0.145;
  final innerR = s * 0.095;
  final holeR = s * 0.052;
  // White/red backing disc so tool emblem reads cleanly at small sizes
  img.fillCircle(
    canvas,
    x: gx,
    y: gy,
    radius: (outerR * 1.15).round(),
    color: withBackground ? red : white,
  );
  // Draw 8 gear teeth
  for (var y = (gy - outerR - 4).floor(); y <= (gy + outerR + 4).ceil(); y++) {
    for (var x = (gx - outerR - 4).floor(); x <= (gx + outerR + 4).ceil(); x++) {
      final dx = x - gx;
      final dy = y - gy;
      final dist = math.sqrt(dx * dx + dy * dy);
      if (dist < holeR) continue;
      final angle = math.atan2(dy, dx);
      final tooth = math.cos(angle * 8) > 0.35 ? outerR : innerR;
      if (dist <= tooth) {
        if (x >= 0 && x < s && y >= 0 && y < s) {
          canvas.setPixel(x, y, withBackground ? white : red);
        }
      }
    }
  }

  return img.copyResize(
    canvas,
    width: size,
    height: size,
    interpolation: img.Interpolation.average,
  );
}

bool _inRoundedBox(int x, int y, int l, int t, int r, int b, int rad, {bool skipTopRight = false}) {
  if (x < l + rad && y < t + rad) {
    final dx = x - (l + rad);
    final dy = y - (t + rad);
    return dx * dx + dy * dy <= rad * rad;
  }
  if (!skipTopRight && x > r - rad && y < t + rad) {
    final dx = x - (r - rad);
    final dy = y - (t + rad);
    return dx * dx + dy * dy <= rad * rad;
  }
  if (x < l + rad && y > b - rad) {
    final dx = x - (l + rad);
    final dy = y - (b - rad);
    return dx * dx + dy * dy <= rad * rad;
  }
  if (x > r - rad && y > b - rad) {
    final dx = x - (r - rad);
    final dy = y - (b - rad);
    return dx * dx + dy * dy <= rad * rad;
  }
  return true;
}

void _fillRoundedRect(img.Image c, int x, int y, int w, int h, int rad, img.Color color) {
  for (var py = y; py < y + h; py++) {
    if (py < 0 || py >= c.height) continue;
    for (var px = x; px < x + w; px++) {
      if (px < 0 || px >= c.width) continue;
      if (_inRoundedBox(px, py, x, y, x + w - 1, y + h - 1, rad)) {
        c.setPixel(px, py, color);
      }
    }
  }
}

void _strokeRoundedRect(img.Image c, int x, int y, int w, int h, int rad, int thickness, img.Color color) {
  for (var py = y; py < y + h; py++) {
    for (var px = x; px < x + w; px++) {
      final inOuter = _inRoundedBox(px, py, x, y, x + w - 1, y + h - 1, rad);
      if (!inOuter) continue;
      final inInner = px >= x + thickness &&
          px < x + w - thickness &&
          py >= y + thickness &&
          py < y + h - thickness &&
          _inRoundedBox(px, py, x + thickness, y + thickness, x + w - 1 - thickness, y + h - 1 - thickness, (rad - thickness).clamp(0, rad));
      if (!inInner) {
        final existing = c.getPixel(px, py);
        final a = color.a / 255.0;
        final nr = (existing.r * (1 - a) + color.r * a).round();
        final ng = (existing.g * (1 - a) + color.g * a).round();
        final nb = (existing.b * (1 - a) + color.b * a).round();
        c.setPixelRgba(px, py, nr, ng, nb, 255);
      }
    }
  }
}

/// Writes a multi-resolution Windows ICO containing PNG-encoded frames.
Uint8List encodeMultiIco(List<img.Image> frames) {
  final pngs = frames.map((f) => Uint8List.fromList(img.encodePng(f))).toList();
  final header = BytesBuilder();
  final dir = ByteData(6 + 16 * frames.length);
  dir.setUint16(0, 0, Endian.little); // reserved
  dir.setUint16(2, 1, Endian.little); // type = icon
  dir.setUint16(4, frames.length, Endian.little);

  var offset = 6 + 16 * frames.length;
  for (var i = 0; i < frames.length; i++) {
    final w = frames[i].width;
    final h = frames[i].height;
    final base = 6 + i * 16;
    dir.setUint8(base + 0, w >= 256 ? 0 : w);
    dir.setUint8(base + 1, h >= 256 ? 0 : h);
    dir.setUint8(base + 2, 0);
    dir.setUint8(base + 3, 0);
    dir.setUint16(base + 4, 1, Endian.little); // planes
    dir.setUint16(base + 6, 32, Endian.little); // bpp
    dir.setUint32(base + 8, pngs[i].length, Endian.little);
    dir.setUint32(base + 12, offset, Endian.little);
    offset += pngs[i].length;
  }
  header.add(dir.buffer.asUint8List());
  for (final p in pngs) {
    header.add(p);
  }
  return header.toBytes();
}

void main() {
  final icon512 = renderIcon(512, withBackground: true);
  File('assets/icons/app_icon.png')
    ..createSync(recursive: true)
    ..writeAsBytesSync(img.encodePng(icon512));

  final mark256 = renderIcon(256, withBackground: false);
  File('assets/branding/app_mark.png')
    ..createSync(recursive: true)
    ..writeAsBytesSync(img.encodePng(mark256));

  final androidDensities = {
    'mdpi': 48,
    'hdpi': 72,
    'xhdpi': 96,
    'xxhdpi': 144,
    'xxxhdpi': 192,
  };
  for (final e in androidDensities.entries) {
    final resized = img.copyResize(icon512, width: e.value, height: e.value, interpolation: img.Interpolation.average);
    final path = 'android/app/src/main/res/mipmap-${e.key}/ic_launcher.png';
    File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(img.encodePng(resized));
  }

  final icoFrames = [16, 32, 48, 64, 256]
      .map((s) => img.copyResize(icon512, width: s, height: s, interpolation: img.Interpolation.average))
      .toList();
  File('windows/runner/resources/app_icon.ico')
    ..createSync(recursive: true)
    ..writeAsBytesSync(encodeMultiIco(icoFrames));

  stdout.writeln('Generated PDF Karuvi app icons and branding assets.');
}
