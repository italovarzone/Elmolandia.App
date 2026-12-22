import 'dart:math' as math;

import '../art/textures.dart';
import 'engine.dart';

/// Capa solta presa no ombro do herói: balança devagar parado, esvoaça andando, voa
/// para trás correndo e sobe na queda. Vai dentro do rig, atrás do corpo.
class Cape {
  final Sprite img = Sprite('px', capeAnchorX, capeAnchorY, originX: 1, originY: 0)..visible = false;
  String _prefix = '';
  double _angle = 0;
  double _phase = math.Random().nextDouble() * 1000;

  /// Troca para a capa de outro conjunto de texturas.
  void use(String prefix) {
    _prefix = prefix;
    final has = Tex.has('${prefix}cape0');
    img.visible = has;
    if (has) img.key = '${prefix}cape0';
  }

  /// `vx`/`vy` em pixels por segundo.
  void update(double delta, double vx, double vy, bool grounded, bool running) {
    if (!img.visible) return;
    final speed = vx.abs();
    double target, rate;
    if (!grounded) {
      target = vy > 120 ? 78 : 30;
      rate = 90;
    } else if (running || speed > 300) {
      target = 58;
      rate = 70;
    } else if (speed > 20) {
      target = 20 + speed / 25;
      rate = 120;
    } else {
      target = 4;
      rate = 420;
    }
    _phase += delta;
    final flutter = math.sin(_phase / (rate * 0.8)) * (target > 10 ? 6 : 3);
    _angle = lerp(_angle, target + flutter, math.min(1, delta / 140));
    img.angle = _angle;
    final frames = target > 10 ? 3 : 2;
    img.key = '${_prefix}cape${(_phase / rate).floor() % frames}';
  }
}

/// Herói completo só para enfeite (tela de entrada): corpo, braços com a arma e a capa.
class HeroRig {
  static const double _shoulderX = 1, _shoulderY = -26, _backShoulderX = -3;
  final String prefix;
  late final Group group;
  late final Sprite body, front, back;
  final Cape cape = Cape();
  final double rest;
  double _actionUntil = 0;
  Tween? _tween;
  double now = 0;

  HeroRig(this.prefix, double x, double y, double scale, this.rest) {
    cape.use(prefix);
    back = Sprite('${prefix}back', _backShoulderX, _shoulderY, originX: 0.5, originY: 0);
    body = Sprite('${prefix}n_idle', 0, 0, originX: 0.5, originY: 1);
    front = Sprite('${prefix}arm', _shoulderX, _shoulderY, originX: 0.5, originY: 0)..angle = rest;
    group = Group([cape.img, back, body, front])
      ..x = x
      ..y = y
      ..scaleX = scale
      ..scaleY = scale;
  }

  void pose(String pose, double phase, double delta, double vx, double vy) {
    now += delta;
    _tween?.step(delta);
    final frame = pose == 'walk' ? stepFrame('w', phase / 90) : pose;
    body.key = '${prefix}n_$frame';
    final drop = heroDrop(frame);
    front.y = _shoulderY + drop;
    back.y = _shoulderY + drop;
    cape.img.y = capeAnchorY + drop;
    final moving = vx.abs() > 10;
    final swing = moving ? math.sin(phase / 90) * 22 : math.sin(phase / 380) * 4;
    if (now >= _actionUntil) front.angle = frame == 'jump' ? -70 : rest - (moving ? 8 : 0) + swing;
    back.angle = frame == 'jump' ? 40 : 12 - swing;
    cape.update(delta, vx, vy, frame != 'jump' && frame != 'fall', false);
  }

  void swing(double from, double to, double duration, [double hold = 80]) {
    front.angle = from;
    _actionUntil = now + duration + hold;
    _tween = Tween(duration: duration, update: (k) => front.angle = lerp(from, to, k), ease: cubicOut);
  }
}
