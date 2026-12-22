import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart' show TextPainter, TextSpan, TextStyle, FontWeight, TextAlign, TextDirection, Shadow;

import '../art/painter.dart';
import '../art/textures.dart';
import '../core/config.dart';

// Pequeno motor 2D no estilo do Phaser (a versão web usa Phaser): objetos com
// profundidade, tweens, temporizadores, física AABB com plataformas de mão única e câmera.

final math.Random rnd = math.Random();

int between(int min, int max) => min + rnd.nextInt(max - min + 1);
double floatBetween(double min, double max) => min + rnd.nextDouble() * (max - min);
double lerp(double a, double b, double t) => a + (b - a) * t;
double radToDeg(double r) => r * 180 / math.pi;

// ---------- easing ----------

typedef Ease = double Function(double t);

double linear(double t) => t;
double cubicOut(double t) => 1 - math.pow(1 - t, 3).toDouble();
double quadIn(double t) => t * t;
double sineInOut(double t) => -(math.cos(math.pi * t) - 1) / 2;
double backOut(double t) {
  const s = 1.70158;
  final u = t - 1;
  return u * u * ((s + 1) * u + s) + 1;
}

// ---------- tweens e temporizadores ----------

class Tween {
  final double duration;
  final double delay;
  final Ease ease;
  final bool yoyo;
  final double hold;
  final int repeat; // -1 = para sempre
  final void Function(double k) update;
  final void Function()? onComplete;
  double _t = 0;
  int _done = 0;
  bool dead = false;

  Tween({
    required this.duration,
    required this.update,
    this.delay = 0,
    this.ease = linear,
    this.yoyo = false,
    this.hold = 0,
    this.repeat = 0,
    this.onComplete,
  });

  void stop() => dead = true;

  /// Avança [dt] milissegundos. Retorna true quando terminou.
  bool step(double dt) {
    if (dead) return true;
    _t += dt;
    if (_t < delay) return false;
    final local = _t - delay;
    final cycle = yoyo ? duration * 2 + hold : duration;
    if (local >= cycle) {
      if (repeat == -1 || _done < repeat) {
        _done++;
        _t = delay + (local - cycle);
        update(yoyo ? ease(0) : ease(1));
        return false;
      }
      update(yoyo ? ease(0) : ease(1));
      dead = true;
      onComplete?.call();
      return true;
    }
    double p;
    if (!yoyo || local <= duration) {
      p = duration <= 0 ? 1 : local / duration;
      update(ease(p.clamp(0, 1)));
    } else if (local <= duration + hold) {
      update(ease(1));
    } else {
      p = 1 - (local - duration - hold) / duration;
      update(ease(p.clamp(0, 1)));
    }
    return false;
  }
}

class Timer {
  double at;
  final void Function() fn;
  bool dead = false;
  Timer(this.at, this.fn);
  void remove() => dead = true;
}

// ---------- objetos desenháveis ----------

enum TintMode { multiply, fill }

abstract class Node {
  double x = 0, y = 0;
  double depth = 0;
  double alpha = 1;
  bool visible = true;
  bool dead = false;

  /// Preso à tela (sem rolar com a câmera).
  bool fixed = false;
  int seq = 0;

  void destroy() => dead = true;
  void render(ui.Canvas c);
}

final ui.Paint _imgPaint = ui.Paint()..filterQuality = ui.FilterQuality.none;

/// Imagem com origem, escala, rotação, transparência e tinta (como `Image` do Phaser).
class Sprite extends Node {
  String key;
  double originX, originY;
  double scaleX = 1, scaleY = 1;
  double angle = 0; // graus
  bool flipX = false;
  int? tint;
  TintMode tintMode = TintMode.multiply;
  bool additive = false;

  /// Tamanho de exibição forçado (opcional).
  double? displayW, displayH;

  Sprite(this.key, double x, double y, {this.originX = 0.5, this.originY = 0.5, double depth = 0}) {
    this.x = x;
    this.y = y;
    this.depth = depth;
  }

  ui.Image get image => Tex.get(key);
  double get width => image.width.toDouble();
  double get height => image.height.toDouble();
  double get displayHeight => (displayH ?? height) * scaleY.abs();

  Sprite setTint(int? color, [TintMode mode = TintMode.multiply]) {
    tint = color;
    tintMode = mode;
    return this;
  }

  void setScale(double s) {
    scaleX = s;
    scaleY = s;
  }

  @override
  void render(ui.Canvas c) {
    if (!visible || alpha <= 0) return;
    drawImageAt(
      c,
      image,
      x,
      y,
      originX,
      originY,
      scaleX * (flipX ? -1 : 1),
      scaleY,
      angle,
      alpha,
      tint,
      tintMode,
      additive,
      displayW,
      displayH,
    );
  }
}

void drawImageAt(
  ui.Canvas c,
  ui.Image img,
  double x,
  double y,
  double ox,
  double oy,
  double sx,
  double sy,
  double angleDeg,
  double alpha,
  int? tint,
  TintMode mode,
  bool additive, [
  double? dw,
  double? dh,
]) {
  final w = dw ?? img.width.toDouble();
  final h = dh ?? img.height.toDouble();
  c.save();
  c.translate(x, y);
  if (angleDeg != 0) c.rotate(degToRad(angleDeg));
  c.scale(sx, sy);
  final paint = _imgPaint;
  paint.color = ui.Color.fromARGB((alpha.clamp(0, 1) * 255).round(), 255, 255, 255);
  paint.colorFilter = tint == null
      ? null
      : ui.ColorFilter.mode(rgb(tint), mode == TintMode.fill ? ui.BlendMode.srcIn : ui.BlendMode.modulate);
  paint.blendMode = additive ? ui.BlendMode.plus : ui.BlendMode.srcOver;
  c.drawImageRect(
    img,
    ui.Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
    ui.Rect.fromLTWH(-ox * w, -oy * h, w, h),
    paint,
  );
  c.restore();
  paint.colorFilter = null;
  paint.blendMode = ui.BlendMode.srcOver;
}

/// Imagem repetida numa área (como `TileSprite`).
class TileArea extends Node {
  final String key;
  double w, h;
  double tileX = 0;
  TileArea(this.key, double x, double y, this.w, this.h, {double depth = 0}) {
    this.x = x;
    this.y = y;
    this.depth = depth;
  }

  @override
  void render(ui.Canvas c) {
    if (!visible || alpha <= 0) return;
    final img = Tex.get(key);
    final iw = img.width.toDouble();
    final ih = img.height.toDouble();
    final paint = _imgPaint..color = ui.Color.fromARGB((alpha * 255).round(), 255, 255, 255);
    // só os ladrilhos que aparecem (a área pode ter a largura do mapa inteiro)
    final area = ui.Rect.fromLTWH(x, y, w, h);
    final view = c.getLocalClipBounds().intersect(area);
    if (view.isEmpty) return;
    c.save();
    c.clipRect(area);
    final start = -(tileX % iw);
    final tx0 = start + math.max(0, ((view.left - x - start) / iw).floor()) * iw;
    final ty0 = ((view.top - y) / ih).floor() * ih;
    for (var ty = math.max(0.0, ty0); ty < h && y + ty < view.bottom; ty += ih) {
      for (var tx = tx0; tx < w && x + tx < view.right; tx += iw) {
        c.drawImage(img, ui.Offset(x + tx, y + ty), paint);
      }
    }
    c.restore();
  }
}

/// Desenho livre (formas, barras).
class Shape extends Node {
  void Function(ui.Canvas c, Shape self) draw;
  Shape(this.draw, {double depth = 0}) {
    this.depth = depth;
  }

  @override
  void render(ui.Canvas c) {
    if (!visible || alpha <= 0) return;
    draw(c, this);
  }
}

/// Elipse preenchida (marcas no chão, brilhos).
class Ellipse extends Node {
  double w, h;
  int color;
  double scaleX = 1, scaleY = 1;
  Ellipse(double x, double y, this.w, this.h, this.color, double alpha, {double depth = 0}) {
    this.x = x;
    this.y = y;
    this.alpha = alpha;
    this.depth = depth;
  }

  @override
  void render(ui.Canvas c) {
    if (!visible || alpha <= 0) return;
    c.drawOval(ui.Rect.fromCenter(center: ui.Offset(x, y), width: w * scaleX, height: h * scaleY), ui.Paint()..color = rgb(color, alpha));
  }
}

/// Texto com contorno (nomes, números de dano, placas).
class Label extends Node {
  String _text;
  double size;
  int color;
  bool bold;
  double stroke;
  int strokeColor;
  int? background;
  double backgroundAlpha;
  double originX, originY;
  double padX, padY;
  double? wrapWidth;
  double scaleBy = 1;
  TextPainter? _fillP, _strokeP;

  Label(
    this._text,
    double x,
    double y, {
    this.size = 12,
    this.color = 0xffffff,
    this.bold = false,
    this.stroke = 3,
    this.strokeColor = 0x000000,
    this.background,
    this.backgroundAlpha = 1,
    this.originX = 0.5,
    this.originY = 1,
    this.padX = 0,
    this.padY = 0,
    this.wrapWidth,
    double depth = 0,
  }) {
    this.x = x;
    this.y = y;
    this.depth = depth;
  }

  String get text => _text;
  set text(String v) {
    if (v == _text) return;
    _text = v;
    _fillP = null;
    _strokeP = null;
  }

  double get measuredWidth => (_fillP ??= _make(false)).width;
  double get measuredHeight => (_fillP ??= _make(false)).height;

  TextPainter _make(bool strokePass) {
    final style = TextStyle(
      fontSize: size,
      fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
      height: 1.15,
      color: strokePass ? null : rgb(color),
      foreground: strokePass
          ? (ui.Paint()
              ..style = ui.PaintingStyle.stroke
              ..strokeWidth = stroke
              ..strokeJoin = ui.StrokeJoin.round
              ..color = rgb(strokeColor))
          : null,
      shadows: const <Shadow>[],
    );
    final tp = TextPainter(
      text: TextSpan(text: _text, style: style),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    );
    tp.layout(maxWidth: wrapWidth ?? double.infinity);
    return tp;
  }

  double get width => (_fillP ??= _make(false)).width + padX * 2;
  double get height => (_fillP ??= _make(false)).height + padY * 2;

  @override
  void render(ui.Canvas c) {
    if (!visible || alpha <= 0 || _text.isEmpty) return;
    final f = _fillP ??= _make(false);
    final w = f.width + padX * 2;
    final h = f.height + padY * 2;
    final left = x - w * originX;
    final top = y - h * originY;
    if (scaleBy != 1) {
      c.save();
      c.translate(x, y);
      c.scale(scaleBy);
      c.translate(-x, -y);
    }
    if (alpha < 1) c.saveLayer(null, ui.Paint()..color = ui.Color.fromARGB((alpha * 255).round(), 0, 0, 0));
    if (background != null) {
      c.drawRRect(
        ui.RRect.fromRectAndRadius(ui.Rect.fromLTWH(left, top, w, h), const ui.Radius.circular(3)),
        ui.Paint()..color = rgb(background!, backgroundAlpha),
      );
    }
    if (stroke > 0) {
      final s = _strokeP ??= _make(true);
      s.paint(c, ui.Offset(left + padX, top + padY));
    }
    f.paint(c, ui.Offset(left + padX, top + padY));
    if (alpha < 1) c.restore();
    if (scaleBy != 1) c.restore();
  }
}

/// Grupo de objetos que se movem juntos (o rig do herói).
class Group extends Node {
  final List<Node> children;
  double scaleX = 1, scaleY = 1;
  double angle = 0;
  Group(this.children, {double depth = 0}) {
    this.depth = depth;
  }

  @override
  void render(ui.Canvas c) {
    if (!visible || alpha <= 0) return;
    c.save();
    c.translate(x, y);
    if (angle != 0) c.rotate(degToRad(angle));
    c.scale(scaleX, scaleY);
    if (alpha < 1) c.saveLayer(null, ui.Paint()..color = ui.Color.fromARGB((alpha * 255).round(), 0, 0, 0));
    for (final ch in children) {
      ch.render(c);
    }
    if (alpha < 1) c.restore();
    c.restore();
  }
}

// ---------- física ----------

class Rect {
  double x, y, w, h;
  Rect(this.x, this.y, this.w, this.h);
  double get left => x;
  double get right => x + w;
  double get top => y;
  double get bottom => y + h;
  bool overlaps(Rect b) => x < b.x + b.w && x + w > b.x && y < b.y + b.h && y + h > b.y;
}

class Solid {
  final Rect r;
  final bool oneWay;
  Solid(this.r, this.oneWay);
}

/// Corpo físico (caixa alinhada aos eixos). x/y = canto superior esquerdo.
class Body extends Rect {
  double vx = 0, vy = 0;
  double prevY = 0;
  bool allowGravity = true;
  double gravityY = 0;
  double maxVy = 10000;
  bool enable = true;
  bool blockedDown = false;
  bool blockedLeft = false, blockedRight = false;
  bool collideWorldX = false;
  bool collideWorldTop = false;
  double bounceY = 0;
  double dragX = 0;

  /// Chamado ao tocar uma plataforma de mão única: false deixa atravessar.
  bool Function(Body b, Solid s)? oneWayFilter;

  /// Projéteis: chamado ao bater em algo sólido (em vez de parar).
  void Function(Solid s)? onHitSolid;

  /// Atravessa tábuas finas (projéteis).
  bool ignoreOneWay = false;

  Body(super.x, super.y, super.w, super.h);

  double get centerX => x + w / 2;
  double get centerY => y + h / 2;

  void setVelocity(double x, double y) {
    vx = x;
    vy = y;
  }

  void stop() => setVelocity(0, 0);
}

class Physics {
  final List<Solid> solids = [];
  final List<Body> bodies = [];
  double worldW = 0;
  bool paused = false;
  double _acc = 0;
  static const double step = 1 / 60;

  void add(Body b) => bodies.add(b);
  void remove(Body b) => bodies.remove(b);

  void update(double dtSec) {
    if (paused) return;
    _acc = math.min(_acc + dtSec, step * 4);
    while (_acc >= step) {
      _acc -= step;
      for (final b in List.of(bodies)) {
        if (b.enable) _stepBody(b, step);
      }
    }
  }

  void _stepBody(Body b, double dt) {
    b.prevY = b.y;
    b.blockedDown = false;
    b.blockedLeft = false;
    b.blockedRight = false;
    if (b.allowGravity) b.vy += (gravity + b.gravityY) * dt;
    if (b.vy > b.maxVy) b.vy = b.maxVy;
    if (b.dragX > 0) {
      final d = b.dragX * dt;
      b.vx = b.vx.abs() <= d ? 0 : b.vx - d * b.vx.sign;
    }

    // eixo x: só os blocos de terreno seguram
    final prevX = b.x;
    b.x += b.vx * dt;
    for (final s in solids) {
      if (s.oneWay || !b.overlaps(s.r)) continue;
      if (b.onHitSolid != null) {
        b.onHitSolid!(s);
        return;
      }
      if (b.vx > 0 && prevX + b.w <= s.r.left + 0.5) {
        b.x = s.r.left - b.w;
        b.vx = 0;
        b.blockedRight = true;
      } else if (b.vx < 0 && prevX >= s.r.right - 0.5) {
        b.x = s.r.right;
        b.vx = 0;
        b.blockedLeft = true;
      }
    }
    if (b.collideWorldX) {
      if (b.x < 0) {
        b.x = 0;
        if (b.vx < 0) b.vx = 0;
      } else if (b.x + b.w > worldW) {
        b.x = worldW - b.w;
        if (b.vx > 0) b.vx = 0;
      }
    }

    // eixo y
    b.y += b.vy * dt;
    for (final s in solids) {
      if (!b.overlaps(s.r)) continue;
      if (s.oneWay) {
        if (b.ignoreOneWay) continue;
        if (b.vy < 0 || b.prevY + b.h > s.r.top + 6) continue;
        if (b.oneWayFilter != null && !b.oneWayFilter!(b, s)) continue;
      }
      if (b.onHitSolid != null) {
        b.onHitSolid!(s);
        return;
      }
      if (b.vy >= 0 && b.prevY + b.h <= s.r.top + 8) {
        b.y = s.r.top - b.h;
        b.vy = b.bounceY > 0 && b.vy > 60 ? -b.vy * b.bounceY : 0;
        b.blockedDown = true;
      } else if (b.vy < 0 && b.prevY >= s.r.bottom - 8) {
        b.y = s.r.bottom;
        b.vy = 0;
      } else if (!s.oneWay) {
        // preso dentro do bloco (ex.: depois de um empurrão): sobe para a superfície
        b.y = s.r.top - b.h;
        b.vy = math.min(0, b.vy);
        b.blockedDown = true;
      }
    }
    if (b.collideWorldTop && b.y < 0) {
      b.y = 0;
      if (b.vy < 0) b.vy = 0;
    }
  }
}

// ---------- câmera ----------

class Camera {
  double scrollX = 0;
  double viewW = 960;
  double worldW = 960;
  double _shakeUntil = 0;
  double _shakeIntensity = 0;
  double shakeX = 0, shakeY = 0;

  /// 0 = transparente, 1 = tela preta.
  double fade = 0;

  void follow(double targetX, double dtMs, {bool snap = false}) {
    final want = targetX - viewW / 2;
    if (snap) {
      scrollX = want;
    } else {
      final k = 1 - math.pow(1 - 0.12, dtMs / 16.67).toDouble();
      scrollX += (want - scrollX) * k;
    }
    clamp();
  }

  void clamp() {
    final maxX = math.max(0.0, worldW - viewW);
    scrollX = scrollX.clamp(0, maxX);
  }

  void shake(double now, double ms, double intensity) {
    if (now + ms > _shakeUntil || intensity > _shakeIntensity) {
      _shakeUntil = now + ms;
      _shakeIntensity = intensity;
    }
  }

  void updateShake(double now) {
    if (now < _shakeUntil) {
      shakeX = (rnd.nextDouble() * 2 - 1) * viewW * _shakeIntensity;
      shakeY = (rnd.nextDouble() * 2 - 1) * gameHeight * _shakeIntensity;
    } else {
      shakeX = 0;
      shakeY = 0;
      _shakeIntensity = 0;
    }
  }
}

// ---------- palco: lista de desenho, relógio, tweens e física ----------

class Stage {
  double now = 0;
  final List<Node> nodes = [];
  final List<Tween> tweens = [];
  final List<Timer> timers = [];
  final Physics physics = Physics();
  final Camera camera = Camera();
  int _seq = 0;
  bool _dirty = false;

  T add<T extends Node>(T n) {
    n.seq = _seq++;
    nodes.add(n);
    _dirty = true;
    return n;
  }

  Tween tween(Tween t) {
    tweens.add(t);
    return t;
  }

  /// Atalho: anima de 0 a 1 em [ms] milissegundos.
  Tween anim(
    double ms,
    void Function(double k) update, {
    Ease ease = linear,
    double delay = 0,
    bool yoyo = false,
    double hold = 0,
    int repeat = 0,
    void Function()? done,
  }) => tween(Tween(duration: ms, update: update, ease: ease, delay: delay, yoyo: yoyo, hold: hold, repeat: repeat, onComplete: done));

  Timer delayedCall(double ms, void Function() fn) {
    final t = Timer(now + ms, fn);
    timers.add(t);
    return t;
  }

  /// Avança o relógio, os temporizadores e os tweens.
  void tickClock(double dtMs) {
    now += dtMs;
    if (timers.isNotEmpty) {
      final due = timers.where((t) => !t.dead && t.at <= now).toList()..sort((a, b) => a.at.compareTo(b.at));
      timers.removeWhere((t) => t.dead || t.at <= now);
      for (final t in due) {
        if (!t.dead) t.fn();
      }
    }
    if (tweens.isNotEmpty) {
      for (final t in List.of(tweens)) {
        if (t.step(dtMs)) tweens.remove(t);
      }
    }
  }

  void clear() {
    nodes.clear();
    tweens.clear();
    timers.clear();
    physics.bodies.clear();
    physics.solids.clear();
  }

  void render(ui.Canvas c, double scale) {
    if (_dirty || nodes.any((n) => n.dead)) {
      nodes.removeWhere((n) => n.dead);
      _dirty = false;
    }
    nodes.sort((a, b) {
      final d = a.depth.compareTo(b.depth);
      return d != 0 ? d : a.seq.compareTo(b.seq);
    });
    c.save();
    c.scale(scale);
    final cam = camera;
    final viewR = ui.Rect.fromLTWH(cam.scrollX - 200, -200, cam.viewW + 400, gameHeight + 400);
    for (final n in nodes) {
      if (!n.visible) continue;
      c.save();
      if (n.fixed) {
        c.translate(cam.shakeX, cam.shakeY);
      } else {
        if (n is Sprite && !viewR.contains(ui.Offset(n.x, n.y))) {
          c.restore();
          continue;
        }
        c.translate(-cam.scrollX + cam.shakeX, cam.shakeY);
      }
      n.render(c);
      c.restore();
    }
    if (cam.fade > 0) {
      c.drawRect(
        ui.Rect.fromLTWH(-10, -10, cam.viewW + 20, gameHeight + 20),
        ui.Paint()..color = ui.Color.fromARGB((cam.fade.clamp(0, 1) * 255).round(), 0, 0, 0),
      );
    }
    c.restore();
  }
}
