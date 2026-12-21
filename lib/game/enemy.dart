import 'dart:math' as math;
import 'dart:ui' as ui;

import '../art/painter.dart';
import '../art/textures.dart';
import '../core/appearance.dart';
import '../core/config.dart';
import '../core/phases.dart';
import '../net/realtime.dart';
import 'engine.dart';
import 'player.dart';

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

class Enemy {
  final Stage s;
  final MonsterDef def;
  late final Sprite sprite;
  late final Body body;
  late final Shape bar;
  double hp;
  bool alive = true;
  void Function(Enemy e)? onSlam;

  final double homeX, homeY, minX, maxX;
  late final double _offX, _offY, _texW, _texH;
  int _dir = 1;
  double _frameTimer = 0;
  int _animFrame = 0;
  double _stunnedUntil = 0;
  double _slowUntil = 0;
  bool _chilled = false;
  double _nextJumpAt = 0;
  bool _airborne = false;
  Timer? _tintTimer;

  Enemy(this.s, Spawn spawn)
      : def = monsters[spawn.monster]!,
        hp = monsters[spawn.monster]!.hp.toDouble(),
        homeX = spawn.x * tile + tile / 2,
        homeY = spawn.y * tile + tile,
        minX = spawn.x * tile + tile / 2 - spawn.range * tile,
        maxX = spawn.x * tile + tile / 2 + spawn.range * tile {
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
    s.physics.add(body);
    bar = s.add(Shape(_drawBar, depth: 20));
  }

  double get x => body.x - _offX;
  double get y => body.y - _offY;
  double get displayHeight => sprite.displayHeight;

  void _sync() {
    sprite.x = x;
    sprite.y = y;
  }

  void tick(double time, double delta, Player player) {
    if (!alive) return;
    _sync();
    final dx = player.x - x;
    final dy = player.y - y;
    final dist = math.sqrt(dx * dx + dy * dy);
    final aggro = dist < def.aggroRange;
    if (time < _stunnedUntil) return;

    if (def.flying) {
      final targetX = aggro ? player.x : homeX + math.sin(time / 900) * (maxX - homeX);
      final targetY = aggro ? player.y - 30 : homeY + math.sin(time / 400) * 14;
      final cx = targetX.clamp(minX - tile * 3, maxX + tile * 3);
      body.setVelocity(((cx - x) * 2).clamp(-def.speed, def.speed), ((targetY - y) * 2).clamp(-def.speed, def.speed));
      _dir = body.vx < 0 ? -1 : 1;
    } else if (def.boss) {
      _golemAi(time, aggro, dx);
    } else {
      var speed = def.speed * 0.6;
      if (aggro && dy.abs() < 80) {
        _dir = dx < 0 ? -1 : 1;
        speed = def.speed;
      }
      if (x <= minX) _dir = 1;
      if (x >= maxX) _dir = -1;
      body.vx = _dir * speed;
    }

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
    _frameTimer += delta;
    if (_frameTimer > (def.flying ? 140 : 260)) {
      _frameTimer = 0;
      _animFrame = 1 - _animFrame;
      sprite.key = '${def.id}_$_animFrame';
    }
  }

  void _golemAi(double time, bool aggro, double dx) {
    final grounded = body.blockedDown;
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
        body.setVelocity(dx.clamp(-220, 220), -560);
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

  void slow(double time, double ms) => _slowUntil = math.max(_slowUntil, time + ms);

  /// Retorna true se o inimigo morreu.
  bool hurt(double amount, int knockDir, double time, [double knock = 180]) {
    if (!alive) return false;
    hp -= amount;
    sprite.setTint(0xffffff, TintMode.fill);
    _tintTimer?.remove();
    _tintTimer = s.delayedCall(70, () {
      sprite.setTint(0xff8080);
      _tintTimer = s.delayedCall(90, () => sprite.setTint(_chilled ? 0x9ad8ff : null));
    });
    if (!def.boss) {
      _stunnedUntil = time + 220 + knock / 2;
      body.setVelocity(knockDir * knock, def.flying ? -60 : -120 - knock / 3);
    }
    if (hp <= 0) {
      _die();
      return true;
    }
    return false;
  }

  void _die() {
    alive = false;
    body.enable = false;
    _sync();
    final sc = def.scale;
    s.anim(260, (k) {
      sprite.alpha = 1 - k;
      sprite.scaleY = lerp(sc, 0.2 * sc, k);
    }, done: () => sprite.visible = false);
    s.delayedCall(def.respawnMs.toDouble(), respawn);
  }

  void respawn() {
    hp = def.hp.toDouble();
    sprite
      ..alpha = 1
      ..setScale(def.scale)
      ..visible = true
      ..setTint(null);
    body.enable = true;
    body.x = homeX + _offX;
    body.y = homeY + _offY;
    body.stop();
    _chilled = false;
    _slowUntil = 0;
    alive = true;
    _sync();
  }

  void _drawBar(ui.Canvas c, Shape _) {
    if (!alive) return;
    final top = y - sprite.displayHeight - 6;
    final w = def.boss ? 90.0 : jsRound(30 * def.scale).toDouble();
    c.drawRect(ui.Rect.fromLTWH(x - w / 2 - 1, top - 1, w + 2, 6), ui.Paint()..color = rgb(0x000000, 0.7));
    c.drawRect(ui.Rect.fromLTWH(x - w / 2, top, w * math.max(0, hp / def.hp), 4), ui.Paint()..color = rgb(0xe0414f));
  }
}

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
  late final Label tag;
  Label? bubble;
  Timer? _bubbleTimer;
  double _tx, _ty;
  int _facing;
  String _frame;
  double _arm;

  RemotePlayer(this.s, RemoteInfo info)
      : id = info.id,
        name = info.name,
        look = info.look,
        _gear = info.g,
        _helmet = info.h,
        _prefix = ensureHeroSet(info.h, info.look, info.g),
        _tx = info.x,
        _ty = info.y,
        _facing = info.f == -1 ? -1 : 1,
        _frame = heroFrameNames.contains(info.fr) ? info.fr : 'idle',
        _arm = info.arm {
    backArm = Sprite('${_prefix}back', -3, -22, originX: 0.5, originY: 0);
    bodyImg = Sprite('$_prefix$_frame', 0, 0, originX: 0.5, originY: 1);
    frontArm = Sprite('${_prefix}arm', 1, -22, originX: 0.5, originY: 0)..angle = _arm;
    rig = s.add(Group([backArm, bodyImg, frontArm], depth: 9))
      ..x = info.x
      ..y = info.y
      ..alpha = 0.92;
    tag = s.add(Label(name, info.x, info.y - 58, size: 11, color: 0x9fe0ff, depth: 19));
  }

  void setState(RemoteInfo r) {
    _tx = r.x;
    _ty = r.y;
    _facing = r.f == -1 ? -1 : 1;
    if (heroFrameNames.contains(r.fr)) _frame = r.fr;
    _arm = r.arm;
    if (r.h != _helmet || r.g != _gear) {
      _helmet = r.h;
      _gear = r.g;
      _prefix = ensureHeroSet(_helmet, look, _gear);
      frontArm.key = '${_prefix}arm';
      backArm.key = '${_prefix}back';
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
    rig.scaleX = _facing.toDouble();
    bodyImg.key = '$_prefix$_frame';
    frontArm.angle = lerp(frontArm.angle, _arm, math.min(1, delta / 60));
    tag.x = rig.x;
    tag.y = rig.y - 58;
    bubble?.x = rig.x;
    bubble?.y = rig.y - 74;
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
    _bubbleTimer?.remove();
    bubble?.destroy();
    tag.destroy();
    rig.destroy();
  }
}

Label speechBubble(double x, double y, String text) => Label(text, x, y,
    size: 11, color: 0x1b1b2a, stroke: 0, background: 0xf4efe0, padX: 6, padY: 4, wrapWidth: 200, depth: 31);
