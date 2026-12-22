import 'dart:math' as math;
import 'dart:ui' as ui;

import '../core/config.dart';
import '../core/phases.dart';
import '../i18n/i18n.dart';
import 'painter.dart';
import 'textures.dart';

// Acampamentos: cada região tem o próprio jeito de construir, cada lugar tem o próprio marco
// (moinho, cais, forja...) e tudo se mexe um pouco. As texturas só são pintadas ao chegar no lugar.
// Aqui fica só a arte e os dados; quem monta e anima é o mundo (world.dart).

const String _ink = '#1b1420';

enum Wall { reboco, tronco, palha, mina, adobe, gelo, basalto }

enum Roof { telha, musgo, sape, escora, plano, neve, laje }

class VStyle {
  final Wall wall;
  final Roof roof;
  final List<String> w, r, wood, stone, awning;
  final String light, plaque;
  final int smoke;
  final bool stilts;
  const VStyle(
    this.wall,
    this.roof,
    this.w,
    this.r,
    this.wood,
    this.stone,
    this.awning,
    this.light,
    this.plaque,
    this.smoke, [
    this.stilts = false,
  ]);
}

const Map<ThemeId, VStyle> _styles = {
  ThemeId.campos: VStyle(
    Wall.reboco,
    Roof.telha,
    ['#f6e8c8', '#e8d4ac', '#c4aa80'],
    ['#d8604a', '#b8433a', '#86302a'],
    ['#a8703c', '#7f5028', '#55341a'],
    ['#c8c8bc', '#a0a098', '#74747a'],
    ['#d94a3a', '#f4efe0'],
    '#ffe9a3',
    '#f0dfb8',
    0xd8d8d8,
  ),
  ThemeId.floresta: VStyle(
    Wall.tronco,
    Roof.musgo,
    ['#a87a4c', '#855a34', '#5a3c22'],
    ['#6fae52', '#4a8a3e', '#2c5c2c'],
    ['#8a5e34', '#664424', '#402a16'],
    ['#8e9c84', '#6a7a64', '#4a584a'],
    ['#3e7a3a', '#e4d8a8'],
    '#ffd878',
    '#e0cc98',
    0xb8c8b0,
  ),
  ThemeId.pantano: VStyle(
    Wall.palha,
    Roof.sape,
    ['#8c8a58', '#6c6c44', '#4a4c32'],
    ['#a89a56', '#807440', '#574e2c'],
    ['#6a5a3a', '#4c4028', '#30281a'],
    ['#7c8470', '#5a6252', '#3e4438'],
    ['#5a7a4a', '#c4bc84'],
    '#a8f07a',
    '#c8bc88',
    0x9fb08a,
    true,
  ),
  ThemeId.gruta: VStyle(
    Wall.mina,
    Roof.escora,
    ['#74788c', '#565a6e', '#3a3c4e'],
    ['#6a5238', '#4e3a26', '#322416'],
    ['#7a5c3a', '#5a4228', '#382818'],
    ['#7c7e92', '#5a5c70', '#3c3e50'],
    ['#3f4a7a', '#a8b0d0'],
    '#ffc060',
    '#c8c4b0',
    0x7c7c90,
  ),
  ThemeId.deserto: VStyle(
    Wall.adobe,
    Roof.plano,
    ['#f2d8a0', '#dcb878', '#b88f54'],
    ['#e8c88c', '#cca468', '#a07c48'],
    ['#a07a48', '#7a5a30', '#523a1c'],
    ['#e0c490', '#c0a06c', '#927648'],
    ['#2f8a8a', '#f4e8c4'],
    '#ffdc8c',
    '#f4e4bc',
    0xe8d8b8,
  ),
  ThemeId.neve: VStyle(
    Wall.gelo,
    Roof.neve,
    ['#a88a68', '#86684a', '#5c4632'],
    ['#ffffff', '#dfeaf8', '#a8bcd8'],
    ['#8a6a4a', '#664c34', '#443222'],
    ['#c4d4e8', '#94a8c4', '#687c9c'],
    ['#3f6fb0', '#f0f4fa'],
    '#ffcf7a',
    '#eaf0f8',
    0xeef2f8,
  ),
  ThemeId.vulcao: VStyle(
    Wall.basalto,
    Roof.laje,
    ['#544a4c', '#3c3438', '#262024'],
    ['#5a4a48', '#42363a', '#2a2226'],
    ['#5c4030', '#402c22', '#281a14'],
    ['#5e5456', '#443c40', '#2c2628'],
    ['#a83a22', '#d8a860'],
    '#ff8a3a',
    '#c8a884',
    0x6a6064,
  ),
};

VStyle villageStyle(int phase) => _styles[phaseTheme(phase)]!;

/// Cor de destaque de cada lugar: bandeiras e detalhes, para dois vizinhos não ficarem iguais.
const List<String> _accent = [
  '#d94a3a',
  '#3f8fd0',
  '#d860a8',
  '#4aa84a',
  '#2f9a78',
  '#b0d040',
  '#a0a040',
  '#7a9a30',
  '#4a70a0',
  '#7a6ad0',
  '#c88a3a',
  '#60d0e8',
  '#e8a030',
  '#d8c050',
  '#30b0a0',
  '#6090e0',
  '#a0c8e8',
  '#4a60c0',
  '#c8603a',
  '#ff7a2a',
  '#ffb020',
];

/// '#rgb', '#rgba', '#rrggbb' ou '#rrggbbaa' (como o canvas aceita).
int hexColor(String s) {
  var h = s.substring(1);
  if (h.length == 3 || h.length == 4) h = h.split('').map((c) => '$c$c').join();
  if (h.length == 6) h = '${h}ff';
  final v = int.parse(h, radix: 16);
  return ((v & 0xff) << 24) | (v >> 8);
}

int hexRgb(String s) => hexColor(s) & 0xffffff;

class C {
  final ui.Canvas c;
  final ui.Paint _p = ui.Paint()..isAntiAlias = false;
  C(this.c);
  void box(num x, num y, num w, num h, String color) {
    final rw = w.round(), rh = h.round();
    if (rw <= 0 || rh <= 0) return;
    _p.color = ui.Color(hexColor(color));
    c.drawRect(ui.Rect.fromLTWH(x.round().toDouble(), y.round().toDouble(), rw.toDouble(), rh.toDouble()), _p);
  }

  /// Caixa com contorno de 2 pixels.
  void framed(num x, num y, num w, num h, String fill) {
    box(x, y, w, h, _ink);
    box(x + 2, y + 2, w - 4, h - 4, fill);
  }
}

/// Número pseudoaleatório fixo: a textura sai igual sempre.
double noise(num a, num b) {
  final v = math.sin(a * 12.9898 + b * 78.233) * 43758.5453;
  return v - v.floorToDouble();
}

void _paint(String key, int w, int h, void Function(C c) draw) {
  if (Tex.has(key)) return;
  Tex.put(key, paintImage(w, h, (canvas) => draw(C(canvas))));
}

// ---------- partes das construções ----------

void _drawWall(C c, VStyle s, num x, num y, num w, num h) {
  c.box(x, y, w, h, _ink);
  final ix = x + 2, iy = y + 2, iw = w - 4, ih = h - 2;
  c.box(ix, iy, iw, ih, s.w[1]);
  switch (s.wall) {
    case Wall.reboco:
      for (var i = 0; i < 26; i++) {
        final px = ix + noise(i, w) * (iw - 8);
        final py = iy + noise(i, h) * (ih - 4);
        c.box(px, py, 7, 3, s.w[2]);
        c.box(px, py, 7, 1, s.w[0]);
      }
      c.box(ix, iy, iw, 4, s.wood[1]);
      for (var bx = ix; bx < ix + iw; bx += 34) {
        c.box(bx, iy, 4, ih, s.wood[1]);
      }
      c.box(ix + iw - 4, iy, 4, ih, s.wood[1]);
      c.box(ix, iy + ih - 10, iw, 10, s.stone[1]);
      for (var bx = ix; bx < ix + iw; bx += 9) {
        c.box(bx, iy + ih - 10, 1, 10, s.stone[2]);
      }
    case Wall.tronco:
      for (var ly = iy; ly < iy + ih; ly += 11) {
        c.box(ix, ly, iw, 3, s.w[0]);
        c.box(ix, ly + 8, iw, 3, s.w[2]);
        for (var k = 0; k < 4; k++) {
          c.box(ix + noise(ly, k) * (iw - 12), ly + 5, 10, 1, s.w[2]);
        }
      }
      for (final ex in [ix - 2, ix + iw - 5]) {
        for (var ly = iy; ly < iy + ih; ly += 11) {
          c.box(ex, ly + 1, 7, 9, s.wood[0]);
          c.box(ex + 2, ly + 3, 3, 5, s.wood[2]);
        }
      }
    case Wall.palha:
      for (var bx = ix; bx < ix + iw; bx += 5) {
        c.box(bx, iy, 2, ih, s.w[0]);
        c.box(bx + 4, iy, 1, ih, s.w[2]);
      }
      for (var ly = iy + 16; ly < iy + ih; ly += 22) {
        c.box(ix, ly, iw, 3, s.wood[1]);
      }
    case Wall.gelo:
      for (var bx = ix; bx < ix + iw; bx += 12) {
        c.box(bx, iy, 2, ih, s.w[2]);
        c.box(bx + 2, iy, 2, ih, s.w[0]);
      }
      c.box(ix, iy + ih - 14, iw, 14, s.stone[1]);
      for (var bx = ix; bx < ix + iw; bx += 11) {
        c.box(bx, iy + ih - 14, 1, 14, s.stone[2]);
      }
      c.box(ix, iy + ih - 15, iw, 3, '#ffffff');
    case Wall.mina:
    case Wall.basalto:
      var row = 0;
      for (var ly = iy; ly < iy + ih; ly += 12, row++) {
        for (var bx = ix - (row % 2) * 10; bx < ix + iw; bx += 20) {
          final n = noise(bx, ly);
          final tone = n > 0.6
              ? s.w[0]
              : n > 0.25
              ? s.w[1]
              : s.w[2];
          final left = math.max(ix, bx);
          c.box(left, ly, math.min(19, ix + iw - left), 11, tone);
          c.box(left, ly + 10, math.min(19, ix + iw - left), 1, _ink);
        }
      }
      if (s.wall == Wall.basalto) {
        for (var i = 0; i < 5; i++) {
          var px = ix + 10 + noise(i, 3) * (iw - 20);
          var py = iy + 8;
          for (var k = 0; k < 7; k++) {
            c.box(px, py, 2, 6, k % 2 == 1 ? '#ff7a2a' : '#ffc040');
            px += noise(i, k) > 0.5 ? 2 : -2;
            py += 6;
          }
        }
      }
    case Wall.adobe:
      for (var i = 0; i < 36; i++) {
        final px = ix + noise(i, 9) * (iw - 8);
        final py = iy + noise(i, 4) * (ih - 4);
        c.box(px, py, 3 + noise(i, 1) * 8, 2, noise(i, 2) > 0.5 ? s.w[0] : s.w[2]);
      }
      c.box(ix, iy + ih - 6, iw, 6, s.w[2]);
  }
}

/// Telhado de duas águas, pintado linha a linha: `x` e `w` são a base.
void _drawGable(C c, VStyle s, num x, num baseY, num w, num topY) {
  final h = baseY - topY;
  for (var i = 0; i <= h; i++) {
    final half = ((w / 2) * i) / h;
    final y = topY + i;
    c.box(x + w / 2 - half - 2, y, half * 2 + 4, 1, _ink);
    if (i < 2) continue;
    final inner = half - 1;
    final band = i ~/ 7;
    final tone = i % 7 == 0
        ? s.r[2]
        : band % 2 == 1
        ? s.r[1]
        : s.r[0];
    c.box(x + w / 2 - inner, y, inner * 2, 1, tone);
    if (i % 7 > 2) {
      for (var k = (band % 2) * 6; k < inner * 2; k += 12) {
        c.box(x + w / 2 - inner + k, y, 1, 1, s.r[2]);
      }
    }
    c.box(
      x + w / 2,
      y,
      inner,
      1,
      tone == s.r[0]
          ? s.r[1]
          : tone == s.r[1]
          ? s.r[2]
          : _ink,
    );
  }
  c.box(x - 2, baseY, w + 4, 4, s.r[2]);
  c.box(x - 2, baseY + 3, w + 4, 2, _ink);
  if (s.roof == Roof.musgo) {
    for (var i = 0; i < 24; i++) {
      final t = noise(i, 7);
      final yy = topY + 6 + t * (h - 8);
      final half = ((w / 2) * (yy - topY)) / h;
      c.box(x + w / 2 - half + noise(i, 8) * half * 2, yy, 6, 3, noise(i, 5) > 0.5 ? '#8ccc62' : '#3a7a34');
    }
  }
  if (s.roof == Roof.sape) {
    for (var i = 0; i < 40; i++) {
      c.box(x + noise(i, 2) * w * 0.9 + w * 0.05, baseY - 2 + noise(i, 3) * 6, 1, 6, s.r[2]);
    }
  }
  if (s.roof == Roof.neve) {
    for (var bx = x + 4; bx < x + w - 4; bx += 11) {
      c.box(bx, baseY + 5, 2, 3 + noise(bx, 1) * 7, '#bfe4ff');
    }
  }
}

void _chimney(C c, VStyle s, num x, num y, num h) {
  c.framed(x, y, 20, h, s.stone[1]);
  for (var ly = y + 6; ly < y + h; ly += 7) {
    c.box(x + 2, ly, 16, 1, s.stone[2]);
  }
  c.box(x - 2, y, 24, 5, _ink);
  c.box(x, y + 1, 20, 3, s.stone[0]);
}

void _door(C c, VStyle s, num x, num y, num w, num h) {
  c.box(x - 3, y - 3, w + 6, h + 3, _ink);
  c.box(x - 1, y - 1, w + 2, h + 1, s.wood[0]);
  c.box(x + 1, y + 1, w - 2, h - 1, s.wood[1]);
  for (var bx = x + 1; bx < x + w - 2; bx += 6) {
    c.box(bx + 5, y + 1, 1, h - 1, s.wood[2]);
  }
  c.box(x + 1, y + h / 3, w - 2, 2, s.wood[2]);
  c.box(x + 1, y + (2 * h) / 3, w - 2, 2, s.wood[2]);
  c.box(x + w - 6, y + h / 2, 3, 3, '#ffd34d');
}

void _windowLit(C c, VStyle s, num x, num y, num w, num h, [String? flowers]) {
  c.box(x - 2, y - 2, w + 4, h + 4, _ink);
  c.box(x, y, w, h, s.light);
  c.box(x, y + h - 5, w, 5, '#00000030');
  c.box(x + w / 2 - 1, y, 2, h, s.wood[2]);
  c.box(x, y + h / 2 - 1, w, 2, s.wood[2]);
  c.box(x + 2, y + 2, 3, 2, '#ffffffa0');
  if (flowers == null) return;
  c.box(x - 4, y + h + 2, w + 8, 5, s.wood[1]);
  for (var fx = x - 3; fx < x + w + 3; fx += 4) {
    c.box(fx, y + h, 2, 2, '#3f8f3f');
    c.box(fx, y + h - 2, 2, 2, flowers);
  }
}

void _plaque(C c, VStyle s, num x, num y, num w, num h) {
  c.framed(x, y, w, h, s.plaque);
  c.box(x + 2, y + h - 4, w - 4, 2, '#00000022');
  for (final p in [
    [x + 3, y + 3],
    [x + w - 5, y + 3],
  ]) {
    c.box(p[0], p[1], 2, 2, s.wood[2]);
  }
}

void _stilts(C c, VStyle s, num x, num y, num w, num h) {
  for (final px in [x + 6, x + w / 2 - 4, x + w - 14]) {
    c.framed(px, y, 8, h, s.wood[1]);
    c.box(px + 2, y + 6, 4, 2, s.wood[2]);
  }
  c.box(x + 6, y + 8, w - 12, 3, s.wood[2]);
}

// ---------- construções ----------

void _paintHouse(String key, VStyle s, String accent) {
  _paint(key, 150, 170, (c) {
    final floor = s.stilts ? 134 : 170;
    if (s.stilts) _stilts(c, s, 14, floor, 122, 170 - floor);
    if (s.roof != Roof.plano) _chimney(c, s, 104, 16, 50);
    _drawWall(c, s, 14, 62, 122, floor - 62);
    if (s.roof == Roof.plano) {
      c.box(40, 30, 70, 34, _ink);
      for (var i = 0; i < 30; i++) {
        final half = math.sqrt(900 - math.pow(30 - i, 2));
        c.box(75 - half, 34 + i, half * 2, 1, i < 8 ? s.w[0] : s.w[1]);
      }
      c.box(8, 54, 134, 10, _ink);
      c.box(10, 56, 130, 6, s.r[0]);
      for (var bx = 10; bx < 138; bx += 14) {
        c.box(bx, 50, 8, 6, s.r[1]);
      }
    } else if (s.roof == Roof.escora) {
      c.framed(4, 44, 142, 22, s.wood[1]);
      for (var bx = 8; bx < 140; bx += 16) {
        c.box(bx, 46, 2, 18, s.wood[2]);
      }
      c.framed(6, 60, 12, floor - 60, s.wood[0]);
      c.framed(132, 60, 12, floor - 60, s.wood[0]);
    } else if (s.roof == Roof.laje) {
      for (var i = 0; i < 4; i++) {
        c.framed(6 + i * 6, 48 - i * 10, 138 - i * 12, 14, i % 2 == 1 ? s.r[0] : s.r[1]);
      }
    } else {
      _drawGable(c, s, 2, 64, 146, 8);
    }
    _door(c, s, 60, floor - 50, 30, 50);
    final flower = s.wall == Wall.reboco || s.wall == Wall.tronco ? accent : null;
    _windowLit(c, s, 26, floor - 58, 22, 24, flower);
    _windowLit(c, s, 102, floor - 58, 22, 24, flower);
  });
}

void _paintBank(String key, VStyle s) {
  _paint(key, 240, 190, (c) {
    _drawWall(c, s, 18, 64, 204, 112);
    if (s.roof == Roof.plano || s.roof == Roof.laje || s.roof == Roof.escora) {
      c.framed(4, 44, 232, 22, s.r[1]);
      c.box(6, 46, 228, 4, s.r[0]);
      for (var bx = 12; bx < 228; bx += 18) {
        c.box(bx, 36, 10, 9, s.r[s.roof == Roof.plano ? 1 : 2]);
      }
    } else {
      _drawGable(c, s, 4, 64, 232, 6);
    }
    c.box(104, 22, 32, 32, _ink);
    c.box(106, 24, 28, 28, '#8a5a00');
    c.box(109, 27, 22, 22, '#ffd34d');
    c.box(112, 30, 6, 16, '#fff4c0');
    c.box(124, 38, 4, 8, '#c8901a');
    _plaque(c, s, 58, 72, 124, 19);
    final col = s.wall == Wall.mina || s.wall == Wall.tronco || s.wall == Wall.palha ? s.wood : s.stone;
    for (final cx in [34, 76, 164, 206]) {
      c.box(cx - 13, 66, 26, 6, _ink);
      c.box(cx - 11, 67, 22, 4, col[0]);
      if (cx == 76 || cx == 164) continue;
      c.framed(cx - 10, 72, 20, 104, col[1]);
      c.box(cx - 7, 74, 4, 100, col[0]);
      c.box(cx + 3, 74, 4, 100, col[2]);
    }
    for (final cx in [76, 164]) {
      c.framed(cx - 10, 94, 20, 82, col[1]);
      c.box(cx - 7, 96, 4, 78, col[0]);
      c.box(cx + 3, 96, 4, 78, col[2]);
    }
    _door(c, s, 96, 106, 48, 70);
    c.box(118, 106, 4, 70, s.wood[2]);
    c.framed(4, 176, 232, 14, s.stone[1]);
    c.box(6, 178, 228, 3, s.stone[0]);
    c.box(6, 184, 228, 1, s.stone[2]);
  });
}

void _paintButcher(String key, VStyle s) {
  _paint(key, 200, 160, (c) {
    if (s.roof != Roof.plano) _chimney(c, s, 154, 0, 28);
    _drawWall(c, s, 10, 26, 180, 134);
    c.framed(0, 16, 200, 14, s.r[1]);
    c.box(2, 18, 196, 3, s.r[0]);
    if (s.roof == Roof.neve) c.box(0, 10, 200, 8, '#ffffff');
    if (s.roof == Roof.musgo) {
      for (var i = 0; i < 18; i++) {
        c.box(noise(i, 6) * 190, 13, 8, 4, '#6fae52');
      }
    }
    _plaque(c, s, 50, 34, 100, 24);
    c.box(22, 94, 156, 38, '#20140c');
    c.box(22, 94, 156, 6, '#0006');
    for (final hx in [38, 66, 124, 152]) {
      c.box(hx, 94, 2, 9, '#c8c8d0');
      c.box(hx - 7, 103, 16, 20, _ink);
      c.box(hx - 5, 105, 12, 16, '#a8463a');
      c.box(hx - 3, 107, 5, 6, '#d8705a');
      c.box(hx - 1, 101, 4, 3, '#f4efe0');
    }
    c.framed(14, 128, 172, 32, s.wood[1]);
    c.box(16, 130, 168, 7, s.wood[0]);
    for (var bx = 22; bx < 182; bx += 20) {
      c.box(bx, 137, 2, 21, s.wood[2]);
    }
    c.box(88, 124, 26, 5, s.wood[2]);
    c.box(96, 118, 10, 7, '#c8ccd8');
    c.box(104, 120, 5, 2, s.wood[0]);
  });
}

/// Barraca do mercador; o toldo é outra imagem, para balançar.
void _paintMarket(String key, VStyle s) {
  _paint(key, 160, 110, (c) {
    for (final px in [6, 146]) {
      c.framed(px, 26, 8, 84, s.wood[1]);
    }
    c.box(14, 40, 132, 40, '#0005');
    c.box(22, 52, 116, 3, s.wood[2]);
    for (var i = 0; i < 8; i++) {
      final fx = 28 + i * 14;
      final color = ['#d94a3a', '#3f7fe0', '#ffd34d', '#4aa84a'][i % 4];
      c.box(fx, 41, 7, 11, _ink);
      c.box(fx + 1, 45, 5, 6, color);
      c.box(fx + 2, 41, 3, 3, s.wood[0]);
    }
    c.framed(0, 76, 160, 34, s.wood[1]);
    c.box(2, 78, 156, 6, s.wood[0]);
    for (var bx = 18; bx < 156; bx += 18) {
      c.box(bx, 84, 2, 24, s.wood[2]);
    }
    c.framed(16, 62, 22, 16, s.wood[0]);
    c.box(18, 69, 18, 2, s.wood[2]);
    c.framed(118, 66, 26, 12, '#c8b080');
    c.box(122, 62, 18, 6, '#d8c090');
    for (var i = 0; i < 5; i++) {
      c.box(50 + i * 12, 70, 8, 8, ['#d94a3a', '#ffd34d'][i % 2]);
    }
  });
  _paint('${key}_toldo', 168, 34, (c) {
    for (var i = 0; i < 8; i++) {
      final color = s.awning[i % 2];
      c.box(4 + i * 20, 2, 20, 22, color);
      c.box(4 + i * 20, 2, 20, 3, '#ffffff40');
      c.box(4 + i * 20, 18, 20, 6, '#00000024');
      for (var k = 0; k < 8; k++) {
        c.box(4 + i * 20 + k, 24 + k / 1.5, 20 - k * 2, 1, color);
      }
    }
    c.box(2, 0, 164, 3, _ink);
  });
}

void _paintBoard(String key, VStyle s, String accent) {
  _paint(key, 96, 100, (c) {
    for (final px in [8, 80]) {
      c.framed(px, 10, 8, 90, s.wood[1]);
    }
    c.framed(0, 6, 96, 64, s.wood[0]);
    for (var y = 20; y < 68; y += 13) {
      c.box(2, y, 92, 1, s.wood[2]);
    }
    _plaque(c, s, 16, 2, 64, 16);
    const papers = [
      [10, 24, '#f4ecd8'],
      [34, 26, '#fff4c0'],
      [58, 22, '#f4ecd8'],
      [20, 46, '#e8dcc0'],
      [50, 48, '#fff4c0'],
    ];
    for (final p in papers) {
      final px = p[0] as int, py = p[1] as int, color = p[2] as String;
      c.box(px + 1, py + 1, 22, 18, '#0005');
      c.box(px, py, 22, 18, color);
      c.box(px + 3, py + 5, 15, 2, '#a89878');
      c.box(px + 3, py + 10, 11, 2, '#a89878');
      c.box(px + 10, py - 1, 3, 3, accent);
    }
    if (s.roof == Roof.neve) c.box(0, 0, 96, 6, '#ffffff');
  });
}

void _paintLamp(String key, VStyle s) {
  _paint(key, 28, 96, (c) {
    c.box(11, 22, 6, 72, _ink);
    c.box(12, 22, 2, 72, s.wood[0]);
    c.box(6, 90, 16, 6, _ink);
    c.box(7, 20, 14, 3, _ink);
    c.box(6, 2, 16, 18, _ink);
    c.box(8, 5, 12, 13, s.light);
    c.box(13, 5, 2, 13, s.wood[2]);
    c.box(4, 0, 20, 4, _ink);
  });
}

void _paintFence(String key, VStyle s) {
  _paint(key, 96, 36, (c) {
    for (var x = 2; x < 96; x += 16) {
      c.framed(x, 2, 10, 34, s.wood[0]);
      c.box(x + 6, 4, 2, 32, s.wood[1]);
    }
    for (final y in [12, 24]) {
      c.box(0, y, 96, 6, _ink);
      c.box(0, y + 1, 96, 4, s.wood[1]);
    }
    if (s.roof == Roof.neve) {
      for (var x = 2; x < 96; x += 16) {
        c.box(x, 0, 10, 4, '#ffffff');
      }
    }
  });
}

/// Bandeirinha em dois quadros, para tremular.
void _paintFlag(String key, String accent) {
  for (final f in [0, 1]) {
    _paint('${key}_$f', 34, 22, (c) {
      for (var x = 0; x < 32; x++) {
        final dy = (math.sin((x + f * 8) / 4) * 2).round();
        final h = 16 - x / 3;
        c.box(x + 1, 3 + dy, 1, h + 2, _ink);
        c.box(x + 1, 4 + dy, 1, h, accent);
        c.box(x + 1, 4 + dy, 1, 2, '#ffffff50');
      }
    });
  }
}

/// Faixa de calçamento que corre pelo chão do acampamento.
void _paintPath(String key, VStyle s) {
  _paint(key, 64, 7, (c) {
    for (var x = 0; x < 64; x += 8) {
      final top = noise(x, 1) > 0.5 ? 1 : 0;
      c.box(x, top, 7, 6 - top, noise(x, 2) > 0.5 ? s.stone[0] : s.stone[1]);
      c.box(x, 6, 7, 1, s.stone[2]);
    }
  });
}

// ---------- marcos: o que torna cada lugar único ----------

enum AnimKind { smoke, embers, bubbles, sparks, steam, glow, spin, sway, ripple }

class VAnim {
  final AnimKind kind;
  final double x, y;
  final int color;
  final double size;
  final String texture;
  final double originY;
  final double w;
  const VAnim(this.kind, this.x, this.y, {this.color = 0xffffff, this.size = 0, this.texture = '', this.originY = 0.5, this.w = 0});
}

class Landmark {
  final int w, h;
  final void Function(C c, VStyle s, String accent) draw;
  final List<VAnim> anims;
  final void Function(VStyle s, String accent)? parts;
  const Landmark(this.w, this.h, this.draw, [this.anims = const [], this.parts]);
}

void _tree(C c, num x, num base, num trunkH, num crown, List<String> colors, List<String> wood) {
  c.framed(x - 7, base - trunkH, 14, trunkH, wood[1]);
  c.box(x - 4, base - trunkH + 2, 3, trunkH - 2, wood[0]);
  for (var pass = 0; pass < 2; pass++) {
    for (var i = 0; i < 9; i++) {
      final a = (i / 9) * math.pi * 2;
      final r = crown * (0.45 + noise(i, x) * 0.2);
      final px = x + math.cos(a) * r;
      final py = base - trunkH + math.sin(a) * r * 0.75;
      final size = crown * 0.75;
      if (pass == 0) {
        c.box(px - size / 2 - 2, py - size / 2 - 2, size + 4, size + 4, _ink);
      } else {
        c.box(px - size / 2, py - size / 2, size, size, py < base - trunkH ? colors[0] : colors[1]);
        c.box(px, py + size / 4, size / 2, size / 4, colors[2]);
      }
    }
  }
}

void _palmLeaf(String key) => _paint(key, 80, 40, (c) {
  for (var i = 0; i < 6; i++) {
    final dir = i % 2 == 1 ? 1 : -1;
    for (var t = 0; t < 34; t += 2) {
      final x = 40 + dir * t;
      final y = 12 - (i % 3) * 3 + (t * t) / 42 - t * 0.2;
      c.box(x, y, 3, 4, t % 8 < 4 ? '#3f9a4a' : '#2c7238');
    }
  }
});

void _cone(C c, num x, num h, num w, num bottom, VStyle s) {
  for (var i = 0; i < h; i++) {
    final half = ((w / 2) * (i + 2)) / h;
    c.box(x + w / 2 - half - 1, bottom - h + i, half * 2 + 2, 1, _ink);
    c.box(x + w / 2 - half, bottom - h + i, half * 2, 1, i % 11 < 2 ? s.stone[2] : s.stone[1]);
    c.box(x + w / 2 - half, bottom - h + i, math.max(1, half / 2), 1, s.stone[0]);
  }
}

final List<Landmark> landmarks = [
  // 1. Campos Verdes: espantalho, fardos de feno
  Landmark(170, 96, (c, s, a) {
    c.framed(40, 20, 6, 76, s.wood[1]);
    c.framed(20, 34, 46, 5, s.wood[1]);
    c.framed(32, 30, 22, 24, '#b05a3a');
    c.box(34, 42, 18, 4, a);
    c.framed(34, 12, 18, 18, '#e8d4a0');
    c.box(26, 8, 34, 5, '#6a4828');
    c.box(34, 0, 18, 9, '#6a4828');
    c.box(38, 18, 3, 3, _ink);
    c.box(45, 18, 3, 3, _ink);
    for (final p in [
      [90, 70],
      [118, 70],
      [104, 48],
    ]) {
      final hx = p[0], hy = p[1];
      c.framed(hx, hy, 30, 26, '#e0c060');
      for (var i = 0; i < 12; i++) {
        c.box(hx + 3 + noise(i, hx) * 22, hy + 3 + noise(i, hy) * 18, 3, 1, '#b89838');
      }
    }
  }),
  // 2. Colinas do Vento: moinho (as pás giram)
  Landmark(
    110,
    150,
    (c, s, a) {
      for (var y = 34; y < 150; y++) {
        final half = 20 + ((y - 34) / 116) * 22;
        c.box(55 - half - 2, y, half * 2 + 4, 1, _ink);
        c.box(55 - half, y, half * 2, 1, y % 14 < 2 ? s.w[2] : s.w[1]);
        c.box(55 - half, y, 5, 1, s.w[0]);
      }
      _drawGable(c, s, 27, 40, 56, 14);
      _door(c, s, 44, 116, 22, 34);
      _windowLit(c, s, 47, 66, 16, 18);
    },
    const [VAnim(AnimKind.spin, 55, 44, texture: 'v_pas')],
    (s, a) {
      _paint('v_pas', 112, 112, (c) {
        for (var k = 0; k < 4; k++) {
          final dx = [0, 1, 0, -1][k];
          final dy = [-1, 0, 1, 0][k];
          for (var t = 4; t < 54; t++) {
            c.box(55 + dx * t, 55 + dy * t, 3, 3, s.wood[2]);
          }
          for (var t = 18; t < 54; t += 5) {
            c.box(55 + dx * t + (dy != 0 ? 3 : 0), 55 + dy * t + (dx != 0 ? 3 : 0), dy != 0 ? 12 : 4, dx != 0 ? 12 : 4, '#f4ecd8');
          }
        }
        c.box(52, 52, 9, 9, s.wood[1]);
      });
    },
  ),
  // 3. Vale das Flores: fonte entre canteiros
  Landmark(170, 74, (c, s, a) {
    c.framed(50, 50, 70, 24, s.stone[1]);
    c.box(54, 52, 62, 6, '#5ab0e8');
    c.framed(78, 26, 14, 26, s.stone[0]);
    c.framed(68, 22, 34, 6, s.stone[1]);
    for (final bx in [0, 124]) {
      c.framed(bx, 60, 46, 14, s.wood[1]);
      for (var i = 0; i < 11; i++) {
        final fx = bx + 3 + i * 4;
        final fy = 46 + noise(i, bx) * 8;
        c.box(fx + 1, fy, 1, 62 - fy, '#3f8f3f');
        c.box(fx, fy - 2, 3, 3, ['#ffffff', a, '#ffd34d', '#ff8ab0'][i % 4]);
      }
    }
  }, const [VAnim(AnimKind.bubbles, 85, 20), VAnim(AnimKind.ripple, 85, 54, w: 54)]),
  // 4. Bosque Sereno: casa na árvore
  Landmark(150, 170, (c, s, a) {
    _tree(c, 75, 170, 112, 66, ['#6fae52', '#4a8a3e', '#2c5c2c'], s.wood);
    c.framed(44, 62, 62, 40, s.w[1]);
    _drawGable(c, s, 38, 64, 74, 38);
    _windowLit(c, s, 66, 72, 18, 18);
    c.framed(34, 98, 82, 7, s.wood[0]);
    for (var y = 106; y < 168; y += 9) {
      c.framed(104, y, 18, 4, s.wood[0]);
    }
  }, const [VAnim(AnimKind.glow, 75, 81, color: 0xffd878, size: 42)]),
  // 5. Floresta Úmida: cogumelos gigantes que brilham
  Landmark(150, 120, (c, s, a) {
    for (final m in [
      [40, 70, 34, '#c04a68'],
      [100, 104, 44, '#3f8aa0'],
      [130, 36, 20, '#c04a68'],
    ]) {
      final x = m[0] as int, stem = m[1] as int, cap = m[2] as int, color = m[3] as String;
      c.framed(x - 7, 120 - stem, 14, stem, '#e8dcc0');
      final top = 120 - stem - cap / 1.6;
      for (var i = 0; i < cap / 1.6; i++) {
        final half = cap * math.sqrt(math.max(0, 1 - math.pow((cap / 1.6 - i) / (cap / 1.6), 2)));
        c.box(x - half - 2, top + i, half * 2 + 4, 1, _ink);
        c.box(x - half, top + i, half * 2, 1, color);
      }
      c.box(x - cap, 120 - stem - 1, cap * 2, 3, '#e8dcc0');
      for (var i = 0; i < 6; i++) {
        c.box(x - cap * 0.7 + noise(i, x) * cap * 1.3, top + 4 + noise(i, cap) * cap * 0.35, 5, 4, '#fff4d8');
      }
    }
  }, const [VAnim(AnimKind.glow, 100, 22, color: 0x60e0e8, size: 70), VAnim(AnimKind.glow, 40, 40, color: 0xff80a0, size: 54)]),
  // 6. Coração da Mata: árvore anciã com lanternas
  Landmark(
    170,
    170,
    (c, s, a) {
      _tree(c, 85, 170, 96, 78, ['#3f8a4a', '#2c6a3a', '#1c4a2c'], s.wood);
      c.framed(72, 140, 26, 30, '#2a1c10');
      for (final p in [
        [40, 96],
        [130, 92],
        [86, 112],
      ]) {
        c.box(p[0], p[1] - 12, 1, 12, _ink);
        c.framed(p[0] - 5, p[1], 11, 13, '#ffd878');
      }
      for (var i = 0; i < 5; i++) {
        c.box(60 + i * 12, 158 + (i % 2) * 4, 8, 12, '#553a20');
      }
    },
    const [
      VAnim(AnimKind.glow, 40, 102, color: 0xffd878, size: 30),
      VAnim(AnimKind.glow, 130, 98, color: 0xffd878, size: 30),
      VAnim(AnimKind.glow, 86, 118, color: 0xffd878, size: 30),
    ],
  ),
  // 7. Brejo Nebuloso: torre de vigia sobre palafitas
  Landmark(110, 170, (c, s, a) {
    _stilts(c, s, 10, 66, 90, 104);
    c.framed(16, 28, 78, 42, s.w[1]);
    for (var bx = 18; bx < 92; bx += 5) {
      c.box(bx, 30, 2, 38, s.w[0]);
    }
    _drawGable(c, s, 8, 30, 94, 2);
    _windowLit(c, s, 44, 40, 22, 18);
    for (var y = 74; y < 166; y += 11) {
      c.framed(84, y, 18, 4, s.wood[0]);
    }
  }, const [VAnim(AnimKind.glow, 55, 49, color: 0xa8f07a, size: 56)]),
  // 8. Pântano Podre: caldeirão da bruxa
  Landmark(120, 74, (c, s, a) {
    for (final p in [
      [8, 36],
      [112, 28],
      [26, 20],
    ]) {
      c.framed(p[0], 74 - p[1], 6, p[1], s.wood[1]);
    }
    c.box(34, 30, 52, 6, _ink);
    for (var i = 0; i < 34; i++) {
      final half = 26 * math.sqrt(1 - math.pow(i / 36, 2));
      c.box(60 - half - 2, 34 + i, half * 2 + 4, 1, _ink);
      c.box(60 - half, 34 + i, half * 2, 1, i < 12 ? '#3a3e48' : '#22252e');
    }
    c.box(36, 32, 48, 7, '#7ae05a');
    c.box(42, 32, 12, 2, '#c8ff90');
    c.framed(36, 66, 10, 8, '#c84a2a');
    c.framed(74, 66, 10, 8, '#c84a2a');
  }, const [VAnim(AnimKind.bubbles, 60, 30), VAnim(AnimKind.glow, 60, 40, color: 0x7ae05a, size: 60)]),
  // 9. Lagoa Escura: cais com barquinho
  Landmark(190, 60, (c, s, a) {
    c.box(40, 42, 150, 18, '#1a3a58');
    c.box(40, 42, 150, 2, '#3a6a90');
    c.framed(0, 30, 110, 8, s.wood[0]);
    for (final x in [14, 50, 92]) {
      c.framed(x, 34, 8, 26, s.wood[1]);
    }
    for (var i = 0; i < 12; i++) {
      final half = 26 - (i - 6).abs();
      c.box(150 - half - 2, 26 + i, half * 2 + 4, 1, _ink);
    }
    c.framed(118, 28, 64, 12, s.wood[0]);
    c.box(150, 8, 2, 20, s.wood[2]);
    c.framed(152, 10, 20, 14, '#e8dcc0');
  }, const [VAnim(AnimKind.ripple, 115, 50, w: 140)]),
  // 10. Gruta Sombria: fogueira entre estalagmites
  Landmark(150, 90, (c, s, a) {
    for (final p in [
      [6, 86, 28],
      [116, 68, 28],
      [36, 40, 18],
      [94, 34, 18],
    ]) {
      _cone(c, p[0], p[1], p[2], 90, s);
    }
    c.framed(58, 80, 36, 8, s.wood[1]);
    c.framed(62, 74, 28, 7, s.wood[0]);
    c.box(66, 56, 20, 20, '#ff7a2a');
    c.box(70, 46, 12, 12, '#ffb040');
    c.box(73, 64, 6, 10, '#fff0a0');
  }, const [VAnim(AnimKind.embers, 76, 50), VAnim(AnimKind.glow, 76, 62, color: 0xff8a3a, size: 100)]),
  // 11. Minas Abandonadas: carrinho nos trilhos e guindaste
  Landmark(190, 130, (c, s, a) {
    c.framed(130, 6, 10, 124, s.wood[1]);
    c.framed(86, 6, 96, 9, s.wood[0]);
    c.box(98, 15, 1, 56, _ink);
    c.framed(90, 70, 18, 14, s.stone[1]);
    c.box(0, 122, 190, 3, '#6a6e7a');
    for (var x = 2; x < 190; x += 14) {
      c.box(x, 125, 7, 5, s.wood[2]);
    }
    c.framed(16, 84, 66, 32, s.wood[1]);
    for (var x = 20; x < 78; x += 13) {
      c.box(x, 86, 2, 28, s.wood[2]);
    }
    for (var i = 0; i < 12; i++) {
      c.box(20 + noise(i, 1) * 50, 78 + noise(i, 2) * 8, 9, 7, noise(i, 3) > 0.7 ? '#ffd34d' : s.stone[1]);
    }
    for (final x in [26, 62]) {
      c.box(x - 2, 112, 14, 11, _ink);
      c.box(x + 2, 116, 6, 4, '#6a6e7a');
    }
  }, const [VAnim(AnimKind.glow, 50, 84, color: 0xffd34d, size: 40)]),
  // 12. Abismo de Cristal: cristais que pulsam
  Landmark(
    150,
    120,
    (c, s, a) {
      for (final p in [
        [34, 108, 26, a],
        [80, 78, 22, '#a8e8ff'],
        [118, 118, 28, a],
        [8, 54, 16, '#a8e8ff'],
      ]) {
        final x = p[0] as int, h = p[1] as int, w = p[2] as int, tone = p[3] as String;
        for (var i = 0; i < h; i++) {
          final half = i < h * 0.3 ? (w / 2) * (i / (h * 0.3)) : w / 2;
          c.box(x - half - 2, 120 - h + i, half * 2 + 4, 1, _ink);
          c.box(x - half, 120 - h + i, half, 1, tone);
          c.box(x, 120 - h + i, half, 1, '#3a6aa0');
        }
        c.box(x - w / 4, 120 - h + h * 0.3, 3, h * 0.4, '#ffffff');
      }
    },
    const [
      VAnim(AnimKind.glow, 34, 40, color: 0x60d0e8, size: 90),
      VAnim(AnimKind.glow, 118, 30, color: 0x60d0e8, size: 100),
      VAnim(AnimKind.glow, 80, 80, color: 0xa8e8ff, size: 60),
    ],
  ),
  // 13. Dunas Douradas: tenda de caravana com camelo
  Landmark(200, 94, (c, s, a) {
    for (var i = 0; i < 74; i++) {
      final half = 8 + i * 0.8;
      c.box(56 - half - 2, 20 + i, half * 2 + 4, 1, _ink);
      c.box(56 - half, 20 + i, half * 2, 1, ((i + 6) ~/ 12) % 2 == 1 ? a : s.awning[1]);
    }
    c.box(44, 60, 24, 34, '#2a1c10');
    c.box(54, 6, 3, 16, s.wood[2]);
    const camel = '#c89a58';
    c.framed(124, 48, 52, 24, camel);
    c.framed(136, 34, 18, 16, camel);
    c.framed(168, 20, 10, 34, camel);
    c.framed(168, 12, 22, 14, camel);
    c.box(184, 16, 3, 3, _ink);
    for (final x in [128, 140, 158, 168]) {
      c.framed(x, 70, 7, 24, camel);
    }
    c.box(132, 50, 30, 8, a);
  }),
  // 14. Ruínas do Sol: colunas quebradas e obelisco
  Landmark(190, 150, (c, s, a) {
    for (final p in [
      [12, 112, 24],
      [60, 64, 24],
      [150, 90, 24],
    ]) {
      final x = p[0], h = p[1], w = p[2];
      c.framed(x, 150 - h, w, h, s.stone[1]);
      c.box(x + 4, 152 - h, 5, h - 4, s.stone[0]);
      c.box(x + w - 8, 152 - h, 5, h - 4, s.stone[2]);
      for (var y = 150 - h + 12; y < 150; y += 22) {
        c.box(x + 2, y, w - 4, 1, _ink);
      }
      c.framed(x - 4, 146, w + 8, 4, s.stone[2]);
    }
    c.framed(102, 36, 30, 114, s.stone[0]);
    for (var i = 0; i < 18; i++) {
      c.box(117 - i * 0.8, 18 + i, i * 1.6 + 1, 1, '#ffd34d');
    }
    for (var y = 46; y < 140; y += 15) {
      c.box(110, y, 14, 3, s.stone[2]);
      c.box(113, y + 5, 8, 3, s.stone[2]);
    }
  }, const [VAnim(AnimKind.glow, 117, 28, color: 0xffd34d, size: 56)]),
  // 15. Oásis Perdido: palmeiras (balançam) em volta da água
  Landmark(
    200,
    124,
    (c, s, a) {
      c.box(34, 108, 134, 16, '#2f8ab0');
      c.box(34, 108, 134, 3, '#70c8e0');
      c.box(26, 118, 150, 6, s.w[1]);
      for (final p in [
        [30, 94],
        [158, 112],
      ]) {
        final x = p[0], h = p[1];
        for (var i = 0; i < h; i++) {
          c.box(x + math.sin(i / 22) * 5 - 4, 124 - i, 9, 1, i % 8 < 2 ? s.wood[2] : s.wood[1]);
        }
      }
    },
    const [
      VAnim(AnimKind.sway, 30, 30, texture: 'v_palma', originY: 0.3),
      VAnim(AnimKind.sway, 158, 12, texture: 'v_palma', originY: 0.3),
      VAnim(AnimKind.ripple, 100, 113, w: 120),
    ],
    (s, a) => _palmLeaf('v_palma'),
  ),
  // 16. Picos Gelados: boneco de neve e trenó
  Landmark(170, 80, (c, s, a) {
    void ball(num x, num y, int r) {
      for (var i = -r; i <= r; i++) {
        final half = math.sqrt(r * r - i * i);
        c.box(x - half - 2, y + i, half * 2 + 4, 1, _ink);
        c.box(x - half, y + i, half * 2, 1, i > r / 2 ? '#c4d4e8' : '#ffffff');
      }
    }

    ball(40, 62, 18);
    ball(40, 34, 13);
    ball(40, 14, 9);
    c.box(34, 2, 12, 5, _ink);
    c.box(30, 6, 20, 2, _ink);
    c.box(44, 13, 9, 3, '#ff8a3a');
    c.box(37, 11, 2, 2, _ink);
    c.box(42, 11, 2, 2, _ink);
    c.box(28, 22, 24, 4, a);
    c.box(46, 26, 5, 12, a);
    c.framed(94, 52, 66, 16, s.wood[0]);
    c.box(90, 70, 74, 4, _ink);
    c.box(90, 66, 3, 6, _ink);
    for (final x in [100, 124, 148]) {
      c.box(x, 66, 4, 6, _ink);
    }
    c.framed(102, 38, 24, 16, a);
    c.framed(130, 42, 18, 12, '#ffd34d');
  }),
  // 17. Tundra Silenciosa: iglu com fogueira
  Landmark(
    170,
    74,
    (c, s, a) {
      for (var i = 0; i < 62; i++) {
        final half = 62 * math.sqrt(1 - math.pow((62 - i) / 62, 2));
        c.box(66 - half - 2, 12 + i, half * 2 + 4, 1, _ink);
        c.box(66 - half, 12 + i, half * 2, 1, i < 24 ? '#ffffff' : '#dfeaf8');
        if (i % 12 == 0) c.box(66 - half, 12 + i, half * 2, 1, '#a8bcd8');
        if (i % 12 < 11) {
          for (var bx = -half + ((i ~/ 12) % 2) * 9; bx < half; bx += 18) {
            c.box(66 + bx, 12 + i, 1, 1, '#a8bcd8');
          }
        }
      }
      c.framed(44, 48, 44, 26, '#3a4a68');
      c.framed(126, 66, 34, 8, s.wood[1]);
      c.box(134, 52, 18, 14, '#ff7a2a');
      c.box(139, 44, 8, 10, '#ffd060');
    },
    const [
      VAnim(AnimKind.embers, 143, 48),
      VAnim(AnimKind.glow, 143, 58, color: 0xff8a3a, size: 70),
      VAnim(AnimKind.glow, 66, 62, color: 0xffcf7a, size: 34),
    ],
  ),
  // 18. Fortaleza de Gelo: torre de gelo com estandarte
  Landmark(110, 170, (c, s, a) {
    c.framed(16, 34, 78, 136, '#a8d4f0');
    var row = 0;
    for (var y = 36; y < 168; y += 16, row++) {
      for (var x = 18 - (row % 2) * 12; x < 92; x += 24) {
        final left = math.max(18, x);
        final w = math.min(23, 92 - left);
        c.box(left, y, w, 15, noise(x, y) > 0.5 ? '#c8e8fa' : '#94c8e8');
        c.box(left, y, w, 2, '#ffffff');
      }
    }
    for (var x = 10; x < 96; x += 22) {
      c.framed(x, 16, 16, 20, '#c8e8fa');
    }
    c.framed(40, 126, 30, 44, '#3a5a88');
    c.framed(46, 62, 18, 24, '#ffe0a0');
    c.box(54, 0, 2, 22, '#3a4a68');
    c.box(56, 2, 26, 14, a);
  }, const [VAnim(AnimKind.glow, 55, 74, color: 0xbfe4ff, size: 60)]),
  // 19. Encosta Fumegante: fumarolas soltando vapor
  Landmark(170, 64, (c, s, a) {
    for (final p in [
      [34, 50, 44],
      [122, 42, 32],
    ]) {
      final x = p[0], w = p[1], h = p[2];
      for (var i = 0; i < h; i++) {
        final half = 8 + (i / h) * (w / 2);
        c.box(x - half - 2, 64 - h + i, half * 2 + 4, 1, _ink);
        c.box(x - half, 64 - h + i, half * 2, 1, i % 9 < 2 ? s.stone[2] : s.stone[1]);
        c.box(x - half, 64 - h + i, half / 2, 1, s.stone[0]);
      }
      c.box(x - 6, 64 - h, 12, 4, '#ff7a2a');
    }
  }, const [VAnim(AnimKind.steam, 34, 20), VAnim(AnimKind.steam, 122, 32), VAnim(AnimKind.glow, 34, 22, color: 0xff7a2a, size: 40)]),
  // 20. Rio de Lava: forja com bigorna
  Landmark(
    190,
    110,
    (c, s, a) {
      c.framed(6, 26, 78, 84, s.stone[1]);
      for (var y = 34; y < 108; y += 12) {
        c.box(8, y, 74, 1, s.stone[2]);
      }
      c.box(26, 66, 38, 44, '#1c1012');
      c.box(30, 88, 30, 22, '#ff7a2a');
      c.box(36, 92, 18, 14, '#ffd060');
      c.framed(26, 0, 22, 28, s.stone[0]);
      c.box(90, 96, 100, 14, '#ff7a2a');
      for (var x = 92; x < 188; x += 7) {
        c.box(x, 96 + noise(x, 2) * 8, 5, 3, '#ffd060');
      }
      c.framed(118, 58, 44, 10, '#50545e');
      c.framed(130, 68, 20, 20, '#3e4048');
      c.framed(122, 86, 36, 10, '#50545e');
      c.framed(156, 48, 16, 6, s.wood[1]);
    },
    const [
      VAnim(AnimKind.sparks, 140, 56),
      VAnim(AnimKind.smoke, 37, 2),
      VAnim(AnimKind.glow, 45, 92, color: 0xff7a2a, size: 80),
      VAnim(AnimKind.glow, 140, 102, color: 0xff7a2a, size: 90),
    ],
  ),
  // 21. Trono de Magma: trono de pedra entre braseiros
  Landmark(170, 130, (c, s, a) {
    c.framed(50, 10, 70, 96, s.stone[1]);
    for (var x = 52; x < 118; x += 16) {
      c.framed(x, 0, 10, 14, s.stone[0]);
    }
    c.framed(60, 24, 50, 62, a);
    c.box(64, 28, 42, 54, '#7a2a1a');
    c.framed(40, 72, 90, 12, s.stone[0]);
    c.framed(40, 84, 16, 46, s.stone[1]);
    c.framed(114, 84, 16, 46, s.stone[1]);
    c.framed(28, 110, 114, 20, s.stone[2]);
    for (final x in [10, 152]) {
      c.framed(x - 4, 92, 14, 38, s.stone[1]);
      c.framed(x - 9, 84, 24, 10, s.stone[0]);
      c.box(x - 3, 72, 12, 12, '#ff7a2a');
      c.box(x, 66, 6, 8, '#ffd060');
    }
  }, const [VAnim(AnimKind.embers, 13, 70), VAnim(AnimKind.embers, 155, 70), VAnim(AnimKind.glow, 85, 50, color: 0xff7a2a, size: 110)]),
];

Landmark landmarkOf(int phase) => landmarks[(phase - 1).clamp(0, landmarks.length - 1)];

// ---------- bichinhos ----------

class Critter {
  final Map<String, String> pal;
  final List<List<String>> frames;
  final double speed;
  const Critter(this.speed, this.pal, this.frames);
}

const Map<ThemeId, Critter> critters = {
  ThemeId.campos: Critter(
    18,
    {'b': '#f4efe0', 'r': '#d94a3a', 'y': '#ffc040', 'k': _ink},
    [
      ['....rr...', '....bbb..', '....bkby.', '.b..bbb..', 'bbbbbbb..', 'bbbbbbb..', '.bbbbb...', '...y.y...'],
      ['....rr...', '....bbb..', '....bkby.', '.b..bbb..', 'bbbbbbb..', 'bbbbbbb..', '.bbbbb...', '..y...y..'],
    ],
  ),
  ThemeId.floresta: Critter(
    34,
    {'b': '#a0622c', 'l': '#d09858', 'k': _ink},
    [
      ['bb.......', 'bbb...b..', 'bbl..bbb.', '.bb.bbkb.', '.bbbbbb..', '..bbbbb..', '...l..l..'],
      ['.bb......', 'bbb...b..', 'bbl..bbb.', '.bb.bbkb.', '.bbbbbb..', '..bbbbb..', '..l....l.'],
    ],
  ),
  ThemeId.pantano: Critter(
    22,
    {'g': '#5aa040', 'd': '#3a7a2c', 'w': '#f4f4d8', 'k': _ink},
    [
      ['..ww.ww..', '..wk.wk..', '.ggggggg.', 'ggggggggg', 'dgggggggd', '.dd...dd.'],
      ['.........', '..ww.ww..', '..wk.wk..', '.ggggggg.', 'ggggggggg', 'dd.....dd'],
    ],
  ),
  ThemeId.gruta: Critter(
    26,
    {'g': '#8a8a98', 'd': '#5a5a68', 'p': '#e8a0a8', 'k': _ink},
    [
      ['.pp......', '.ggg.....', 'gkgggg...', 'ggggggg.p', '.ggggggpp', '..d..d...'],
      ['.pp......', '.ggg.....', 'gkgggg...', 'ggggggg..', '.ggggggpp', '.d....d..'],
    ],
  ),
  ThemeId.deserto: Critter(
    30,
    {'o': '#c07a30', 'd': '#8a5420', 'k': _ink},
    [
      ['o.......o', '.o.ooo.o.', '..ooooo..', '.okoooko.', 'o.ooooo.o', '...o.o...', '....o....'],
      ['.o.....o.', 'o..ooo..o', '..ooooo..', '.okoooko.', '.oooooooo', 'o..o.o..d', '....o....'],
    ],
  ),
  ThemeId.neve: Critter(
    28,
    {'w': '#ffffff', 'g': '#c4d4e8', 'p': '#f0a0b0', 'k': _ink},
    [
      ['....ww...', '....ww...', '...wwww..', '...wkww..', 'wwwwwwp..', 'wwwwwww..', '.g...g...'],
      ['...ww....', '...ww....', '...wwww..', '...wkww..', 'wwwwwwp..', 'wwwwwww..', 'g.....g..'],
    ],
  ),
  ThemeId.vulcao: Critter(
    24,
    {'r': '#c8402a', 'y': '#ffb040', 'k': _ink},
    [
      ['...........', '.....rrrr..', 'r...rrkrrr.', 'rrrrryrrrr.', '.rrrrrrrr..', '..r....r...'],
      ['...........', '.....rrrr..', '.r..rrkrrr.', '.rrrryrrrr.', 'r.rrrrrrr..', '...r..r....'],
    ],
  ),
};

const _butterfly = Critter(
  0,
  {'a': '#ffffff', 'k': _ink},
  [
    ['aa.aa', 'aakaa', '.aka.', 'aa.aa'],
    ['.....', '.aka.', 'aakaa', '.....'],
  ],
);

void _paintGrid(String key, List<String> grid, Map<String, String> pal) {
  _paint(key, grid[0].length * 2, grid.length * 2, (c) {
    for (var y = 0; y < grid.length; y++) {
      final row = grid[y];
      for (var x = 0; x < row.length; x++) {
        final col = pal[row[x]];
        if (col != null) c.box(x * 2, y * 2, 2, 2, col);
      }
    }
  });
}

// ---------- montagem ----------

String villageKey(int phase, String kind) => 'v${phase}_$kind';

/// Texturas de brilho e partículas usadas em qualquer lugar (pintadas na abertura).
void makeVillageCommon() {
  _paint('v_luz', 64, 64, (c) {
    final p = ui.Paint()..isAntiAlias = true;
    for (var r = 32; r > 0; r -= 2) {
      p.color = ui.Color.fromARGB((0.016 * (33 - r) * 0.5 * 255).round().clamp(0, 255), 255, 255, 255);
      c.c.drawCircle(const ui.Offset(32, 32), r.toDouble(), p);
    }
  });
  _paint('v_fumo', 8, 8, (c) {
    c.box(2, 0, 4, 8, '#ffffff');
    c.box(0, 2, 8, 4, '#ffffff');
  });
  _paint('v_ponto', 3, 3, (c) => c.box(0, 0, 3, 3, '#ffffff'));
  for (var f = 0; f < 2; f++) {
    _paintGrid('v_borboleta_$f', _butterfly.frames[f], _butterfly.pal);
  }
}

/// Pinta o que o acampamento deste lugar usa (uma vez por lugar).
void ensureVillageArt(int phase) {
  final s = villageStyle(phase);
  final accent = _accent[(phase - 1).clamp(0, _accent.length - 1)];
  String key(String kind) => villageKey(phase, kind);
  _paintHouse(key('casa'), s, accent);
  _paintBank(key('banco'), s);
  _paintButcher(key('acougue'), s);
  _paintMarket(key('barraca'), s);
  _paintBoard(key('quadro'), s, accent);
  _paintLamp(key('poste'), s);
  _paintFence(key('cerca'), s);
  _paintFlag(key('bandeira'), accent);
  _paintPath(key('rua'), s);
  final mark = landmarkOf(phase);
  _paint(key('marco'), mark.w, mark.h, (c) => mark.draw(c, s, accent));
  mark.parts?.call(s, accent);
  makeVillageCommon();
  final theme = phaseTheme(phase);
  final critter = critters[theme]!;
  for (var f = 0; f < 2; f++) {
    _paintGrid('v_bicho_${theme.name}_$f', critter.frames[f], critter.pal);
  }
  _paintMarketEntrance(phase);
}

/// Postes de bandeirinha do acampamento, em colunas.
const List<double> bannerPoles = [8.5, 20, 27, 40.5];

/// Casas ao fundo do acampamento, em colunas.
const List<double> backHouses = [8, 17.5, 27.5, 46];

/// Coluna do marco do lugar.
const double landmarkTile = 37.5;

// ---------- Mercadão dos Moradores ----------

/// Coluna da porta do Mercadão em cada acampamento (é aí que o herói reaparece ao sair).
const int marketTile = 51;

final VStyle _hall = _styles[ThemeId.campos]!;

/// Fachada na vila: telhado e paredes da região, com portal largo aberto para o salão.
void _paintMarketEntrance(int phase) {
  final s = villageStyle(phase);
  _paint(villageKey(phase, 'mercadao'), 230, 190, (c) {
    _drawWall(c, s, 12, 70, 206, 120);
    if (s.roof == Roof.plano || s.roof == Roof.laje || s.roof == Roof.escora) {
      c.framed(2, 52, 226, 22, s.r[1]);
      c.box(4, 54, 222, 4, s.r[0]);
      for (var bx = 10; bx < 216; bx += 18) {
        c.box(bx, 44, 10, 9, s.r[2]);
      }
    } else {
      _drawGable(c, s, 2, 70, 226, 8);
    }
    _plaque(c, s, 40, 76, 150, 22);
    c.box(77, 106, 76, 84, _ink);
    c.box(81, 110, 68, 80, '#ffcf7a');
    c.box(81, 110, 68, 12, '#d89a4a');
    for (var i = 0; i < 6; i++) {
      c.box(84 + i * 11, 124, 8, 30, i % 2 == 1 ? '#c8703a' : '#e8b060');
    }
    c.box(81, 170, 68, 20, '#8a5a30');
    for (final p in [
      [20, 160, 40, 30, s.wood[0]],
      [28, 140, 26, 20, s.wood[1]],
      [170, 164, 38, 26, s.wood[0]],
    ]) {
      final x = p[0] as int, y = p[1] as int, w = p[2] as int, h = p[3] as int;
      c.framed(x, y, w, h, p[4] as String);
      c.box(x + 2, y + h / 2, w - 4, 2, s.wood[2]);
    }
    for (var i = 0; i < 5; i++) {
      c.box(176 + i * 6, 158, 5, 6, ['#d94a3a', '#ffd34d'][i % 2]);
    }
  });
}

/// Parede de tijolo, janelões, porta, lanternas e piso de tábuas do Mercadão.
void ensureHallArt() {
  makeVillageCommon();
  final h = _hall;
  _paint('hall_parede', 128, 64, (c) {
    c.box(0, 0, 128, 64, '#6a3f2c');
    for (var row = 0; row < 4; row++) {
      for (var x = -(row % 2) * 16; x < 128; x += 32) {
        final n = noise(x, row);
        final tone = n > 0.66
            ? '#9a6244'
            : n > 0.33
            ? '#8a5438'
            : '#7c4a32';
        c.box(x + 1, row * 16 + 1, 30, 14, tone);
        c.box(x + 1, row * 16 + 1, 30, 2, '#ffffff14');
      }
    }
  });
  _paint('hall_rodape', 64, 72, (c) {
    c.box(0, 0, 64, 72, h.wood[1]);
    c.box(0, 0, 64, 7, h.wood[0]);
    c.box(0, 7, 64, 2, _ink);
    for (var x = 0; x < 64; x += 16) {
      c.box(x, 9, 2, 63, h.wood[2]);
      c.box(x + 2, 9, 2, 63, '#ffffff14');
    }
  });
  _paint('hall_piso', 64, 32, (c) {
    c.box(0, 0, 64, 32, '#a8743f');
    c.box(0, 0, 64, 3, '#d8a868');
    for (var y = 3; y < 32; y += 7) {
      c.box(0, y + 6, 64, 1, '#5a3a20');
      for (var x = (y % 2) * 13; x < 64; x += 26) {
        c.box(x, y, 1, 6, '#5a3a20');
      }
    }
  });
  _paint('hall_janela', 110, 150, (c) {
    c.framed(0, 18, 110, 132, h.wood[1]);
    c.box(8, 28, 94, 114, '#bfe6ff');
    c.box(8, 100, 94, 42, '#8fd08a');
    for (final x in [38, 70]) {
      c.box(x, 28, 4, 114, h.wood[1]);
    }
    c.box(8, 76, 94, 4, h.wood[1]);
    for (var i = 0; i < 110; i += 2) {
      final half = math.sqrt(math.max(0, 55 * 55 - (55 - i) * (55 - i)));
      c.box(i, 18 - half / 3, 2, half / 3 + 2, h.wood[0]);
    }
  });
  _paint('hall_lanterna', 18, 30, (c) {
    c.box(8, 0, 2, 10, _ink);
    c.framed(2, 8, 14, 18, h.light);
    c.box(0, 8, 18, 3, _ink);
    c.box(0, 24, 18, 3, _ink);
  });
  _paint('hall_porta', 90, 130, (c) {
    c.framed(0, 0, 90, 130, h.wood[0]);
    c.box(8, 8, 74, 122, '#ffe9a3');
    c.box(8, 96, 74, 34, '#8fd08a');
    for (final x in [8, 62]) {
      c.framed(x, 8, 20, 122, h.wood[1]);
    }
  });
  for (final st in hallStalls.take(5)) {
    _paintStall('hall_barraca_${st.goods.name}', st.goods, st.a, st.b);
  }
  _paintBanca();
}

enum Goods { frutas, tecidos, peixes, ferramentas, especiarias, doces }

void _paintStall(String key, Goods goods, String a, String b) {
  final h = _hall;
  _paint(key, 170, 140, (c) {
    for (final x in [6, 154]) {
      c.framed(x, 22, 10, 118, h.wood[1]);
    }
    c.box(14, 44, 142, 46, '#2a1810');
    for (var i = 0; i < 7; i++) {
      final x = 22 + i * 20;
      switch (goods) {
        case Goods.tecidos:
          c.box(x, 44, 14, 38 - (i % 3) * 8, ['#d94a3a', '#3f7fe0', '#e8c040', '#8a4ac0'][i % 4]);
          c.box(x + 10, 44, 4, 38 - (i % 3) * 8, '#00000040');
        case Goods.peixes:
          c.box(x + 6, 44, 2, 12, '#c8c8d0');
          c.box(x + 2, 56, 10, 22, '#8fb0c8');
          c.box(x + 2, 56, 10, 3, '#c8e0f0');
          c.box(x + 4, 74, 6, 8, '#6a88a0');
        case Goods.ferramentas:
          c.box(x + 6, 46, 3, 34, h.wood[0]);
          c.box(x + 2, 46, 11, 7, '#9aa0ac');
        case Goods.especiarias:
          c.box(x + 1, 50, 14, 18, ['#c8a040', '#c8502a', '#7a9a3a'][i % 3]);
          c.box(x + 4, 46, 8, 5, h.wood[0]);
        default:
          c.box(x + 6, 44, 2, 8, h.wood[2]);
          c.box(
            x + 1,
            52,
            13,
            13,
            goods == Goods.doces ? ['#f4a0c0', '#fff0c0', '#a06a3a'][i % 3] : ['#d94a3a', '#ffc040', '#4aa84a'][i % 3],
          );
      }
    }
    c.framed(0, 88, 170, 52, h.wood[1]);
    c.box(2, 90, 166, 7, h.wood[0]);
    for (var x = 20; x < 168; x += 20) {
      c.box(x, 97, 2, 41, h.wood[2]);
    }
    for (var i = 0; i < 16; i++) {
      final x = 10 + i * 9.5;
      final y = 80 - noise(i, key.length) * 6;
      final color = switch (goods) {
        Goods.frutas => ['#d94a3a', '#ffc040', '#4aa84a'][i % 3],
        Goods.doces => ['#f4a0c0', '#fff0c0'][i % 2],
        Goods.peixes => '#c8e0f0',
        Goods.tecidos => a,
        Goods.ferramentas => '#74747a',
        Goods.especiarias => b,
      };
      c.box(x, y, 9, 90 - y, _ink);
      c.box(x + 1, y + 1, 7, 88 - y, color);
    }
    for (var i = 0; i < 8; i++) {
      final color = i % 2 == 1 ? b : a;
      c.box(1 + i * 21, 2, 21, 26, color);
      c.box(1 + i * 21, 2, 21, 4, '#ffffff40');
      c.box(1 + i * 21, 22, 21, 6, '#00000024');
      for (var k = 0; k < 8; k++) {
        c.box(1 + i * 21 + k, 28 + k / 1.5, 21 - k * 2, 1, color);
      }
    }
    c.box(0, 0, 170, 3, _ink);
  });
}

void _paintBanca() {
  final h = _hall;
  _paint('hall_banca', 300, 176, (c) {
    for (final x in [8, 282]) {
      c.framed(x, 34, 12, 142, h.wood[1]);
    }
    c.box(20, 56, 262, 60, '#2a1810');
    c.box(30, 66, 240, 3, h.wood[2]);
    for (var i = 0; i < 12; i++) {
      c.framed(36 + i * 20, 70, 14, 22, ['#d94a3a', '#3f7fe0', '#ffd34d', '#4aa84a', '#8a4ac0'][i % 5]);
    }
    for (var i = 0; i < 9; i++) {
      c.box(40 + i * 26, 100, 18, 12, h.wood[0]);
    }
    c.framed(0, 114, 300, 62, h.wood[1]);
    c.box(2, 116, 296, 8, h.wood[0]);
    for (var x = 22; x < 296; x += 22) {
      c.box(x, 124, 2, 50, h.wood[2]);
    }
    _plaque(c, h, 60, 130, 180, 28);
    for (var i = 0; i < 15; i++) {
      final color = i % 2 == 1 ? '#ffd34d' : '#3f8a6a';
      c.box(i * 20, 0, 20, 36, color);
      c.box(i * 20, 0, 20, 5, '#ffffff40');
      for (var k = 0; k < 8; k++) {
        c.box(i * 20 + k, 36 + k / 1.5, 20 - k * 2, 1, color);
      }
    }
    c.box(0, 0, 300, 3, _ink);
  });
}

class HallStall {
  final double tile;
  final Goods goods;
  final String a, b, npc;
  final int tint;
  final String _name;
  final List<String> _lines;
  const HallStall(this.tile, this.goods, this.a, this.b, this.npc, this.tint, this._name, this._lines);
  String get name => t(_name);
  List<String> get lines => _lines.map((l) => t(l)).toList();
}

const List<HallStall> hallStalls = [
  HallStall(11, Goods.frutas, '#d94a3a', '#f4efe0', 'mercador', 0xffffff, 'Tio Nico', [
    'Olha a fruta fresquinha!',
    'Hoje tá doce que só vendo!',
  ]),
  HallStall(19, Goods.tecidos, '#8a4ac0', '#f4d0f0', 'banqueira', 0xffe0f0, 'Tecelã Rosa', [
    'Pano bom não desfia!',
    'Essa cor combina com você.',
  ]),
  HallStall(41, Goods.peixes, '#3f7fe0', '#e8f0fa', 'acougueiro', 0xd0e8ff, 'Pescador Beto', [
    'Pescado hoje de manhã!',
    'Da Lagoa Escura, palavra!',
  ]),
  HallStall(49, Goods.ferramentas, '#5a6270', '#d8a830', 'capita', 0xffe8c0, 'Ferreiro Duda', [
    'Martelo que não quebra!',
    'Consertei o portão da vila.',
  ]),
  HallStall(55, Goods.especiarias, '#c8602a', '#f4e0a0', 'mercador', 0xffd8b0, 'Dona Saara', [
    'Tempero do Oásis Perdido!',
    'Sente só esse cheirinho.',
  ]),
  HallStall(12.5, Goods.doces, '#f4a0c0', '#fff4d8', 'banqueira', 0xfff0d0, 'Vó Lena', []),
];

/// Coluna da porta de saída e da banca dos jogadores no salão.
const double hallDoorTile = 3;
const double hallStandTile = 30;

/// Freguesia passeando: (npc, tinta, de, até) em colunas.
const List<(String, int, double, double)> hallWalkers = [
  ('mercador', 0xc8e0ff, 13, 24),
  ('banqueira', 0xffe0c0, 35, 46),
  ('acougueiro', 0xd0ffd0, 44, 57),
];

const List<String> bunting = ['#d94a3a', '#3f7fe0', '#ffd34d', '#4aa84a'];
