import 'dart:math' as math;

import '../art/painter.dart';
import '../art/textures.dart';
import '../audio/sfx.dart';
import '../core/graphics.dart';
import '../i18n/i18n.dart';
import '../core/config.dart';
import '../core/state.dart';
import '../net/realtime.dart';
import 'cape.dart';
import 'engine.dart';

class PlayerInput {
  bool left = false, right = false, jump = false, drop = false;
}

// ombro em relação ao pé do personagem (origem do rig)
const double shoulderX = 1;
const double shoulderY = -26;
const double backShoulderX = -3;

// comprimento do braço até a ponta da arma, por classe
const Map<HelmetId, double> _reach = {HelmetId.guerreiro: 46, HelmetId.arqueiro: 18, HelmetId.mago: 47};
// ângulo de descanso do braço (0 = para baixo, -90 = para frente, -180 = para cima)
const Map<HelmetId, double> restAngle = {HelmetId.guerreiro: -25, HelmetId.arqueiro: -15, HelmetId.mago: -40};

const double _dashSpeed = 600;
const double _dashTime = 170;
const double _dashCooldown = 1400; // esquiva é para o aperto
const double _doubleTapMs = 280;
const double _runRampMs = 1400;

/// Herói jogável: a física fica numa caixa invisível; o visual é um rig (corpo + braços + arma).
class Player {
  final Stage s;
  final Body body;
  int facing = 1;
  double invulnerableUntil = 0;
  double lockedUntil = 0;
  double dropUntil = 0;
  double dashingUntil = 0;
  bool running = false;
  bool active = true;

  late final Group rig;
  late final Sprite bodyImg;
  late final Sprite frontArm;
  late final Sprite backArm;
  final Cape cape = Cape();

  double _actionUntil = 0;
  double _poseUntil = 0;
  String? _pose;
  double _squashX = 1, _squashY = 1;
  double _bob = 0;
  double _runPhase = 0;
  bool _wasOnGround = true;
  double _fallSpeed = 0;
  bool _jumpHeld = false;
  double _nextDashAt = 0;
  bool _airDashUsed = false;
  double _lastGhostAt = 0;
  String _tex = '';
  int _runDir = 1;
  int _lastTapDir = 0;
  double _lastTapAt = -1000;
  bool _prevLeft = false, _prevRight = false;
  double _lastRunFxAt = 0;
  double runCharge = 0;
  double _lean = 0;
  int _lastStep = 0;
  double _spinUntil = 0;
  Tween? _armTween;
  String currentFrame = 'idle';

  Player(this.s, double x, double y) : body = Body(x - 8, y - 36, 18, 36) {
    body.maxVy = 900;
    body.collideWorldX = true;
    body.collideWorldTop = true;
    s.physics.add(body);
    backArm = Sprite('px', backShoulderX, shoulderY, originX: 0.5, originY: 0);
    bodyImg = Sprite('px', 0, 0, originX: 0.5, originY: 1);
    frontArm = Sprite('px', shoulderX, shoulderY, originX: 0.5, originY: 0);
    rig = s.add(Group([cape.img, backArm, bodyImg, frontArm], depth: 10));
    rig.x = x;
    rig.y = y;
    frontArm.angle = restAngle[state.data.current]!;
    refreshLook();
  }

  double get x => body.x + 8;
  double get y => body.y + 36;
  set x(double v) => body.x = v - 8;

  bool get onGround => body.blockedDown;
  bool get isDashing => s.now < dashingUntil;

  void reset(double nx, double ny) {
    body.x = nx - 8;
    body.y = ny - 36;
    body.stop();
  }

  void refreshHelmet() {
    refreshLook();
    frontArm.angle = restAngle[state.data.current]!;
    _actionUntil = 0;
    squash(0.8, 1.25);
  }

  /// Veste no rig o equipamento atual.
  void refreshLook() {
    _tex = ensureHeroSet(state.data.current, state.character.appearance, state.gearKey);
    bodyImg.key = '${_tex}n_$currentFrame';
    frontArm.key = '${_tex}arm';
    backArm.key = '${_tex}back';
    cape.use(_tex);
  }

  void move(PlayerInput input, double time, double delta) {
    final grounded = onGround;
    if (grounded) _airDashUsed = false;
    if (!isDashing && !body.allowGravity) body.allowGravity = true;

    _updateRun(input, time, delta);
    final speed = state.moveSpeed + (state.runSpeed - state.moveSpeed) * runCharge * runCharge;

    if (time >= lockedUntil) {
      if (input.left && !input.right) {
        body.vx = -speed;
        facing = -1;
      } else if (input.right && !input.left) {
        body.vx = speed;
        facing = 1;
      } else {
        body.vx *= 0.7;
        if (body.vx.abs() < 8) body.vx = 0;
      }

      if (input.jump && !_jumpHeld && grounded) {
        if (input.drop) {
          dropUntil = time + 250;
        } else {
          body.vy = -state.jumpPower;
          sfx.play('jump');
          squash(0.8, 1.2);
          dust(4, 0);
        }
      }
      // pulo variável: soltar cedo corta a subida
      if (!input.jump && body.vy < -200) body.vy *= 0.85;
    }
    _jumpHeld = input.jump;

    if (grounded && !_wasOnGround && _fallSpeed > 260) {
      final k = (_fallSpeed / 900).clamp(0.15, 0.4);
      squash(1 + k, 1 - k);
      dust(_fallSpeed > 600 ? 8 : 5, 0);
      sfx.play('land', volume: (_fallSpeed / 800).clamp(0.35, 1));
    }
    if (!grounded) _fallSpeed = math.max(0, body.vy);
    _wasOnGround = grounded;

    if (running && grounded && runCharge > 0.75 && time - _lastRunFxAt > 110) {
      _lastRunFxAt = time;
      ghost(0xffe9a3, 0.22 * runCharge, 150);
      if (runCharge >= 1 && rnd.nextDouble() < 0.35) _windLine();
    }
    if (isDashing && time - _lastGhostAt > 28) {
      _lastGhostAt = time;
      ghost(0xbfe3ff, 0.45, 220);
    }
    animate(time, delta);
  }

  void _updateRun(PlayerInput input, double time, double delta) {
    final dir = input.left && !input.right ? -1 : (input.right && !input.left ? 1 : 0);
    final tapped = input.left && !_prevLeft ? -1 : (input.right && !_prevRight ? 1 : 0);
    _prevLeft = input.left;
    _prevRight = input.right;
    if (tapped != 0) {
      if (tapped == _lastTapDir && time - _lastTapAt < _doubleTapMs) {
        if (state.mp >= 1) {
          running = true;
          _runDir = tapped;
          sfx.play('run');
        } else {
          state.message(t('Sem mana para correr.'), 0x8fb8ff);
          sfx.play('noMana');
        }
      }
      _lastTapDir = tapped;
      _lastTapAt = time;
    }
    if (!running) {
      runCharge = 0;
      return;
    }
    if (dir != _runDir) {
      running = false;
      runCharge = 0;
      return;
    }
    if (onGround) runCharge = math.min(1, runCharge + delta / _runRampMs);
    final cost = state.runCost * delta / 1000;
    if (!state.useMp(math.min(cost, state.mp)) || state.mp <= 0) {
      running = false;
      runCharge = 0;
      state.message(t('A mana acabou: você parou de correr.'), 0x8fb8ff);
      sfx.play('noMana');
    }
  }

  /// Liga a corrida direto (botão de correr do celular).
  void startRun(int dir) {
    if (state.mp < 1) {
      state.message(t('Sem mana para correr.'), 0x8fb8ff);
      sfx.play('noMana');
      return;
    }
    running = true;
    _runDir = dir;
  }

  void animate(double time, double delta) {
    final id = state.data.current;
    final grounded = onGround;
    final moving = body.vx.abs() > 20;
    var frame = 'idle';
    var armBase = restAngle[id]!;
    var backBase = 15.0;
    _bob = 0;
    var breathe = 0.0;
    var leanTarget = 0.0;

    if (time < _poseUntil && _pose != null) {
      frame = _pose!;
    } else if (isDashing) {
      frame = 'jump';
      armBase = 50;
      backBase = 60;
    } else if (!grounded) {
      frame = body.vy < 0 ? 'jump' : 'fall';
      armBase = body.vy < 0 ? -70 : -120;
      backBase = body.vy < 0 ? 40 : -110;
    } else if (moving && running) {
      final c = runCharge;
      _runPhase += (delta / 1000) * (body.vx.abs() / (16 - 3 * c));
      final step = (_runPhase / math.pi).floor() % 2;
      frame = stepFrame('r', _runPhase);
      final swing = math.sin(_runPhase) * (38 + 30 * c);
      armBase = restAngle[id]! - 25 - 15 * c + swing;
      backBase = 30 + 20 * c - swing;
      leanTarget = 6 + 10 * c;
      if (step != _lastStep) {
        _lastStep = step;
        squash(1.06 + 0.04 * c, 0.94 - 0.03 * c);
        dust(c > 0.5 ? 2 : 1, -facing);
        sfx.play('step', rate: 1.1);
      }
    } else if (moving) {
      _runPhase += (delta / 1000) * (body.vx.abs() / 15);
      final step = (_runPhase / math.pi).floor() % 2;
      frame = stepFrame('w', _runPhase);
      if (step != _lastStep) {
        _lastStep = step;
        sfx.play('step', volume: 0.7);
      }
      final swing = math.sin(_runPhase) * 30;
      armBase = restAngle[id]! - 10 + swing;
      backBase = 10 - swing;
      leanTarget = 2;
    } else {
      _runPhase = 0;
      breathe = math.sin(time / 380) * 0.025;
      armBase = restAngle[id]! + math.sin(time / 380) * 4;
      backBase = 12 + math.sin(time / 380) * 3;
      // pisca de vez em quando
      if (time % 3700 < 130) frame = 'blink';
    }

    bodyImg.key = '${_tex}n_$frame';
    currentFrame = frame;
    // tronco sobe e desce com a passada: braços e capa vão junto
    final drop = heroDrop(frame);
    frontArm.y = shoulderY + drop;
    backArm.y = shoulderY + drop;
    cape.img.y = capeAnchorY + drop;
    cape.update(delta, body.vx, body.vy, grounded, running || isDashing);
    if (time >= _actionUntil) frontArm.angle = lerp(frontArm.angle, armBase, math.min(1, delta / 60));
    backArm.angle = lerp(backArm.angle, backBase, math.min(1, delta / 60));

    final ease = math.min(1.0, delta / 90);
    _squashX = lerp(_squashX, 1, ease);
    _squashY = lerp(_squashY, 1, ease);
    _lean = lerp(_lean, leanTarget, math.min(1, delta / 120));
    if (time >= _spinUntil) rig.angle = facing * _lean;
    rig.x = x;
    rig.y = y + _bob;
    rig.scaleX = facing * _squashX;
    rig.scaleY = _squashY * (1 + breathe);
    rig.alpha = time < invulnerableUntil && !isDashing ? ((time / 70).floor() % 2 == 0 ? 0.35 : 1) : 1;
  }

  void squash(double x, double y) {
    _squashX = x;
    _squashY = y;
  }

  void _armTo(double? from, double to, double duration, {Ease ease = cubicOut, double hold = 80}) {
    _armTween?.stop();
    if (from != null) frontArm.angle = from;
    final start = frontArm.angle;
    _actionUntil = s.now + duration + hold;
    _armTween = s.anim(duration, (k) => frontArm.angle = lerp(start, to, k), ease: ease);
  }

  void _armX(double from, double to, double ms, {Ease ease = cubicOut, bool yoyo = false, double hold = 0}) {
    frontArm.x = from;
    s.anim(ms, (k) => frontArm.x = lerp(from, to, k), ease: ease, yoyo: yoyo, hold: hold, done: () => frontArm.x = shoulderX);
  }

  /// Golpe de espada: 0 corte descendente, 1 corte ascendente, 2 estocada.
  void slash(int step) {
    if (step == 0) {
      _armTo(-175, -15, 150);
      squash(1.12, 0.92);
      body.vx += facing * 90;
    } else if (step == 1) {
      _armTo(-10, -170, 150);
      squash(0.92, 1.1);
      body.vx += facing * 90;
    } else {
      _armTo(-60, -92, 90, ease: backOut, hold: 160);
      _armX(shoulderX - 4, shoulderX + 6, 90, yoyo: true, hold: 120);
      squash(1.25, 0.85);
      lockedUntil = s.now + 180;
      body.vx = facing * 330.0;
      dust(4, -facing);
    }
  }

  LocalNetState netState() => LocalNetState(
    x: jsRound(x),
    y: jsRound(y),
    f: facing,
    fr: currentFrame,
    arm: jsRound(frontArm.angle).toDouble(),
    h: state.data.current.name,
    g: state.gearKey,
  );

  void faceTowards(double worldX) {
    if ((worldX - x).abs() > 4) facing = worldX < x ? -1 : 1;
  }

  /// Ângulo do braço que aponta do ombro para um ponto do mundo.
  double aimAngle(double worldX, double worldY) {
    final sx = x + shoulderX * facing;
    final sy = y + shoulderY;
    final dx = math.max(0.0, (worldX - sx) * facing);
    final dy = worldY - sy;
    final deg = radToDeg(math.atan2(-dx, dy));
    return deg.clamp(-178, -2);
  }

  void shootPose([double angle = -90]) {
    _armTo(angle + 30, angle, 70, hold: 140);
    _armX(shoulderX - 3, shoulderX + 1, 70, ease: backOut);
    backArm.angle = -80;
    squash(0.94, 1.04);
  }

  void castPose({bool big = false, double angle = -95}) {
    if (big) {
      _armTo(-80, -178, 220, ease: backOut, hold: 220);
      _pose = 'jump';
      _poseUntil = s.now + 360;
      squash(0.85, 1.2);
    } else {
      _armTo(-165, angle, 110, ease: backOut, hold: 140);
      squash(1.06, 0.95);
    }
  }

  bool dash(double time) {
    if (time < _nextDashAt || time < lockedUntil) return false;
    if (!onGround) {
      if (_airDashUsed) return false;
      _airDashUsed = true;
    }
    _nextDashAt = time + _dashCooldown * state.dashCooldownMult;
    dashingUntil = time + _dashTime;
    lockedUntil = time + _dashTime;
    invulnerableUntil = math.max(invulnerableUntil, time + _dashTime + 60);
    body.allowGravity = false;
    body.setVelocity(facing * _dashSpeed, 0);
    squash(1.35, 0.78);
    sfx.play('dash');
    dust(6, -facing);
    _speedLines();
    return true;
  }

  double get dashReadyAt => _nextDashAt;

  void charge(double time, double duration) {
    dashingUntil = time + duration;
    lockedUntil = time + duration;
    invulnerableUntil = math.max(invulnerableUntil, time + duration + 100);
    _armTo(-60, -92, 80, ease: backOut, hold: duration);
    body.allowGravity = false;
    body.setVelocity(facing * 680.0, 0);
    squash(1.4, 0.75);
    dust(8, -facing);
    _speedLines();
  }

  void spin(double duration) {
    _armTween?.stop();
    _actionUntil = s.now + duration;
    _spinUntil = s.now + duration + 20;
    frontArm.angle = -90;
    final dir = facing;
    s.anim(duration, (k) => rig.angle = 360 * dir * k, done: () => rig.angle = 0);
  }

  void hurtPose() {
    _armTween?.stop();
    _actionUntil = s.now + 220;
    frontArm.angle = 40;
    backArm.angle = 50;
    squash(0.85, 1.15);
    for (final p in [bodyImg, frontArm, backArm]) {
      p.setTint(0xffffff, TintMode.fill);
    }
    s.delayedCall(80, () {
      for (final p in [bodyImg, frontArm, backArm]) {
        p.setTint(null);
      }
    });
  }

  void setDefeated() {
    for (final p in [bodyImg, frontArm, backArm]) {
      p.setTint(0x666666);
    }
    frontArm.angle = 30;
  }

  ({double x, double y}) weaponTip() => weaponTipAt(frontArm.angle);

  ({double x, double y}) weaponTipAt(double angle) {
    final a = degToRad(angle);
    final id = state.data.current;
    final len = _reach[id]! + weaponReachBonus(id, state.gearKey);
    final lx = shoulderX - math.sin(a) * len;
    final ly = shoulderY + math.cos(a) * len;
    return (x: x + lx * facing, y: y + ly);
  }

  /// Cópia translúcida do rig, usada em rastros.
  void ghost(int color, [double alpha = 0.5, double duration = 250]) {
    if (!graphics.trails) return;
    final parts = [backArm, bodyImg, frontArm]
        .map(
          (p) => Sprite(p.key, p.x, p.y, originX: p.originX, originY: p.originY)
            ..angle = p.angle
            ..setTint(color, TintMode.fill),
        )
        .toList();
    final g = s.add(Group(parts, depth: 9))
      ..x = rig.x
      ..y = rig.y
      ..scaleX = rig.scaleX
      ..scaleY = rig.scaleY
      ..alpha = alpha;
    s.anim(duration, (k) => g.alpha = alpha * (1 - k), done: g.destroy);
  }

  void dust(int count, int dir) {
    final n = graphics.count(count);
    for (var i = 0; i < n; i++) {
      final d = s.add(Sprite('poeira', x + between(-10, 10), y - 2, depth: 11))
        ..setTint(0xd8d0c0)
        ..alpha = 0.8;
      final sc = floatBetween(0.4, 0.9);
      d.setScale(sc);
      final spread = dir == 0 ? between(-30, 30) : dir * between(10, 40);
      final x0 = d.x, y0 = d.y, rise = between(4, 16);
      s.anim(
        between(260, 420).toDouble(),
        (k) {
          d.x = x0 + spread * k;
          d.y = y0 - rise * k;
          d.setScale(sc * (1 + 0.8 * k));
          d.alpha = 0.8 * (1 - k);
        },
        ease: cubicOut,
        done: d.destroy,
      );
    }
  }

  void _windLine() {
    if (!graphics.trails) return;
    final l = s.add(Sprite('linha', x - facing * 14, y - between(10, 38), depth: 9))..alpha = 0.55;
    final x0 = l.x, dx = -facing * between(50, 90);
    s.anim(260, (k) {
      l.x = x0 + dx * k;
      l.alpha = 0.55 * (1 - k);
      l.scaleX = 1 - 0.7 * k;
    }, done: l.destroy);
  }

  void _speedLines() {
    if (!graphics.trails) return;
    for (var i = 0; i < 6; i++) {
      final l = s.add(Sprite('linha', x - facing * between(0, 20), y - between(6, 40), depth: 9))..alpha = 0.8;
      final x0 = l.x, dx = -facing * between(40, 90);
      s.anim(220, (k) {
        l.x = x0 + dx * k;
        l.alpha = 0.8 * (1 - k);
        l.scaleX = 1 - 0.7 * k;
      }, done: l.destroy);
    }
  }
}
