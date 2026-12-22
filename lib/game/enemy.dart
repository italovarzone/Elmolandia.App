import 'dart:math' as math;
import 'dart:ui' as ui;

import '../art/painter.dart';
import '../art/textures.dart';
import '../audio/sfx.dart';
import '../core/appearance.dart';
import '../core/config.dart';
import '../core/phases.dart';
import '../net/realtime.dart';
import 'cape.dart';
import 'engine.dart';

/// Caixa de colisão de cada corpo, em pixels da textura (largura, altura, deslocamento y opcional).
const Map<Archetype, List<double?>> _bodySize = {
  Archetype.gosma: [26, 18, null],
  Archetype.besouro: [26, 18, null],
  Archetype.morcego: [24, 16, 2],
  Archetype.cogumelo: [22, 22, null],
  Archetype.lobo: [28, 16, null],
  Archetype.esqueleto: [16, 28, null],
  Archetype.espirito: [22, 20, 4],
  Archetype.aranha: [26, 12, null],
  Archetype.golem: [60, 84, null],
};

enum _Mode { patrol, notice, chase, windup, strike, recover }

class Enemy {
  final Stage s;
  final MonsterDef def;
  late final Sprite sprite;
  late final Body body;
  late final Shape bar;
  double hp;
  bool alive = true;
  void Function(Enemy e)? onSlam;

  /// Monstro compartilhado (online): vida, morte e renascimento vêm do servidor.
  bool networked = false;

  /// Marionete: quem move é o anfitrião da zona; aqui ele só segue as posições recebidas.
  bool puppet = false;

  final double homeX, homeY, minX, maxX;
  late double chaseMinX, chaseMaxX;
  late final double _offX, _offY, _texW, _texH;
  int _dir = 1;
  double _frameTimer = 0;
  int _animFrame = 0;
  double _stunnedUntil = 0;
  double _stunnedAt = -1e9;
  double _slowUntil = 0;
  bool _chilled = false;
  double _nextJumpAt = 0;
  double _nextHopAt = 0;
  bool _airborne = false;
  bool _leftGround = false;
  double _awayFromHomeAt = 0;
  double dropUntil = 0;
  void Function(Enemy e)? onLand;
  bool Function(double x, double y)? floorBelow;
  double _targetX = 0, _targetY = 0;
  Timer? _tintTimer;

  _Mode _mode = _Mode.patrol;
  double _modeUntil = 0;
  double _lastSeenX = 0, _lastSeenY = 0, _lastSeenAt = -1e9;
  double _turnAt = 0;
  double _nextAttackAt = 0;
  double _idleUntil = 0;
  double _nextIdleAt = 0;
  double _swoopVx = 0, _swoopVy = 0;
  Label? _alert;
  Tween? _alertTween;
  final double _reaction, _turnDelay, _speedMul, _windup, _cooldown;
  final int _side;
  bool? _puppetStrike;

  Enemy(this.s, Spawn spawn)
      : def = monsters[spawn.monster]!,
        hp = monsters[spawn.monster]!.hp.toDouble(),
        homeX = spawn.x * tile + tile / 2,
        homeY = spawn.y * tile + tile,
        minX = spawn.x * tile + tile / 2 - spawn.range * tile,
        maxX = spawn.x * tile + tile / 2 + spawn.range * tile,
        _reaction = 220 + rnd.nextDouble() * 380,
        _turnDelay = 120 + rnd.nextDouble() * 220,
        _speedMul = 0.85 + rnd.nextDouble() * 0.3,
        _windup = 260 + rnd.nextDouble() * 200,
        _cooldown = 700 + rnd.nextDouble() * 700,
        _side = rnd.nextBool() ? -1 : 1 {
    chaseMinX = minX;
    chaseMaxX = maxX;
    sprite = s.add(Sprite('${def.id}_0', homeX, homeY, originX: 0.5, originY: 1, depth: 8))..setScale(def.scale);
    _texW = sprite.width;
    _texH = sprite.height;
    final sz = _bodySize[def.archetype]!;
    final bw = sz[0]!, bh = sz[1]!;
    final by = sz[2] ?? _texH - bh;
    final sc = def.scale;
    _offX = ((_texW - bw) / 2) * sc - _texW * sc / 2;
    _offY = by * sc - _texH * sc;
    body = Body(homeX + _offX, homeY + _offY, bw * sc, bh * sc);
    if (def.flying) body.allowGravity = false;
    body.oneWayFilter = (b, sol) => s.now >= dropUntil;
    s.physics.add(body);
    bar = s.add(Shape(_drawBar, depth: 20));
  }

  double get x => body.x - _offX;
  double get y => body.y - _offY;
  double get displayHeight => sprite.displayHeight;
  bool get _grounded => body.blockedDown;

  void _sync() {
    sprite.x = x;
    sprite.y = y;
  }

  void _setPos(double nx, double ny) {
    body.x = nx + _offX;
    body.y = ny + _offY;
  }

  /// IA e animação. `px`/`py` é o alvo mais perto.
  void tick(double time, double delta, double px, double py) {
    if (!alive) return;
    _sync();
    final dx = px - x;
    final dy = py - y;
    final dist = math.sqrt(dx * dx + dy * dy);
    final aggro = dist < def.aggroRange;
    if (time < _stunnedUntil) return;

    final sees = aggro && dy.abs() < 220;
    if (sees) {
      _lastSeenX = px;
      _lastSeenY = py;
      _lastSeenAt = time;
      if (_mode == _Mode.patrol) {
        _setMode(_Mode.notice, time + _reaction);
        _showAlert();
      }
    } else if (_mode != _Mode.patrol && time - _lastSeenAt > 2200) {
      _setMode(_Mode.patrol, 0);
    }

    if (def.flying) {
      _flyingAi(time, delta, px, py);
    } else if (def.boss) {
      _golemAi(time, aggro, dx);
    } else {
      _groundAi(time, delta, px, py, sees);
      if (!_grounded) {
        _leftGround = true;
      } else if (_leftGround) {
        _leftGround = false;
        onLand?.call(this);
      }
    }
    _alert?.x = x;
    _alert?.y = y - displayHeight - 14;

    if (time < _slowUntil) {
      body.vx *= 0.4;
      if (def.flying) body.vy *= 0.4;
      if (!_chilled) sprite.setTint(0x9ad8ff);
      _chilled = true;
    } else if (_chilled) {
      _chilled = false;
      sprite.setTint(null);
    }

    sprite.flipX = def.flying ? false : _dir == -1;
    if (def.flying || body.vx.abs() > 1) _frameTimer += delta;
    if (_frameTimer > (def.flying ? 140 : 260)) {
      _frameTimer = 0;
      _animFrame = 1 - _animFrame;
      sprite.key = '${def.id}_$_animFrame';
    }
  }

  void _setMode(_Mode m, double until) {
    _mode = m;
    _modeUntil = until;
    if (m != _Mode.windup) sprite.angle = 0;
  }

  void _showAlert() {
    _alert ??= s.add(Label('!', x, y, size: 18, color: 0xffe066, bold: true, stroke: 4, strokeColor: 0x3a2410, depth: 21));
    final a = _alert!;
    a
      ..visible = true
      ..alpha = 1;
    _alertTween?.stop();
    _alertTween = s.anim(900, (k) {
      final t = k * 900;
      a.scaleBy = t < 140 ? lerp(0.4, 1, backOut(t / 140)) : 1;
      a.alpha = t < 650 ? 1 : 1 - (t - 650) / 250;
    }, done: () => a.visible = false);
  }

  void _steerX(double target, double delta, double accel) {
    final step = accel * delta / 1000;
    body.vx = body.vx + (target - body.vx).clamp(-step, step);
  }

  /// O monstro só machuca no bote (o golem, com o corpo todo).
  bool canHit() {
    if (def.boss) return true;
    if (puppet) return _puppetStrike ?? true;
    return _mode == _Mode.strike;
  }

  /// Acertou: o bote acaba e ele recua um pouco antes de tentar de novo.
  void landedHit(double time) {
    if (puppet || def.boss) return;
    _setMode(_Mode.recover, time + 500 + rnd.nextDouble() * 300);
    _nextAttackAt = time + _cooldown;
  }

  void _groundAi(double time, double delta, double px, double py, bool sees) {
    final grounded = _grounded;
    final tx = sees ? px : _lastSeenX;
    final dx = tx - x;
    final dy = (sees ? py : _lastSeenY) - y;
    final chaseSpeed = math.max(90.0, def.speed * 1.25) * _speedMul;
    final want = dx < 0 ? -1 : 1;

    switch (_mode) {
      case _Mode.patrol:
        if (time > _nextIdleAt) {
          _idleUntil = time + 600 + rnd.nextDouble() * 1200;
          _nextIdleAt = _idleUntil + 2500 + rnd.nextDouble() * 4000;
        }
        if (x <= minX) {
          _dir = 1;
        } else if (x >= maxX) {
          _dir = -1;
        }
        _steerX(time < _idleUntil ? 0 : _dir * def.speed * 0.5, delta, 400);
        if ((y - homeY).abs() > tile) {
          if (_awayFromHomeAt == 0) _awayFromHomeAt = time + 6000;
          if (time > _awayFromHomeAt) returnHome();
        } else {
          _awayFromHomeAt = 0;
        }
        return;
      case _Mode.notice:
        _steerX(0, delta, 900);
        _dir = want;
        if (time > _modeUntil) _setMode(_Mode.chase, 0);
        return;
      case _Mode.windup:
        _steerX(0, delta, 1400);
        sprite.angle = math.sin(time / 28) * 7 * _dir;
        if (time > _modeUntil) {
          _setMode(_Mode.strike, time + 240);
          body.vx = _dir * math.max(240.0, chaseSpeed * 2.2);
          if (grounded) body.vy = def.archetype == Archetype.gosma ? -300 : -140;
        }
        return;
      case _Mode.strike:
        if (time > _modeUntil) {
          _setMode(_Mode.recover, time + 450 + rnd.nextDouble() * 350);
          _nextAttackAt = time + _cooldown;
        }
        return;
      case _Mode.recover:
        _steerX(time < _modeUntil - 250 ? -_dir * 40.0 : 0, delta, 800);
        if (time > _modeUntil) _setMode(_Mode.chase, 0);
        return;
      case _Mode.chase:
        break;
    }

    if (dx.abs() > 18 && want != _dir) {
      if (_turnAt == 0) _turnAt = time + _turnDelay;
      if (time >= _turnAt) {
        _dir = want;
        _turnAt = 0;
      }
    } else {
      _turnAt = 0;
    }

    final below = dy > 24;
    final fb = floorBelow;
    final canDescend = !grounded || (below && fb != null && fb(x + _dir * tile, y) && fb(x + _dir * tile * 2, y));
    final atEdge = !canDescend && ((_dir == -1 && x <= chaseMinX) || (_dir == 1 && x >= chaseMaxX));
    if (grounded && below && dx.abs() < 70) dropUntil = time + 250;

    final reach = 26 + 14 * def.scale;
    if (sees && grounded && dx.abs() < reach && dy.abs() < 40 && time > _nextAttackAt && want == _dir) {
      _setMode(_Mode.windup, time + _windup);
      return;
    }
    final arrived = !sees && dx.abs() < 20;
    _steerX(atEdge || arrived || dx.abs() < reach * 0.6 ? 0 : _dir * chaseSpeed, delta, 700);

    final above = dy < -24 && dy > -150 && dx.abs() < 110;
    if (grounded && (above || body.blockedLeft || body.blockedRight) && time > _nextHopAt) {
      _nextHopAt = time + 1100 + rnd.nextDouble() * 500;
      body.vy = -430;
    }
    _awayFromHomeAt = 0;
  }

  void _flyingAi(double time, double delta, double px, double py) {
    final dt = delta / 1000;
    void steer(double tx, double ty, double speed, double accel) {
      final ddx = tx.clamp(chaseMinX, chaseMaxX) - x;
      final ddy = ty - y;
      var d = math.sqrt(ddx * ddx + ddy * ddy);
      if (d == 0) d = 1;
      final want = math.min(speed, d * 2.5);
      final vx = ddx / d * want, vy = ddy / d * want;
      final step = accel * dt;
      body.vx += (vx - body.vx).clamp(-step, step);
      body.vy += (vy - body.vy).clamp(-step, step);
    }

    final speed = def.speed * _speedMul;
    switch (_mode) {
      case _Mode.patrol:
        steer(homeX + math.sin(time / 900) * (maxX - homeX), homeY + math.sin(time / 400) * 14, speed * 0.5, 200);
      case _Mode.notice:
        steer(x, y - 6, speed, 300);
        if (time > _modeUntil) _setMode(_Mode.chase, 0);
      case _Mode.chase:
        final side = x < _lastSeenX ? -1 : 1;
        final hx = _lastSeenX + side * 80 + math.sin(time / 500 + _side) * 24;
        final hy = _lastSeenY - 70 + math.sin(time / 330) * 16;
        steer(hx, hy, speed, 320);
        final close = math.sqrt(math.pow(hx - x, 2) + math.pow(hy - y, 2)) < 50;
        if (close && time > _nextAttackAt && time - _lastSeenAt < 200) _setMode(_Mode.windup, time + _windup + 120);
      case _Mode.windup:
        steer(x, y - 10, speed, 500);
        sprite.angle = math.sin(time / 26) * 10;
        if (time > _modeUntil) {
          final ddx = px - x;
          final ddy = py - 22 - y;
          var d = math.sqrt(ddx * ddx + ddy * ddy);
          if (d == 0) d = 1;
          final swoop = math.max(260.0, speed * 2.6);
          _swoopVx = ddx / d * swoop;
          _swoopVy = ddy / d * swoop;
          _setMode(_Mode.strike, time + math.min(650, d / swoop * 1000 + 120));
        }
      case _Mode.strike:
        body.setVelocity(_swoopVx, _swoopVy);
        if (time > _modeUntil) {
          _setMode(_Mode.recover, time + 700);
          _nextAttackAt = time + _cooldown + 600;
        }
      case _Mode.recover:
        steer(x - (_swoopVx == 0 ? 1 : _swoopVx.sign) * 40, _lastSeenY - 90, speed, 260);
        if (time > _modeUntil) _setMode(_Mode.chase, 0);
    }
    _dir = body.vx < 0 ? -1 : 1;
  }

  void _golemAi(double time, bool aggro, double dx) {
    final grounded = _grounded;
    if (_airborne && grounded && body.vy >= 0) {
      _airborne = false;
      onSlam?.call(this);
      body.vx = 0;
    }
    if (!grounded) return;
    if (aggro) {
      _dir = dx < 0 ? -1 : 1;
      if (time > _nextJumpAt) {
        _nextJumpAt = time + 2600;
        _airborne = true;
        sfx.play('golemJump');
        final landing = (x + dx).clamp(minX, maxX);
        body.setVelocity((landing - x).clamp(-220, 220), -560);
        return;
      }
      body.vx = _dir * def.speed;
    } else {
      if (x <= minX) _dir = 1;
      if (x >= maxX) _dir = -1;
      body.vx = _dir * def.speed * 0.5;
    }
    if (x <= minX && body.vx < 0) body.vx = 0;
    if (x >= maxX && body.vx > 0) body.vx = 0;
  }

  /// Bote visto de fora: inclina na direção do alvo.
  void lunge(double targetX) {
    if (!alive) return;
    final side = targetX < x ? -1 : 1;
    if (!def.flying && !puppet) _dir = side;
    sprite.flipX = def.flying ? false : side == -1;
    s.anim(90, (k) => sprite.angle = side * 16 * k, yoyo: true, done: () => sprite.angle = 0);
  }

  void slow(double time, double ms) => _slowUntil = math.max(_slowUntil, time + ms);

  /// Retorna true se o inimigo morreu. Online, a morte vem do servidor (ver kill).
  bool hurt(double amount, int knockDir, double time, [double knock = 180]) {
    if (!alive) return false;
    hp = math.max(0, hp - amount);
    react(knockDir, time, knock);
    if (hp <= 0 && !networked) {
      kill();
      return true;
    }
    return false;
  }

  /// Pisca e recua com o golpe (também quando o golpe veio de outro jogador).
  void react(int knockDir, double time, [double knock = 180]) {
    if (!alive) return;
    sprite.setTint(0xffffff, TintMode.fill);
    _tintTimer?.remove();
    _tintTimer = s.delayedCall(70, () {
      sprite.setTint(0xff8080);
      _tintTimer = s.delayedCall(90, () => sprite.setTint(_chilled ? 0x9ad8ff : null));
    });
    if (!def.boss && !puppet) {
      if (_mode == _Mode.windup || _mode == _Mode.strike) return;
      if (time - _stunnedAt < 700) return;
      _stunnedAt = time;
      _stunnedUntil = time + 120 + knock / 4;
      body.setVelocity(knockDir * knock, def.flying ? -60 : -120 - knock / 3);
    }
  }

  void setHp(double v) => hp = v.clamp(0, def.hp.toDouble());

  void setPuppet(bool on) {
    if (on == puppet) return;
    puppet = on;
    body.stop();
    body.allowGravity = !on && !def.flying;
    _targetX = x;
    _targetY = y;
  }

  void puppetTo(double nx, double ny, int dir, int frame, [int? striking]) {
    _puppetStrike = striking == null ? null : striking == 1;
    _targetX = nx;
    _targetY = ny;
    _dir = dir;
    if (frame != _animFrame) {
      _animFrame = frame;
      sprite.key = '${def.id}_$frame';
    }
  }

  void puppetTick(double delta) {
    if (!alive) return;
    final k = math.min(1.0, delta / 90);
    final dx = _targetX - x, dy = _targetY - y;
    final far = math.sqrt(dx * dx + dy * dy) > 200;
    _setPos(far ? _targetX : x + dx * k, far ? _targetY : y + dy * k);
    body.stop();
    sprite.flipX = def.flying ? false : _dir == -1;
    _sync();
  }

  /// Para o anfitrião mandar aos outros: [x, y, direção, quadro, dando o bote].
  List<int> netState() => [jsRound(x), jsRound(y), _dir, _animFrame, _mode == _Mode.strike ? 1 : 0];

  void returnHome() {
    _setPos(homeX, homeY);
    body.stop();
    _awayFromHomeAt = 0;
    _leftGround = true;
  }

  void kill() {
    if (!alive) return;
    _die();
  }

  void _die() {
    alive = false;
    sfx.play(def.boss ? 'bossDie' : 'enemyDie', rate: 1 / math.max(0.7, def.scale), x: x, voice: def.boss ? null : def.archetype);
    body.enable = false;
    _sync();
    final sc = def.scale;
    s.anim(260, (k) {
      sprite.alpha = 1 - k;
      sprite.scaleY = lerp(sc, 0.2 * sc, k);
    }, done: () => sprite.visible = false);
    if (!networked) s.delayedCall(def.respawnMs.toDouble(), respawn);
  }

  void respawn() {
    if (alive) return;
    hp = def.hp.toDouble();
    sprite
      ..alpha = 1
      ..setScale(def.scale)
      ..visible = true
      ..angle = 0
      ..setTint(null);
    body.enable = true;
    _setPos(homeX, homeY);
    body.stop();
    _targetX = homeX;
    _targetY = homeY;
    _leftGround = true;
    _awayFromHomeAt = 0;
    _chilled = false;
    _slowUntil = 0;
    _setMode(_Mode.patrol, 0);
    _lastSeenAt = -1e9;
    alive = true;
    _sync();
  }

  void destroy() {
    sprite.destroy();
    bar.destroy();
    _alert?.destroy();
    s.physics.remove(body);
  }

  void _drawBar(ui.Canvas c, Shape _) {
    if (!alive) return;
    final top = y - sprite.displayHeight - 6;
    final w = def.boss ? 90.0 : jsRound(30 * def.scale).toDouble();
    c.drawRect(ui.Rect.fromLTWH(x - w / 2 - 1, top - 1, w + 2, 6), ui.Paint()..color = rgb(0x000000, 0.7));
    c.drawRect(ui.Rect.fromLTWH(x - w / 2, top, w * math.max(0, hp / def.hp), 4), ui.Paint()..color = rgb(0xe0414f));
  }
}

const double _remoteShoulderY = -26;

/// Outro jogador na mesma zona: só visual, seguindo a posição que chega do servidor.
class RemotePlayer {
  final Stage s;
  final int id;
  final String name;
  final Appearance look;
  String _prefix;
  String _gear;
  HelmetId _helmet;
  late final Group rig;
  late final Sprite bodyImg, frontArm, backArm;
  final Cape cape = Cape();
  late final Label tag;
  Label? bubble;
  Timer? _bubbleTimer;
  double _tx, _ty;
  int _facing;
  String _frame;
  double _arm;
  double _lastX, _lastY;
  double _actionUntil = 0;
  Tween? _armTween;
  double _squashX = 1, _squashY = 1;

  RemotePlayer(this.s, RemoteInfo info)
      : id = info.id,
        name = info.name,
        look = info.look,
        _gear = info.g,
        _helmet = info.h,
        _prefix = ensureHeroSet(info.h, info.look, info.g),
        _tx = info.x,
        _ty = info.y,
        _lastX = info.x,
        _lastY = info.y,
        _facing = info.f == -1 ? -1 : 1,
        _frame = heroPoses.containsKey(info.fr) ? info.fr : 'idle',
        _arm = info.arm {
    backArm = Sprite('${_prefix}back', -3, _remoteShoulderY, originX: 0.5, originY: 0);
    bodyImg = Sprite('${_prefix}n_$_frame', 0, 0, originX: 0.5, originY: 1);
    frontArm = Sprite('${_prefix}arm', 1, _remoteShoulderY, originX: 0.5, originY: 0)..angle = _arm;
    cape.use(_prefix);
    rig = s.add(Group([cape.img, backArm, bodyImg, frontArm], depth: 9))
      ..x = info.x
      ..y = info.y
      ..alpha = 0.92;
    tag = s.add(Label(name, info.x, info.y - 58, size: 11, color: 0x9fe0ff, bold: true, strokeColor: 0x3a2410, depth: 19));
  }

  ({double x, double y}) get position => (x: rig.x, y: rig.y);

  bool contains(double px, double py) => (px - rig.x).abs() <= 20 && py >= rig.y - 72 && py <= rig.y + 2;

  int get side => _facing;

  void face(int f) => _facing = f;

  void setState(RemoteInfo r) {
    _tx = r.x;
    _ty = r.y;
    _facing = r.f == -1 ? -1 : 1;
    if (heroPoses.containsKey(r.fr)) _frame = r.fr;
    _arm = r.arm;
    if (r.h != _helmet || r.g != _gear) {
      _helmet = r.h;
      _gear = r.g;
      _prefix = ensureHeroSet(_helmet, look, _gear);
      frontArm.key = '${_prefix}arm';
      backArm.key = '${_prefix}back';
      cape.use(_prefix);
    }
  }

  void update(double delta) {
    final dx = _tx - rig.x;
    final dy = _ty - rig.y;
    if (math.sqrt(dx * dx + dy * dy) > 320) {
      rig.x = _tx;
      rig.y = _ty;
    } else {
      final k = math.min(1.0, delta / 90);
      rig.x += dx * k;
      rig.y += dy * k;
    }
    final ease = math.min(1.0, delta / 90);
    _squashX = lerp(_squashX, 1, ease);
    _squashY = lerp(_squashY, 1, ease);
    rig.scaleX = _facing * _squashX;
    rig.scaleY = _squashY;
    final secs = math.max(0.001, delta / 1000);
    final vx = (rig.x - _lastX) / secs, vy = (rig.y - _lastY) / secs;
    _lastX = rig.x;
    _lastY = rig.y;
    cape.update(delta, vx, vy, _frame != 'jump' && _frame != 'fall', vx.abs() > 300);
    bodyImg.key = '${_prefix}n_$_frame';
    final drop = heroDrop(_frame);
    frontArm.y = _remoteShoulderY + drop;
    backArm.y = _remoteShoulderY + drop;
    cape.img.y = capeAnchorY + drop;
    if (s.now >= _actionUntil) frontArm.angle = lerp(frontArm.angle, _arm, math.min(1, delta / 60));
    tag.x = rig.x;
    tag.y = rig.y - 58;
    bubble?.x = rig.x;
    bubble?.y = rig.y - 74;
  }

  /// Movimento do braço de um ataque, inteiro.
  void swing(double from, double to, double duration, {double hold = 80, Ease ease = cubicOut}) {
    _armTween?.stop();
    frontArm.angle = from;
    _actionUntil = s.now + duration + hold;
    _armTween = s.anim(duration, (k) => frontArm.angle = lerp(from, to, k), ease: ease);
  }

  void squash(double x, double y) {
    _squashX = x;
    _squashY = y;
  }

  void spin(double duration) {
    _armTween?.stop();
    _actionUntil = s.now + duration;
    frontArm.angle = -90;
    final dir = _facing;
    s.anim(duration, (k) => rig.angle = 360 * dir * k, done: () => rig.angle = 0);
  }

  void say(String text) {
    bubble?.destroy();
    _bubbleTimer?.remove();
    bubble = s.add(speechBubble(rig.x, rig.y - 74, text));
    _bubbleTimer = s.delayedCall(5000, () {
      bubble?.destroy();
      bubble = null;
    });
  }

  void destroy() {
    _armTween?.stop();
    _bubbleTimer?.remove();
    bubble?.destroy();
    tag.destroy();
    rig.destroy();
  }
}

Label speechBubble(double x, double y, String text) => Label(text, x, y,
    size: 11, color: 0x1b1b2a, stroke: 0, background: 0xf4efe0, padX: 6, padY: 4, wrapWidth: 200, depth: 31);
