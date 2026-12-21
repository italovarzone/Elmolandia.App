import 'dart:math' as math;
import 'dart:ui' as ui;

/// Cor 0xRRGGBB com alfa.
ui.Color rgb(int c, [double a = 1]) => ui.Color.fromARGB((a.clamp(0, 1) * 255).round(), (c >> 16) & 255, (c >> 8) & 255, c & 255);

double degToRad(double d) => d * math.pi / 180;

/// Pincel no estilo do `Graphics` do Phaser, para portar a arte da versão web.
class Gfx {
  final ui.Canvas c;
  final ui.Paint _fill = ui.Paint()..isAntiAlias = true;
  final ui.Paint _line = ui.Paint()
    ..style = ui.PaintingStyle.stroke
    ..isAntiAlias = true;
  ui.Path? _path;

  Gfx(this.c);

  void fillStyle(int color, [double alpha = 1]) => _fill.color = rgb(color, alpha);

  void lineStyle(double width, int color, [double alpha = 1]) {
    _line
      ..strokeWidth = width
      ..color = rgb(color, alpha);
  }

  void fillRect(double x, double y, double w, double h) => c.drawRect(ui.Rect.fromLTWH(x, y, w, h), _fill);

  void fillCircle(double x, double y, double r) => c.drawCircle(ui.Offset(x, y), r, _fill);

  /// Elipse com largura e altura totais [w] e [h], centrada em (x, y).
  void fillEllipse(double x, double y, double w, double h) => c.drawOval(ui.Rect.fromCenter(center: ui.Offset(x, y), width: w, height: h), _fill);

  void fillTriangle(double x1, double y1, double x2, double y2, double x3, double y3) {
    final p = ui.Path()
      ..moveTo(x1, y1)
      ..lineTo(x2, y2)
      ..lineTo(x3, y3)
      ..close();
    c.drawPath(p, _fill);
  }

  void fillRoundedRect(double x, double y, double w, double h, double r) =>
      c.drawRRect(ui.RRect.fromRectAndRadius(ui.Rect.fromLTWH(x, y, w, h), ui.Radius.circular(r)), _fill);

  void fillRoundedRectCorners(double x, double y, double w, double h, {double tl = 0, double tr = 0, double bl = 0, double br = 0}) {
    c.drawRRect(
      ui.RRect.fromRectAndCorners(ui.Rect.fromLTWH(x, y, w, h),
          topLeft: ui.Radius.circular(tl), topRight: ui.Radius.circular(tr), bottomLeft: ui.Radius.circular(bl), bottomRight: ui.Radius.circular(br)),
      _fill,
    );
  }

  void strokeRoundedRect(double x, double y, double w, double h, double r) =>
      c.drawRRect(ui.RRect.fromRectAndRadius(ui.Rect.fromLTWH(x, y, w, h), ui.Radius.circular(r)), _line);

  void strokeCircle(double x, double y, double r) => c.drawCircle(ui.Offset(x, y), r, _line);

  void lineBetween(double x1, double y1, double x2, double y2) => c.drawLine(ui.Offset(x1, y1), ui.Offset(x2, y2), _line);

  void beginPath() => _path = ui.Path();

  void moveTo(double x, double y) => _path!.moveTo(x, y);

  void lineTo(double x, double y) => _path!.lineTo(x, y);

  /// Arco (como o `arc` do Phaser): ângulos em radianos, sentido horário.
  void arc(double x, double y, double r, double start, double end) {
    _path!.addArc(ui.Rect.fromCircle(center: ui.Offset(x, y), radius: r), start, end - start);
  }

  void strokePath() {
    if (_path != null) c.drawPath(_path!, _line);
  }
}

/// Desenha numa imagem nova de [w]×[h] pixels.
ui.Image paintImage(int w, int h, void Function(ui.Canvas c) draw) {
  final rec = ui.PictureRecorder();
  final canvas = ui.Canvas(rec, ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()));
  draw(canvas);
  final pic = rec.endRecording();
  final img = pic.toImageSync(math.max(1, w), math.max(1, h));
  pic.dispose();
  return img;
}

ui.Image gfxImage(int w, int h, void Function(Gfx g) draw) => paintImage(w, h, (c) => draw(Gfx(c)));

/// Mapa de pixels: cada caractere é uma cor da paleta ('.' = transparente).
ui.Image drawPixels(List<List<String>> layers, Map<String, int> palette, int width, int scale) {
  final height = layers.map((l) => l.length).fold(0, math.max);
  return paintImage(width * scale, height * scale, (c) {
    final paint = ui.Paint()..isAntiAlias = false;
    for (final layer in layers) {
      for (var y = 0; y < layer.length; y++) {
        final row = layer[y];
        for (var x = 0; x < row.length && x < width; x++) {
          final ch = row[x];
          final col = palette[ch];
          if (ch == '.' || col == null) continue;
          paint.color = rgb(col);
          c.drawRect(ui.Rect.fromLTWH((x * scale).toDouble(), (y * scale).toDouble(), scale.toDouble(), scale.toDouble()), paint);
        }
      }
    }
  });
}

/// Multiplica a cor (f < 1 escurece, f > 1 clareia em direção ao branco).
int shade(int c, double f) {
  final r = (c >> 16) & 255;
  final g = (c >> 8) & 255;
  final b = c & 255;
  int from(double r, double g, double b) => (r.round() << 16) | (g.round() << 8) | b.round();
  if (f <= 1) return from(r * f, g * f, b * f);
  final t = math.min(1.0, f - 1);
  return from(r + (255 - r) * t, g + (255 - g) * t, b + (255 - b) * t);
}

/// Cor de destaque (olhos, ferrão): o complemento da cor principal, bem clara.
int accent(int c) => shade(0xffffff ^ c, 1.45);
