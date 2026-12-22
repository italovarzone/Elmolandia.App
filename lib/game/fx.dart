import 'dart:math' as math;
import 'dart:ui' as ui;

import '../art/textures.dart';
import 'engine.dart';

/// Faixa de valores sorteados (min..max).
class Range {
  final double min, max;
  const Range(this.min, this.max);
  const Range.v(double v)
      : min = v,
        max = v;
  double roll() => min + rnd.nextDouble() * (max - min);
}

class _Part {
  double x, y, vx, vy, age = 0;
  final double life;
  final int tint;
  final double scale;
  _Part(this.x, this.y, this.vx, this.vy, this.life, this.tint, this.scale);
}

/// Emissor de partículas preso a um ponto do mundo (fumaça, brasas, faíscas, bolhas, vapor).
class Emitter extends Node {
  final String key;
  final double frequency;
  final double lifespan;
  final Range speedX, speedY;
  final Range? speed, angle;
  final Range spawnX, spawnY;
  final double scaleStart, scaleEnd;
  final Range? scaleRand;
  final double alphaStart, alphaEnd;
  final List<int> tints;
  final double gravityY;
  final int quantity;
  final bool add;
  final List<_Part> _ps = [];
  double _acc = 0;

  Emitter(
    this.key,
    double x,
    double y, {
    required this.frequency,
    required this.lifespan,
    this.speedX = const Range.v(0),
    this.speedY = const Range.v(0),
    this.speed,
    this.angle,
    this.spawnX = const Range.v(0),
    this.spawnY = const Range.v(0),
    this.scaleStart = 1,
    this.scaleEnd = 1,
    this.scaleRand,
    this.alphaStart = 1,
    this.alphaEnd = 1,
    this.tints = const [0xffffff],
    this.gravityY = 0,
    this.quantity = 1,
    this.add = false,
    double depth = 0,
  }) {
    this.x = x;
    this.y = y;
    this.depth = depth;
  }

  void update(double dt) {
    _acc += dt;
    while (_acc >= frequency) {
      _acc -= frequency;
      for (var q = 0; q < quantity; q++) {
        double vx, vy;
        if (speed != null) {
          final a = (angle?.roll() ?? 0) * math.pi / 180;
          final sp = speed!.roll();
          vx = math.cos(a) * sp;
          vy = math.sin(a) * sp;
        } else {
          vx = speedX.roll();
          vy = speedY.roll();
        }
        _ps.add(_Part(x + spawnX.roll(), y + spawnY.roll(), vx, vy, lifespan, tints[rnd.nextInt(tints.length)], scaleRand?.roll() ?? 1));
      }
    }
    final s = dt / 1000;
    for (final p in _ps) {
      p.age += dt;
      p.vy += gravityY * s;
      p.x += p.vx * s;
      p.y += p.vy * s;
    }
    _ps.removeWhere((p) => p.age >= p.life);
  }

  /// Avança o tempo de uma vez (começa já povoado).
  void fastForward(double ms) {
    for (var t = 0.0; t < ms; t += 50) {
      update(50);
    }
  }

  @override
  void render(ui.Canvas c) {
    if (!visible || _ps.isEmpty) return;
    final img = Tex.get(key);
    for (final p in _ps) {
      final k = (p.age / p.life).clamp(0.0, 1.0);
      final a = alphaStart + (alphaEnd - alphaStart) * k;
      final sc = (scaleStart + (scaleEnd - scaleStart) * k) * p.scale;
      if (a <= 0.01) continue;
      drawImageAt(c, img, p.x, p.y, 0.5, 0.5, sc, sc, 0, a * alpha, p.tint == 0xffffff ? null : p.tint, TintMode.multiply, add);
    }
  }
}
