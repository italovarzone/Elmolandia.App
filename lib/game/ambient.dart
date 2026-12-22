import 'dart:math' as math;
import 'dart:ui' as ui;

import '../art/scenery.dart';
import '../art/textures.dart';
import '../core/config.dart';
import 'engine.dart';

class _P {
  double x, y, vx, vy, life, age = 0, scale, rot = 0;
  _P(this.x, this.y, this.vx, this.vy, this.life, this.scale);
}

/// Partículas de ambiente presas à tela: pólen, folhas, vaga-lumes, poeira, areia, neve ou brasas.
class Ambient extends Node {
  final ParticleKind kind;
  final double Function() viewW;
  final List<_P> _ps = [];
  double _acc = 0;
  late final String _key;
  late final double _freq;
  late final bool _add;

  Ambient(this.kind, this.viewW, [double amount = 1]) {
    _key = const {
      ParticleKind.polen: 'p_polen',
      ParticleKind.folhas: 'p_folha',
      ParticleKind.vagalumes: 'p_vagalume',
      ParticleKind.poeira: 'p_poeira',
      ParticleKind.areia: 'p_areia',
      ParticleKind.neve: 'p_neve',
      ParticleKind.brasas: 'p_brasa',
    }[kind]!;
    _freq =
        const {
          ParticleKind.polen: 260.0,
          ParticleKind.folhas: 420.0,
          ParticleKind.vagalumes: 220.0,
          ParticleKind.poeira: 200.0,
          ParticleKind.areia: 60.0,
          ParticleKind.neve: 45.0,
          ParticleKind.brasas: 90.0,
        }[kind]! /
        (amount <= 0 ? 1 : amount);
    _add = kind == ParticleKind.vagalumes || kind == ParticleKind.poeira || kind == ParticleKind.brasas;
    depth = kind == ParticleKind.folhas || kind == ParticleKind.neve ? 26 : 12;
    // começa com a tela já povoada
    for (var t = 0; t < 8000; t += 50) {
      update(50);
    }
  }

  _P _spawn() {
    final w = viewW();
    const h = gameHeight;
    switch (kind) {
      case ParticleKind.polen:
        return _P(floatBetween(0, w), floatBetween(60, h - 80), floatBetween(6, 20), floatBetween(-8, 4), 6000, floatBetween(0.8, 1.4));
      case ParticleKind.folhas:
        return _P(floatBetween(0, w), -10, floatBetween(-30, 10), floatBetween(30, 55), 9000, 1);
      case ParticleKind.vagalumes:
        return _P(floatBetween(0, w), floatBetween(160, h - 70), floatBetween(-12, 12), floatBetween(-12, 6), 4000, floatBetween(0.6, 1));
      case ParticleKind.poeira:
        return _P(floatBetween(0, w), floatBetween(0, h), floatBetween(-6, 6), floatBetween(2, 10), 7000, floatBetween(0.5, 1.2));
      case ParticleKind.areia:
        return _P(-10, floatBetween(200, h - 50), floatBetween(220, 360), floatBetween(-10, 10), 4000, 1);
      case ParticleKind.neve:
        return _P(floatBetween(-100, w), -10, floatBetween(5, 30), floatBetween(40, 80), 9000, floatBetween(0.5, 1.3));
      case ParticleKind.brasas:
        return _P(floatBetween(0, w), h + 10, floatBetween(-20, 20), floatBetween(-90, -40), 5000, 1);
    }
  }

  void update(double dtMs) {
    _acc += dtMs;
    while (_acc >= _freq) {
      _acc -= _freq;
      _ps.add(_spawn());
    }
    final dt = dtMs / 1000;
    for (final p in _ps) {
      p.age += dtMs;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
    }
    _ps.removeWhere((p) => p.age >= p.life);
  }

  double _alpha(_P p) {
    final t = p.age / p.life;
    switch (kind) {
      case ParticleKind.polen:
        return math.sin(t * math.pi) * 0.8;
      case ParticleKind.vagalumes:
      case ParticleKind.poeira:
        return math.sin(t * math.pi);
      case ParticleKind.folhas:
      case ParticleKind.neve:
        return 0.9;
      case ParticleKind.areia:
        return 0.7 * (1 - t);
      case ParticleKind.brasas:
        return 1 - t;
    }
  }

  @override
  void render(ui.Canvas c) {
    final img = Tex.get(_key);
    for (final p in _ps) {
      final t = p.age / p.life;
      final sc = kind == ParticleKind.brasas ? lerp(1, 0.3, t) : p.scale;
      final rot = kind == ParticleKind.folhas ? 360 * t : 0.0;
      drawImageAt(c, img, p.x, p.y, 0.5, 0.5, sc, sc, rot, _alpha(p), null, TintMode.multiply, _add);
    }
  }
}
