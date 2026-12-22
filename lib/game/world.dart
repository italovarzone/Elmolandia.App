import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';

import '../art/painter.dart';
import '../art/scenery.dart';
import '../art/textures.dart';
import '../art/villages.dart';
import '../audio/sfx.dart';
import '../core/config.dart';
import '../core/graphics.dart';
import '../core/items.dart';
import '../core/phases.dart';
import '../core/powers.dart';
import '../core/rng.dart';
import '../core/state.dart';
import '../i18n/i18n.dart';
import '../net/realtime.dart';
import 'ambient.dart';
import 'enemy.dart';
import 'engine.dart';
import 'fx.dart';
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

/// Alcance do golpe dos monstros além da caixa deles, em pixels.
const double _monsterReachX = 16;
const double _monsterReachY = 10;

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
  final void Function(ShopVendor vendor, int phase) openShop;
  final void Function() openBank;
  final void Function() openQuests;
  final void Function() openMarket;
  final void Function(NpcId npc, void Function(bool accepted) done) openDialogue;
  final void Function(String name) openProfile;
  final void Function(int levels) onLevelUp;
  const WorldHooks({
    required this.openShop,
    required this.openBank,
    required this.openQuests,
    required this.openMarket,
    required this.openDialogue,
    required this.openProfile,
    required this.onLevelUp,
  });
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
  final double radius, splash;

  /// Tiro de outro jogador: só o desenho (o dano vem do servidor).
  final bool other;
  final Set<Enemy> hit = {};
  bool active = true;
  _Proj(
    this.sprite,
    this.body,
    this.kind,
    this.damage,
    this.dir, {
    this.originX = 0,
    this.originY = 0,
    this.pierce = 0,
    this.slow = 0,
    this.radius = 0,
    this.splash = 0,
    this.other = false,
  });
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

class _Door {
  final double x;
  final String label;
  final void Function() action;
  const _Door(this.x, this.label, this.action);
}

// último lugar anunciado: entre áreas do mesmo lugar não repete a chegada
String _lastAnnounced = '';

/// O mundo do jogo: uma zona por vez (trilha, acampamentos, áreas e o Mercadão).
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
  final List<_Door> _doors = [];
  final List<({TileArea obj, double factor, double drift})> _parallax = [];
  final List<Emitter> _emitters = [];
  final Map<int, RemotePlayer> _remotes = {};
  final Map<String, Sprite> _ground = {};
  final Map<String, double> _groundAsked = {};
  final Set<String> _groundIgnored = {};
  ({String item, int qty, double at})? _lastDrop;
  double _groundFullWarnAt = 0;
  Ambient? _ambient;
  late Label _hint;
  late Label _nameTag;
  Sprite? _sky, _sun, _vignette;
  TileArea? _farLayer, _fogLayer;
  Label? _myBubble;
  StreamSubscription<NetEvent>? _netSub;
  void Function()? _offGraphics;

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
  bool get isTutorial => _ready && zone.id == 'tutorial';

  bool halted = false;

  /// Quadros por segundo (média suave), para o contador das Opções.
  double fps = 60;

  /// Algum menu aberto: o herói não recebe comandos, mas o mundo segue (online nada pode pausar).
  bool uiOpen = false;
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
  double _stealWindowEnd = 0;
  double _stealLeft = 0;

  /// Online: a vida dos monstros é a mesma para todos da zona.
  bool _sharedMobs = false;
  double _lastMobSend = 0;
  double _lastMobFull = 0;
  final Map<int, String> _mobSent = {};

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
    if (dt > 0) fps = fps * 0.95 + (1 / dt) * 0.05;
    final delta = math.min(dt, 0.05) * 1000;
    s.tickClock(delta);
    s.physics.update(delta / 1000);
    _tick(s.now, delta);
    sfx.listenerX = player.x;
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
    _offGraphics?.call();
    _offGraphics = null;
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
    _doors.clear();
    _parallax.clear();
    _emitters.clear();
    _ground.clear();
    _groundAsked.clear();
    _groundIgnored.clear();
    _dashHits.clear();
    _mobSent.clear();
    _myBubble = null;
    _sky = _sun = _vignette = null;
    _farLayer = _fogLayer = null;
    _ambient = null;
    _dashUntil = 0;
    _comboStep = -1;
    _transitioning = false;
    _sharedMobs = false;
    _lastMobSend = 0;
    _lastMobFull = 0;
    uiOpen = false;
    input.releaseAll();

    zone = getZone(zoneId ?? state.data.zone);
    final arrival = portal != null ? zone.portals.where((p) => p.index == portal).firstOrNull : null;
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
    _buildHall();
    _buildSigns();

    final worldMax = zone.widthTiles * tile - tile;
    // o ponto salvo pode ser de um terreno antigo: sobe para a superfície ou, se for abismo, volta ao começo
    if (spotPx != null) {
      final px = spotPx.$1.clamp(tile, worldMax);
      final py = spotPx.$2;
      final land = zone.platforms.where((p) => !p.oneWay && px >= p.x * tile && px < (p.x + p.w) * tile).firstOrNull;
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
    // ao voltar ao ponto salvo pode haver monstros por perto: um respiro para se situar
    if (spotPx != null) player.invulnerableUntil = s.now + 2000;
    _safeX = player.x;
    _safeY = player.y;
    _nameTag = s.add(
      Label(state.character.name, player.x, player.y - 56, size: 11, color: 0xfff7c2, bold: true, strokeColor: 0x3a2410, depth: 20),
    );

    for (final spawn in zone.spawns) {
      final e = Enemy(s, spawn);
      _setChaseBounds(e);
      e.onLand = _setChaseBounds;
      e.floorBelow = _floorBelow;
      if (e.def.boss) {
        e.onSlam = (g) {
          _golemSlam(g);
          // o pisão acontece no jogo do anfitrião: avisa os outros para sentirem também
          if (_sharedMobs && net.isHost) net.mobFx('slam', enemies.indexOf(g));
        };
      }
      enemies.add(e);
    }

    _hint = s.add(
      Label('', 0, 0, size: 12, color: 0xfff7c2, stroke: 0, background: 0x000000, backgroundAlpha: 0.67, padX: 6, padY: 3, depth: 30),
    )..visible = false;

    s.camera.follow(player.x, 16, snap: true);
    s.camera.fade = 1;
    s.anim(250, (k) => s.camera.fade = 1 - k);

    // chegar numa área a registra como alcançada (libera as missões do lugar)
    if (zone.phase > 0 && state.discoverPortal(zone.phase, (zone.area ?? 1) - 1) && (zone.area ?? 1) == 1) {
      state.message(t('Novo lugar alcançado: {place}!', {'place': phaseName(zone.phase)}), 0xd8c8ff);
    }
    if (zone.phase > 0) state.questArrive(zone.phase, zone.area ?? 1);

    _setupNet();
    zoneLabel.value = zone.name;
    cooldownsUntil.clear();
    buffUntil = 0;
    _buff = (until: 0, bonus: 0, reduce: 0);
    sfx.setAmbience(zone.theme);
    sfx.music(zone.theme);
    _ready = true;
    // só anuncia ao mudar de lugar, não a cada portal dentro dele
    if (_lastAnnounced != zone.name) state.message(t('Você chegou em {place}.', {'place': zone.name}), 0x9fe0ff);
    _lastAnnounced = zone.name;
    state.changed();
  }

  // ---------- construção da zona ----------

  void _buildBackground() {
    if (zone.interior) {
      _buildHallBackground();
      return;
    }
    final t = zone.theme;
    final n = t.name;
    final art = themeArt[t]!;
    _sky = s.add(Sprite('ceu_$n', 0, 0, originX: 0, originY: 0, depth: -20)..fixed = true);
    _sun = art.sun != null ? (s.add(Sprite('sol_$n', 0, gameHeight * art.sun!.y, depth: -19)..fixed = true)) : null;
    TileArea layer(String key, double y, double factor, double depth, [double drift = 0, double alpha = 1]) {
      final img = Tex.get(key);
      final obj = s.add(
        TileArea(key, 0, y, _viewW, img.height.toDouble(), depth: depth)
          ..fixed = true
          ..alpha = alpha,
      );
      _parallax.add((obj: obj, factor: factor, drift: drift));
      return obj;
    }

    const base = gameHeight - 320;
    if (art.clouds != null) layer('nuvens_$n', 10, 0.06, -18, 0.004);
    if (Tex.has('teto_$n')) layer('teto_$n', 0, 0.2, -16);
    _farLayer = layer('longe_$n', base, 0.12, -17);
    layer('meio_$n', base, 0.3, -15);
    if (art.fog != null) _fogLayer = layer('nevoa_$n', gameHeight - 260, 0.45, -14, 0.012, 0.9);
    layer('perto_$n', base, 0.55, -13);
    _vignette = art.vignette != null
        ? (s.add(
            Sprite('vinheta', 0, 0, originX: 0, originY: 0, depth: 28)
              ..fixed = true
              ..alpha = art.vignette!,
          ))
        : null;
    _applyScenery();
    _offGraphics = graphics.onChange(_applyScenery);
    _layoutBackground();
  }

  /// Gráficos baixos: sem névoa, vinheta e a camada mais distante; sem clima.
  void _applyScenery() {
    for (final o in <Node?>[_farLayer, _fogLayer, _vignette]) {
      o?.visible = graphics.scenery;
    }
    _ambient?.destroy();
    _ambient = null;
    if (zone.interior) return;
    final amount = graphics.ambient;
    if (amount <= 0) return;
    _ambient = s.add(Ambient(themeArt[zone.theme]!.particles, () => _viewW, amount)..fixed = true);
  }

  void _layoutBackground() {
    if (!_ready && _sky == null) return;
    _sky?.displayW = _viewW;
    _sky?.displayH = gameHeight;
    if (_ready) {
      final sun = themeArt[zone.theme]?.sun;
      if (sun != null) _sun?.x = _viewW * sun.x;
    }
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
      if (zone.interior) continue;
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
    s.add(
      Shape((c, _) {
        final g = Gfx(c);
        for (final d in supportDraws) {
          d(g);
        }
      }, depth: 1),
    );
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
    if (zone.interior) return;
    final t = zone.theme.name;
    final rand = SeededRandom(['deco-${zone.id}']);
    bool blocked(double px) =>
        zone.portals.any((p) => (p.x * tile + tile / 2 - px).abs() < 50) || zone.buildings.any((b) => (b.x * tile - px).abs() < 90);
    for (final g in grounds) {
      for (var px = g.x * tile + 10; px < (g.x + g.w) * tile - 10; px += rand.between(40, 110)) {
        if (blocked(px)) continue;
        final key = 'deco_${t}_${rand.between(0, decoCount - 1)}';
        final front = rand.frac() < 0.18;
        s.add(
          Sprite(key, px, g.y * tile + 2, originX: 0.5, originY: 1, depth: front ? 11 : 3)
            ..alpha = front ? 0.85 : 1
            ..flipX = rand.frac() < 0.5,
        );
      }
    }
  }

  void _buildPortals() {
    for (final portal in zone.portals) {
      final x = portal.x * tile + tile / 2;
      final ground = (portal.y ?? groundRow) * tile;
      // brilho no chão em volta do portal
      final glow = s.add(Ellipse(x, ground - 2, 130, 22, 0xb08cff, 0.4, depth: 4));
      s.anim(900, (k) => glow.alpha = lerp(0.4, 0.15, k), yoyo: true, repeat: -1);
      // redemoinho girando dentro do arco (o arco, na frente, esconde as sobras)
      final spin = s.add(Sprite('portal_vortice', x, ground - 56, depth: 4))
        ..scaleX = 0.74
        ..scaleY = 0.98;
      s.anim(2600, (k) => spin.angle = 360 * k, repeat: -1);
      s.anim(
        800,
        (k) {
          spin.scaleX = 0.74 * lerp(1, 1.08, k);
          spin.scaleY = 0.98 * lerp(1, 1.08, k);
        },
        ease: sineInOut,
        yoyo: true,
        repeat: -1,
      );
      final sprite = s.add(Sprite('portal', x, ground, originX: 0.5, originY: 1, depth: 5));
      // faíscas subindo de dentro do portal
      for (var i = 0, n = graphics.count(6); i < n; i++) {
        final spark = s.add(Sprite('px', x, ground - 12, depth: 6)..setTint(0xe6dcff))..setScale(0.6);
        var fromX = x, toX = x;
        s.anim(
          1300 + rnd.nextDouble() * 700,
          (k) {
            if (k == 0) {
              fromX = x - 20 + rnd.nextDouble() * 40;
              toX = x - 14 + rnd.nextDouble() * 28;
            }
            spark.x = lerp(fromX, toX, k);
            spark.y = lerp(ground - 8, ground - 100, k);
            spark.alpha = lerp(0.9, 0, k);
          },
          delay: i * 300.0,
          repeat: -1,
        );
      }
      s.add(Label(_portalLabel(portal.index), x, ground - 128, size: 12, color: 0xe6dcff, bold: true, strokeColor: 0x3a2410, depth: 6));
      _portals.add((sprite: sprite, index: portal.index));
    }
  }

  /// Placas de madeira fincadas na grama (tutorial), com o texto pintado na tábua.
  void _buildSigns() {
    for (final sign in zone.signs) {
      final x = sign.x * tile + tile / 2;
      final row = zone.platforms.where((p) => !p.oneWay && sign.x >= p.x && sign.x < p.x + p.w).firstOrNull?.y ?? groundRow;
      final ground = row * tile;
      final label = Label(t(sign.text), x, 0, size: 12, bold: true, color: 0x3a2410, stroke: 0, originY: 0.5, depth: 4);
      final w = (label.measuredWidth + 22).ceilToDouble();
      final h = (label.measuredHeight + 14).ceilToDouble();
      const postH = 30.0;
      final cy = ground - postH - h / 2;
      label.y = cy;
      s.add(
        Shape((c, _) {
          final g = Gfx(c);
          g.fillStyle(0x3a2410);
          g.fillRect(x - 5, cy, 10, ground - cy + 4);
          g.fillStyle(0x7a4f2a);
          g.fillRect(x - 3, cy, 6, ground - cy + 4);
          g.fillStyle(0x3a2410);
          g.fillRoundedRect(x - w / 2 - 3, cy - h / 2 - 3, w + 6, h + 6, 5);
          g.fillStyle(0xd4a868);
          g.fillRoundedRect(x - w / 2, cy - h / 2, w, h, 4);
          g.fillStyle(0xb98a4e);
          for (var ly = cy - h / 2 + 7; ly < cy + h / 2 - 3; ly += 9) {
            g.fillRect(x - w / 2 + 4, ly, w - 8, 1);
          }
          g.fillStyle(0x5a3a1c);
          for (final n in const [(-1, -1), (1, -1), (-1, 1), (1, 1)]) {
            g.fillCircle(x + n.$1 * (w / 2 - 6), cy + n.$2 * (h / 2 - 5), 1.6);
          }
          g.fillStyle(0x4a9a3a);
          for (final dx in const [-9.0, -5.0, 5.0, 9.0]) {
            g.fillTriangle(x + dx - 2, ground + 1, x + dx + 2, ground + 1, x + dx, ground - 6);
          }
        }, depth: 3),
      );
      s.add(label);
    }
  }

  // ---------- acampamentos ----------

  double _at(double col) => col * tile + tile / 2;

  void _emit(Emitter e) {
    final amount = graphics.ambient;
    if (amount <= 0) return;
    s.add(e);
    _emitters.add(e);
  }

  void _smoke(double x, double y, int tint) => _emit(
    Emitter(
      'v_fumo',
      x,
      y,
      frequency: 340 / math.max(0.01, graphics.ambient),
      lifespan: 2800,
      speedY: const Range(-24, -14),
      speedX: const Range(2, 12),
      scaleStart: 0.7,
      scaleEnd: 2.4,
      alphaStart: 0.45,
      alphaEnd: 0,
      tints: [tint],
      depth: 2,
    ),
  );

  void _glow(double x, double y, int color, double size, double depth) {
    final light = s.add(
      Sprite('v_luz', x, y, depth: depth)
        ..setTint(color)
        ..displayW = size
        ..displayH = size
        ..additive = true
        ..alpha = 0.45,
    );
    s.anim(500 + rnd.nextDouble() * 900, (k) => light.alpha = lerp(0.45, 0.2, k), ease: sineInOut, yoyo: true, repeat: -1);
  }

  void _playAnim(VAnim a, double left, double top) {
    final x = left + a.x, y = top + a.y;
    final amt = math.max(0.01, graphics.ambient);
    switch (a.kind) {
      case AnimKind.smoke:
        _smoke(x, y, 0x8a8088);
      case AnimKind.steam:
        _emit(
          Emitter(
            'v_fumo',
            x,
            y,
            frequency: 170 / amt,
            lifespan: 2200,
            speedY: const Range(-50, -26),
            speedX: const Range(-8, 10),
            scaleStart: 0.6,
            scaleEnd: 3,
            alphaStart: 0.55,
            alphaEnd: 0,
            tints: const [0xe8e0d8],
            depth: 5,
          ),
        );
      case AnimKind.embers:
        _emit(
          Emitter(
            'v_ponto',
            x,
            y,
            frequency: 130 / amt,
            lifespan: 1400,
            speedY: const Range(-60, -24),
            speedX: const Range(-14, 14),
            scaleStart: 1,
            scaleEnd: 0.2,
            alphaStart: 1,
            alphaEnd: 0,
            tints: const [0xff7a2a, 0xffc040],
            add: true,
            depth: 5,
          ),
        );
      case AnimKind.sparks:
        _emit(
          Emitter(
            'v_ponto',
            x,
            y,
            frequency: 1100 / amt,
            lifespan: 500,
            speed: const Range(30, 120),
            angle: const Range(200, 340),
            gravityY: 260,
            scaleStart: 0.8,
            scaleEnd: 0.2,
            tints: const [0xffd060],
            quantity: 8,
            add: true,
            depth: 5,
          ),
        );
      case AnimKind.bubbles:
        _emit(
          Emitter(
            'v_ponto',
            x,
            y,
            frequency: 220 / amt,
            lifespan: 900,
            speedY: const Range(-26, -10),
            speedX: const Range(-8, 8),
            scaleStart: 0.8,
            scaleEnd: 1.5,
            alphaStart: 0.9,
            alphaEnd: 0,
            tints: const [0xd8ffd0],
            depth: 5,
          ),
        );
      case AnimKind.glow:
        _glow(x, y, a.color, a.size, 4);
      case AnimKind.spin:
        final blades = s.add(Sprite(a.texture, x, y, depth: 4));
        s.anim(7000, (k) => blades.angle = 360 * k, repeat: -1);
      case AnimKind.sway:
        final leaf = s.add(Sprite(a.texture, x, y, originX: 0.5, originY: a.originY, depth: 4)..angle = -3);
        s.anim(1700 + rnd.nextDouble() * 500, (k) => leaf.angle = lerp(-3, 3, k), ease: sineInOut, yoyo: true, repeat: -1);
      case AnimKind.ripple:
        for (var i = 0; i < 3; i++) {
          final rx = x - a.w / 3 + (i * a.w) / 3;
          final ring = s.add(
            Shape((c, self) {
              c.drawRect(
                ui.Rect.fromCenter(center: ui.Offset(rx, y), width: 22 * self.x, height: 1),
                ui.Paint()..color = rgb(0xffffff, 0.7 * self.alpha),
              );
            }, depth: 4),
          )..x = 1;
          s.anim(
            1900,
            (k) {
              ring.x = lerp(1, 2.2, k);
              ring.alpha = 1 - k;
            },
            delay: i * 620.0,
            repeat: -1,
          );
        }
    }
  }

  /// Bichinho andando de um lado para o outro no chão do acampamento.
  void _walkCritter(ThemeId theme, double fromX, double toX, double ground) {
    final def = critters[theme]!;
    final animal = s.add(Sprite('v_bicho_${theme.name}_0', fromX, ground, originX: 0.5, originY: 1, depth: 5));
    var frame = 0;
    void flip() {
      frame = 1 - frame;
      animal.key = 'v_bicho_${theme.name}_$frame';
      s.delayedCall(170, flip);
    }

    s.delayedCall(170, flip);
    void walk(double to) {
      animal.flipX = to < animal.x;
      final from = animal.x;
      s.anim(
        (to - from).abs() / def.speed * 1000,
        (k) => animal.x = lerp(from, to, k),
        done: () => s.delayedCall(800 + rnd.nextDouble() * 2600, () => walk(to == toX ? fromX : toX)),
      );
    }

    walk(toX);
  }

  void _butterfly(double x, double y, int tint) {
    final b = s.add(Sprite('v_borboleta_0', x, y, depth: 7)..setTint(tint));
    var frame = 0;
    void flap() {
      frame = 1 - frame;
      b.key = 'v_borboleta_$frame';
      s.delayedCall(130, flap);
    }

    s.delayedCall(130, flap);
    final dx = 70 + rnd.nextDouble() * 60;
    var last = 0.0;
    s.anim(
      4200,
      (k) {
        b.x = x + dx * k;
        if ((k - last).abs() > 0.5) b.flipX = !b.flipX;
        b.flipX = k < last;
        last = k;
      },
      ease: sineInOut,
      yoyo: true,
      repeat: -1,
    );
    s.anim(900, (k) => b.y = y - 26 * k, ease: sineInOut, yoyo: true, repeat: -1);
  }

  /// Tudo o que enfeita e anima o acampamento, fora os prédios com morador.
  void _decorateVillage(int phase, double ground, int campTiles) {
    final theme = phaseTheme(phase);
    final st = villageStyle(phase);
    String key(String kind) => villageKey(phase, kind);

    // calçada por todo o acampamento
    s.add(TileArea(key('rua'), _at(4), ground, (campTiles - 6) * tile, 7, depth: 2));

    // casas ao fundo, mais escuras: dão profundidade e cada uma solta fumaça
    for (final col in backHouses) {
      final x = _at(col);
      s.add(
        Sprite(key('casa'), x, ground, originX: 0.5, originY: 1, depth: 1)
          ..setScale(0.78)
          ..setTint(0xb8b8c8),
      );
      if (st.roof != Roof.plano) _smoke(x + 67 * 0.78 - 75 * 0.78 + 40, ground - 170 * 0.78 + 14, st.smoke);
    }

    // marco do lugar
    final mark = landmarkOf(phase);
    final markX = _at(landmarkTile);
    final left = markX - mark.w / 2;
    final top = ground - mark.h;
    s.add(Sprite(key('marco'), markX, ground, originX: 0.5, originY: 1, depth: 3));
    for (final a in mark.anims) {
      _playAnim(a, left, top);
    }

    // bandeirinhas nos postes
    for (final col in bannerPoles) {
      final x = _at(col);
      s.add(Shape((c, _) => c.drawRect(ui.Rect.fromLTWH(x - 2, ground - 104, 4, 104), ui.Paint()..color = rgb(0x1b1420)), depth: 2));
      final flag = s.add(Sprite('${key('bandeira')}_0', x + 2, ground - 102, originX: 0, originY: 0, depth: 2));
      var f = 0;
      final delay = 240 + (col % 3) * 40;
      void wave() {
        f = 1 - f;
        flag.key = '${key('bandeira')}_$f';
        s.delayedCall(delay, wave);
      }

      s.delayedCall(delay, wave);
    }

    // arco de entrada com o nome do lugar, na saída do acampamento
    final gate = _at(campTiles - 2.0);
    final wood = hexRgb(st.wood[1]);
    final plaque = hexRgb(st.plaque);
    s.add(
      Shape((c, _) {
        final ink = ui.Paint()..color = rgb(0x1b1420);
        final fill = ui.Paint()..color = rgb(wood);
        for (final dx in const [-54.0, 54.0]) {
          c.drawRect(ui.Rect.fromLTWH(gate + dx - 7, ground - 93, 14, 93), ink);
          c.drawRect(ui.Rect.fromLTWH(gate + dx - 5, ground - 91, 10, 91), fill);
        }
        c.drawRect(ui.Rect.fromCenter(center: ui.Offset(gate, ground - 92), width: 156, height: 30), ink);
        c.drawRect(ui.Rect.fromCenter(center: ui.Offset(gate, ground - 92), width: 150, height: 24), ui.Paint()..color = rgb(plaque));
      }, depth: 7),
    );
    s.add(Label(phaseName(phase), gate, ground - 92, size: 12, bold: true, color: 0x3a2410, stroke: 0, originY: 0.5, depth: 7));

    // bichinhos
    _walkCritter(theme, _at(14), _at(25), ground);
    if (graphics.ambient > 0) _walkCritter(theme, _at(41), _at(46), ground);
    if (theme == ThemeId.campos || theme == ThemeId.floresta) {
      _butterfly(_at(20), ground - 56, 0xffd34d);
      _butterfly(_at(33), ground - 70, 0xff8ab0);
    }
    if (theme == ThemeId.neve) {
      for (final col in const [10.0, 25.0, 41.0]) {
        _smoke(_at(col), ground - 4, 0xffffff);
      }
    }
  }

  /// Luz dos postes e o toldo que balança.
  void _animateBuilding(int phase, BuildingKind kind, double x, double ground) {
    final st = villageStyle(phase);
    if (kind == BuildingKind.poste) {
      _glow(x, ground - 86, hexRgb(st.light), 110, 6);
    } else if (kind == BuildingKind.barraca) {
      final awning = s.add(Sprite('${villageKey(phase, 'barraca')}_toldo', x, ground - 96, originX: 0.5, originY: 0, depth: 4));
      s.anim(1100, (k) => awning.scaleY = lerp(1, 1.1, k), ease: sineInOut, yoyo: true, repeat: -1);
    } else if (kind == BuildingKind.acougue && st.roof != Roof.plano) {
      _smoke(x + 64, ground - 160, st.smoke);
    }
  }

  /// Casas, banco, açougue e enfeites da zona, com os moradores na frente.
  void _buildVillage() {
    const ground = groundRow * tile;
    const npcOffset = {BuildingKind.barraca: 0.0, BuildingKind.banco: -64.0, BuildingKind.acougue: 74.0, BuildingKind.quadro: 56.0};
    const signY = {BuildingKind.banco: 108.0, BuildingKind.acougue: 113.0, BuildingKind.quadro: 90.0};
    final phase = zone.phase;
    if (phase > 0 && zone.buildings.isNotEmpty) {
      ensureVillageArt(phase);
      _decorateVillage(phase, ground, zone.safeUntil ?? 0);
      // fachada do Mercadão: a mesma sala para todas as vilas
      final door = _at(marketTile.toDouble());
      s.add(Sprite(villageKey(phase, 'mercadao'), door, ground, originX: 0.5, originY: 1, depth: 3));
      s.add(Label(t('MERCADÃO'), door, ground - 103, size: 14, bold: true, color: 0x5e1f18, stroke: 0, originY: 0.5, depth: 4));
      _glow(door, ground - 44, 0xffcf7a, 130, 4);
      _doors.add(_Door(door, t('Entrar no Mercadão'), _enterMarket));
    }

    for (final b in zone.buildings) {
      final x = b.x * tile + tile / 2;
      final depth = b.kind == BuildingKind.poste || b.kind == BuildingKind.cerca ? 5.0 : 3.0;
      s.add(Sprite(villageKey(phase, b.kind.name), x, ground, originX: 0.5, originY: 1, depth: depth));
      _animateBuilding(phase, b.kind, x, ground);
      if (b.sign != null) {
        s.add(
          Label(
            t(b.sign!),
            x,
            ground - (signY[b.kind] ?? 100),
            size: b.kind == BuildingKind.banco ? 11 : 12,
            bold: true,
            stroke: 0,
            color: b.kind == BuildingKind.banco ? 0x3a2a1d : 0x5e1f18,
            originY: 0.5,
            depth: 4,
          ),
        );
      }
      if (b.npc == null) continue;
      final def = npcs[b.npc]!;
      final nx = x + (npcOffset[b.kind] ?? 0);
      final sprite = s.add(Sprite('${def.texture}_0', nx, ground - 2, originX: 0.5, originY: 1, depth: 6))
        ..flipX = nx > x || b.kind == BuildingKind.barraca;
      s.anim(600 + rnd.nextDouble() * 200, (k) => sprite.y = lerp(ground - 2, ground - 5, k), yoyo: true, repeat: -1);
      s.add(Label(def.name, nx, ground - 52, size: 12, color: 0xffd34d, bold: true, strokeColor: 0x3a2410, depth: 7));
      _npcs.add((sprite: sprite, id: b.npc!));
    }
    if (zone.safeUntil != null) {
      s.add(
        Label(
          '${t('← Acampamento')}\n${t('Monstros →')}',
          zone.safeUntil! * tile - tile * 2 + tile / 2,
          ground - 108,
          size: 12,
          bold: true,
          color: 0xfff7c2,
          strokeColor: 0x3a2410,
          depth: 7,
        ),
      );
    }
  }

  // ---------- Mercadão dos Moradores ----------

  void _buildHallBackground() {
    ensureHallArt();
    const ground = groundRow * tile;
    final worldW = zone.widthTiles * tile;
    const top = -500.0;
    s.add(Shape((c, _) => c.drawRect(ui.Rect.fromLTWH(0, top, worldW, ground - top), ui.Paint()..color = rgb(0x2a1a12)), depth: -20));
    s.add(TileArea('hall_parede', 0, top, worldW, ground - top, depth: -19));
    s.add(TileArea('hall_rodape', 0, ground - 72, worldW, 72, depth: -16));
    for (var x = 170.0; x < worldW; x += 420) {
      s.add(Sprite('hall_janela', x, ground - 86, originX: 0.5, originY: 1, depth: -18));
      // feixe de sol que entra pela janela
      final bx = x + 60;
      final beam = s.add(
        Shape((c, self) {
          final path = ui.Path()
            ..moveTo(bx - 120, ground - 226)
            ..lineTo(bx - 26, ground - 226)
            ..lineTo(bx + 120, ground)
            ..lineTo(bx - 10, ground)
            ..close();
          c.drawPath(
            path,
            ui.Paint()
              ..color = rgb(0xfff0c0, 0.09 * self.alpha)
              ..blendMode = ui.BlendMode.plus,
          );
        }, depth: 1),
      );
      s.anim(3200, (k) => beam.alpha = lerp(1, 5.5, k), ease: sineInOut, yoyo: true, repeat: -1);
    }
    // colunas e vigas de madeira
    s.add(
      Shape((c, _) {
        final ink = ui.Paint()..color = rgb(0x1b1420);
        final wood = ui.Paint()..color = rgb(0x55341a);
        for (var x = 0.0; x < worldW + 420; x += 420) {
          c.drawRect(ui.Rect.fromLTWH(x - 40 - 15, top, 30, ground - top), ink);
          c.drawRect(ui.Rect.fromLTWH(x - 40 - 13, top, 26, ground - top), wood);
        }
        for (final y in const [ground - 300, ground - 560]) {
          c.drawRect(ui.Rect.fromLTWH(0, y - 2, worldW, 22), ink);
          c.drawRect(ui.Rect.fromLTWH(0, y, worldW, 18), wood);
        }
      }, depth: -15),
    );
    _emit(
      Emitter(
        'v_ponto',
        worldW / 2,
        ground - 150,
        frequency: 260 / math.max(0.01, graphics.ambient),
        lifespan: 5000,
        spawnX: Range(-worldW / 2, worldW / 2),
        spawnY: const Range(-120, 120),
        speedX: const Range(-6, 8),
        speedY: const Range(-6, 6),
        alphaStart: 0.35,
        alphaEnd: 0,
        scaleStart: 0.5,
        scaleEnd: 0.2,
        tints: const [0xfff0c0],
        depth: 12,
      )..fastForward(5000),
    );
    s.add(TileArea('hall_piso', 0, ground, worldW, 400, depth: 2.5));
  }

  /// Interior: barracas com comerciantes, freguesia andando e, no meio, a banca dos jogadores.
  void _buildHall() {
    if (!zone.interior) return;
    const ground = groundRow * tile;
    final door = hallDoorTile * tile + tile / 2;
    s.add(Sprite('hall_porta', door, ground, originX: 0.5, originY: 1, depth: 3));
    _glow(door, ground - 60, 0xffe9a3, 150, 4);
    s.add(Label(t('SAÍDA'), door, ground - 142, size: 12, bold: true, color: 0xffe066, strokeColor: 0x3a2410, originY: 0.5, depth: 6));
    void tag(double x, String text) =>
        s.add(Label(text, x, ground - 52, size: 11, bold: true, color: 0xffd34d, strokeColor: 0x3a2410, depth: 7));
    final talkers = <(Sprite, List<String>)>[];
    for (final st in hallStalls.take(5)) {
      final x = st.tile * tile;
      s.add(Sprite('hall_barraca_${st.goods.name}', x, ground, originX: 0.5, originY: 1, depth: 3));
      final seller = s.add(
        Sprite('${st.npc}_0', x + 56, ground - 2, originX: 0.5, originY: 1, depth: 6)..setTint(st.tint == 0xffffff ? null : st.tint),
      );
      s.anim(600 + rnd.nextDouble() * 300, (k) => seller.y = lerp(ground - 2, ground - 5, k), yoyo: true, repeat: -1);
      tag(seller.x, st.name);
      talkers.add((seller, st.lines));
    }
    // de vez em quando um comerciante chama a freguesia
    void call() {
      final pick = talkers[rnd.nextInt(talkers.length)];
      final lines = pick.$2;
      if (lines.isNotEmpty) {
        final bubble = s.add(speechBubble(pick.$1.x, ground - 66, lines[rnd.nextInt(lines.length)]));
        s.delayedCall(3000, bubble.destroy);
      }
      s.delayedCall(4200, call);
    }

    s.delayedCall(4200, call);

    const stand = hallStandTile * tile;
    s.add(Sprite('hall_banca', stand, ground, originX: 0.5, originY: 1, depth: 3));
    s.add(Label(t('BANCA DOS JOGADORES'), stand, ground - 32, size: 12, bold: true, color: 0x5e1f18, stroke: 0, originY: 0.5, depth: 4));
    final zefa = s.add(Sprite('feirante_0', stand, ground - 2, originX: 0.5, originY: 1, depth: 6));
    s.anim(700, (k) => zefa.y = lerp(ground - 2, ground - 5, k), yoyo: true, repeat: -1);
    tag(stand, t('Dona Zefa'));
    _npcs.add((sprite: zefa, id: NpcId.zefa));

    // lanternas balançando
    for (var x = 90.0; x < 60 * tile; x += 210) {
      const y = ground - 276;
      final lamp = s.add(Sprite('hall_lanterna', x, y, originX: 0.5, originY: 0, depth: 4)..angle = -4);
      s.anim(1500 + rnd.nextDouble() * 600, (k) => lamp.angle = lerp(-4, 4, k), ease: sineInOut, yoyo: true, repeat: -1);
      _glow(x, y + 18, 0xffcf7a, 90, 4);
    }
    // varal de bandeirinhas
    s.add(
      Shape((c, _) {
        for (var x = 0.0; x < 60 * tile; x += 24) {
          final y = ground - 240 + math.sin(x / 60) * 8;
          final path = ui.Path()
            ..moveTo(x, y)
            ..lineTo(x + 16, y)
            ..lineTo(x + 8, y + 14)
            ..close();
          c.drawPath(path, ui.Paint()..color = ui.Color(hexColor(bunting[(x / 24).round() % 4])));
        }
      }, depth: 4),
    );

    // freguesia passeando
    if (graphics.ambient > 0) {
      for (final w in hallWalkers) {
        final walker = s.add(Sprite('${w.$1}_0', w.$3 * tile, ground, originX: 0.5, originY: 1, depth: 5)..setTint(w.$2));
        var f = 0;
        void step() {
          f = 1 - f;
          if (Tex.has('${w.$1}_$f')) walker.key = '${w.$1}_$f';
          s.delayedCall(220, step);
        }

        s.delayedCall(220, step);
        final dur = (w.$4 - w.$3) * 900;
        s.anim(
          dur,
          (k) {
            walker.x = lerp(w.$3 * tile, w.$4 * tile, k);
          },
          yoyo: true,
          hold: 1500,
          repeat: -1,
        );
        // vira ao chegar em cada ponta
        void turn(bool back) {
          walker.flipX = back;
          s.delayedCall(back ? dur + 2000 : dur + 1500, () => turn(!back));
        }

        s.delayedCall(dur + 1500, () => turn(true));
      }
    }

    final home = state.data.marketFrom ?? areaId(1, 1);
    _doors.add(_Door(door, t('Voltar para {place}', {'place': getZone(home).name}), () => _leaveTo(home, marketTile)));
  }

  void _enterMarket() {
    state.data.marketFrom = zone.id;
    state.save();
    _leaveTo('mercadao', 6);
  }

  void _leaveTo(String zoneId, int spawnX) {
    _transitioning = true;
    sfx.play('open');
    _fadeOut(250, () => start(zoneId: zoneId, spawnX: spawnX));
  }

  /// Painel do personagem pediu para viajar a um acampamento (mapa).
  void travelToCamp(int phase) => _leaveTo(areaId(phase, 1), marketTile);

  // ---------- loop ----------

  void _tick(double time, double delta) {
    if (_transitioning) {
      _syncSprites();
      return;
    }
    if (uiOpen) {
      player.move(PlayerInput(), time, delta);
      input.clearTaps();
      _hint.visible = false;
      if (hint.value != null) hint.value = null;
    } else {
      _handleInput(time, delta);
    }
    _worldTick(time, delta);
    state.questClock(delta, zone.phase, zone.area ?? 1);
  }

  void _handleInput(double time, double delta) {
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

    if (input.dash && player.dash(time)) {
      _comboStep = -1;
      _share('dash', {'f': player.facing});
    }
    if (input.attack) _attack(time);
    for (final k in input.powers) {
      _castPower(k, time);
    }
    for (final q in input.quick) {
      _useQuick(q, time);
    }
    input.clearTaps();
  }

  /// Tudo o que anda sozinho: projéteis, monstros, outros jogadores, cenário. Nunca para.
  void _worldTick(double time, double delta) {
    _groundUpdate(time);
    _monstersAttack(time);
    if (time < _dashUntil) _dashStrike(time);
    _syncNet(time, delta);
    _nameTag
      ..x = player.x
      ..y = player.rig.y - 58;

    for (final e in enemies) {
      if (e.puppet) {
        e.puppetTick(delta);
        continue;
      }
      final target = _aggroTarget(e);
      e.tick(time, delta, target.x, target.y);
      if (e.alive && e.y > gameHeight + 80) e.returnHome();
    }
    _sendMobPositions(time);
    _overlaps(time);
    _syncSprites();

    s.camera.follow(player.x, delta);
    final cam = s.camera;
    for (final p in _parallax) {
      p.obj.tileX = (cam.scrollX * p.factor + time * p.drift).roundToDouble();
    }
    _ambient?.update(delta);
    for (final e in _emitters) {
      e.update(delta);
    }

    // ponto seguro: só em chão firme e longe da beira, para não voltar caindo de novo
    if (player.onGround && time - _lastHurtAt > 500 && _firmFooting(player.x, player.y)) {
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

  bool _firmFooting(double x, double y) {
    const margin = tile * 2;
    return zone.platforms.any((p) => (p.y * tile - y).abs() < 6 && x >= p.x * tile + margin && x <= (p.x + p.w) * tile - margin);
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
    for (final p in List.of(_projectiles)) {
      if (!p.active || !p.body.enable) continue;
      for (final e in enemies) {
        if (!p.active) break;
        if (e.alive && e.body.enable && p.body.overlaps(e.body)) {
          if (p.other) {
            _otherShotHit(p, e);
          } else {
            _projectileHit(p, e);
          }
        }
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
        return _Interaction(t('Usar portal'), () => _usePortal(p.index));
      }
    }
    for (final d in _doors) {
      if ((d.x - px).abs() < 34 && (groundRow * tile - py).abs() < 50) return _Interaction(d.label, d.action);
    }
    for (final n in _npcs) {
      if ((n.sprite.x - px).abs() < 46 && (n.sprite.y - py).abs() < 50) {
        return _Interaction(npcs[n.id]!.prompt, () => _talkTo(n.id));
      }
    }
    return null;
  }

  /// Toque no mundo (coordenadas da tela): abre o perfil de outro jogador.
  bool tapAt(double screenX, double screenY) {
    if (!_ready || uiOpen) return false;
    final wx = screenX / _scale + s.camera.scrollX;
    final wy = screenY / _scale;
    for (final r in _remotes.values) {
      if (r.contains(wx, wy)) {
        final foe = enemies.any((e) => e.alive && math.sqrt(math.pow(e.body.centerX - wx, 2) + math.pow(e.body.centerY - wy, 2)) < 44);
        if (foe) return false;
        hooks?.openProfile(r.name);
        return true;
      }
    }
    return false;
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
      _share('slash', {'s': step, 'f': p.facing});
      sfx.play(
        finisher
            ? 'thrust'
            : step == 0
            ? 'swing0'
            : 'swing1',
      );
      _later(finisher ? 40 : 60, () => _swordHit(step));
    } else if (helmet.id == HelmetId.arqueiro) {
      _nextAttackAt = time + helmet.attackCooldown * state.attackCooldownMult;
      final target = _autoAim(arrowRange);
      final shot = _arrowLaunch(target);
      p.shootPose(shot.armAngle);
      _later(60, () {
        final tip = p.weaponTipAt(shot.armAngle);
        _flash(tip.x, tip.y, 0xf2e6a0, 0.6);
        sfx.play('bow');
        _fireArrow(tip.x, tip.y, shot.angle, state.attack.toDouble());
        _share('arrow', {'x': tip.x, 'y': tip.y, 'a': shot.angle, 'arm': shot.armAngle, 'f': p.facing});
      });
    } else {
      if (!state.useMp(mageAttackMp.toDouble())) {
        state.message(t('Sem mana! Use uma poção (2) ou troque de capacete.'), 0x9fb8ff);
        sfx.play('noMana');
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
        sfx.play('fire');
        final angle = target != null ? math.atan2(target.y - tip.y, target.x - tip.x) : (p.facing == 1 ? 0.0 : math.pi);
        _fireFireball(tip.x, tip.y, angle, state.attack * 1.4 * (1 + state.passive(PowerId.chama_viva, 'bonus')));
        _share('fire', {'x': tip.x, 'y': tip.y, 'a': angle, 'arm': armAngle, 'f': p.facing});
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

  /// Rastro da espada.
  void _swordFx(double x, double y, int f, int step) {
    if (step == 2) {
      final fx = s.add(Sprite('estocada', x + f * 8, y - 22, originX: 0, originY: 0.5, depth: 12))..scaleX = f.toDouble();
      s.anim(180, (k) {
        fx.alpha = 1 - k;
        fx.scaleX = f * lerp(1, 1.4, k);
      }, done: fx.destroy);
    } else {
      final fx = s.add(Sprite('corte', x + f * 14, y - 24, originX: 0.1, originY: 0.5, depth: 12))
        ..scaleX = f.toDouble()
        ..scaleY = step == 0 ? 1 : -1;
      s.anim(170, (k) {
        fx.alpha = 1 - k;
        fx.scaleX = f * lerp(1, 1.35, k);
      }, done: fx.destroy);
    }
  }

  void _swordHit(int step) {
    final p = player;
    final f = p.facing;
    final time = s.now;
    final finisher = step == 2;
    final reach = finisher ? 84.0 : 64.0;
    _swordFx(p.x, p.y, f, step);
    final box = Rect(f == 1 ? p.x - 6 : p.x - reach + 6, p.y - 56, reach, 60);
    var hit = false;
    for (final e in enemies) {
      if (e.alive && box.overlaps(e.body)) {
        _damageEnemy(e, state.attack * const [1.0, 1.1, 1.7][step], f, time, finisher ? 340 : 180);
        hit = true;
      }
    }
    if (hit) {
      sfx.play('swordHit', rate: finisher ? 0.8 : 1);
      _hitstop(finisher ? 90 : 45, finisher ? 0.006 : 0.003);
    }
  }

  void _castPower(PowerKey key, double time) {
    final def = activePower(state.data.current, key);
    final level = state.powerLevel(def.id);
    if (level == 0) {
      state.message(t('{name} ainda não foi aprendido. Abra o botão Poderes.', {'name': def.name}), 0xcccccc);
      return;
    }
    if (player.isDashing || time < player.lockedUntil) return;
    final readyAt = cooldownsUntil[def.id] ?? 0;
    if (time < readyAt) return;
    final st = def.stats(level);
    final cost = jsRound(st['mp']! * (1 - state.passive(PowerId.mente_clara, 'cost')));
    if (!state.useMp(cost.toDouble())) {
      state.message(t('Mana insuficiente para {name} ({n} MP).', {'name': def.name, 'n': cost}), 0x9fb8ff);
      sfx.play('noMana');
      return;
    }
    cooldownsUntil[def.id] = time + st['cooldown']!;
    cooldownsTotal[def.id] = st['cooldown']!;
    _floatText(player.x, player.y - 74, def.name, def.color, 12);
    _share('power', {'p': def.id.name});

    switch (def.id) {
      case PowerId.investida:
        _dashHits.clear();
        _dashMult = st['mult']!;
        _dashUntil = time + st['duration']!;
        player.charge(time, st['duration']!);
        _share('charge', {'d': st['duration'], 'f': player.facing});
        sfx.play('charge');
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
      sfx.play('bow', rate: 1.15);
      sfx.play('volley', volume: 0.6);
      final n = st['arrows']!.round();
      for (var i = 0; i < n; i++) {
        final spread = (i - (n - 1) / 2) * (0.34 / math.max(1, n - 1)) * 2;
        _fireArrow(tip.x, tip.y, shot.angle + spread, state.attack * st['mult']!);
      }
      _share('fan', {'x': tip.x, 'y': tip.y, 'a': shot.angle, 'arm': shot.armAngle, 'n': n, 'f': p.facing});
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
      sfx.play('bowHeavy');
      _fireArrow(tip.x, tip.y, angle, state.attack * st['mult']!, pierce: st['pierce']!.round(), speed: 1.35, grav: 0, tint: 0xffcf5a);
      _share('pierce', {'x': tip.x, 'y': tip.y, 'a': angle, 'arm': armAngle, 'f': p.facing});
    });
  }

  void _arrowRain(Stats st) {
    final p = player;
    final center = _areaTarget(arrowRange);
    p.shootPose(-165);
    sfx.play('bow', rate: 0.9);
    _share('rain', {'x': center.x, 'y': center.y, 'r': st['radius'], 'n': st['arrows']!.round(), 'f': p.facing});
    _rainFx(center.x, center.y, st['radius']!, st['arrows']!.round(), state.attack * st['mult']!, false);
  }

  void _rainFx(double cx, double cy, double radius, int arrows, double damage, bool other) {
    _later(150, () => sfx.play('volley'));
    final mark = s.add(Ellipse(cx, cy + 10, radius * 2, 18, 0xa8743f, 0.35, depth: 1));
    s.anim(500, (k) => mark.alpha = 0.35 * (1 - k), delay: 500, done: mark.destroy);
    for (var i = 0; i < arrows; i++) {
      _later(150 + i * 55.0, () {
        final x = cx + between(-radius.round(), radius.round());
        _fireArrow(x - 40, cy - 420, math.atan2(420, 40), damage, speed: 1.1, tint: 0xe8d4b0, other: other);
      });
    }
  }

  void _novaCast(Stats st) {
    final p = player;
    p.castPose(big: true);
    p.body.vy = -260;
    p.lockedUntil = s.now + 300;
    final radius = st['radius']!;
    _share('nova', {'r': radius, 'f': p.facing});
    sfx.play('novaCharge');
    _novaChargeFx(p.x, p.y);
    _later(230, () {
      _novaBlastFx(p.x, p.y, radius);
      sfx.play('nova');
      s.camera.shake(s.now, 160, 0.006);
      if (_damageArea(p.x, p.y - 22, radius, state.attack * st['mult']!, 300)) _hitstop(70, 0);
    });
  }

  void _novaChargeFx(double x, double y) {
    final charge = s.add(Sprite('brilho', x, y - 30, depth: 12)..setTint(0xb08cff))..setScale(0.3);
    s.anim(220, (k) {
      charge.setScale(lerp(0.3, 1.6, k));
      charge.alpha = lerp(1, 0.3, k);
    }, done: charge.destroy);
  }

  void _novaBlastFx(double x, double y, double radius) {
    final ring = s.add(Sprite('anel', x, y - 22, depth: 12))..setScale(0.2);
    final to = (2.2 * radius) / 140;
    s.anim(400, (k) {
      ring.setScale(lerp(0.2, to, k));
      ring.alpha = 1 - k;
    }, done: ring.destroy);
    _burst(x, y - 22, 0xb08cff, 20, radius * 0.85);
  }

  void _iceLance(Stats st) {
    final p = player;
    final target = _autoAim(fireballRange);
    final armAngle = target != null ? p.aimAngle(target.x, target.y) : -95.0;
    p.castPose(angle: armAngle);
    _later(100, () {
      final tip = p.weaponTipAt(armAngle);
      _flash(tip.x, tip.y, 0x8ad8ff, 1);
      sfx.play('ice');
      final angle = target != null ? math.atan2(target.y - tip.y, target.x - tip.x) : (p.facing == 1 ? 0.0 : math.pi);
      _fireIce(tip.x, tip.y, angle, state.attack * st['mult']!, st['slow']!.roundToDouble(), st['radius'] ?? 0, st['splash'] ?? 0);
      _share('ice', {'x': tip.x, 'y': tip.y, 'a': angle, 'arm': armAngle, 'f': p.facing, 'r': st['radius']});
    });
  }

  void _fireIce(double fx, double fy, double angle, double damage, double slow, double radius, double splash, {bool other = false}) {
    final sprite = s.add(Sprite('gelo', fx, fy, depth: 11))..angle = radToDeg(angle);
    final body = Body(fx - 10, fy - 6, 20, 12)
      ..allowGravity = false
      ..ignoreOneWay = true
      ..setVelocity(math.cos(angle) * 560, math.sin(angle) * 560);
    final proj = _Proj(
      sprite,
      body,
      'gelo',
      damage,
      math.cos(angle) >= 0 ? 1 : -1,
      slow: slow,
      radius: radius,
      splash: splash,
      other: other,
    );
    _addProj(proj);
    _later(1200, () => _killProj(proj));
  }

  void _meteor(Stats st) {
    final p = player;
    final target = _areaTarget(fireballRange + 100);
    p.castPose(big: true);
    p.lockedUntil = s.now + 300;
    final radius = st['radius']!;
    final groundY = _groundBelow(target.x, target.y);
    _share('meteor', {'x': target.x, 'y': groundY, 'r': radius, 'f': p.facing});
    _meteorFx(target.x, groundY, radius, () {
      s.camera.shake(s.now, 260, 0.01);
      if (_damageArea(target.x, groundY - 20, radius, state.attack * st['mult']!, 360)) _hitstop(90, 0);
    });
  }

  void _meteorFx(double x, double groundY, double radius, [void Function()? onImpact]) {
    final warn = s.add(Ellipse(x, groundY - 4, radius * 2, 22, 0xff7a1a, 0.25, depth: 1));
    s.anim(150, (k) => warn.alpha = lerp(0.25, 0.6, k), yoyo: true, repeat: 2);
    sfx.play('meteorFall');
    final rock = s.add(Sprite('bola_fogo', x + 160, groundY - 520, depth: 12))..setScale(2.4);
    final gen = _generation;
    s.anim(
      650,
      (k) {
        rock.x = lerp(x + 160, x, k);
        rock.y = lerp(groundY - 520, groundY - 12, k);
      },
      ease: quadIn,
      done: () {
        rock.destroy();
        warn.destroy();
        if (gen != _generation) return;
        final boom = s.add(Sprite('bola_fogo', x, groundY - 12, depth: 12));
        s.anim(380, (k) {
          boom.setScale(lerp(1, radius / 9, k));
          boom.alpha = 1 - k;
        }, done: boom.destroy);
        _burst(x, groundY - 12, 0xff7a1a, 26, radius);
        sfx.play('meteor');
        onImpact?.call();
      },
    );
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
    final hits = st['hits']!.round();
    _share('spin', {'n': hits, 'r': radius, 'f': p.facing});
    for (var i = 0; i < hits; i++) {
      _later(i * 140.0, () {
        p.spin(130);
        sfx.play('spin');
        _spinFx(p.x, p.y, radius);
        if (_damageArea(p.x, p.y - 24, radius, state.attack * st['mult']!, 200)) _hitstop(35, 0.003);
      });
    }
  }

  void _spinFx(double x, double y, double radius) {
    final fx = s.add(Sprite('anel', x, y - 24, depth: 12)..setTint(0xd9e2ee))..setScale(0.35);
    final to = (radius / 64) * 1.1;
    s.anim(180, (k) {
      fx.setScale(lerp(0.35, to, k));
      fx.alpha = 1 - k;
      fx.angle = 180 * k;
    }, done: fx.destroy);
  }

  void _warCryFx(double x, double y) {
    for (var i = 0; i < 3; i++) {
      final ring = s.add(Sprite('anel', x, y - 26, depth: 12)..setTint(0xff7a5a))..setScale(0.3);
      s.anim(
        420,
        (k) {
          ring.setScale(lerp(0.3, 2, k));
          ring.alpha = 1 - k;
        },
        delay: i * 120.0,
        done: ring.destroy,
      );
    }
  }

  void _warCry(Stats st, double time) {
    final p = player;
    _buff = (until: time + st['duration']!, bonus: st['bonus']!, reduce: st['reduce']!);
    buffUntil = _buff.until;
    p.squash(0.85, 1.25);
    sfx.play('warCry');
    s.camera.shake(s.now, 200, 0.006);
    _share('cry', {'f': p.facing});
    _warCryFx(p.x, p.y);
    state.message(
      t('Grito de Guerra: +{a}% de dano por {b}s.', {'a': jsRound(st['bonus']! * 100), 'b': jsRound(st['duration']! / 1000)}),
      0xff9f8a,
    );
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

  /// Peso do impacto: tremida de câmera (a física nunca para; online o mundo é de todos).
  void _hitstop(double ms, double shake) {
    if (shake > 0) s.camera.shake(s.now, ms + 40, shake);
  }

  void _flash(double x, double y, int color, double scale) {
    final f = s.add(Sprite('brilho', x, y, depth: 13)..setTint(color))..setScale(scale * 0.5);
    s.anim(140, (k) {
      f.setScale(lerp(scale * 0.5, scale * 1.2, k));
      f.alpha = 1 - k;
    }, done: f.destroy);
  }

  void _burst(double x, double y, int color, int total, double radius) {
    final count = graphics.count(total);
    for (var i = 0; i < count; i++) {
      final a = (i / count) * math.pi * 2;
      final sp = s.add(Sprite('px', x, y, depth: 13)..setTint(color));
      final tx = x + math.cos(a) * radius * floatBetween(0.6, 1);
      final ty = y + math.sin(a) * radius * floatBetween(0.6, 1);
      s.anim(
        420,
        (k) {
          sp.x = lerp(x, tx, k);
          sp.y = lerp(y, ty, k);
          sp.alpha = 1 - k;
        },
        ease: cubicOut,
        done: sp.destroy,
      );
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

  void _fireArrow(
    double fx,
    double fy,
    double angle,
    double damage, {
    int pierce = 0,
    double speed = 1,
    double grav = 1,
    int? tint,
    bool other = false,
  }) {
    final sp = arrowSpeed * speed;
    final sprite = s.add(Sprite('flecha', fx, fy, depth: 11))..angle = radToDeg(angle);
    if (tint != null) sprite.setTint(tint);
    final body = Body(fx - 9, fy - 6, 18, 12)
      ..gravityY = arrowGravity * grav - gravity
      ..ignoreOneWay = true
      ..setVelocity(math.cos(angle) * sp, math.sin(angle) * sp);
    final proj = _Proj(
      sprite,
      body,
      'flecha',
      damage,
      math.cos(angle) >= 0 ? 1 : -1,
      originX: fx,
      originY: fy,
      pierce: pierce,
      other: other,
    );
    _addProj(proj);
    _later(2200, () => _killProj(proj));
  }

  void _fireFireball(double fx, double fy, double angle, double damage, {bool other = false}) {
    final sprite = s.add(Sprite('bola_fogo', fx, fy, depth: 11));
    final body = Body(fx - 10, fy - 10, 20, 20)
      ..allowGravity = false
      ..ignoreOneWay = true
      ..setVelocity(math.cos(angle) * fireballSpeed, math.sin(angle) * fireballSpeed);
    final proj = _Proj(sprite, body, 'fogo', damage, math.cos(angle) >= 0 ? 1 : -1, other: other);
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
      _damageEnemy(e, p.damage, p.dir, s.now, 120, p.slow);
      _shatterIce(p, e);
      return;
    }
    if (p.hit.contains(e)) return;
    p.hit.add(e);
    _damageEnemy(e, _arrowDamage(p), p.dir, s.now);
    if (p.hit.length > p.pierce) _killProj(p);
  }

  /// Tiro de outro jogador encostou num monstro: mostra o impacto; o dano quem conta é o servidor.
  void _otherShotHit(_Proj p, Enemy e) {
    if (!p.active || !e.alive || !p.body.enable) return;
    if (p.kind == 'fogo') {
      _explode(p);
      return;
    }
    if (p.kind == 'gelo') {
      _iceShatterFx(p.sprite.x, p.sprite.y, p.radius);
      _killProj(p);
      return;
    }
    if (p.hit.contains(e)) return;
    p.hit.add(e);
    if (p.hit.length > p.pierce) _killProj(p);
  }

  void _projectileGround(_Proj p) {
    if (!p.active) return;
    if (p.kind == 'fogo') {
      _explode(p);
      return;
    }
    if (p.kind == 'gelo') {
      _shatterIce(p, null);
      return;
    }
    p.body.stop();
    p.body.enable = false;
    p.sprite.x = p.body.centerX;
    p.sprite.y = p.body.centerY;
    s.anim(400, (k) => p.sprite.alpha = 1 - k, delay: 900, done: () => _killProj(p));
  }

  /// A lança de gelo estilhaça: fere e deixa lentos os monstros em volta (menos o que levou o golpe direto).
  void _shatterIce(_Proj p, Enemy? struck) {
    final x = p.body.centerX, y = p.body.centerY;
    final damage = p.damage * p.splash;
    _killProj(p);
    _iceShatterFx(x, y, p.radius);
    if (p.other || p.radius <= 0 || damage <= 0) return;
    final time = s.now;
    for (final e in enemies) {
      if (!e.alive || e == struck) continue;
      final b = e.body;
      final nx = x.clamp(b.left, b.right);
      final ny = y.clamp(b.top, b.bottom);
      if (math.sqrt((x - nx) * (x - nx) + (y - ny) * (y - ny)) <= p.radius) _damageEnemy(e, damage, p.dir, time, 60, p.slow);
    }
  }

  void _iceShatterFx(double x, double y, double radius) {
    sfx.play('iceHit');
    _burst(x, y, 0x8ad8ff, 12, math.max(30, radius * 0.6));
    if (radius <= 0) return;
    final ring = s.add(
      Shape((c, self) {
        final r = radius * self.x;
        c.drawCircle(ui.Offset(x, y), r, ui.Paint()..color = rgb(0x8ad8ff, 0.18 * self.alpha));
        c.drawCircle(
          ui.Offset(x, y),
          r,
          ui.Paint()
            ..style = ui.PaintingStyle.stroke
            ..strokeWidth = 3
            ..color = rgb(0xdff4ff, 0.9 * self.alpha),
        );
      }, depth: 12),
    )..x = 0.2;
    s.anim(
      320,
      (k) {
        ring.x = lerp(0.2, 1, k);
        ring.alpha = 1 - k;
      },
      ease: cubicOut,
      done: ring.destroy,
    );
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
    sfx.play('boom');
    if (ball.other) return;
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

  /// Avisa os outros jogadores da zona do que este herói acabou de fazer.
  void _share(String kind, Map<String, Object?> data) {
    if (_remotes.isEmpty) return;
    final out = <String, Object?>{};
    data.forEach((k, v) {
      if (v == null) return;
      if (k == 'a' && v is num) {
        out[k] = (v * 1000).round() / 1000;
      } else if ((k == 'x' || k == 'y' || k == 'arm') && v is num) {
        out[k] = v.round();
      } else {
        out[k] = v;
      }
    });
    net.act(HeroAction(kind, out));
  }

  /// Mostra o ataque ou poder de outro jogador. Só desenho e som: nada aqui causa dano.
  void _playOtherAction(int id, HeroAction act) {
    final r = _remotes[id];
    if (r == null) return;
    final fv = act.num_('f');
    if (fv != null) r.face(fv < 0 ? -1 : 1);
    final f = r.side;
    final pos = r.position;
    final px = pos.x, py = pos.y;
    final sx = act.num_('x') ?? px, sy = act.num_('y') ?? py - 26;
    final a = act.num_('a') ?? (f == 1 ? 0.0 : math.pi);
    final arm = act.num_('arm') ?? -90;
    final radius = act.num_('r') ?? 100;
    switch (act.k) {
      case 'power':
        final pid = PowerId.values.where((p) => p.name == act.data['p']).firstOrNull;
        if (pid != null) {
          final def = powers[pid]!;
          _floatText(px, py - 74, def.name, def.color, 12);
        }
      case 'slash':
        final step = (act.num_('s') ?? 0).round();
        if (step == 0) {
          r.swing(-175, -15, 150);
        } else if (step == 1) {
          r.swing(-10, -170, 150);
        } else {
          r.swing(-60, -92, 90, hold: 160, ease: backOut);
        }
        r.squash(step == 1 ? 0.92 : 1.12, step == 1 ? 1.1 : 0.92);
        sfx.play(
          step == 2
              ? 'thrust'
              : step == 0
              ? 'swing0'
              : 'swing1',
        );
        _later(step == 2 ? 40 : 60, () {
          final at = r.position;
          _swordFx(at.x, at.y, f, step);
        });
      case 'arrow':
        r.swing(arm + 30, arm, 70, hold: 140);
        _flash(sx, sy, 0xf2e6a0, 0.6);
        sfx.play('bow');
        _fireArrow(sx, sy, a, 0, other: true);
      case 'fan':
        r.swing(arm + 30, arm, 70, hold: 140);
        _flash(sx, sy, 0xf2e6a0, 0.9);
        sfx.play('volley', volume: 0.6);
        final n = (act.num_('n') ?? 3).round();
        for (var i = 0; i < n; i++) {
          _fireArrow(sx, sy, a + (i - (n - 1) / 2) * (0.34 / math.max(1, n - 1)) * 2, 0, other: true);
        }
      case 'pierce':
        r.swing(arm + 30, arm, 70, hold: 140);
        _flash(sx, sy, 0xffcf5a, 1.1);
        sfx.play('bowHeavy');
        _fireArrow(sx, sy, a, 0, pierce: 99, speed: 1.35, grav: 0, tint: 0xffcf5a, other: true);
      case 'rain':
        r.swing(-135, -165, 70, hold: 140);
        _rainFx(sx, sy, radius, (act.num_('n') ?? 8).round(), 0, true);
      case 'fire':
        r.swing(-165, arm, 110, hold: 140, ease: backOut);
        _flash(sx, sy, 0xffb03a, 1);
        sfx.play('fire');
        _fireFireball(sx, sy, a, 0, other: true);
      case 'ice':
        r.swing(-165, arm, 110, hold: 140, ease: backOut);
        _flash(sx, sy, 0x8ad8ff, 1);
        sfx.play('ice');
        _fireIce(sx, sy, a, 0, 0, act.num_('r') ?? 0, 0, other: true);
      case 'nova':
        r.swing(-80, -178, 220, hold: 220, ease: backOut);
        r.squash(0.85, 1.2);
        sfx.play('novaCharge');
        _novaChargeFx(px, py);
        _later(230, () {
          final at = r.position;
          _novaBlastFx(at.x, at.y, radius);
          sfx.play('nova');
        });
      case 'meteor':
        r.swing(-80, -178, 220, hold: 220, ease: backOut);
        r.squash(0.85, 1.2);
        _meteorFx(sx, sy, radius);
      case 'spin':
        for (var i = 0; i < (act.num_('n') ?? 3).round(); i++) {
          _later(i * 140.0, () {
            if (_remotes[id] != r) return;
            final at = r.position;
            r.spin(130);
            sfx.play('spin');
            _spinFx(at.x, at.y, radius);
          });
        }
      case 'cry':
        r.squash(0.85, 1.25);
        sfx.play('warCry');
        _warCryFx(px, py);
      case 'charge':
        r.swing(-60, -92, 80, hold: act.num_('d') ?? 300, ease: backOut);
        r.squash(1.4, 0.75);
        sfx.play('charge');
        _speedLinesAt(px, py, f);
      case 'dash':
        r.squash(1.35, 0.78);
        sfx.play('dash');
        _speedLinesAt(px, py, f);
    }
  }

  void _speedLinesAt(double x, double y, int f) {
    if (!graphics.trails) return;
    for (var i = 0; i < 6; i++) {
      final l = s.add(Sprite('linha', x - f * between(0, 20), y - between(6, 40), depth: 9))..alpha = 0.8;
      final x0 = l.x, dx = -f * between(40, 90);
      s.anim(220, (k) {
        l.x = x0 + dx * k;
        l.alpha = 0.8 * (1 - k);
        l.scaleX = 1 - 0.7 * k;
      }, done: l.destroy);
    }
  }

  void _damageEnemy(Enemy e, double base, int dir, double time, [double knock = 180, double slowMs = 0]) {
    final r = _roll(base);
    if (slowMs > 0) e.slow(time, slowMs);
    final died = e.hurt(r.dmg.toDouble(), dir, time, knock);
    sfx.play('enemyHit', rate: 1 / math.max(0.7, e.def.scale), x: e.x, voice: math.Random().nextDouble() < 0.35 ? e.def.archetype : null);
    if (r.crit) sfx.play('crit');
    // online, o servidor soma os golpes de todos e avisa quem derrubou
    if (_sharedMobs) net.mobHit(enemies.indexOf(e), r.dmg.toDouble(), slowMs, dir);
    _lifeSteal(r.dmg.toDouble(), time);
    _burst(e.x, e.y - e.displayHeight / 2, r.crit ? 0xffcf5a : 0xffffff, r.crit ? 10 : 6, r.crit ? 46 : 30);
    _floatText(e.x, e.y - e.displayHeight, r.crit ? '${r.dmg}!' : '${r.dmg}', r.crit ? 0xffcf5a : 0xffffff, r.crit ? 18 : 14);
    if (died) _reward(e);
  }

  /// Sede de Batalha: cura uma parte do dano, com limite por segundo.
  void _lifeSteal(double dmg, double time) {
    final steal = state.passive(PowerId.vampirismo, 'steal');
    if (steal <= 0) return;
    if (time >= _stealWindowEnd) {
      _stealWindowEnd = time + 1000;
      _stealLeft = state.maxHp * lifeStealCap;
    }
    final amount = math.min(dmg * steal, _stealLeft);
    _stealLeft -= amount;
    if (amount > 0) state.heal(amount);
  }

  void _reward(Enemy e) {
    final def = e.def;
    final gap = state.level - def.level;
    final factor = (1 - (gap - 3) * 0.15).clamp(0.2, 1.2);
    final xp = math.max(1, jsRound(def.xp * factor));
    _floatText(e.x, e.y - e.displayHeight - 18, '+$xp XP', 0x9fe0ff, 13);
    final ups = state.gainXp(xp);
    if (ups > 0) _levelUp();
    state.questKill(def.id);
    if (state.recordKill(def.id)) state.message(t('Nova espécie no bestiário: {name}.', {'name': def.name}), 0xc6f5c2);
    final coins = def.boss ? 8 : between(1, 2);
    final total = between(def.gold[0], def.gold[1]);
    for (var i = 0; i < coins; i++) {
      _dropPickup(e.x, e.y - 20, 'moeda', math.max(1, jsRound(total / coins)));
    }
    final qty = 1 + ((def.phase - 1) / 6).floor();
    for (final d in def.drops) {
      if (rnd.nextDouble() < d.chance) _dropPickup(e.x, e.y - 20, d.item, items[d.item]!.kind == ItemKind.material ? qty : 1);
    }
    if (def.boss) state.message(t('{name} foi derrotado! Ele vai se reerguer em 1 minuto.', {'name': def.name}), 0xffcf5a);
  }

  /// Ajudou a derrubar: metade do XP e conta no bestiário, sem moedas nem itens.
  void _assistReward(Enemy e) {
    final def = e.def;
    final gap = state.level - def.level;
    final factor = (1 - (gap - 3) * 0.15).clamp(0.2, 1.2);
    final xp = math.max(1, jsRound(def.xp * factor * 0.5));
    _floatText(e.x, e.y - e.displayHeight - 18, '+$xp XP (${t('ajuda')})', 0x9fe0ff, 12);
    if (state.gainXp(xp) > 0) _levelUp();
    state.questKill(def.id);
    if (state.recordKill(def.id)) state.message(t('Nova espécie no bestiário: {name}.', {'name': def.name}), 0xc6f5c2);
  }

  // ---------- monstros compartilhados (online) ----------

  ({double x, double y}) _aggroTarget(Enemy e) {
    var best = (x: player.x, y: player.y);
    if (!_sharedMobs) return best;
    var bestD = math.sqrt(math.pow(e.x - best.x, 2) + math.pow(e.y - best.y, 2));
    for (final r in _remotes.values) {
      final pos = r.position;
      final d = math.sqrt(math.pow(e.x - pos.x, 2) + math.pow(e.y - pos.y, 2));
      if (d < bestD) {
        best = pos;
        bestD = d;
      }
    }
    return best;
  }

  /// Anfitrião: manda 10 vezes por segundo as posições dos monstros que se mexeram.
  void _sendMobPositions(double time) {
    if (!_sharedMobs || !net.isHost || _remotes.isEmpty || time - _lastMobSend < 100) return;
    final full = time - _lastMobFull > 1000;
    final list = <MobPos>[];
    for (var i = 0; i < enemies.length; i++) {
      final e = enemies[i];
      if (!e.alive) continue;
      final st = e.netState();
      final key = st.join(',');
      if (!full && _mobSent[i] == key) continue;
      _mobSent[i] = key;
      list.add(MobPos(i, st[0].toDouble(), st[1].toDouble(), st[2], st[3], st[4] == 1));
    }
    _lastMobSend = time;
    if (full) _lastMobFull = time;
    if (list.isNotEmpty || full) net.sendMobs(list);
  }

  void _applyNetMode() {
    final shared = net.online && net.rosterZone == zone.id && enemies.isNotEmpty;
    final was = _sharedMobs;
    _sharedMobs = shared;
    for (final e in enemies) {
      e.networked = shared;
      e.setPuppet(shared && !net.isHost);
      if (was && !shared && !e.alive) s.delayedCall(e.def.respawnMs.toDouble(), e.respawn);
    }
  }

  void _joinMobs(List<List<int>>? snapshot) {
    if (enemies.isEmpty) return;
    if (snapshot != null) {
      for (final row in snapshot) {
        if (row.length < 3) continue;
        final i = row[0];
        if (i < 0 || i >= enemies.length) continue;
        final e = enemies[i];
        if (row[2] > 0) {
          e.kill();
        } else {
          e.respawn();
          e.setHp(row[1].toDouble());
        }
      }
    } else {
      net.registerMobs(zone.id, [
        for (var i = 0; i < enemies.length; i++) [i, enemies[i].def.hp, enemies[i].def.respawnMs],
      ]);
    }
    _mobSent.clear();
    _applyNetMode();
  }

  void _onMobHit(NetMobHit h) {
    if (h.i < 0 || h.i >= enemies.length) return;
    final e = enemies[h.i];
    e.setHp(h.hp.toDouble());
    if (h.by == net.myId) return;
    if (h.d > 0 && e.alive) {
      _floatText(e.x, e.y - e.displayHeight, '${h.d}', 0xc8d8ff, 12);
      sfx.play('enemyHit', volume: 0.5);
    }
    if (!e.puppet) {
      if (h.d > 0) e.react(h.knock, s.now);
      if (h.slow > 0) e.slow(s.now, h.slow.toDouble());
    }
  }

  void _onMobDeath(NetMobDead d) {
    if (d.i < 0 || d.i >= enemies.length) return;
    final e = enemies[d.i];
    e.kill();
    if (d.by == net.myId) {
      _reward(e);
    } else if (d.assist.contains(net.myId)) {
      _assistReward(e);
    }
    if (e.def.boss && d.by != net.myId) {
      final who = _remotes[d.by]?.name ?? t('Alguém');
      state.message(t('{who} derrotou {name}!', {'who': who, 'name': e.def.name}), 0xffcf5a);
    }
  }

  // ---------- coleta ----------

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
      sfx.play('coin');
      _floatText(it.sprite.x, it.sprite.y - 10, '+${it.value}', 0xffd34d, 12);
      _removePickup(it);
      return;
    }
    final left = state.addItem(it.key, it.value);
    if (left == it.value) {
      if (s.now > _fullBagWarnAt) {
        _fullBagWarnAt = s.now + 3000;
        state.message(t('Inventário cheio! Venda materiais ao mercador ou descarte itens (I).'), 0xff9f8a);
      }
      return;
    }
    sfx.play('pickup');
    _floatText(it.sprite.x, it.sprite.y - 10, '+${items[it.key]!.name}', 0xc6f5c2, 11);
    if (left > 0) {
      it.value = left;
    } else {
      _removePickup(it);
    }
  }

  // ---------- itens no chão (de todos da zona) ----------

  /// Larga no chão a pilha de um slot da mochila (todos da zona podem pegar).
  void dropSlot(int index) {
    if (!net.online) {
      state.message(t('Sem conexão: não dá para largar itens agora.'), 0xff9f8a);
      return;
    }
    final slot = state.takeSlot(index);
    if (slot == null) return;
    net.dropItem(slot.id, slot.qty, player.x + player.facing * 36, player.y - 8);
    _lastDrop = (item: slot.id, qty: slot.qty, at: s.now);
    sfx.play('unequip');
    state.message(t('Você largou {n}× {name} no chão.', {'n': slot.qty, 'name': items[slot.id]?.name ?? slot.id}), 0xcccccc);
  }

  void _syncGround() {
    for (final gid in _ground.keys.toList()) {
      if (net.ground.containsKey(gid)) continue;
      _ground.remove(gid)?.destroy();
      _groundAsked.remove(gid);
      _groundIgnored.remove(gid);
    }
    for (final g in net.ground.values) {
      if (_ground.containsKey(g.gid)) continue;
      final key = Tex.has('item_${g.item}') ? 'item_${g.item}' : 'moeda';
      final sprite = s.add(Sprite(key, g.x, g.y - 14, depth: 9));
      final mine = _lastDrop;
      if (mine != null && mine.item == g.item && mine.qty == g.qty && s.now - mine.at < 3000) {
        _groundIgnored.add(g.gid);
        _lastDrop = null;
      }
      s.anim(700, (k) => sprite.y = lerp(g.y - 14, g.y - 20, k), ease: sineInOut, yoyo: true, repeat: -1);
      _ground[g.gid] = sprite;
    }
  }

  void _groundUpdate(double time) {
    for (final entry in _ground.entries) {
      final gid = entry.key;
      final sprite = entry.value;
      final near = (sprite.x - player.x).abs() <= 26 && (sprite.y - (player.y - 12)).abs() <= 40;
      if (_groundIgnored.contains(gid)) {
        if ((sprite.x - player.x).abs() > 60) _groundIgnored.remove(gid);
        continue;
      }
      if (!near || time < (_groundAsked[gid] ?? 0)) continue;
      final g = net.ground[gid];
      if (g == null || !items.containsKey(g.item)) continue;
      if (state.roomFor(g.item) < g.qty) {
        if (time > _groundFullWarnAt) {
          _groundFullWarnAt = time + 3000;
          state.message(t('Inventário cheio: abra espaço para pegar esse item.'), 0xff9f8a);
        }
        continue;
      }
      _groundAsked[gid] = time + 1500;
      net.pickItem(gid);
    }
  }

  void _got(String item, int qty) {
    if (!items.containsKey(item)) return;
    final left = state.addItem(item, qty);
    sfx.play('pickup');
    _floatText(player.x, player.y - 50, '+${items[item]!.name}${qty > 1 ? ' ×$qty' : ''}', 0xc6f5c2, 12);
    if (left > 0) net.dropItem(item, left, player.x, player.y - 8);
  }

  // ---------- dano no herói ----------

  /// Golpe dos monstros: quem estiver com o herói ao alcance e dando o bote ataca.
  void _monstersAttack(double time) {
    final p = player;
    if (time < p.invulnerableUntil || !p.active || _inSafeArea()) return;
    final hero = p.body;
    for (final e in enemies) {
      if (!e.alive || !e.body.enable) continue;
      final b = e.body;
      final near = Rect(b.x - _monsterReachX, b.y - _monsterReachY, b.w + _monsterReachX * 2, b.h + _monsterReachY * 2);
      if (!e.canHit() || !near.overlaps(hero)) continue;
      e.lunge(p.x);
      e.landedHit(time);
      _hurtPlayer(e.def.damage.toDouble(), e.x < p.x ? 1 : -1);
      return;
    }
  }

  /// Limites da perseguição: o chão contínuo em volta do monstro, fora do acampamento.
  void _setChaseBounds(Enemy e) {
    if (e.def.boss) return;
    final safe = (zone.safeUntil ?? 0) * tile;
    final col = (e.x / tile).floor();
    var from = col;
    var to = col + 1;
    if (e.def.flying) {
      from -= 14;
      to += 14;
    } else {
      final row = (e.y / tile).round();
      final parts = zone.platforms.where((q) => q.oneWay ? q.y == row : (q.y - row).abs() <= 2).toList()
        ..sort((a, c) => a.x.compareTo(c.x));
      final here = parts.indexWhere((q) => col >= q.x && col < q.x + q.w && q.y == row);
      if (here >= 0) {
        from = parts[here].x;
        to = parts[here].x + parts[here].w;
        for (var i = here + 1; i < parts.length && parts[i].x <= to; i++) {
          to = math.max(to, parts[i].x + parts[i].w);
        }
        for (var i = here - 1; i >= 0 && parts[i].x + parts[i].w >= from; i--) {
          from = math.min(from, parts[i].x);
        }
      }
    }
    e.chaseMinX = math.max(from * tile + 10, safe + tile);
    e.chaseMaxX = to * tile - 10;
  }

  /// Há onde cair nesta coluna, abaixo de `y` e fora do acampamento?
  bool _floorBelow(double x, double y) {
    if (x < ((zone.safeUntil ?? 0) + 1) * tile) return false;
    final col = (x / tile).floor();
    return zone.platforms.any((q) => col >= q.x && col < q.x + q.w && q.y * tile > y);
  }

  void _golemSlam(Enemy golem) {
    sfx.play('slam');
    s.camera.shake(s.now, 220, 0.008);
    final p = player;
    for (var i = 0, n = graphics.count(14); i < n; i++) {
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
      state.message(t('A onda de choque do Golem te atingiu! Pule na hora da queda.'), 0xff9f8a);
    }
  }

  void _hurtPlayer(double raw, int dir) {
    final time = s.now;
    final p = player;
    final reduce = time < _buff.until ? _buff.reduce : 0.0;
    final amount = math.max(1, jsRound(raw * math.max(0.2, state.damageTakenMult - reduce)));
    state.questHit();
    state.damage(amount.toDouble());
    _lastHurtAt = time;
    p.invulnerableUntil = time + 900;
    if (p.running) {
      p.body.vy = -140;
    } else {
      p.lockedUntil = time + 200;
      p.body.setVelocity(dir * 180.0, -220);
      p.facing = dir == 1 ? -1 : 1;
    }
    p.hurtPose();
    sfx.play('hurt');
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
    state.message(t('Você caiu! -{n} de vida.', {'n': loss}), 0xff9f8a);
    sfx.play('pit');
    player.reset(_safeX, _safeY - 4);
    player.invulnerableUntil = s.now + 1000;
  }

  void _die() {
    if (_transitioning) return;
    _transitioning = true;
    final lost = (state.data.gold * 0.7).floor();
    state.addGold(-lost);
    final home = _nearestVillage();
    state.message(
      t('Você desmaiou e acordou {where}. Perdeu {n} moedas, 70% do que levava (as do banco ficam seguras).', {
        'where': home.where,
        'n': lost,
      }),
      0xff6b6b,
    );
    player.body.stop();
    player.setDefeated();
    sfx.play('faint');
    _fadeOut(600, () {
      state.fullRestore();
      start(zoneId: home.zone, spawnX: home.spawnX);
    });
  }

  ({String zone, int spawnX, String where}) _nearestVillage() {
    if (zone.id == 'tutorial') return (zone: 'tutorial', spawnX: 3, where: t('no começo da trilha'));
    final phase = math.max(1, zone.phase);
    return (zone: areaId(phase, 1), spawnX: 9, where: t('no acampamento de {place}', {'place': phaseName(phase)}));
  }

  void _fadeOut(double ms, void Function() then) {
    final gen = _generation;
    s.anim(
      ms,
      (k) => s.camera.fade = k,
      done: () {
        if (gen == _generation) then();
      },
    );
  }

  // ---------- utilidades ----------

  void _useQuick(int slot, double time) {
    final id = state.data.quick[slot];
    if (id == null) {
      state.message(t('Atalho {n} vazio. Arraste um consumível para ele no inventário (I).', {'n': slot + 1}), 0xcccccc);
      return;
    }
    if (time < _nextItemAt) return;
    final (ok, text) = state.useItem(id);
    if (!ok) {
      sfx.play('error');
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
    sfx.play('levelUp');
    _floatText(p.x, p.y - 70, t('NÍVEL {n}!', {'n': state.level}), 0xffcf5a, 22);
    state.message(t('{name} subiu para o nível {n}! Vida e mana restauradas.', {'name': state.helmet.name, 'n': state.level}), 0xffcf5a);
    state.message(t('+3 pontos de atributo e +3 pontos de poder: use os botões Personagem e Poderes.'), 0xffe9a3);
    final sparks = graphics.count(18);
    for (var i = 0; i < sparks; i++) {
      final sp = s.add(Sprite('px', p.x, p.y - 20, depth: 13)..setTint(0xffcf5a));
      final a = (i / sparks) * math.pi * 2;
      final x0 = p.x, y0 = p.y - 20;
      s.anim(600, (k) {
        sp.x = x0 + math.cos(a) * 60 * k;
        sp.y = y0 + math.sin(a) * 60 * k;
        sp.alpha = 1 - k;
      }, done: sp.destroy);
    }
  }

  /// Subiu de nível por fora do combate (missão entregue).
  void celebrateLevel(int levels) {
    if (_ready && levels > 0) _levelUp();
  }

  void _floatText(double x, double y, String text, int color, double size) {
    final lbl = s.add(
      Label(text, x + between(-6, 6), y, size: size, bold: true, color: color, stroke: 4, strokeColor: 0x3a2410, originY: 0.5, depth: 40),
    );
    s.anim(
      900,
      (k) {
        lbl.y = y - 36 * k;
        lbl.alpha = 1 - k;
      },
      ease: cubicOut,
      done: lbl.destroy,
    );
  }

  void travel(String to, int portal) {
    final target = getZone(to);
    if (target.phase > 0) {
      final minLevel = levelRange(target.phase)[0];
      if (state.level + 3 < minLevel) {
        state.message(t('Cuidado: {place} tem monstros de nível {n}+.', {'place': target.name, 'n': minLevel}), 0xff9f8a);
      }
    }
    _transitioning = true;
    sfx.play('portal');
    _fadeOut(250, () => start(zoneId: to, portal: portal));
  }

  String _portalLabel(int index) {
    final phase = zone.phase;
    final area = zone.area ?? 1;
    if (zone.id == 'tutorial') return '${phaseName(1)} →';
    final (dz, _) = portalDestination(zone, index);
    if (phase == phaseCount && index == 1 && area == areasPerPhase) return t('{place} (fim da jornada!) →', {'place': phaseName(1)});
    final dPhase = phaseOf(dz);
    if (index == 0) return dPhase == phase ? t('← Voltar') : '← ${phaseName(dPhase)}';
    if (dPhase == phase) return t('Avançar →');
    return area == areasPerPhase && bossPhases.contains(phase)
        ? t('{place} → (vença o chefe)', {'place': phaseName(dPhase)})
        : '${phaseName(dPhase)} →';
  }

  void _usePortal(int index) {
    final phase = zone.phase;
    final area = zone.area ?? 1;
    if (index == 1 && area == areasPerPhase && bossPhases.contains(phase) && (state.data.kills['chefe_$phase'] ?? 0) == 0) {
      final boss = enemies.where((e) => e.def.boss).firstOrNull;
      state.message(t('O portal está selado. Derrote {name} para seguir em frente.', {'name': boss?.def.name ?? t('o chefe')}), 0xff9f8a);
      sfx.play('sealed');
      return;
    }
    final (dz, dp) = portalDestination(zone, index);
    if (zone.id == 'tutorial') {
      state.message(t('Bem-vindo a {place}! Converse com os moradores (E) e siga em frente.', {'place': phaseName(1)}), 0xffcf5a);
    } else if (phase == phaseCount && area == areasPerPhase && index == 1) {
      state.message(t('Você completou toda a jornada! Bem-vindo de volta ao começo, herói.'), 0xffcf5a);
    }
    travel(dz, dp);
  }

  /// Na primeira vez o morador conta a história dele; depois, falar com ele abre direto a ação.
  void _talkTo(NpcId npc) {
    player.body.vx = 0;
    final h = hooks;
    if (h == null) return;
    void act() {
      switch (npc) {
        case NpcId.iara:
          h.openQuests();
        case NpcId.zefa:
          h.openMarket();
        case NpcId.aurelia:
          h.openBank();
        case NpcId.joaquim:
          h.openShop(ShopVendor.acougue, zone.phase);
        case NpcId.bento:
          h.openShop(ShopVendor.bento, zone.phase);
      }
    }

    if (state.hasMet(npc)) return act();
    h.openDialogue(npc, (accepted) {
      state.meet(npc);
      if (accepted) s.delayedCall(160, act);
    });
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
      if (net.online && net.rosterZone == zone.id) {
        _joinMobs(net.mobs);
      } else {
        _applyNetMode();
      }
    }

    _netSub = net.events.listen((ev) {
      if (!_ready) return;
      switch (ev) {
        case NetRoom(:final players):
          onRoom(players);
          _syncGround();
        case NetJoin(:final player):
          add(player);
          count();
          state.message(t('{name} chegou em {place}.', {'name': player.name, 'place': zone.name}), 0x9fe0ff);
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
          sfx.play('chat', volume: id == net.myId ? 0.6 : 1);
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
        case NetInfo(:final text):
          state.message(text, 0x9fe0ff);
        case NetHost():
          _applyNetMode();
        case NetMobHit():
          _onMobHit(ev);
        case NetMobDead():
          _onMobDeath(ev);
        case NetMobRespawn(:final i):
          if (i >= 0 && i < enemies.length) enemies[i].respawn();
        case NetMobPos(:final list):
          for (final m in list) {
            if (m.i < 0 || m.i >= enemies.length) continue;
            final e = enemies[m.i];
            if (e.puppet) e.puppetTo(m.x, m.y, m.f, m.frame, m.lunge ? 1 : 0);
          }
        case NetFx(:final kind, :final i):
          if (kind == 'slam' && i >= 0 && i < enemies.length && enemies[i].alive) _golemSlam(enemies[i]);
        case NetAct(:final id, :final action):
          _playOtherAction(id, action);
        case NetGround():
          _syncGround();
        case NetGot(:final item, :final qty):
          _got(item, qty);
        case NetVersion() || NetSocial() || NetTradeState() || NetTransfer() || NetTradeClosed():
          // tratados pela tela do jogo (avisos, trocas e versão)
          break;
      }
    });
    netOnline.value = net.online;
    if (net.rosterZone == zone.id) {
      onRoom(net.roster.values.toList());
    } else {
      count();
    }
    _syncGround();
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
    _offGraphics?.call();
    _ready = false;
  }
}
