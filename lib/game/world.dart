import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';

import '../art/painter.dart';
import '../art/scenery.dart';
import '../art/textures.dart';
import '../core/config.dart';
import '../core/items.dart';
import '../core/phases.dart';
import '../core/powers.dart';
import '../core/rng.dart';
import '../core/state.dart';
import '../net/realtime.dart';
import 'ambient.dart';
import 'enemy.dart';
import 'engine.dart';
import 'player.dart';

// física das flechas: gravidade própria (mais leve que a do mundo) e alcance
const double arrowSpeed = 720;
const double arrowGravity = 650;
const double arrowRange = 640;
const int manaRegenDelayMs = 3000;
const double arrowFullDamageRange = 320;
const double fireballSpeed = 440;
const double fireballRange = 560;
const double fireballSplash = 46;

/// Abas do painel do personagem.
enum PanelTab { atributos, poderes, equipamento, inventario, bestiario }

enum ShopVendor { bento, acougue }

/// Comandos dos controles (toque ou teclado), lidos a cada quadro.
class GameInput {
  bool left = false, right = false, up = false, down = false;
  bool jump = false;
  bool attack = false;
  // toques únicos
  bool dash = false, interact = false, run = false;
  final Set<PowerKey> powers = {};
  final Set<int> quick = {};

  void clearTaps() {
    dash = false;
    interact = false;
    run = false;
    powers.clear();
    quick.clear();
  }

  void releaseAll() {
    left = right = up = down = jump = attack = false;
    clearTaps();
  }
}

/// O que a tela do jogo precisa abrir quando o mundo pede.
class WorldHooks {
  final void Function(PanelTab tab) openPanel;
  final void Function(ShopVendor vendor, int phase) openShop;
  final void Function() openBank;
  final void Function() openPortalMenu;
  const WorldHooks({required this.openPanel, required this.openShop, required this.openBank, required this.openPortalMenu});
}

class _Aim {
  final double x, y;
  const _Aim(this.x, this.y);
}

class _Proj {
  final Sprite sprite;
  final Body body;
  final String kind;
  final double damage;
  final int dir;
  final double originX, originY;
  final int pierce;
  final double slow;
  final Set<Enemy> hit = {};
  bool active = true;
  bool stuck = false;
  _Proj(this.sprite, this.body, this.kind, this.damage, this.dir,
      {this.originX = 0, this.originY = 0, this.pierce = 0, this.slow = 0});
}

class _Pickup {
  final Sprite sprite;
  final Body body;
  final String key;
  int value;
  final double readyAt;
  bool active = true;
  _Pickup(this.sprite, this.body, this.key, this.value, this.readyAt);
}

class _Interaction {
  final String label;
  final void Function() action;
  const _Interaction(this.label, this.action);
}

/// O mundo do jogo: uma zona por vez (vila ou área de fase).
class WorldGame extends Game {
  final GameInput input = GameInput();
  WorldHooks? hooks;

  final Stage s = Stage();
  late ZoneDef zone;
  late Player player;
  final List<Enemy> enemies = [];
  final List<_Proj> _projectiles = [];
  final List<_Pickup> _pickups = [];
  final List<({Sprite sprite, int index})> _portals = [];
  final List<({Sprite sprite, NpcId id})> _npcs = [];
  final List<({TileArea obj, double factor, double drift})> _parallax = [];
  final Map<int, RemotePlayer> _remotes = {};
  Ambient? _ambient;
  late Label _hint;
  late Label _nameTag;
  Sprite? _sky, _sun, _vignette;
  Label? _myBubble;
  StreamSubscription<NetEvent>? _netSub;

  // estado visível para o HUD
  final ValueNotifier<String?> hint = ValueNotifier(null);
  final ValueNotifier<String> zoneLabel = ValueNotifier('');
  final ValueNotifier<int> roomCount = ValueNotifier(1);
  final ValueNotifier<bool> netOnline = ValueNotifier(false);
  final ValueNotifier<int> hudTick = ValueNotifier(0);
  final Map<PowerId, double> cooldownsUntil = {};
  final Map<PowerId, double> cooldownsTotal = {};
  double buffUntil = 0;
  double get now => s.now;
  double get itemReadyAt => _nextItemAt;
  double get dashReadyAt => _ready ? player.dashReadyAt : 0;

  bool halted = false;
  bool _ready = false;
  bool _transitioning = false;
  int _generation = 0;
  double _viewW = 960;
  double _scale = 1;

  double _nextAttackAt = 0;
  double _nextItemAt = 0;
  ({double until, double bonus, double reduce}) _buff = (until: 0, bonus: 0, reduce: 0);
  double _dashMult = 1.8;
  double _fullBagWarnAt = 0;
  double _lastHurtAt = -99999;
  final Set<Enemy> _dashHits = {};
  int _comboStep = -1;
  double _comboUntil = 0;
  double _dashUntil = 0;
  double _lastNetSend = 0;
  String _lastNetPayload = '';
  double _safeX = 0, _safeY = 0;
  double _regenAcc = 0;
  double _hudAcc = 0;
  bool _prevUp = false;

  // ---------- ciclo do Flame ----------

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _scale = size.y / gameHeight;
    _viewW = size.x / _scale;
    s.camera.viewW = _viewW;
    s.camera.clamp();
    _layoutBackground();
  }

  @override
  void update(double dt) {
    if (!_ready || halted) return;
    final delta = math.min(dt, 0.05) * 1000;
    s.tickClock(delta);
    s.physics.update(delta / 1000);
    _tick(s.now, delta);
    s.camera.updateShake(s.now);
    _hudAcc += delta;
    if (_hudAcc > 100) {
      _hudAcc = 0;
      hudTick.value++;
    }
  }

  @override
  void render(ui.Canvas canvas) {
    if (!_ready) return;
    s.render(canvas, _scale);
  }

  // ---------- início de cada zona ----------

  /// Monta uma zona. [portal]: chegar por este portal; [spot]: ponto salvo; [spawnX]: coluna.
  void start({String? zoneId, int? portal, (int, int)? spot, int? spawnX}) {
    _generation++;
    _netSub?.cancel();
    for (final r in _remotes.values) {
      r.destroy();
    }
    _remotes.clear();
    s.clear();
    enemies.clear();
    _projectiles.clear();
    _pickups.clear();
    _portals.clear();
    _npcs.clear();
    _parallax.clear();
    _dashHits.clear();
    _myBubble = null;
    _dashUntil = 0;
    _comboStep = -1;
    _transitioning = false;
    input.releaseAll();

    zone = getZone(zoneId ?? state.data.zone);
    final arrival = portal != null && portal < zone.portals.length ? zone.portals[portal] : null;
    final sx = arrival != null ? arrival.x + (arrival.index == 0 && zone.phase > 0 ? 2 : -2) : (spawnX ?? 4);
    final spawnRow = arrival?.y ?? groundRow;
    (double, double)? spotPx = arrival != null || spawnX != null || spot == null ? null : (spot.$1.toDouble(), spot.$2.toDouble());

    state.setZone(zone.id);
    final worldW = zone.widthTiles * tile;
    s.physics.worldW = worldW;
    s.camera.worldW = worldW;
    s.camera.viewW = _viewW;

    _buildBackground();
    _buildPlatforms();
    _buildPortals();
    _buildVillage();

    final worldMax = zone.widthTiles * tile - tile;
    if (spotPx != null) {
      final px = spotPx.$1.clamp(tile, worldMax);
      final py = spotPx.$2;
      Platform? land;
      for (final p in zone.platforms) {
        if (!p.oneWay && px >= p.x * tile && px < (p.x + p.w) * tile) {
          land = p;
          break;
        }
      }
      final onPlank = zone.platforms.any((p) => p.oneWay && px >= p.x * tile && px < (p.x + p.w) * tile && (p.y * tile - py).abs() < 4);
      if (onPlank) {
        spotPx = (px, py);
      } else {
        spotPx = land != null ? (px, math.min(py, land.y * tile)) : null;
      }
    }
    player = spotPx != null
        ? Player(s, spotPx.$1, spotPx.$2.clamp(tile, groundRow * tile))
        : Player(s, sx * tile + tile / 2, spawnRow * tile);
    player.body.oneWayFilter = (b, sol) => s.now >= player.dropUntil;
    if (spotPx != null) player.invulnerableUntil = s.now + 2000;
    _safeX = player.x;
    _safeY = player.y;
    _nameTag = s.add(Label(state.character.name, player.x, player.y - 56, size: 11, color: 0xfff7c2, depth: 20));

    for (final spawn in zone.spawns) {
      final e = Enemy(s, spawn);
      if (e.def.boss) e.onSlam = _golemSlam;
      e.body.oneWayFilter = (b, sol) => true;
      enemies.add(e);
    }

    _hint = s.add(Label('', 0, 0, size: 12, color: 0xfff7c2, stroke: 0, background: 0x000000, backgroundAlpha: 0.67, padX: 6, padY: 3, depth: 30))
      ..visible = false;

    s.camera.follow(player.x, 16, snap: true);
    s.camera.fade = 1;
    s.anim(250, (k) => s.camera.fade = 1 - k);

    if (zone.phase > 0 && state.discoverPortal(zone.phase, (zone.area ?? 1) - 1) && (zone.area ?? 1) == 1) {
      state.message('Nova fase alcançada: ${phaseName(zone.phase)}! O portal da vila já leva até aqui.', 0xd8c8ff);
    }

    _setupNet();
    zoneLabel.value = zone.name;
    cooldownsUntil.clear();
    buffUntil = 0;
    _buff = (until: 0, bonus: 0, reduce: 0);
    _ready = true;
    state.message('Você chegou em ${zone.name}.', 0x9fe0ff);
    state.changed();
  }

  // ---------- construção da zona ----------

  void _buildBackground() {
    final t = zone.theme;
    final n = t.name;
    final art = themeArt[t]!;
    _sky = s.add(Sprite('ceu_$n', 0, 0, originX: 0, originY: 0, depth: -20)..fixed = true);
    _sun = art.sun != null ? (s.add(Sprite('sol_$n', 0, gameHeight * art.sun!.y, depth: -19)..fixed = true)) : null;
    void layer(String key, double y, double factor, double depth, [double drift = 0, double alpha = 1]) {
      final img = Tex.get(key);
      final obj = s.add(TileArea(key, 0, y, _viewW, img.height.toDouble(), depth: depth)
        ..fixed = true
        ..alpha = alpha);
      _parallax.add((obj: obj, factor: factor, drift: drift));
    }

    const base = gameHeight - 320;
    if (art.clouds != null) layer('nuvens_$n', 10, 0.06, -18, 0.004);
    if (Tex.has('teto_$n')) layer('teto_$n', 0, 0.2, -16);
    layer('longe_$n', base, 0.12, -17);
    layer('meio_$n', base, 0.3, -15);
    if (art.fog != null) layer('nevoa_$n', gameHeight - 260, 0.45, -14, 0.012, 0.9);
    layer('perto_$n', base, 0.55, -13);
    _vignette = art.vignette != null
        ? (s.add(Sprite('vinheta', 0, 0, originX: 0, originY: 0, depth: 28)
          ..fixed = true
          ..alpha = art.vignette!))
        : null;
    _ambient = s.add(Ambient(art.particles, () => _viewW)..fixed = true);
    _layoutBackground();
  }

  void _layoutBackground() {
    if (!_ready && _sky == null) return;
    _sky?.displayW = _viewW;
    _sky?.displayH = gameHeight;
    final sun = themeArt[zone.theme]?.sun;
    if (sun != null) _sun?.x = _viewW * sun.x;
    _vignette?.displayW = _viewW;
    _vignette?.displayH = gameHeight;
    for (final p in _parallax) {
      p.obj.w = _viewW;
    }
  }

  void _buildPlatforms() {
    final t = zone.theme.name;
    final grounds = zone.platforms.where((p) => !p.oneWay).toList();
    double groundTop(double px) {
      for (final g in grounds) {
        if (px >= g.x * tile && px < (g.x + g.w) * tile) return g.y * tile;
      }
      return gameHeight + 20;
    }

    final supportDraws = <void Function(Gfx g)>[];
    for (final p in zone.platforms) {
      final x = p.x * tile;
      final y = p.y * tile;
      final w = p.w * tile;
      if (p.oneWay) {
        s.add(TileArea('plat_$t', x, y, w, 16, depth: 2));
        s.physics.solids.add(Solid(Rect(x, y, w, 14), true));
        supportDraws.add((g) => _drawSupport(g, p, groundTop));
        continue;
      }
      final h = gameHeight - y + tile;
      s.physics.solids.add(Solid(Rect(x, y, w, h), false));
      s.add(TileArea('chao_$t', x, y, w, tile, depth: 2));
      s.add(TileArea('chao_fundo_$t', x, y + tile, w, h - tile, depth: 2));
      s.add(TileArea('chao_borda_$t', x, y + 6, 4, h, depth: 2));
      s.add(TileArea('chao_borda_$t', x + w - 4, y + 6, 4, h, depth: 2));
      if (p.kind == PlatformKind.pillar) {
        supportDraws.add((g) {
          g.fillStyle(0x000000, 0.25);
          for (var k = y + tile + 10; k < gameHeight; k += 26) {
            g.fillRect(x + 6 + ((k / 26) % 2) * 10, k, 8, 2);
          }
        });
      }
    }
    s.add(Shape((c, _) {
      final g = Gfx(c);
      for (final d in supportDraws) {
        d(g);
      }
    }, depth: 1));
    _buildDecorations(grounds);
  }

  void _drawSupport(Gfx g, Platform p, double Function(double) groundTop) {
    final t = zone.theme;
    final x = p.x * tile;
    final y = p.y * tile + 14;
    final w = p.w * tile;
    if (p.kind == PlatformKind.bridge) {
      final top = p.y * tile - 22;
      g.fillStyle(0x5a3a1e);
      g.fillRect(x + 2, top, 6, 24);
      g.fillRect(x + w - 8, top, 6, 24);
      g.lineStyle(2, 0xc8a070);
      g.beginPath();
      g.moveTo(x + 5, top + 2);
      for (var k = 1; k <= 12; k++) {
        final f = k / 12;
        g.lineTo(x + 5 + (w - 10) * f, top + 2 + math.sin(f * math.pi) * 10);
      }
      g.strokePath();
      return;
    }
    if (t == ThemeId.campos || t == ThemeId.deserto) {
      final wood = t == ThemeId.deserto ? 0x9a6a3a : 0x7a5230;
      for (final px in [x + 6, x + w - 12]) {
        final bottom = groundTop(px + 3);
        g.fillStyle(0x2a1a0c);
        g.fillRect(px - 1, y, 8, bottom - y);
        g.fillStyle(wood);
        g.fillRect(px, y, 6, bottom - y);
      }
      final mid = math.min(groundTop(x + 8), groundTop(x + w - 8));
      if (mid < gameHeight && mid - y > 40) {
        g.lineStyle(4, wood);
        g.lineBetween(x + 9, y + 6, x + w - 9, mid - 6);
      }
    } else if (t == ThemeId.floresta || t == ThemeId.pantano) {
      final cx = x + w / 2;
      final bottom = groundTop(cx);
      final bark = t == ThemeId.pantano ? 0x4a4030 : 0x5a3a22;
      g.fillStyle(0x1e140c);
      g.fillRect(cx - 10, y - 4, 20, bottom - y + 4);
      g.fillStyle(bark);
      g.fillRect(cx - 8, y - 4, 16, bottom - y + 4);
      g.fillStyle(0x000000, 0.2);
      for (var k = y + 10; k < bottom; k += 18) {
        g.fillRect(cx - 4, k, 3, 8);
      }
      final leaf = t == ThemeId.pantano ? 0x5f7a3a : 0x3f8a3a;
      g.fillStyle(leaf);
      for (final ex in [x + 4, x + w - 4]) {
        g.fillCircle(ex, y - 18, 10);
        g.fillCircle(ex - 8, y - 12, 8);
        g.fillCircle(ex + 8, y - 12, 8);
      }
      if (t == ThemeId.pantano) {
        g.fillStyle(0x6a8a3a);
        for (var k = x + 6; k < x + w; k += 14) {
          g.fillRect(k, y, 2, 10 + ((k / 14) % 3) * 6);
        }
      }
    } else if (t == ThemeId.neve) {
      g.fillStyle(0x9adcf0, 0.9);
      for (var k = x + 4; k < x + w - 4; k += 9) {
        final len = 8 + ((k * 7) % 14);
        g.fillTriangle(k, y - 2, k + 7, y - 2, k + 3, y + len);
      }
    } else {
      final rock = t == ThemeId.vulcao ? 0x2a1a1a : 0x3a3450;
      g.fillStyle(rock);
      final steps = math.max(2, (w / 18).floor());
      for (var k = 0; k < steps; k++) {
        final kx = x + (k * w) / steps;
        final kw = w / steps;
        g.fillTriangle(kx, y - 2, kx + kw, y - 2, kx + kw / 2, y + 16 + ((k * 13) % 22));
      }
      if (t == ThemeId.vulcao) {
        g.fillStyle(0xff6a1a, 0.8);
        g.fillRect(x + w / 2 - 1, y + 2, 2, 10);
      }
    }
  }

  void _buildDecorations(List<Platform> grounds) {
    final t = zone.theme.name;
    final rand = SeededRandom(['deco-${zone.id}']);
    bool blocked(double px) =>
        zone.portals.any((p) => (p.x * tile + tile / 2 - px).abs() < 50) || zone.buildings.any((b) => (b.x * tile - px).abs() < 90);
    for (final g in grounds) {
      for (var px = g.x * tile + 10; px < (g.x + g.w) * tile - 10; px += rand.between(40, 110)) {
        if (blocked(px)) continue;
        final key = 'deco_${t}_${rand.between(0, decoCount - 1)}';
        final front = rand.frac() < 0.18;
        s.add(Sprite(key, px, g.y * tile + 2, originX: 0.5, originY: 1, depth: front ? 11 : 3)
          ..alpha = front ? 0.85 : 1
          ..flipX = rand.frac() < 0.5);
      }
    }
  }

  void _buildPortals() {
    for (final portal in zone.portals) {
      final x = portal.x * tile + tile / 2;
      final ground = (portal.y ?? groundRow) * tile;
      final glow = s.add(Ellipse(x, ground, 90, 18, 0xb08cff, 0.35, depth: 4));
      s.anim(900, (k) => glow.alpha = lerp(0.35, 0.15, k), yoyo: true, repeat: -1);
      final sprite = s.add(Sprite('portal', x, ground, originX: 0.5, originY: 1, depth: 5));
      s.anim(700, (k) => sprite.scaleX = lerp(1, 0.85, k), yoyo: true, repeat: -1);
      s.add(Label(_portalLabel(portal.index), x, ground - 96, size: 12, color: 0xe6dcff, depth: 6));
      _portals.add((sprite: sprite, index: portal.index));
    }
  }

  void _buildVillage() {
    const ground = groundRow * tile;
    const npcOffset = {BuildingKind.barraca: 0.0, BuildingKind.banco: -64.0, BuildingKind.acougue: 74.0};
    const signY = {BuildingKind.banco: 108.0, BuildingKind.acougue: 113.0};
    for (final b in zone.buildings) {
      final x = b.x * tile + tile / 2;
      final depth = b.kind == BuildingKind.poste || b.kind == BuildingKind.cerca ? 5.0 : 3.0;
      s.add(Sprite(b.kind.name, x, ground, originX: 0.5, originY: 1, depth: depth));
      if (b.sign != null) {
        s.add(Label(b.sign!, x, ground - (signY[b.kind] ?? 100),
            size: b.kind == BuildingKind.banco ? 11 : 12,
            bold: true,
            stroke: 0,
            color: b.kind == BuildingKind.banco ? 0x3a2a1d : 0x5e1f18,
            originY: 0.5,
            depth: 4));
      }
      if (b.npc == null) continue;
      final def = npcs[b.npc]!;
      final nx = x + (npcOffset[b.kind] ?? 0);
      final sprite = s.add(Sprite('${def.texture}_0', nx, ground - 2, originX: 0.5, originY: 1, depth: 6))
        ..flipX = nx > x || b.kind == BuildingKind.barraca;
      s.anim(600 + rnd.nextDouble() * 200, (k) => sprite.y = lerp(ground - 2, ground - 5, k), yoyo: true, repeat: -1);
      s.add(Label(def.name, nx, ground - 52, size: 12, color: 0xffd34d, depth: 7));
      _npcs.add((sprite: sprite, id: b.npc!));
    }
    if (zone.safeUntil != null) {
      s.add(Label('← Área segura\nMonstros →', zone.safeUntil! * tile - tile * 2, ground - 70, size: 12, bold: true, color: 0xfff7c2, depth: 7));
    }
  }

  // ---------- loop ----------

  void _tick(double time, double delta) {
    if (_transitioning) {
      _syncSprites();
      return;
    }
    final near = _nearbyInteraction();
    final upPressed = input.interact || (input.up && !_prevUp);
    _prevUp = input.up;
    if (near != null && upPressed) {
      input.clearTaps();
      near.action();
      return;
    }
    _hint.visible = near != null;
    if (near != null) {
      _hint
        ..text = near.label
        ..x = player.x
        ..y = player.y - 76;
    }
    if (hint.value != near?.label) hint.value = near?.label;

    if (input.run) {
      final dir = input.left ? -1 : (input.right ? 1 : player.facing);
      player.startRun(dir);
    }
    final pin = PlayerInput()
      ..left = input.left
      ..right = input.right
      ..jump = input.jump || (input.up && near == null)
      ..drop = input.down;
    player.move(pin, time, delta);

    if (input.dash && player.dash(time)) _comboStep = -1;
    if (input.attack) _attack(time);
    for (final k in input.powers) {
      _castPower(k, time);
    }
    for (final q in input.quick) {
      _useQuick(q, time);
    }
    input.clearTaps();

    if (time < _dashUntil) _dashStrike(time);
    _syncNet(time, delta);
    _nameTag
      ..x = player.x
      ..y = player.rig.y - 58;

    for (final e in enemies) {
      e.tick(time, delta, player);
      if (e.alive && e.y > gameHeight + 80) e.respawn();
    }
    _overlaps(time);
    _syncSprites();

    s.camera.follow(player.x, delta);
    final cam = s.camera;
    for (final p in _parallax) {
      p.obj.tileX = cam.scrollX * p.factor + time * p.drift;
    }
    _ambient?.update(delta);

    if (player.onGround && time - _lastHurtAt > 500) {
      _safeX = player.x;
      _safeY = player.y;
      state.setSpot(_safeX, _safeY);
    }
    if (player.y > gameHeight + 60) _fellInPit();

    _regenAcc += delta;
    if (_regenAcc >= 1000) {
      _regenAcc -= 1000;
      _regen();
    }
  }

  void _syncSprites() {
    for (final p in _projectiles) {
      if (!p.active) continue;
      p.sprite.x = p.body.centerX;
      p.sprite.y = p.body.centerY;
      if (p.kind == 'flecha' && p.body.enable) p.sprite.angle = radToDeg(math.atan2(p.body.vy, p.body.vx));
    }
    for (final it in _pickups) {
      it.sprite.x = it.body.centerX;
      it.sprite.y = it.body.centerY;
    }
    for (final e in enemies) {
      if (e.alive) {
        e.sprite.x = e.x;
        e.sprite.y = e.y;
      }
    }
  }

  void _overlaps(double time) {
    final pb = player.body;
    for (final e in enemies) {
      if (e.alive && e.body.enable && pb.overlaps(e.body)) _touchEnemy(e);
    }
    for (final p in List.of(_projectiles)) {
      if (!p.active || !p.body.enable) continue;
      for (final e in enemies) {
        if (!p.active) break;
        if (e.alive && e.body.enable && p.body.overlaps(e.body)) _projectileHit(p, e);
      }
    }
    for (final it in List.of(_pickups)) {
      if (it.active && pb.overlaps(it.body)) _collect(it);
    }
  }

  _Interaction? _nearbyInteraction() {
    final px = player.x;
    final py = player.y;
    for (final p in _portals) {
      if ((p.sprite.x - px).abs() < 34 && (p.sprite.y - py).abs() < 50) {
        return _Interaction('Usar portal', () => _usePortal(p.index));
      }
    }
    for (final n in _npcs) {
      if ((n.sprite.x - px).abs() < 46 && (n.sprite.y - py).abs() < 50) {
        return _Interaction(npcs[n.id]!.prompt, () => _talkTo(n.id));
      }
    }
    return null;
  }

  // ---------- combate ----------

  ({int dmg, bool crit}) _roll(double base) {
    final crit = rnd.nextDouble() < state.critChance;
    final buff = s.now < _buff.until ? 1 + _buff.bonus : 1;
    final dmg = math.max(1, jsRound(base * state.damageMult * buff * floatBetween(0.85, 1.15) * (crit ? 1.6 : 1)));
    return (dmg: dmg, crit: crit);
  }

  /// Mira automática: o monstro vivo mais próximo à frente.
  _Aim? _autoAim(double range) {
    final p = player;
    Enemy? best;
    var bestDist = double.infinity;
    for (final e in enemies) {
      if (!e.alive) continue;
      final dx = (e.body.centerX - p.x) * p.facing;
      final dy = e.body.centerY - (p.y - 22);
      if (dx < -8 || dx > range || dy.abs() > 260) continue;
      final d = math.sqrt(dx * dx + dy * dy);
      if (d < bestDist) {
        bestDist = d;
        best = e;
      }
    }
    return best != null ? _Aim(best.body.centerX, best.body.centerY) : null;
  }

  void _attack(double time) {
    if (time < _nextAttackAt || player.isDashing || time < player.lockedUntil) return;
    final helmet = state.helmet;
    final p = player;
    if (helmet.id == HelmetId.guerreiro) {
      _comboStep = time < _comboUntil ? (_comboStep + 1) % 3 : 0;
      final step = _comboStep;
      final finisher = step == 2;
      _nextAttackAt = time + (finisher ? 460 : 250) * state.attackCooldownMult;
      _comboUntil = finisher ? 0 : time + 520;
      p.slash(step);
      _later(finisher ? 40 : 60, () => _swordHit(step));
    } else if (helmet.id == HelmetId.arqueiro) {
      _nextAttackAt = time + helmet.attackCooldown * state.attackCooldownMult;
      final target = _autoAim(arrowRange);
      final shot = _arrowLaunch(target);
      p.shootPose(shot.armAngle);
      _later(60, () {
        final tip = p.weaponTipAt(shot.armAngle);
        _flash(tip.x, tip.y, 0xf2e6a0, 0.6);
        _fireArrow(tip.x, tip.y, shot.angle, state.attack.toDouble());
      });
    } else {
      if (!state.useMp(mageAttackMp.toDouble())) {
        state.message('Sem mana! Use uma poção ou troque de capacete.', 0x9fb8ff);
        _nextAttackAt = time + 400;
        return;
      }
      _nextAttackAt = time + helmet.attackCooldown * state.attackCooldownMult;
      final target = _autoAim(fireballRange);
      final armAngle = target != null ? p.aimAngle(target.x, target.y) : -95.0;
      p.castPose(angle: armAngle);
      _later(110, () {
        final tip = p.weaponTipAt(armAngle);
        _flash(tip.x, tip.y, 0xffb03a, 1);
        final angle = target != null ? math.atan2(target.y - tip.y, target.x - tip.x) : (p.facing == 1 ? 0.0 : math.pi);
        _fireFireball(tip.x, tip.y, angle, state.attack * 1.4 * (1 + state.passive(PowerId.chama_viva, 'bonus')));
      });
    }
  }

  /// Chamada atrasada que não roda se a zona mudou nesse meio tempo.
  void _later(double ms, void Function() fn) {
    final gen = _generation;
    s.delayedCall(ms, () {
      if (gen == _generation && player.active) fn();
    });
  }

  ({double angle, double armAngle}) _arrowLaunch(_Aim? target) {
    final p = player;
    if (target == null) {
      final angle = p.facing == 1 ? -0.06 : math.pi + 0.06;
      return (angle: angle, armAngle: -93);
    }
    final from = p.weaponTipAt(p.aimAngle(target.x, target.y));
    final dx = target.x - from.x;
    final side = dx >= 0 ? 1 : -1;
    final bigX = math.max(1.0, dx.abs());
    final h = from.y - target.y;
    const v = arrowSpeed;
    const g = arrowGravity;
    final disc = math.pow(v, 4) - g * (g * bigX * bigX + 2 * h * v * v);
    final elev = disc >= 0 ? math.atan((v * v - math.sqrt(disc)) / (g * bigX)) : math.pi / 4;
    final angle = side == 1 ? -elev : math.pi + elev;
    final armAngle = p.aimAngle(p.x + math.cos(angle) * 100, p.y - 22 + math.sin(angle) * 100);
    return (angle: angle, armAngle: armAngle);
  }

  void _swordHit(int step) {
    final p = player;
    final f = p.facing;
    final time = s.now;
    final finisher = step == 2;
    final reach = finisher ? 84.0 : 64.0;
    if (finisher) {
      final fx = s.add(Sprite('estocada', p.x + f * 8, p.y - 22, originX: 0, originY: 0.5, depth: 12))..scaleX = f.toDouble();
      s.anim(180, (k) {
        fx.alpha = 1 - k;
        fx.scaleX = f * lerp(1, 1.4, k);
      }, done: fx.destroy);
    } else {
      final fx = s.add(Sprite('corte', p.x + f * 14, p.y - 24, originX: 0.1, originY: 0.5, depth: 12))
        ..scaleX = f.toDouble()
        ..scaleY = step == 0 ? 1 : -1;
      s.anim(170, (k) {
        fx.alpha = 1 - k;
        fx.scaleX = f * lerp(1, 1.35, k);
      }, done: fx.destroy);
    }
    final box = Rect(f == 1 ? p.x - 6 : p.x - reach + 6, p.y - 56, reach, 60);
    var hit = false;
    for (final e in enemies) {
      if (e.alive && box.overlaps(e.body)) {
        _damageEnemy(e, state.attack * const [1.0, 1.1, 1.7][step], f, time, finisher ? 340 : 180);
        hit = true;
      }
    }
    if (hit) _hitstop(finisher ? 90 : 45, finisher ? 0.006 : 0.003);
  }

  void _castPower(PowerKey key, double time) {
    final def = activePower(state.data.current, key);
    final level = state.powerLevel(def.id);
    if (level == 0) {
      state.message('${def.name} ainda não foi aprendido. Abra os poderes no menu do personagem.', 0xcccccc);
      return;
    }
    if (player.isDashing || time < player.lockedUntil) return;
    final readyAt = cooldownsUntil[def.id] ?? 0;
    if (time < readyAt) return;
    final st = def.stats(level);
    final cost = jsRound(st['mp']! * (1 - state.passive(PowerId.mente_clara, 'cost')));
    if (!state.useMp(cost.toDouble())) {
      state.message('Mana insuficiente para ${def.name} ($cost MP).', 0x9fb8ff);
      return;
    }
    cooldownsUntil[def.id] = time + st['cooldown']!;
    cooldownsTotal[def.id] = st['cooldown']!;
    _floatText(player.x, player.y - 74, def.name, def.color, 12);

    switch (def.id) {
      case PowerId.investida:
        _dashHits.clear();
        _dashMult = st['mult']!;
        _dashUntil = time + st['duration']!;
        player.charge(time, st['duration']!);
      case PowerId.giro:
        _spin(st);
      case PowerId.grito:
        _warCry(st, time);
      case PowerId.tripla:
        _tripleShot(st);
      case PowerId.perfurante:
        _piercingShot(st);
      case PowerId.chuva:
        _arrowRain(st);
      case PowerId.nova:
        _novaCast(st);
      case PowerId.gelo:
        _iceLance(st);
      case PowerId.meteoro:
        _meteor(st);
      default:
        break;
    }
  }

  ({double x, double y}) _areaTarget(double range) {
    final auto = _autoAim(range);
    if (auto != null) return (x: auto.x, y: auto.y);
    return (x: player.x + player.facing * 220, y: player.y - 10);
  }

  void _tripleShot(Stats st) {
    final p = player;
    final target = _autoAim(arrowRange);
    p.body.setVelocity(-p.facing * 230.0, -340);
    p.lockedUntil = s.now + 260;
    p.dust(5, p.facing);
    p.shootPose(_arrowLaunch(target).armAngle);
    _later(90, () {
      final shot = _arrowLaunch(target);
      final tip = p.weaponTipAt(shot.armAngle);
      _flash(tip.x, tip.y, 0xf2e6a0, 0.9);
      final n = st['arrows']!.round();
      for (var i = 0; i < n; i++) {
        final spread = (i - (n - 1) / 2) * (0.34 / math.max(1, n - 1)) * 2;
        _fireArrow(tip.x, tip.y, shot.angle + spread, state.attack * st['mult']!);
      }
    });
  }

  void _piercingShot(Stats st) {
    final p = player;
    final target = _autoAim(arrowRange + 200);
    final ty = target != null ? target.y - 5 : 0.0;
    final armAngle = target != null ? p.aimAngle(target.x, ty) : -90.0;
    p.shootPose(armAngle);
    _later(70, () {
      final tip = p.weaponTipAt(armAngle);
      final angle = target != null ? math.atan2(ty - tip.y, target.x - tip.x) : (p.facing == 1 ? 0.0 : math.pi);
      _flash(tip.x, tip.y, 0xffcf5a, 1.1);
      _fireArrow(tip.x, tip.y, angle, state.attack * st['mult']!, pierce: st['pierce']!.round(), speed: 1.35, grav: 0, tint: 0xffcf5a);
    });
  }

  void _arrowRain(Stats st) {
    final p = player;
    final center = _areaTarget(arrowRange);
    p.shootPose(-165);
    final radius = st['radius']!;
    final mark = s.add(Ellipse(center.x, center.y + 10, radius * 2, 18, 0xa8743f, 0.35, depth: 1));
    s.anim(500, (k) => mark.alpha = 0.35 * (1 - k), delay: 500, done: mark.destroy);
    for (var i = 0; i < st['arrows']!.round(); i++) {
      _later(150 + i * 55.0, () {
        final x = center.x + between(-radius.round(), radius.round());
        _fireArrow(x - 40, center.y - 420, math.atan2(420, 40), state.attack * st['mult']!, speed: 1.1, tint: 0xe8d4b0);
      });
    }
  }

  void _novaCast(Stats st) {
    final p = player;
    p.castPose(big: true);
    p.body.vy = -260;
    p.lockedUntil = s.now + 300;
    final charge = s.add(Sprite('brilho', p.x, p.y - 30, depth: 12)..setTint(0xb08cff))..setScale(0.3);
    s.anim(220, (k) {
      charge.setScale(lerp(0.3, 1.6, k));
      charge.alpha = lerp(1, 0.3, k);
    }, done: charge.destroy);
    _later(230, () {
      final radius = st['radius']!;
      final ring = s.add(Sprite('anel', p.x, p.y - 22, depth: 12))..setScale(0.2);
      final to = (2.2 * radius) / 140;
      s.anim(400, (k) {
        ring.setScale(lerp(0.2, to, k));
        ring.alpha = 1 - k;
      }, done: ring.destroy);
      _burst(p.x, p.y - 22, 0xb08cff, 20, radius * 0.85);
      s.camera.shake(s.now, 160, 0.006);
      if (_damageArea(p.x, p.y - 22, radius, state.attack * st['mult']!, 300)) _hitstop(70, 0);
    });
  }

  void _iceLance(Stats st) {
    final p = player;
    final target = _autoAim(fireballRange);
    final armAngle = target != null ? p.aimAngle(target.x, target.y) : -95.0;
    p.castPose(angle: armAngle);
    _later(100, () {
      final tip = p.weaponTipAt(armAngle);
      _flash(tip.x, tip.y, 0x8ad8ff, 1);
      final angle = target != null ? math.atan2(target.y - tip.y, target.x - tip.x) : (p.facing == 1 ? 0.0 : math.pi);
      final sprite = s.add(Sprite('gelo', tip.x, tip.y, depth: 11))..angle = radToDeg(angle);
      final body = Body(tip.x - 10, tip.y - 6, 20, 12)
        ..allowGravity = false
        ..ignoreOneWay = true
        ..setVelocity(math.cos(angle) * 560, math.sin(angle) * 560);
      final proj = _Proj(sprite, body, 'gelo', state.attack * st['mult']!, math.cos(angle) >= 0 ? 1 : -1, slow: st['slow']!);
      _addProj(proj);
      _later(1200, () => _killProj(proj));
    });
  }

  void _meteor(Stats st) {
    final p = player;
    final target = _areaTarget(fireballRange + 100);
    p.castPose(big: true);
    p.lockedUntil = s.now + 300;
    final radius = st['radius']!;
    final groundY = _groundBelow(target.x, target.y);
    final warn = s.add(Ellipse(target.x, groundY - 4, radius * 2, 22, 0xff7a1a, 0.25, depth: 1));
    s.anim(150, (k) => warn.alpha = lerp(0.25, 0.6, k), yoyo: true, repeat: 2);
    final rock = s.add(Sprite('bola_fogo', target.x + 160, groundY - 520, depth: 12))..setScale(2.4);
    final gen = _generation;
    s.anim(650, (k) {
      rock.x = lerp(target.x + 160, target.x, k);
      rock.y = lerp(groundY - 520, groundY - 12, k);
    }, ease: quadIn, done: () {
      rock.destroy();
      warn.destroy();
      if (gen != _generation) return;
      final boom = s.add(Sprite('bola_fogo', target.x, groundY - 12, depth: 12));
      s.anim(380, (k) {
        boom.setScale(lerp(1, radius / 9, k));
        boom.alpha = 1 - k;
      }, done: boom.destroy);
      _burst(target.x, groundY - 12, 0xff7a1a, 26, radius);
      s.camera.shake(s.now, 260, 0.01);
      if (_damageArea(target.x, groundY - 20, radius, state.attack * st['mult']!, 360)) _hitstop(90, 0);
    });
  }

  double _groundBelow(double x, double y) {
    var best = groundRow * tile;
    var found = false;
    for (final sol in s.physics.solids) {
      final b = sol.r;
      if (x >= b.left && x <= b.right && b.top >= y - 20 && (!found || b.top < best)) {
        best = b.top;
        found = true;
      }
    }
    return best;
  }

  void _spin(Stats st) {
    final p = player;
    final radius = st['radius']!;
    for (var i = 0; i < st['hits']!.round(); i++) {
      _later(i * 140.0, () {
        p.spin(130);
        final fx = s.add(Sprite('anel', p.x, p.y - 24, depth: 12)..setTint(0xd9e2ee))..setScale(0.35);
        final to = (radius / 64) * 1.1;
        s.anim(180, (k) {
          fx.setScale(lerp(0.35, to, k));
          fx.alpha = 1 - k;
          fx.angle = 180 * k;
        }, done: fx.destroy);
        if (_damageArea(p.x, p.y - 24, radius, state.attack * st['mult']!, 200)) _hitstop(35, 0.003);
      });
    }
  }

  void _warCry(Stats st, double time) {
    final p = player;
    _buff = (until: time + st['duration']!, bonus: st['bonus']!, reduce: st['reduce']!);
    buffUntil = _buff.until;
    p.squash(0.85, 1.25);
    s.camera.shake(s.now, 200, 0.006);
    for (var i = 0; i < 3; i++) {
      final ring = s.add(Sprite('anel', p.x, p.y - 26, depth: 12)..setTint(0xff7a5a))..setScale(0.3);
      s.anim(420, (k) {
        ring.setScale(lerp(0.3, 2, k));
        ring.alpha = 1 - k;
      }, delay: i * 120.0, done: ring.destroy);
    }
    state.message('Grito de Guerra: +${jsRound(st['bonus']! * 100)}% de dano por ${(st['duration']! / 1000).toStringAsFixed(0)}s.', 0xff9f8a);
  }

  bool _damageArea(double x, double y, double radius, double base, double knock) {
    final time = s.now;
    var hit = false;
    for (final e in enemies) {
      if (!e.alive) continue;
      final b = e.body;
      final nx = x.clamp(b.left, b.right);
      final ny = y.clamp(b.top, b.bottom);
      if (math.sqrt((x - nx) * (x - nx) + (y - ny) * (y - ny)) <= radius) {
        _damageEnemy(e, base, e.x < x ? -1 : 1, time, knock);
        hit = true;
      }
    }
    return hit;
  }

  void _dashStrike(double time) {
    final pb = player.body;
    final box = Rect(pb.x - 10, pb.y, pb.w + 20, pb.h);
    for (final e in enemies) {
      if (e.alive && !_dashHits.contains(e) && box.overlaps(e.body)) {
        _dashHits.add(e);
        _damageEnemy(e, state.attack * _dashMult, player.facing, time, 320);
        _hitstop(60, 0.004);
      }
    }
  }

  void _hitstop(double ms, double shake) {
    if (shake > 0) s.camera.shake(s.now, ms + 40, shake);
    if (s.physics.paused) return;
    s.physics.paused = true;
    s.delayedCall(ms, () => s.physics.paused = false);
  }

  void _flash(double x, double y, int color, double scale) {
    final f = s.add(Sprite('brilho', x, y, depth: 13)..setTint(color))..setScale(scale * 0.5);
    s.anim(140, (k) {
      f.setScale(lerp(scale * 0.5, scale * 1.2, k));
      f.alpha = 1 - k;
    }, done: f.destroy);
  }

  void _burst(double x, double y, int color, int count, double radius) {
    for (var i = 0; i < count; i++) {
      final a = (i / count) * math.pi * 2;
      final sp = s.add(Sprite('px', x, y, depth: 13)..setTint(color));
      final tx = x + math.cos(a) * radius * floatBetween(0.6, 1);
      final ty = y + math.sin(a) * radius * floatBetween(0.6, 1);
      s.anim(420, (k) {
        sp.x = lerp(x, tx, k);
        sp.y = lerp(y, ty, k);
        sp.alpha = 1 - k;
      }, ease: cubicOut, done: sp.destroy);
    }
  }

  void _addProj(_Proj p) {
    p.body.onHitSolid = (sol) => _projectileGround(p);
    s.physics.add(p.body);
    _projectiles.add(p);
  }

  void _killProj(_Proj p) {
    if (!p.active) return;
    p.active = false;
    p.sprite.destroy();
    s.physics.remove(p.body);
    _projectiles.remove(p);
  }

  void _fireArrow(double fx, double fy, double angle, double damage, {int pierce = 0, double speed = 1, double grav = 1, int? tint}) {
    final sp = arrowSpeed * speed;
    final sprite = s.add(Sprite('flecha', fx, fy, depth: 11))..angle = radToDeg(angle);
    if (tint != null) sprite.setTint(tint);
    final body = Body(fx - 9, fy - 6, 18, 12)
      ..gravityY = arrowGravity * grav - gravity
      ..ignoreOneWay = true
      ..setVelocity(math.cos(angle) * sp, math.sin(angle) * sp);
    final proj = _Proj(sprite, body, 'flecha', damage, math.cos(angle) >= 0 ? 1 : -1, originX: fx, originY: fy, pierce: pierce);
    _addProj(proj);
    _later(2200, () => _killProj(proj));
  }

  void _fireFireball(double fx, double fy, double angle, double damage) {
    final sprite = s.add(Sprite('bola_fogo', fx, fy, depth: 11));
    final body = Body(fx - 10, fy - 10, 20, 20)
      ..allowGravity = false
      ..ignoreOneWay = true
      ..setVelocity(math.cos(angle) * fireballSpeed, math.sin(angle) * fireballSpeed);
    final proj = _Proj(sprite, body, 'fogo', damage, math.cos(angle) >= 0 ? 1 : -1);
    _addProj(proj);
    _later(fireballRange / fireballSpeed * 1000, () => _explode(proj));
  }

  double _arrowDamage(_Proj a) {
    final dx = a.sprite.x - a.originX, dy = a.sprite.y - a.originY;
    final traveled = math.sqrt(dx * dx + dy * dy);
    final falloff = traveled <= arrowFullDamageRange ? 1.0 : math.max(0.6, 1 - (traveled - arrowFullDamageRange) / 900);
    return a.damage * falloff;
  }

  void _projectileHit(_Proj p, Enemy e) {
    if (!p.active || !e.alive || !p.body.enable) return;
    if (p.kind == 'fogo') {
      _explode(p);
      return;
    }
    if (p.kind == 'gelo') {
      _damageEnemy(e, p.damage, p.dir, s.now, 120);
      e.slow(s.now, p.slow);
      _burst(p.sprite.x, p.sprite.y, 0x8ad8ff, 8, 30);
      _killProj(p);
      return;
    }
    if (p.hit.contains(e)) return;
    p.hit.add(e);
    _damageEnemy(e, _arrowDamage(p), p.dir, s.now);
    if (p.hit.length > p.pierce) _killProj(p);
  }

  void _projectileGround(_Proj p) {
    if (!p.active) return;
    if (p.kind == 'fogo') {
      _explode(p);
      return;
    }
    if (p.kind == 'gelo') {
      _burst(p.sprite.x, p.sprite.y, 0x8ad8ff, 6, 20);
      _killProj(p);
      return;
    }
    p.body.stop();
    p.body.enable = false;
    p.sprite.x = p.body.centerX;
    p.sprite.y = p.body.centerY;
    s.anim(400, (k) => p.sprite.alpha = 1 - k, delay: 900, done: () => _killProj(p));
  }

  void _explode(_Proj ball) {
    if (!ball.active) return;
    final x = ball.body.centerX, y = ball.body.centerY;
    _killProj(ball);
    final boom = s.add(Sprite('bola_fogo', x, y, depth: 12));
    s.anim(220, (k) {
      boom.setScale(lerp(1, 3, k));
      boom.alpha = 1 - k;
    }, done: boom.destroy);
    _burst(x, y, 0xffb03a, 10, 40);
    final time = s.now;
    final reach = fireballSplash + state.passive(PowerId.chama_viva, 'splash');
    for (final e in enemies) {
      if (!e.alive) continue;
      final b = e.body;
      final nx = x.clamp(b.left, b.right);
      final ny = y.clamp(b.top, b.bottom);
      if (math.sqrt((x - nx) * (x - nx) + (y - ny) * (y - ny)) <= reach) _damageEnemy(e, ball.damage, ball.dir, time);
    }
  }

  void _damageEnemy(Enemy e, double base, int dir, double time, [double knock = 180]) {
    final r = _roll(base);
    final died = e.hurt(r.dmg.toDouble(), dir, time, knock);
    final steal = state.passive(PowerId.vampirismo, 'steal');
    if (steal > 0) state.heal(math.max(1, jsRound(r.dmg * steal)).toDouble());
    _burst(e.x, e.y - e.displayHeight / 2, r.crit ? 0xffcf5a : 0xffffff, r.crit ? 10 : 6, r.crit ? 46 : 30);
    _floatText(e.x, e.y - e.displayHeight, r.crit ? '${r.dmg}!' : '${r.dmg}', r.crit ? 0xffcf5a : 0xffffff, r.crit ? 18 : 14);
    if (died) _reward(e);
  }

  void _reward(Enemy e) {
    final def = e.def;
    final gap = state.level - def.level;
    final factor = (1 - (gap - 3) * 0.15).clamp(0.2, 1.2);
    final xp = math.max(1, jsRound(def.xp * factor));
    _floatText(e.x, e.y - e.displayHeight - 18, '+$xp XP', 0x9fe0ff, 13);
    final ups = state.gainXp(xp);
    if (ups > 0) _levelUp();
    if (state.recordKill(def.id)) state.message('Nova espécie no bestiário: ${def.name}.', 0xc6f5c2);
    final coins = def.boss ? 8 : between(1, 2);
    final total = between(def.gold[0], def.gold[1]);
    for (var i = 0; i < coins; i++) {
      _dropPickup(e.x, e.y - 20, 'moeda', math.max(1, jsRound(total / coins)));
    }
    final qty = 1 + ((def.phase - 1) / 6).floor();
    for (final d in def.drops) {
      if (rnd.nextDouble() < d.chance) _dropPickup(e.x, e.y - 20, d.item, items[d.item]!.kind == ItemKind.material ? qty : 1);
    }
    if (def.boss) state.message('${def.name} foi derrotado! Ele vai se reerguer em 1 minuto.', 0xffcf5a);
  }

  void _dropPickup(double x, double y, String key, int value) {
    final sprite = s.add(Sprite(key == 'moeda' ? 'moeda' : 'item_$key', x, y, depth: 9));
    final w = sprite.width, h = sprite.height;
    final body = Body(x - w / 2, y - h / 2, w, h)
      ..bounceY = 0.4
      ..dragX = 300
      ..setVelocity(between(-140, 140).toDouble(), between(-380, -260).toDouble());
    body.oneWayFilter = (b, sol) => true;
    s.physics.add(body);
    final it = _Pickup(sprite, body, key, value, s.now + 300);
    _pickups.add(it);
    _later(20000, () {
      if (!it.active) return;
      s.anim(400, (k) => sprite.alpha = 1 - k, done: () => _removePickup(it));
    });
  }

  void _removePickup(_Pickup it) {
    if (!it.active) return;
    it.active = false;
    it.sprite.destroy();
    s.physics.remove(it.body);
    _pickups.remove(it);
  }

  void _collect(_Pickup it) {
    if (!it.active || s.now < it.readyAt) return;
    if (it.key == 'moeda') {
      state.addGold(it.value);
      _floatText(it.sprite.x, it.sprite.y - 10, '+${it.value}', 0xffd34d, 12);
      _removePickup(it);
      return;
    }
    final left = state.addItem(it.key, it.value);
    if (left == it.value) {
      if (s.now > _fullBagWarnAt) {
        _fullBagWarnAt = s.now + 3000;
        state.message('Inventário cheio! Venda materiais ao mercador ou descarte itens.', 0xff9f8a);
      }
      return;
    }
    _floatText(it.sprite.x, it.sprite.y - 10, '+${items[it.key]!.name}', 0xc6f5c2, 11);
    if (left > 0) {
      it.value = left;
    } else {
      _removePickup(it);
    }
  }

  void _touchEnemy(Enemy e) {
    if (!e.alive || s.now < player.invulnerableUntil) return;
    _hurtPlayer(e.def.damage.toDouble(), e.x < player.x ? 1 : -1);
  }

  void _golemSlam(Enemy golem) {
    s.camera.shake(s.now, 220, 0.008);
    final p = player;
    for (var i = 0; i < 14; i++) {
      final d = s.add(Sprite('px', golem.x + between(-60, 60), golem.y - 4, depth: 12)..setTint(0x9aa0aa));
      final x0 = d.x, y0 = d.y, dx = between(-40, 40), dy = between(10, 40);
      s.anim(500, (k) {
        d.x = x0 + dx * k;
        d.y = y0 - dy * k;
        d.alpha = 1 - k;
      }, done: d.destroy);
    }
    if (p.onGround && (p.x - golem.x).abs() < 170 && (p.y - golem.y).abs() < 40 && s.now >= p.invulnerableUntil) {
      _hurtPlayer(jsRound(golem.def.damage * 0.8).toDouble(), p.x < golem.x ? -1 : 1);
      state.message('A onda de choque do Golem te atingiu! Pule na hora da queda.', 0xff9f8a);
    }
  }

  void _hurtPlayer(double raw, int dir) {
    final time = s.now;
    final p = player;
    final reduce = time < _buff.until ? _buff.reduce : 0.0;
    final amount = math.max(1, jsRound(raw * math.max(0.2, state.damageTakenMult - reduce)));
    state.damage(amount.toDouble());
    _lastHurtAt = time;
    p.invulnerableUntil = time + 900;
    if (p.running) {
      p.body.vy = -140;
    } else {
      p.lockedUntil = time + 200;
      p.body.setVelocity(dir * 260.0, -260);
      p.facing = dir == 1 ? -1 : 1;
    }
    p.hurtPose();
    _comboStep = -1;
    _floatText(p.x, p.y - 48, '-$amount', 0xff6b6b, 15);
    s.camera.shake(s.now, 90, 0.003);
    if (state.hp <= 0) _die();
  }

  void _fellInPit() {
    final loss = math.max(1, jsRound(state.maxHp * 0.15));
    state.damage(loss.toDouble());
    if (state.hp <= 0) {
      _die();
      return;
    }
    state.message('Você caiu! -$loss de vida.', 0xff9f8a);
    player.reset(_safeX, _safeY - 4);
    player.invulnerableUntil = s.now + 1000;
  }

  void _die() {
    if (_transitioning) return;
    _transitioning = true;
    final lost = (state.data.gold * 0.7).floor();
    state.addGold(-lost);
    state.message('Você desmaiou e acordou na vila. Perdeu $lost moedas, 70% do que levava (as do banco ficam seguras).', 0xff6b6b);
    player.body.stop();
    player.setDefeated();
    _fadeOut(600, () {
      state.fullRestore();
      start(zoneId: 'vila', spawnX: 4);
    });
  }

  void _fadeOut(double ms, void Function() then) {
    final gen = _generation;
    s.anim(ms, (k) => s.camera.fade = k, done: () {
      if (gen == _generation) then();
    });
  }

  // ---------- utilidades ----------

  void _useQuick(int slot, double time) {
    final id = state.data.quick[slot];
    if (id == null) {
      state.message('Atalho ${slot + 1} vazio. Escolha um consumível para ele no inventário.', 0xcccccc);
      return;
    }
    if (time < _nextItemAt) return;
    final (ok, text) = state.useItem(id);
    if (!ok) {
      state.message(text, 0xcccccc);
      return;
    }
    _nextItemAt = time + itemCooldown;
    _floatText(player.x, player.y - 50, text, id == 'pocao_mana' ? 0x7db8ff : 0x7dff8a, 14);
  }

  bool _manaCanRegen() => !player.running && GameState.nowMs() - state.lastMpSpentAt > manaRegenDelayMs;

  bool _inSafeArea() => zone.safe || (zone.safeUntil != null && player.x < zone.safeUntil! * tile);

  void _regen() {
    if (_transitioning) return;
    if (_inSafeArea()) {
      state.heal((state.maxHp * 0.08).ceilToDouble());
      if (_manaCanRegen()) state.restoreMp(state.maxMp * 0.01);
      return;
    }
    if (_manaCanRegen()) state.restoreMp(state.manaRegen);
    if (s.now - _lastHurtAt > 5000) state.heal(math.max(1, jsRound(state.maxHp * 0.01)).toDouble());
  }

  void _levelUp() {
    final p = player;
    _floatText(p.x, p.y - 70, 'NÍVEL ${state.level}!', 0xffcf5a, 22);
    state.message('${state.helmet.name} subiu para o nível ${state.level}! Vida e mana restauradas.', 0xffcf5a);
    state.message('+3 pontos de atributo e +3 pontos de poder para distribuir.', 0xffe9a3);
    for (var i = 0; i < 18; i++) {
      final sp = s.add(Sprite('px', p.x, p.y - 20, depth: 13)..setTint(0xffcf5a));
      final a = (i / 18) * math.pi * 2;
      final x0 = p.x, y0 = p.y - 20;
      s.anim(600, (k) {
        sp.x = x0 + math.cos(a) * 60 * k;
        sp.y = y0 + math.sin(a) * 60 * k;
        sp.alpha = 1 - k;
      }, done: sp.destroy);
    }
  }

  void _floatText(double x, double y, String text, int color, double size) {
    final t = s.add(Label(text, x + between(-6, 6), y, size: size, bold: true, color: color, stroke: 4, originY: 0.5, depth: 40));
    s.anim(900, (k) {
      t.y = y - 36 * k;
      t.alpha = 1 - k;
    }, ease: cubicOut, done: t.destroy);
  }

  void travel(String to, int portal) {
    final target = getZone(to);
    if (target.phase > 0) {
      final minLevel = levelRange(target.phase)[0];
      if (state.level + 3 < minLevel) state.message('Cuidado: ${target.name} tem monstros de nível $minLevel+.', 0xff9f8a);
    }
    _transitioning = true;
    _fadeOut(250, () => start(zoneId: to, portal: portal));
  }

  String _portalLabel(int index) {
    final phase = zone.phase;
    final area = zone.area ?? 1;
    if (phase == 0) return 'Portal das Fases';
    final (dz, _) = portalDestination(zone, index);
    if (dz == 'vila') return index == 0 ? '← Vila do Elmo' : 'Vila do Elmo (fim da jornada!) →';
    final dPhase = phaseOf(dz);
    final dArea = areaOf(dz);
    if (index == 0) return dPhase == phase ? '← Área $dArea/$areasPerPhase' : '← Fase $dPhase';
    if (dPhase == phase) return 'Área $dArea/$areasPerPhase →';
    return area == areasPerPhase && bossPhases.contains(phase) ? 'Fase $dPhase → (vença o chefe)' : 'Fase $dPhase · ${phaseName(dPhase)} →';
  }

  void _usePortal(int index) {
    if (zone.phase == 0) {
      player.body.vx = 0;
      hooks?.openPortalMenu();
      return;
    }
    final phase = zone.phase;
    final area = zone.area ?? 1;
    if (index == 1 && area == areasPerPhase && bossPhases.contains(phase) && (state.data.kills['chefe_$phase'] ?? 0) == 0) {
      final boss = enemies.where((e) => e.def.boss).firstOrNull;
      state.message('O portal está selado. Derrote ${boss?.def.name ?? 'o chefe'} para seguir em frente.', 0xff9f8a);
      return;
    }
    final (dz, dp) = portalDestination(zone, index);
    if (dz == 'vila' && index == 1) state.message('Você completou todas as fases! Bem-vindo de volta à vila, herói.', 0xffcf5a);
    travel(dz, dp);
  }

  void _talkTo(NpcId npc) {
    player.body.vx = 0;
    if (npc == NpcId.aurelia) {
      hooks?.openBank();
    } else {
      hooks?.openShop(npc == NpcId.joaquim ? ShopVendor.acougue : ShopVendor.bento, zone.phase);
    }
  }

  /// O jogador mudou de equipamento ou de capacete.
  void refreshLook({bool helmet = false}) {
    if (!_ready) return;
    if (helmet) {
      player.refreshHelmet();
    } else {
      player.refreshLook();
    }
  }

  // ---------- multijogador ----------

  void _setupNet() {
    void add(RemoteInfo p) {
      if (p.id == net.myId || _remotes.containsKey(p.id)) return;
      _remotes[p.id] = RemotePlayer(s, p);
    }

    void count() => roomCount.value = _remotes.length + 1;
    void onRoom(List<RemoteInfo> players) {
      for (final r in _remotes.values) {
        r.destroy();
      }
      _remotes.clear();
      players.forEach(add);
      count();
    }

    _netSub = net.events.listen((ev) {
      switch (ev) {
        case NetRoom(:final players):
          onRoom(players);
        case NetJoin(:final player):
          add(player);
          count();
          state.message('${player.name} chegou em ${zone.name}.', 0x9fe0ff);
        case NetLeave(:final id):
          _remotes.remove(id)?.destroy();
          count();
        case NetState(:final list):
          for (final e in list) {
            final id = (e[0] as num).toInt();
            final info = net.roster[id];
            if (info != null) _remotes[id]?.setState(info);
          }
        case NetChat(:final id, :final name, :final text):
          state.message('$name: $text', id == net.myId ? 0xfff7c2 : 0xd8f0ff);
          if (id == net.myId) {
            _sayLocal(text);
          } else {
            _remotes[id]?.say(text);
          }
        case NetStatus(:final online):
          netOnline.value = online;
          if (!online) onRoom([]);
        case NetError(:final text):
          state.message(text, 0xff9f8a);
      }
    });
    netOnline.value = net.online;
    if (net.rosterZone == zone.id) {
      onRoom(net.roster.values.toList());
    } else {
      count();
    }
    net.setZone(zone.id);
  }

  void _syncNet(double time, double delta) {
    for (final r in _remotes.values) {
      r.update(delta);
    }
    _myBubble
      ?..x = player.x
      ..y = player.rig.y - 74;
    if (time - _lastNetSend < 100) return;
    final st = player.netState();
    final payload = st.toJson().toString();
    if (payload == _lastNetPayload && time - _lastNetSend < 1000) return;
    _lastNetSend = time;
    _lastNetPayload = payload;
    net.sendState(st);
  }

  void _sayLocal(String text) {
    _myBubble?.destroy();
    final bubble = s.add(speechBubble(player.x, player.rig.y - 74, text));
    _myBubble = bubble;
    s.delayedCall(5000, () {
      bubble.destroy();
      if (_myBubble == bubble) _myBubble = null;
    });
  }

  void dispose() {
    _netSub?.cancel();
    _ready = false;
  }
}
