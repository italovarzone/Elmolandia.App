import 'dart:math' as math;
import 'dart:typed_data';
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
  void fillEllipse(double x, double y, double w, double h) =>
      c.drawOval(ui.Rect.fromCenter(center: ui.Offset(x, y), width: w, height: h), _fill);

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
      ui.RRect.fromRectAndCorners(
        ui.Rect.fromLTWH(x, y, w, h),
        topLeft: ui.Radius.circular(tl),
        topRight: ui.Radius.circular(tr),
        bottomLeft: ui.Radius.circular(bl),
        bottomRight: ui.Radius.circular(br),
      ),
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

/// Mistura duas cores (t = 0 → a, 1 → b).
int mix(int a, int b, double t) {
  int ch(int shift) => (((a >> shift) & 255) * (1 - t) + ((b >> shift) & 255) * t).round();
  return (ch(16) << 16) | (ch(8) << 8) | ch(0);
}

/// Clareia (t > 0) ou escurece (t < 0).
int tone(int c, double t) => mix(c, t > 0 ? 0xffffff : 0x000000, t.abs());

const int outlineColor = 0x1b1b2a;

/// Imagem a partir de uma grade de cores (-1 = transparente).
ui.Image pixelsToImage(Int32List px, int w, int h) {
  final byColor = <int, List<double>>{};
  for (var i = 0; i < px.length; i++) {
    final c = px[i];
    if (c < 0) continue;
    (byColor[c] ??= []).addAll([(i % w) + 0.5, (i ~/ w) + 0.5]);
  }
  return paintImage(w, h, (canvas) {
    final paint = ui.Paint()
      ..isAntiAlias = false
      ..strokeWidth = 1
      ..strokeCap = ui.StrokeCap.square;
    for (final e in byColor.entries) {
      paint.color = rgb(e.key);
      canvas.drawRawPoints(ui.PointMode.points, Float32List.fromList(e.value), paint);
    }
  });
}

List<String> _grid(List<String> rows, int width) =>
    rows.map((r) => r.length >= width ? r.substring(0, width) : r.padRight(width, '.')).toList();

/// Pernas articuladas do herói, desenhadas já ampliadas.
class LegPaint {
  final LegPose pose;
  final int thigh, shin, boot;
  const LegPaint(this.pose, this.thigh, this.shin, this.boot);
}

/// Ângulos de uma perna, em graus: `a` coxa para a frente, `k` dobra do joelho.
class Leg {
  final double a, k;
  const Leg(this.a, this.k);
}

class LegPose {
  final Leg near, far;

  /// Quanto o corpo desce neste quadro (a perna esticada sustenta, a dobrada deixa cair).
  final int drop;
  const LegPose(this.near, this.far, this.drop);
}

const int heroHipY = 34;
const int heroBone = 6;
const int heroFootH = 2;
const int heroH = heroHipY + heroBone * 2 + heroFootH;

double _rad(double d) => d * math.pi / 180;

/// Mapa de pixels: cada caractere é uma cor da paleta ('.' = transparente). Na escala 2,
/// amplia com a regra EPX e pinta luz, sombra e contornos internos (como a versão web).
ui.Image drawPixels(
  List<List<String>> layers,
  Map<String, int> palette,
  int width,
  int scale, [
  List<List<String>> hi = const [],
  LegPaint? legs,
]) {
  var height = 0;
  for (final l in layers) {
    height = math.max(height, l.length);
  }
  for (final l in hi) {
    height = math.max(height, (l.length / 2).ceil());
  }
  final low = Int32List(width * height)..fillRange(0, width * height, -1);
  for (final layer in layers) {
    final rows = _grid(layer, width);
    for (var y = 0; y < rows.length; y++) {
      final row = rows[y];
      for (var x = 0; x < row.length; x++) {
        final c = row[x];
        final col = palette[c];
        if (c == '.' || col == null) continue;
        low[y * width + x] = col;
      }
    }
  }
  if (scale != 2) {
    final w = width * scale, h = height * scale;
    final out = Int32List(w * h)..fillRange(0, w * h, -1);
    for (var i = 0; i < low.length; i++) {
      if (low[i] < 0) continue;
      final x0 = (i % width) * scale, y0 = (i ~/ width) * scale;
      for (var dy = 0; dy < scale; dy++) {
        for (var dx = 0; dx < scale; dx++) {
          out[(y0 + dy) * w + x0 + dx] = low[i];
        }
      }
    }
    return pixelsToImage(out, w, h);
  }
  return _paintHD(_epx(low, width, height), width * 2, height * 2, hi, palette, legs);
}

/// Amplia 2× com a regra EPX: os degraus das diagonais viram curvas.
Int32List _epx(Int32List src, int w, int h) {
  final out = Int32List(w * 2 * h * 2);
  int at(int x, int y) => x < 0 || y < 0 || x >= w || y >= h ? -1 : src[y * w + x];
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = at(x, y), a = at(x, y - 1), b = at(x + 1, y), c = at(x - 1, y), d = at(x, y + 1);
      var p1 = p, p2 = p, p3 = p, p4 = p;
      if (c == a && c != d && a != b) p1 = a;
      if (a == b && a != c && b != d) p2 = b;
      if (d == c && d != b && c != a) p3 = c;
      if (b == d && b != a && d != c) p4 = d;
      final i = y * 2 * w * 2 + x * 2;
      out[i] = p1;
      out[i + 1] = p2;
      out[i + w * 2] = p3;
      out[i + w * 2 + 1] = p4;
    }
  }
  return out;
}

/// Pinta a imagem ampliada: camadas em alta resolução por cima, luz na borda de cima
/// e sombra na de baixo de cada parte, e os contornos internos na cor da parte.
ui.Image _paintHD(Int32List px, int w, int h, List<List<String>> hi, Map<String, int> palette, LegPaint? legs) {
  for (final layer in hi) {
    for (var y = 0; y < layer.length && y < h; y++) {
      final row = layer[y];
      for (var x = 0; x < math.min(row.length, w); x++) {
        final c = row[x];
        final col = palette[c];
        if (c == '.' || c == ' ' || col == null) continue;
        px[y * w + x] = col;
      }
    }
  }
  if (legs != null) _paintLegs(px, w, h, legs);
  int at(int x, int y) => x < 0 || y < 0 || x >= w || y >= h ? -1 : px[y * w + x];
  final out = Int32List.fromList(px);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = px[y * w + x];
      if (p < 0) continue;
      final up = at(x, y - 1), down = at(x, y + 1), left = at(x - 1, y), right = at(x + 1, y);
      if (p == outlineColor) {
        // contorno entre duas partes (não na silhueta): vira a cor escura da parte vizinha
        if (up < 0 || down < 0 || left < 0 || right < 0) continue;
        for (final n in [down, right, up, left]) {
          if (n != outlineColor) {
            out[y * w + x] = tone(n, -0.55);
            break;
          }
        }
        continue;
      }
      final edgeUp = up < 0 || up == outlineColor;
      final edgeDown = down < 0 || down == outlineColor;
      if (edgeUp && !edgeDown) {
        out[y * w + x] = tone(p, 0.22);
      } else if (edgeDown && !edgeUp) {
        out[y * w + x] = tone(p, -0.2);
      } else if (right < 0 || right == outlineColor) {
        out[y * w + x] = tone(p, -0.1);
      }
    }
  }
  return pixelsToImage(out, w, h);
}

/// Desce o tronco, desenha a perna de trás e a da frente e devolve o tronco por cima do quadril.
void _paintLegs(Int32List px, int w, int h, LegPaint lp) {
  final pose = lp.pose;
  final upper = Int32List.fromList(px);
  px.fillRange(0, px.length, -1);
  void stamp(double x, double y, double r, int c) {
    final span = r.ceil();
    for (var dy = -span; dy <= span; dy++) {
      for (var dx = -span; dx <= span; dx++) {
        final nx = (x + 0.5).floor() + dx;
        final ny = (y + 0.5).floor() + dy;
        if (dx * dx + dy * dy > r * r || nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
        px[ny * w + nx] = c;
      }
    }
  }

  void line(double x0, double y0, double x1, double y1, double r, int c) {
    var n = (math.sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0)) * 2).ceil();
    if (n == 0) n = 1;
    for (var i = 0; i <= n; i++) {
      stamp(x0 + (x1 - x0) * i / n, y0 + (y1 - y0) * i / n, r, c);
    }
  }

  void drawLeg(double hipX, Leg leg, double shadeT) {
    final a = leg.a, k = leg.k;
    final hipY = (heroHipY + pose.drop - 1).toDouble();
    final kneeX = hipX + heroBone * math.sin(_rad(a));
    final kneeY = hipY + heroBone * math.cos(_rad(a));
    final ankX = kneeX + heroBone * math.sin(_rad(a - k));
    final ankY = kneeY + heroBone * math.cos(_rad(a - k));
    // o pé acompanha a canela só em parte: fica plano no chão e aponta para baixo no ar
    final tilt = _rad(math.max(-12, (k - a) * 0.55));
    final toeX = ankX + 4 * math.cos(tilt);
    final toeY = ankY + 4 * math.sin(tilt);
    final parts = [
      [hipX, hipY, kneeX, kneeY, 2.3, lp.thigh.toDouble()],
      [kneeX, kneeY, ankX, ankY, 2.0, lp.shin.toDouble()],
      [ankX, ankY, ankX, ankY, 2.3, lp.boot.toDouble()],
      [ankX, ankY, toeX, toeY, 1.5, lp.boot.toDouble()],
    ];
    for (final p in parts) {
      line(p[0], p[1], p[2], p[3], p[4] + 1, outlineColor);
    }
    for (final p in parts) {
      line(p[0], p[1], p[2], p[3], p[4], tone(p[5].toInt(), shadeT));
    }
  }

  drawLeg(14, pose.far, -0.28);
  drawLeg(18, pose.near, 0);
  for (var y = 0; y + pose.drop < h; y++) {
    for (var x = 0; x < w; x++) {
      final c = upper[y * w + x];
      if (c >= 0) px[(y + pose.drop) * w + x] = c;
    }
  }
}
