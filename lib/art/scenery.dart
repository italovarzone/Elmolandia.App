import 'dart:math' as math;
import 'dart:ui' as ui;

import '../core/config.dart';
import '../core/rng.dart';
import 'painter.dart';
import 'textures.dart';

// Cenários de cada tema, desenhados na hora do carregamento:
// céu em degradê, três camadas de paralaxe, chão, plataformas, enfeites e partículas.

/// Largura das camadas de paralaxe (repetem na horizontal sem emenda).
const int layerW = 960;
const double _lw = 960;

/// Pincel no estilo do `CanvasRenderingContext2D` (o cenário da web usa canvas 2D).
class Ctx {
  final ui.Canvas c;
  final ui.Paint _fill = ui.Paint()..isAntiAlias = true;
  final ui.Paint _stroke = ui.Paint()
    ..style = ui.PaintingStyle.stroke
    ..isAntiAlias = true;
  ui.Path _path = ui.Path();
  Ctx(this.c);

  set fillStyle(ui.Color col) {
    _fill
      ..shader = null
      ..color = col;
  }

  set fillShader(ui.Shader s) {
    _fill
      ..color = const ui.Color(0xffffffff)
      ..shader = s;
  }

  set strokeStyle(ui.Color col) => _stroke.color = col;
  set lineWidth(double w) => _stroke.strokeWidth = w;
  set roundCap(bool v) => _stroke.strokeCap = v ? ui.StrokeCap.round : ui.StrokeCap.butt;

  void fillRect(double x, double y, double w, double h) => c.drawRect(ui.Rect.fromLTWH(x, y, w, h), _fill);
  void strokeRect(double x, double y, double w, double h) => c.drawRect(ui.Rect.fromLTWH(x, y, w, h), _stroke);
  void beginPath() => _path = ui.Path();
  void moveTo(double x, double y) => _path.moveTo(x, y);
  void lineTo(double x, double y) => _path.lineTo(x, y);
  void quadraticCurveTo(double cx, double cy, double x, double y) => _path.quadraticBezierTo(cx, cy, x, y);
  void closePath() => _path.close();

  /// Círculo inteiro (todos os usos do cenário são círculos completos).
  void circle(double x, double y, double r) => _path.addOval(ui.Rect.fromCircle(center: ui.Offset(x, y), radius: r));

  /// Elipse inteira.
  void ellipse(double x, double y, double rx, double ry) =>
      _path.addOval(ui.Rect.fromCenter(center: ui.Offset(x, y), width: rx * 2, height: ry * 2));

  /// Metade de cima da elipse (ângulo de π a 0, como no canvas).
  void halfEllipseTop(double x, double y, double rx, double ry) {
    _path.addArc(ui.Rect.fromCenter(center: ui.Offset(x, y), width: rx * 2, height: ry * 2), math.pi, math.pi);
  }

  void roundRect(double x, double y, double w, double h, double r) =>
      _path.addRRect(ui.RRect.fromRectAndRadius(ui.Rect.fromLTWH(x, y, w, h), ui.Radius.circular(r)));

  void fill() => c.drawPath(_path, _fill);
  void stroke() => c.drawPath(_path, _stroke);

  /// Degradê radial do canvas (raio interno r0, externo r1, mesmo centro).
  ui.Shader radial(double x, double y, double r0, double r1, ui.Color a, ui.Color b) =>
      ui.Gradient.radial(ui.Offset(x, y), r1, [a, a, b], [0, r1 <= 0 ? 0 : r0 / r1, 1]);
}

ui.Color css(int c, [double a = 1]) => rgb(c, a);

ui.Image _canvas(int w, int h, void Function(Ctx ctx) draw) => paintImage(w, h, (c) => draw(Ctx(c)));

void _put(String key, int w, int h, void Function(Ctx ctx) draw) => Tex.put(key, _canvas(w, h, draw));

/// Desenha `fn` em x e em x±W, para a camada repetir sem emenda.
void _wrap(double x, void Function(double x) fn) {
  fn(x);
  fn(x - _lw);
  fn(x + _lw);
}

typedef Rand = double Function();

void _ridge(Ctx ctx, double h, double base, double amp, List<double> waves, ui.Color color, Rand rand) {
  final phases = waves.map((_) => rand() * math.pi * 2).toList();
  ctx.fillStyle = color;
  ctx.beginPath();
  ctx.moveTo(0, h);
  for (var x = 0.0; x <= _lw; x += 4) {
    var y = base;
    for (var i = 0; i < waves.length; i++) {
      y -= math.sin((x / _lw) * math.pi * 2 * waves[i] + phases[i]) * amp / (i + 1);
    }
    ctx.lineTo(x, y);
  }
  ctx.lineTo(_lw, h);
  ctx.closePath();
  ctx.fill();
}

void _peaks(Ctx ctx, double h, double base, int count, List<double> height, ui.Color color, Rand rand, [ui.Color? snow]) {
  for (var i = 0; i < count; i++) {
    final cx = (i + rand() * 0.6) * (_lw / count);
    final ph = height[0] + rand() * (height[1] - height[0]);
    final half = ph * (0.8 + rand() * 0.5);
    _wrap(cx, (x) {
      ctx.fillStyle = color;
      ctx.beginPath();
      ctx.moveTo(x - half, base);
      ctx.lineTo(x - half * 0.15, base - ph);
      ctx.lineTo(x + half * 0.1, base - ph * 0.96);
      ctx.lineTo(x + half, base);
      ctx.closePath();
      ctx.fill();
      if (snow != null) {
        ctx.fillStyle = snow;
        ctx.beginPath();
        ctx.moveTo(x - half * 0.15 - ph * 0.12, base - ph * 0.72);
        ctx.lineTo(x - half * 0.15, base - ph);
        ctx.lineTo(x + half * 0.1, base - ph * 0.96);
        ctx.lineTo(x + half * 0.28, base - ph * 0.7);
        ctx.lineTo(x + half * 0.08, base - ph * 0.78);
        ctx.lineTo(x - half * 0.05, base - ph * 0.68);
        ctx.closePath();
        ctx.fill();
      }
    });
  }
  ctx.fillRect(0, base, _lw, h - base);
}

void _pine(Ctx ctx, double x, double base, double hgt, ui.Color color, [ui.Color? snow]) {
  final w = hgt * 0.42;
  ctx.fillStyle = color;
  ctx.fillRect(x - hgt * 0.03, base - hgt * 0.15, hgt * 0.06, hgt * 0.15);
  for (var t = 0; t < 3; t++) {
    final top = base - hgt + t * hgt * 0.22;
    final bottom = base - hgt * 0.12 - (2 - t) * hgt * 0.1;
    final ww = w * (0.55 + t * 0.22);
    ctx.beginPath();
    ctx.moveTo(x, top);
    ctx.lineTo(x - ww, bottom);
    ctx.lineTo(x + ww, bottom);
    ctx.closePath();
    ctx.fill();
    if (snow != null) {
      ctx.fillStyle = snow;
      ctx.beginPath();
      ctx.moveTo(x, top);
      ctx.lineTo(x - ww * 0.45, top + (bottom - top) * 0.45);
      ctx.lineTo(x + ww * 0.45, top + (bottom - top) * 0.45);
      ctx.closePath();
      ctx.fill();
      ctx.fillStyle = color;
    }
  }
}

void _roundTree(Ctx ctx, double x, double base, double hgt, ui.Color trunk, ui.Color leaf, ui.Color light) {
  ctx.fillStyle = trunk;
  ctx.fillRect(x - hgt * 0.05, base - hgt * 0.45, hgt * 0.1, hgt * 0.45);
  final r = hgt * 0.32;
  ctx.fillStyle = leaf;
  for (final p in const [
    [-0.5, -0.62, 0.8],
    [0.5, -0.62, 0.8],
    [0.0, -0.78, 1.0],
    [0.0, -0.55, 0.9],
  ]) {
    ctx.beginPath();
    ctx.circle(x + p[0] * r, base + p[1] * hgt, r * p[2]);
    ctx.fill();
  }
  ctx.fillStyle = light;
  ctx.beginPath();
  ctx.circle(x - r * 0.3, base - hgt * 0.86, r * 0.45);
  ctx.fill();
}

void _deadTree(Ctx ctx, double x, double base, double hgt, ui.Color color, ui.Color moss, Rand rand) {
  ctx.strokeStyle = color;
  ctx.roundCap = true;
  void branch(double bx, double by, double len, double ang, double width, int depth) {
    final ex = bx + math.cos(ang) * len;
    final ey = by + math.sin(ang) * len;
    ctx.lineWidth = width;
    ctx.beginPath();
    ctx.moveTo(bx, by);
    ctx.lineTo(ex, ey);
    ctx.stroke();
    if (depth > 0) {
      branch(ex, ey, len * 0.7, ang - 0.5 - rand() * 0.3, width * 0.65, depth - 1);
      branch(ex, ey, len * 0.65, ang + 0.4 + rand() * 0.3, width * 0.6, depth - 1);
    } else {
      ctx.fillStyle = moss;
      ctx.fillRect(ex - 1, ey, 2, 6 + rand() * 14);
    }
  }

  branch(x, base, hgt * 0.45, -math.pi / 2 + (rand() - 0.5) * 0.2, hgt * 0.07, 3);
  ctx.roundCap = false;
}

void _cactus(Ctx ctx, double x, double base, double hgt, ui.Color color, ui.Color shadeC) {
  final w = hgt * 0.16;
  ctx.fillStyle = color;
  void pill(double px, double py, double pw, double ph) {
    ctx.beginPath();
    ctx.roundRect(px, py, pw, ph, pw / 2);
    ctx.fill();
  }

  pill(x - w / 2, base - hgt, w, hgt);
  pill(x - w * 2, base - hgt * 0.7, w * 0.8, hgt * 0.35);
  ctx.fillRect(x - w * 2 + w * 0.4, base - hgt * 0.42, w * 1.6, w * 0.6);
  pill(x + w * 1.1, base - hgt * 0.85, w * 0.8, hgt * 0.4);
  ctx.fillRect(x + w * 0.4, base - hgt * 0.5, w * 1.1, w * 0.6);
  ctx.fillStyle = shadeC;
  ctx.fillRect(x + w * 0.1, base - hgt + w * 0.5, w * 0.2, hgt - w);
}

void _crystal(Ctx ctx, double x, double base, double hgt, ui.Color color, ui.Color light) {
  final w = hgt * 0.28;
  ctx.fillStyle = css(0xffffff, 0.08);
  ctx.beginPath();
  ctx.circle(x, base - hgt * 0.5, hgt * 0.8);
  ctx.fill();
  ctx.fillStyle = color;
  ctx.beginPath();
  ctx.moveTo(x - w, base);
  ctx.lineTo(x - w, base - hgt * 0.7);
  ctx.lineTo(x, base - hgt);
  ctx.lineTo(x + w, base - hgt * 0.7);
  ctx.lineTo(x + w, base);
  ctx.closePath();
  ctx.fill();
  ctx.fillStyle = light;
  ctx.beginPath();
  ctx.moveTo(x - w * 0.6, base - hgt * 0.1);
  ctx.lineTo(x - w * 0.6, base - hgt * 0.68);
  ctx.lineTo(x, base - hgt * 0.95);
  ctx.lineTo(x - w * 0.1, base - hgt * 0.1);
  ctx.closePath();
  ctx.fill();
}

void _stalactites(Ctx ctx, int count, double maxH, ui.Color color, Rand rand, bool fromTop, [double base = 0]) {
  ctx.fillStyle = color;
  for (var i = 0; i < count; i++) {
    final cx = rand() * _lw;
    final w = 10 + rand() * 26;
    final hh = maxH * (0.3 + rand() * 0.7);
    _wrap(cx, (x) {
      ctx.beginPath();
      if (fromTop) {
        ctx.moveTo(x - w / 2, 0);
        ctx.lineTo(x, hh);
        ctx.lineTo(x + w / 2, 0);
      } else {
        ctx.moveTo(x - w / 2, base);
        ctx.lineTo(x, base - hh);
        ctx.lineTo(x + w / 2, base);
      }
      ctx.closePath();
      ctx.fill();
    });
  }
}

// ---------- paleta de cada tema ----------

class SunArt {
  final double x, y, r;
  final int color, glow;
  const SunArt(this.x, this.y, this.r, this.color, this.glow);
}

enum ParticleKind { polen, folhas, vagalumes, poeira, areia, neve, brasas }

class ThemeArt {
  final int skyTop, skyBottom;
  final SunArt? sun;
  final int? clouds;
  final int? fog;

  /// Vinheta escura nas bordas (cavernas).
  final double? vignette;
  final ParticleKind particles;
  const ThemeArt(this.skyTop, this.skyBottom, {this.sun, this.clouds, this.fog, this.vignette, required this.particles});
}

const Map<ThemeId, ThemeArt> themeArt = {
  ThemeId.campos: ThemeArt(
    0x4f9fe0,
    0xd4f0ff,
    sun: SunArt(0.78, 0.16, 34, 0xfff4c0, 0xfff0a0),
    clouds: 0xffffff,
    particles: ParticleKind.polen,
  ),
  ThemeId.floresta: ThemeArt(
    0x3a86b0,
    0xc8ecd8,
    sun: SunArt(0.2, 0.12, 26, 0xfff8d8, 0xe8ffd0),
    clouds: 0xf0fff4,
    particles: ParticleKind.folhas,
  ),
  ThemeId.pantano: ThemeArt(0x3c4a52, 0x9aa894, clouds: 0x6a7470, fog: 0xc8d4c0, particles: ParticleKind.vagalumes),
  ThemeId.gruta: ThemeArt(0x0d0a1c, 0x3a2c5a, fog: 0x6a4ab8, vignette: 0.5, particles: ParticleKind.poeira),
  ThemeId.deserto: ThemeArt(
    0xd8783a,
    0xffe2a0,
    sun: SunArt(0.68, 0.3, 54, 0xfff0b0, 0xffb050),
    clouds: 0xffd8a8,
    particles: ParticleKind.areia,
  ),
  ThemeId.neve: ThemeArt(
    0x6c98c8,
    0xeef6ff,
    sun: SunArt(0.3, 0.18, 24, 0xffffff, 0xdceeff),
    clouds: 0xe8eef8,
    fog: 0xffffff,
    particles: ParticleKind.neve,
  ),
  ThemeId.vulcao: ThemeArt(0x140505, 0x6a1c0c, fog: 0x3a0a04, vignette: 0.45, particles: ParticleKind.brasas),
};

// ---------- texturas ----------

void _makeSky(ThemeId t) {
  final art = themeArt[t]!;
  final n = t.name;
  _put('ceu_$n', 64, gameHeight.toInt(), (ctx) {
    ctx.fillShader = ui.Gradient.linear(ui.Offset.zero, const ui.Offset(0, gameHeight), [css(art.skyTop), css(art.skyBottom)]);
    ctx.fillRect(0, 0, 64, gameHeight);
  });
  final s = art.sun;
  if (s != null) {
    final size = (s.r * 5).round();
    final h = size / 2;
    _put('sol_$n', size, size, (ctx) {
      ctx.fillShader = ctx.radial(h, h, s.r * 0.6, h, css(s.glow, 0.55), css(s.glow, 0));
      ctx.fillRect(0, 0, size.toDouble(), size.toDouble());
      ctx.fillStyle = css(s.color);
      ctx.beginPath();
      ctx.circle(h, h, s.r);
      ctx.fill();
    });
  }
  if (art.clouds != null) {
    final rand = sceneryRng('nuvens-$n');
    _put('nuvens_$n', layerW, 170, (ctx) {
      for (var i = 0; i < 7; i++) {
        final cx = rand() * _lw;
        final cy = 30 + rand() * 100;
        final w = 70 + rand() * 90;
        _wrap(cx, (x) {
          ctx.fillStyle = css(art.clouds!, 0.85);
          for (var k = 0; k < 5; k++) {
            ctx.beginPath();
            ctx.ellipse(x + (k - 2) * w * 0.22, cy - math.sin((k / 4) * math.pi) * 14, w * 0.24, 16);
            ctx.fill();
          }
          ctx.fillStyle = css(0x000000, 0.06);
          ctx.fillRect(x - w * 0.5, cy + 6, w, 5);
        });
      }
    });
  }
  if (art.fog != null) {
    final rand = sceneryRng('nevoa-$n');
    _put('nevoa_$n', layerW, 160, (ctx) {
      for (var i = 0; i < 14; i++) {
        final cx = rand() * _lw;
        final cy = 60 + rand() * 70;
        final rx = 90 + rand() * 140;
        _wrap(cx, (x) {
          ctx.fillShader = ctx.radial(x, cy, 4, rx, css(art.fog!, 0.28), css(art.fog!, 0));
          ctx.beginPath();
          ctx.ellipse(x, cy, rx, rx * 0.35);
          ctx.fill();
        });
      }
    });
  }
}

/// Três camadas de paralaxe: longe, meio e perto.
void _makeLayers(ThemeId t) {
  const h = 300.0;
  final n = t.name;
  final rand = sceneryRng('camadas-$n');
  void far(void Function(Ctx) d) => _put('longe_$n', layerW, 300, d);
  void mid(void Function(Ctx) d) => _put('meio_$n', layerW, 300, d);
  void near(void Function(Ctx) d) => _put('perto_$n', layerW, 300, d);
  void along(int count, void Function(double x, int i) fn) {
    for (var i = 0; i < count; i++) {
      final cx = (i + rand() * 0.8) * (_lw / count);
      _wrap(cx, (x) => fn(x, i));
    }
  }

  if (t == ThemeId.gruta || t == ThemeId.vulcao) {
    _put('teto_$n', layerW, 180, (ctx) {
      final rock = t == ThemeId.gruta ? 0x150f22 : 0x140605;
      ctx.fillStyle = css(rock);
      ctx.fillRect(0, 0, _lw, 24);
      _stalactites(ctx, 26, 110, css(rock), rand, true);
      _stalactites(ctx, 12, 170, css(t == ThemeId.gruta ? 0x0c0816 : 0x0c0302), rand, true);
      if (t == ThemeId.vulcao) {
        ctx.fillStyle = css(0xff5a1a, 0.5);
        for (var i = 0; i < 10; i++) {
          ctx.fillRect(rand() * _lw, 10 + rand() * 10, 2, 8);
        }
      }
    });
  }

  switch (t) {
    case ThemeId.campos:
      far((ctx) {
        _ridge(ctx, h, 200, 40, [2, 5], css(0xa8d4b0), rand);
        _ridge(ctx, h, 235, 26, [3, 7], css(0x8cc890), rand);
      });
      mid((ctx) {
        _ridge(ctx, h, 240, 22, [2, 4], css(0x6db85a), rand);
        along(9, (x, _) => _roundTree(ctx, x, 236 + rand() * 10, 70 + rand() * 40, css(0x6a4a2a), css(0x4f9d4a), css(0x7cc864)));
        ctx.fillStyle = css(0x8a6a4a);
        for (var x = 0.0; x < _lw; x += 22) {
          ctx.fillRect(x, 262, 4, 18);
        }
        ctx.fillRect(0, 266, _lw, 3);
      });
      near((ctx) {
        _ridge(ctx, h, 282, 10, [3, 8], css(0x3f8a3a), rand);
        along(14, (x, _) {
          ctx.fillStyle = css(0x2f7a32);
          for (var k = 0; k < 4; k++) {
            ctx.beginPath();
            ctx.circle(x + k * 12 - 18, 276 - (k % 2) * 6, 14);
            ctx.fill();
          }
          ctx.fillStyle = css(const [0xffe066, 0xff8ab0, 0xffffff][(rand() * 3).floor()]);
          ctx.fillRect(x - 10, 268, 3, 3);
          ctx.fillRect(x + 8, 272, 3, 3);
        });
      });
    case ThemeId.floresta:
      far((ctx) {
        _ridge(ctx, h, 210, 24, [3, 6], css(0x7aa89a), rand);
        along(26, (x, _) => _pine(ctx, x, 230, 70 + rand() * 50, css(0x6a988a)));
        ctx.fillRect(0, 228, _lw, h);
      });
      mid((ctx) {
        along(16, (x, _) => _pine(ctx, x, 270, 120 + rand() * 80, css(0x3f6f4a)));
        ctx.fillStyle = css(0x3f6f4a);
        ctx.fillRect(0, 268, _lw, h);
        // raios de luz entre as árvores, sumindo no alto (sem corte na borda da camada)
        final ray = ui.Gradient.linear(
          ui.Offset.zero,
          ui.Offset(0, h),
          [css(0xfff8d0, 0), css(0xfff8d0, 0.08), css(0xfff8d0, 0.02)],
          [0, 0.5, 1],
        );
        for (var i = 0; i < 4; i++) {
          final x = rand() * _lw;
          ctx.fillShader = ray;
          ctx.beginPath();
          ctx.moveTo(x, 0);
          ctx.lineTo(x + 40, 0);
          ctx.lineTo(x + 160, h);
          ctx.lineTo(x + 70, h);
          ctx.closePath();
          ctx.fill();
        }
      });
      near((ctx) {
        // árvores inteiras em primeiro plano: copa redonda acima do tronco, tudo dentro da camada
        along(6, (x, _) {
          final top = 70 + rand() * 40;
          final r = 38 + rand() * 14;
          ctx.fillStyle = css(0x2a1f16);
          ctx.fillRect(x - 10, top, 20, h - top);
          ctx.fillStyle = css(0x3a2a1c);
          ctx.fillRect(x - 5, top, 4, h - top);
          ctx.strokeStyle = css(0x2a1f16);
          ctx.lineWidth = 6;
          ctx.beginPath();
          ctx.moveTo(x, top + 40);
          ctx.lineTo(x + r * 0.7, top + 10);
          ctx.moveTo(x, top + 55);
          ctx.lineTo(x - r * 0.6, top + 28);
          ctx.stroke();
          for (final e in const [
            [0.0, 0.0, 1.0, 0x1f3a22],
            [-0.75, 0.35, 0.75, 0x1f3a22],
            [0.75, 0.3, 0.75, 0x1f3a22],
            [-0.25, -0.35, 0.6, 0x2a4f2c],
            [0.35, -0.2, 0.55, 0x2a4f2c],
          ]) {
            ctx.fillStyle = css(e[3].toInt());
            ctx.beginPath();
            ctx.circle(x + e[0] * r, top + e[1] * r, r * e[2]);
            ctx.fill();
          }
        });
        _ridge(ctx, h, 286, 8, [5, 9], css(0x24452a), rand);
      });
    case ThemeId.pantano:
      far((ctx) {
        _ridge(ctx, h, 228, 14, [2, 5], css(0x7f8f84), rand);
        along(10, (x, _) => _deadTree(ctx, x, 232, 70 + rand() * 30, css(0x707e74), css(0x70806a), rand));
      });
      mid((ctx) {
        along(7, (x, _) => _deadTree(ctx, x, 270, 120 + rand() * 50, css(0x434a3a), css(0x5f7a3a), rand));
        ctx.fillStyle = css(0x4a5a3a);
        ctx.fillRect(0, 266, _lw, h);
        ctx.fillStyle = css(0x9ab0a0, 0.35);
        for (var i = 0; i < 12; i++) {
          ctx.fillRect(rand() * _lw, 272 + rand() * 20, 30 + rand() * 50, 2);
        }
      });
      near((ctx) {
        along(30, (x, _) {
          ctx.strokeStyle = css(0x2f3f22);
          ctx.lineWidth = 3;
          for (var k = 0; k < 3; k++) {
            ctx.beginPath();
            ctx.moveTo(x + k * 6, h);
            ctx.quadraticCurveTo(x + k * 6 + 6, h - 40, x + k * 9 - 4, h - 60 - rand() * 30);
            ctx.stroke();
          }
          ctx.fillStyle = css(0x5a3a22);
          ctx.fillRect(x + 4, h - 82, 5, 16);
        });
      });
    case ThemeId.gruta:
      far((ctx) {
        _ridge(ctx, h, 230, 30, [3, 7], css(0x3a2f5c), rand);
        _stalactites(ctx, 16, 110, css(0x3a2f5c), rand, false, 240);
      });
      mid((ctx) {
        _ridge(ctx, h, 262, 16, [4, 9], css(0x2a2148), rand);
        along(9, (x, i) {
          final (c, l) = i % 3 == 0 ? (0x4ad8e8, 0xc8f8ff) : (i % 3 == 1 ? (0x8a5ae8, 0xe0c8ff) : (0xe85ab8, 0xffc8ec));
          _crystal(ctx, x, 266, 30 + rand() * 40, css(c), css(l));
          _crystal(ctx, x + 18, 268, 18 + rand() * 20, css(c), css(l));
        });
      });
      near((ctx) => _stalactites(ctx, 10, 90, css(0x120d1e), rand, false, h));
    case ThemeId.deserto:
      far((ctx) {
        along(5, (x, _) {
          final w = 90 + rand() * 120;
          final hh = 60 + rand() * 60;
          ctx.fillStyle = css(0xd08a5a);
          ctx.beginPath();
          ctx.moveTo(x - w / 2 - 20, 240);
          ctx.lineTo(x - w / 2, 240 - hh);
          ctx.lineTo(x + w / 2, 240 - hh);
          ctx.lineTo(x + w / 2 + 20, 240);
          ctx.closePath();
          ctx.fill();
          ctx.fillStyle = css(0xb87048);
          ctx.fillRect(x - w / 2, 240 - hh, w, 8);
        });
        _ridge(ctx, h, 240, 10, [2, 5], css(0xe0a46a), rand);
      });
      mid((ctx) {
        _ridge(ctx, h, 258, 24, [2, 3], css(0xeab878), rand);
        final px = rand() * _lw;
        _wrap(px, (x) {
          ctx.fillStyle = css(0xd09a5a);
          ctx.beginPath();
          ctx.moveTo(x - 90, 262);
          ctx.lineTo(x, 170);
          ctx.lineTo(x + 90, 262);
          ctx.closePath();
          ctx.fill();
          ctx.fillStyle = css(0xb87a40);
          ctx.beginPath();
          ctx.moveTo(x, 170);
          ctx.lineTo(x + 90, 262);
          ctx.lineTo(x + 30, 262);
          ctx.closePath();
          ctx.fill();
        });
      });
      near((ctx) {
        _ridge(ctx, h, 284, 8, [3, 6], css(0xc88a48), rand);
        along(8, (x, _) => _cactus(ctx, x, 284, 50 + rand() * 40, css(0x5a8a3a), css(0x7aaa52)));
        along(10, (x, _) {
          ctx.fillStyle = css(0x9a6a3a);
          ctx.beginPath();
          ctx.halfEllipseTop(x, 286, 16 + rand() * 12, 9);
          ctx.fill();
        });
      });
    case ThemeId.neve:
      far((ctx) => _peaks(ctx, h, 240, 6, [110, 180], css(0x9ab4d4), rand, css(0xf4f8ff)));
      mid((ctx) {
        _ridge(ctx, h, 262, 18, [2, 5], css(0xdce8f8), rand);
        along(14, (x, _) => _pine(ctx, x, 266 + rand() * 6, 80 + rand() * 50, css(0x2f5a4a), css(0xf4f8ff)));
      });
      near((ctx) {
        _ridge(ctx, h, 284, 12, [3, 7], css(0xf0f6ff), rand);
        along(8, (x, _) {
          ctx.fillStyle = css(0xb8d8f8);
          ctx.beginPath();
          ctx.moveTo(x - 8, 284);
          ctx.lineTo(x, 250 - rand() * 20);
          ctx.lineTo(x + 8, 284);
          ctx.closePath();
          ctx.fill();
        });
      });
    case ThemeId.vulcao:
      far((ctx) {
        _wrap(_lw * 0.6, (x) {
          ctx.fillStyle = css(0x2a1210);
          ctx.beginPath();
          ctx.moveTo(x - 240, 250);
          ctx.lineTo(x - 50, 80);
          ctx.lineTo(x + 50, 80);
          ctx.lineTo(x + 240, 250);
          ctx.closePath();
          ctx.fill();
          ctx.fillShader = ctx.radial(x, 80, 4, 80, css(0xffb040, 0.9), css(0xff4010, 0));
          ctx.fillRect(x - 90, 0, 180, 140);
          ctx.strokeStyle = css(0xff6a1a);
          ctx.lineWidth = 4;
          ctx.beginPath();
          ctx.moveTo(x - 10, 82);
          ctx.quadraticCurveTo(x - 40, 160, x - 90, 250);
          ctx.stroke();
        });
        _ridge(ctx, h, 250, 14, [3, 6], css(0x2a1210), rand);
      });
      mid((ctx) {
        _ridge(ctx, h, 262, 30, [4, 9], css(0x1e0c0a), rand);
        ctx.strokeStyle = css(0xff5a1a, 0.8);
        ctx.lineWidth = 2;
        for (var i = 0; i < 18; i++) {
          final x = rand() * _lw;
          final y = 262 + rand() * 30;
          ctx.beginPath();
          ctx.moveTo(x, y);
          ctx.lineTo(x + 10 + rand() * 20, y + 6 - rand() * 12);
          ctx.lineTo(x + 30 + rand() * 20, y + rand() * 8);
          ctx.stroke();
        }
      });
      near((ctx) {
        _stalactites(ctx, 12, 90, css(0x120605), rand, false, h);
        along(5, (x, _) {
          ctx.fillShader = ctx.radial(x, h - 4, 2, 60, css(0xff8a2a, 0.6), css(0xff3a0a, 0));
          ctx.fillRect(x - 60, h - 64, 120, 64);
        });
      });
  }
}

class _GroundStyle {
  final int top, topLight, topDark, fill, fillDark, fillLight, edge;
  const _GroundStyle(this.top, this.topLight, this.topDark, this.fill, this.fillDark, this.fillLight, this.edge);
}

const Map<ThemeId, _GroundStyle> _groundStyles = {
  ThemeId.campos: _GroundStyle(0x5fbf4a, 0x8ee070, 0x3f9a3a, 0x8a5a3b, 0x6a4228, 0xa8744c, 0x2a1c12),
  ThemeId.floresta: _GroundStyle(0x3f9a3a, 0x6ec85a, 0x2a6a2a, 0x5e4028, 0x46301e, 0x7a5636, 0x1e140c),
  ThemeId.pantano: _GroundStyle(0x6a7a3a, 0x8aa04a, 0x4a5a2a, 0x4a4030, 0x382f22, 0x5e523e, 0x1a160e),
  ThemeId.gruta: _GroundStyle(0x6a6088, 0x8a80a8, 0x4a4268, 0x3a3450, 0x2a2440, 0x4a4462, 0x120e1c),
  ThemeId.deserto: _GroundStyle(0xf0d090, 0xfff0c0, 0xd8b070, 0xd8a060, 0xb8844a, 0xe8b878, 0x6a4420),
  ThemeId.neve: _GroundStyle(0xf4f8ff, 0xffffff, 0xc8daf0, 0x8a9ab0, 0x6a7a92, 0xa8b8cc, 0x2a3444),
  ThemeId.vulcao: _GroundStyle(0x3a2a2a, 0x5a4040, 0x281c1c, 0x261818, 0x1a1010, 0x3a2424, 0x0a0505),
};

/// Chão (topo e preenchimento) e plataforma suspensa de cada tema, em tiles de 32px.
void _makeGround(ThemeId t) {
  final n = t.name;
  final rand = sceneryRng('chao-$n');
  const tl = tile;
  const ti = 32;
  void px(Ctx ctx, int color, double x, double y, [double w = 2, double h = 2]) {
    ctx.fillStyle = css(color);
    ctx.fillRect(x, y, w, h);
  }

  final s = _groundStyles[t]!;
  _put('chao_$n', ti, ti, (ctx) {
    ctx.fillStyle = css(s.fill);
    ctx.fillRect(0, 0, tl, tl);
    for (var i = 0; i < 6; i++) {
      px(ctx, rand() < 0.5 ? s.fillDark : s.fillLight, (rand() * 15).floor() * 2.0, 14 + (rand() * 8).floor() * 2.0, 4, 2);
    }
    ctx.fillStyle = css(s.top);
    ctx.fillRect(0, 0, tl, 10);
    px(ctx, s.topLight, 0, 0, tl, 2);
    for (var x = 0.0; x < tl; x += 2) {
      final d = 10 + (rand() * 3).floor() * 2.0;
      px(ctx, s.top, x, 10, 2, d - 10);
      if (rand() < 0.35) px(ctx, s.topDark, x, d - 2, 2, 2);
    }
    if (t == ThemeId.campos || t == ThemeId.floresta || t == ThemeId.pantano) {
      for (var i = 0; i < 4; i++) {
        px(ctx, s.topLight, (rand() * 15).floor() * 2.0, 2 + (rand() * 3).floor() * 2.0, 2, 2);
      }
    }
    if (t == ThemeId.vulcao) {
      ctx.strokeStyle = css(0xff7a2a);
      ctx.lineWidth = 2;
      ctx.beginPath();
      ctx.moveTo(4, 14);
      ctx.lineTo(12, 20);
      ctx.lineTo(10, 28);
      ctx.moveTo(22, 12);
      ctx.lineTo(26, 22);
      ctx.stroke();
    }
    if (t == ThemeId.deserto) {
      for (var y = 4; y < 10; y += 4) {
        px(ctx, s.topDark, ((y * 7) % 24).toDouble(), y.toDouble(), 8, 1);
      }
    }
  });
  _put('chao_fundo_$n', ti, ti, (ctx) {
    ctx.fillStyle = css(s.fill);
    ctx.fillRect(0, 0, tl, tl);
    if (t == ThemeId.gruta || t == ThemeId.vulcao) {
      ctx.strokeStyle = css(s.fillDark);
      ctx.lineWidth = 2;
      ctx.strokeRect(1, 1, 30, 14);
      ctx.strokeRect(-15, 17, 30, 14);
      ctx.strokeRect(17, 17, 30, 14);
      if (t == ThemeId.vulcao) px(ctx, 0xff6a1a, 8, 24, 2, 2);
    } else if (t == ThemeId.deserto) {
      px(ctx, s.fillDark, 0, 8, tl, 3);
      px(ctx, s.fillLight, 0, 20, tl, 2);
    } else {
      for (var i = 0; i < 7; i++) {
        px(ctx, rand() < 0.5 ? s.fillDark : s.fillLight, (rand() * 15).floor() * 2.0, (rand() * 15).floor() * 2.0, 4, 2);
      }
    }
  });
  _put('chao_borda_$n', 4, ti, (ctx) {
    ctx.fillStyle = css(s.edge, 0.55);
    ctx.fillRect(0, 0, 4, tl);
  });
  _put('plat_$n', ti, 16, (ctx) {
    if (t == ThemeId.gruta || t == ThemeId.vulcao) {
      ctx.fillStyle = css(s.fillLight);
      ctx.fillRect(0, 0, tl, 16);
      px(ctx, s.topLight, 0, 0, tl, 3);
      px(ctx, s.fillDark, 0, 13, tl, 3);
      px(ctx, s.fillDark, 14, 4, 2, 9);
      if (t == ThemeId.vulcao) px(ctx, 0xff6a1a, 4, 8, 6, 2);
    } else if (t == ThemeId.neve) {
      ctx.fillStyle = css(0x9adcf0);
      ctx.fillRect(0, 4, tl, 12);
      px(ctx, 0xd8f4ff, 0, 6, tl, 2);
      ctx.fillStyle = css(0xffffff);
      ctx.fillRect(0, 0, tl, 6);
      px(ctx, 0x6aa8c8, 0, 14, tl, 2);
    } else {
      final wood = t == ThemeId.deserto ? 0xb8864a : (t == ThemeId.pantano ? 0x6a5a3a : 0x9a6a3a);
      ctx.fillStyle = css(wood);
      ctx.fillRect(0, 2, tl, 12);
      px(ctx, 0x000000, 0, 14, tl, 2);
      ctx.fillStyle = css(0xffffff, 0.18);
      ctx.fillRect(0, 2, tl, 2);
      px(ctx, 0x4a3018, 15, 2, 2, 12);
      px(ctx, 0x3a2410, 6, 7, 2, 2);
      px(ctx, 0x3a2410, 24, 7, 2, 2);
      if (t == ThemeId.pantano) {
        px(ctx, 0x6a8a3a, 0, 0, tl, 3);
      } else if (t == ThemeId.floresta) {
        px(ctx, 0x4f9d4a, 2, 0, 10, 2);
      }
    }
  });
}

/// Enfeites do chão de cada tema: `deco_<tema>_<n>`.
const int decoCount = 5;

void _makeDecos(ThemeId t) {
  final n = t.name;
  final rand = sceneryRng('deco-$n');
  void draw(int i, int w, int h, void Function(Ctx c) fn) => _put('deco_${n}_$i', w, h, fn);
  void tuft(Ctx ctx, ui.Color color, double w, double h) {
    ctx.fillStyle = color;
    for (var k = 0; k < 7; k++) {
      final x = 2 + k * ((w - 4) / 6);
      ctx.beginPath();
      ctx.moveTo(x - 2, h);
      ctx.lineTo(x + (rand() - 0.5) * 6, h - 6 - rand() * (h - 6));
      ctx.lineTo(x + 2, h);
      ctx.fill();
    }
  }

  void rock(Ctx ctx, double w, double h, ui.Color c, ui.Color l) {
    ctx.fillStyle = c;
    ctx.beginPath();
    ctx.halfEllipseTop(w / 2, h, w / 2, h * 0.9);
    ctx.fill();
    ctx.fillStyle = l;
    ctx.beginPath();
    ctx.ellipse(w * 0.4, h * 0.55, w * 0.18, h * 0.2);
    ctx.fill();
  }

  void flower(Ctx ctx, double x, double h, ui.Color petal) {
    ctx.fillStyle = css(0x3f8a3a);
    ctx.fillRect(x, h - 12, 2, 12);
    ctx.fillStyle = petal;
    for (final d in const [
      [-2.0, 0.0],
      [2.0, 0.0],
      [0.0, -2.0],
      [0.0, 2.0],
    ]) {
      ctx.fillRect(x - 1 + d[0], h - 15 + d[1], 3, 3);
    }
    ctx.fillStyle = css(0xffe066);
    ctx.fillRect(x, h - 14, 2, 2);
  }

  void mushroom(Ctx ctx, double w, double h, ui.Color cap) {
    ctx.fillStyle = css(0xf0e8d8);
    ctx.fillRect(w / 2 - 3, h - 10, 6, 10);
    ctx.fillStyle = cap;
    ctx.beginPath();
    ctx.halfEllipseTop(w / 2, h - 10, w / 2, 8);
    ctx.fill();
    ctx.fillStyle = css(0xffffff);
    ctx.fillRect(w / 2 - 5, h - 15, 3, 3);
    ctx.fillRect(w / 2 + 3, h - 13, 2, 2);
  }

  void bone(Ctx c) {
    c.fillStyle = css(0xe8e0d0);
    c.fillRect(2, 6, 18, 3);
    c.beginPath();
    c.circle(4, 4, 4);
    c.fill();
  }

  switch (t) {
    case ThemeId.campos:
      draw(0, 24, 14, (c) => tuft(c, css(0x4fb040), 24, 14));
      draw(1, 20, 18, (c) {
        flower(c, 5, 18, css(0xff8ab0));
        flower(c, 14, 18, css(0xffffff));
      });
      draw(2, 22, 12, (c) => rock(c, 22, 12, css(0x9a9aa0), css(0xc8c8d0)));
      draw(3, 16, 18, (c) => flower(c, 7, 18, css(0xffd040)));
      draw(4, 28, 10, (c) => tuft(c, css(0x6fd060), 28, 10));
    case ThemeId.floresta:
      draw(0, 20, 18, (c) => mushroom(c, 20, 18, css(0xd84a3a)));
      draw(1, 28, 16, (c) => tuft(c, css(0x2f7a32), 28, 16));
      draw(2, 34, 14, (c) {
        c.fillStyle = css(0x5a3a22);
        c.beginPath();
        c.roundRect(0, 4, 34, 10, 5);
        c.fill();
        c.fillStyle = css(0x7a5a3a);
        c.beginPath();
        c.ellipse(4, 9, 3, 4);
        c.fill();
        c.fillStyle = css(0x4f9d4a);
        c.fillRect(12, 2, 10, 3);
      });
      draw(3, 24, 20, (c) {
        c.strokeStyle = css(0x3f8a3a);
        c.lineWidth = 2;
        for (var k = 0; k < 4; k++) {
          c.beginPath();
          c.moveTo(12, 20);
          c.quadraticCurveTo(k * 8 - 4, 8, k * 7.0, 2);
          c.stroke();
        }
      });
      draw(4, 14, 14, (c) => mushroom(c, 14, 14, css(0xb8a070)));
    case ThemeId.pantano:
      draw(0, 18, 30, (c) {
        c.fillStyle = css(0x4a5a2a);
        for (var k = 0; k < 3; k++) {
          c.fillRect(3 + k * 6.0, 8 + k * 3.0, 2, 22 - k * 3.0);
        }
        c.fillStyle = css(0x5a3a22);
        c.fillRect(2, 2, 4, 10);
        c.fillRect(14, 8, 4, 9);
      });
      draw(1, 30, 8, (c) {
        c.fillStyle = css(0x5a7a6a, 0.8);
        c.beginPath();
        c.ellipse(15, 6, 15, 3);
        c.fill();
        c.fillStyle = css(0xb8d0c0, 0.6);
        c.fillRect(8, 5, 8, 1);
      });
      draw(2, 20, 16, (c) => mushroom(c, 20, 16, css(0x8a5ab8)));
      draw(3, 26, 14, (c) => tuft(c, css(0x5a6a2a), 26, 14));
      draw(4, 22, 10, (c) => rock(c, 22, 10, css(0x4a5040), css(0x6a8a3a)));
    case ThemeId.gruta:
      draw(0, 16, 22, (c) => _crystal(c, 8, 22, 20, css(0x4ad8e8), css(0xc8f8ff)));
      draw(1, 16, 18, (c) => _crystal(c, 8, 18, 16, css(0x8a5ae8), css(0xe0c8ff)));
      draw(2, 24, 12, (c) => rock(c, 24, 12, css(0x4a4268), css(0x6a6088)));
      draw(3, 22, 10, bone);
      draw(4, 18, 20, (c) => mushroom(c, 18, 20, css(0x4ae8a8)));
    case ThemeId.deserto:
      draw(0, 22, 30, (c) => _cactus(c, 11, 30, 28, css(0x5a8a3a), css(0x7aaa52)));
      draw(1, 24, 12, (c) => rock(c, 24, 12, css(0xb87a48), css(0xd8a070)));
      draw(2, 26, 12, (c) {
        c.fillStyle = css(0xf0e8d8);
        c.beginPath();
        c.circle(8, 6, 6);
        c.fill();
        c.fillStyle = css(0x3a2a1a);
        c.fillRect(5, 5, 2, 2);
        c.fillRect(10, 5, 2, 2);
        c.fillStyle = css(0xf0e8d8);
        c.fillRect(14, 8, 12, 3);
      });
      draw(3, 24, 14, (c) => tuft(c, css(0xa8a050), 24, 14));
      draw(4, 30, 22, (c) {
        c.strokeStyle = css(0x8a6a3a);
        c.lineWidth = 2;
        c.beginPath();
        c.circle(15, 12, 9);
        c.moveTo(6, 12);
        c.lineTo(24, 12);
        c.moveTo(15, 3);
        c.lineTo(15, 21);
        c.stroke();
      });
    case ThemeId.neve:
      draw(0, 18, 26, (c) => _pine(c, 9, 26, 26, css(0x2f5a4a), css(0xffffff)));
      draw(1, 26, 12, (c) => rock(c, 26, 12, css(0xc8daf0), css(0xffffff)));
      draw(2, 14, 20, (c) {
        c.fillStyle = css(0xb8e8ff);
        c.beginPath();
        c.moveTo(1, 20);
        c.lineTo(7, 0);
        c.lineTo(13, 20);
        c.fill();
      });
      draw(3, 18, 22, (c) {
        c.fillStyle = css(0xffffff);
        c.beginPath();
        c.circle(9, 16, 6);
        c.circle(9, 7, 4);
        c.fill();
        c.fillStyle = css(0xf08a2a);
        c.fillRect(11, 7, 4, 2);
      });
      draw(4, 24, 10, (c) => tuft(c, css(0x8aa4b0), 24, 10));
    case ThemeId.vulcao:
      draw(0, 22, 14, (c) {
        rock(c, 22, 14, css(0x2a1a1a), css(0x4a2a2a));
        c.fillStyle = css(0xff6a1a);
        c.fillRect(8, 9, 6, 2);
      });
      draw(1, 26, 10, (c) {
        c.fillShader = c.radial(13, 8, 1, 13, css(0xffd040), css(0xff4010, 0));
        c.fillRect(0, 0, 26, 10);
      });
      draw(2, 22, 10, bone);
      draw(3, 14, 24, (c) {
        c.fillStyle = css(0x1a0c0a);
        c.beginPath();
        c.moveTo(0, 24);
        c.lineTo(7, 0);
        c.lineTo(14, 24);
        c.fill();
        c.fillStyle = css(0xff5a1a);
        c.fillRect(6, 10, 2, 10);
      });
      draw(4, 24, 12, (c) => rock(c, 24, 12, css(0x3a2424), css(0x5a3434)));
  }
}

/// Texturas das partículas de ambiente e a vinheta das cavernas.
void makeParticles() {
  void dot(String key, int r, int color, [bool soft = false]) => _put(key, r * 2, r * 2, (ctx) {
    final rr = r.toDouble();
    if (soft) {
      ctx.fillShader = ctx.radial(rr, rr, 0, rr, css(color), css(color, 0));
    } else {
      ctx.fillStyle = css(color);
    }
    ctx.beginPath();
    ctx.circle(rr, rr, rr);
    ctx.fill();
  });
  dot('p_polen', 2, 0xfff6c0);
  dot('p_vagalume', 6, 0xe8ff7a, true);
  dot('p_poeira', 3, 0xc8b8ff, true);
  dot('p_neve', 3, 0xffffff);
  dot('p_brasa', 4, 0xff8a2a, true);
  _put('p_areia', 6, 2, (ctx) {
    ctx.fillStyle = css(0xfff0c0, 0.8);
    ctx.fillRect(0, 0, 6, 2);
  });
  _put('p_folha', 8, 5, (ctx) {
    ctx.fillStyle = css(0x8ac04a);
    ctx.beginPath();
    ctx.ellipse(4, 2.5, 4, 2.5);
    ctx.fill();
    ctx.fillStyle = css(0x5a8a2a);
    ctx.fillRect(1, 2, 6, 1);
  });
  _put('vinheta', 256, 256, (ctx) {
    ctx.fillShader = ctx.radial(128, 128, 60, 182, const ui.Color(0x00000000), const ui.Color(0xff000000));
    ctx.fillRect(0, 0, 256, 256);
  });
}

/// Gera céu, camadas, chão e enfeites de um tema.
void makeSceneryTheme(ThemeId t) {
  _makeSky(t);
  _makeLayers(t);
  _makeGround(t);
  _makeDecos(t);
}
