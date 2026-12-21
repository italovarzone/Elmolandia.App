import 'dart:math' as math;
import 'dart:ui' as ui;

import '../core/appearance.dart';
import '../core/config.dart';
import '../core/gear.dart';
import '../core/phases.dart';
import '../core/rng.dart';
import 'painter.dart';
import 'scenery.dart';

/// Toda a arte do jogo é gerada aqui, a partir de mapas de pixels e formas simples
/// (igual à versão web). Não há arquivos de imagem.
class Tex {
  Tex._();
  static final Map<String, ui.Image> _map = {};

  static ui.Image get(String key) => _map[key] ?? _map['px']!;
  static ui.Image? maybe(String key) => _map[key];
  static bool has(String key) => _map.containsKey(key);
  static void put(String key, ui.Image img) {
    _map[key]?.dispose();
    _map[key] = img;
  }

  static bool _ready = false;
  static bool get ready => _ready;

  /// Gera toda a arte. Chamado uma vez na abertura do app (em etapas, para a barra andar).
  static Iterable<double> generateAll() sync* {
    if (_ready) {
      yield 1;
      return;
    }
    _makeEffects();
    _makeProps();
    yield 0.1;
    _makeMerchant();
    _makeVillagers();
    _makeVillageProps();
    yield 0.2;
    _makeEnemies();
    yield 0.35;
    _makeItems();
    _makeGearIcons();
    yield 0.5;
    _makeTiles();
    for (final h in HelmetId.values) {
      put('icone_${h.name}', drawPixels([_head, _helmetArt[h.name]!], _heroPalette(h.name, defaultAppearance), 16, 2));
    }
    var i = 0;
    for (final t in ThemeId.values) {
      makeSceneryTheme(t);
      i++;
      yield 0.5 + 0.45 * i / ThemeId.values.length;
    }
    makeParticles();
    _ready = true;
    yield 1;
  }
}

const int outline = 0x1b1b2a;

// ---------- Herói ----------

const List<String> _head = ['', '', '', '', '....kkkkkkkk', '....kssssssk', '....ksssesek', '....kssssssk', '....ksssmssk', '.....kkkkkk'];

const List<String> _torsoArmed = [
  '....kttttttk',
  '...kTttttttTk',
  '..ksTttttttTsk',
  '..ksTttttttTsk',
  '..kkTttttttTkk',
  '...kbbbbybbbk',
  '...kTttttttTk',
];

const List<String> _torso = ['....kttttttk', '....kTttttTk', '....kTttttTk', '....kTttttTk', '....kTttttTk', '....kbbbybbk', '....kTttttTk'];

const List<String> _legStand = ['....kppkkppk', '....kppkkppk', '....kppkkppk', '....kookkook', '....kkkkkkkk'];
const List<String> _legWide = ['....kppkkppk', '...kppk..kppk', '..kppk....kppk', '..kook....kook', '..kkkk....kkkk'];
const List<String> _legTogether = ['.....kpppk', '.....kpppk', '.....kpppk', '.....kooook', '.....kkkkkk'];
const List<String> _legTuck = ['....kppkkppk', '...kppkkpppk', '..kookkkookk', '..kkkk.kkkk', ''];
const List<String> _legFall = ['....kppkkppk', '...kppk..kppk', '...kppk..kppk', '...kook..kook', '...kkkk..kkkk'];

/// Quadros do corpo do herói.
const Map<String, List<String>> heroFrames = {
  'idle': _legStand,
  'run0': _legWide,
  'run1': _legTogether,
  'jump': _legTuck,
  'fall': _legFall,
};

const List<List<String>> _legs = [_legStand, _legWide, _legTogether];

const Map<String, List<String>> _helmetArt = {
  'guerreiro': ['.......gg', '......gggg', '....kkhhhhkk', '...khhhhhhhHk', '...khhhhhhhHk', '...khkkkkkkhk', '...kh......hk', '...kH......Hk', '....kk....kk'],
  'arqueiro': ['......kkkk', '....kkhhhhkg', '...khhhhhhhkg', '..khhhhhhhhhk', '.kHhhhhhhhhhk', '..kHhk.....hk', '..kHhk......k', '..kHHk......k', '...kk'],
  'mago': ['.......kk', '......khhk', '.....khhghk', '....khhhhhhk', '..kkkkkkkkkkkk', '..kHHHHHHHHHHk'],
  'mercador': ['', '', '....kkkkkkkk', '...khhhhhhhhk', '..kHHHHHHHHHHk'],
};

const Map<String, Map<String, int>> _helmetPalettes = {
  'guerreiro': {'h': 0xb8c4d6, 'H': 0x7d8aa1, 'g': 0xd94a3a},
  'arqueiro': {'h': 0x4f9d4a, 'H': 0x2f6b31, 'g': 0xf2e6a0},
  'mago': {'h': 0x5b4bd1, 'H': 0x3a2f94, 'g': 0xffe066},
  'mercador': {'h': 0xc9873a, 'H': 0x8a5a22},
};

Map<String, int> _heroPalette(String id, Appearance look) {
  final skin = skinTones[look.skin];
  final tunicBase = id == 'mercador' ? 0xa8463a : tunicColors[look.tunic].base;
  final tunicShade = id == 'mercador' ? 0x7a3128 : tunicColors[look.tunic].shade;
  return {
    'k': outline,
    's': skin.base,
    'e': outline,
    'm': skin.shade,
    'b': 0x6b4423,
    'y': 0xffd34d,
    'p': 0x3a3a4a,
    'o': 0x5a3a22,
    't': tunicBase,
    'T': tunicShade,
    ..._helmetPalettes[id]!,
  };
}

void _makeMerchant() {
  for (var f = 0; f < _legs.length; f++) {
    final body = [..._head, ..._torsoArmed, ..._legs[f]];
    Tex.put('mercador_$f', drawPixels([body, _helmetArt['mercador']!], _heroPalette('mercador', defaultAppearance), 16, 2));
  }
}

const Map<String, List<String>> _npcHeads = {
  'banqueira': ['.....kkkkkk', '.....khhhhk', '.....khhhhk', '.....kggggk', '...kkkkkkkkkk'],
  'acougueiro': ['', '', '....kkkkkkk', '...khhhhhhhk', '...khhhhhhhk', '....kHHHHHk'],
};

void _makeNpc(String key, Map<String, int> pal) {
  for (var f = 0; f < _legs.length; f++) {
    final body = [..._head, ..._torsoArmed, ..._legs[f]];
    Tex.put('${key}_$f', drawPixels([body, _npcHeads[key]!], {..._heroPalette('mercador', defaultAppearance), ...pal}, 16, 2));
  }
}

void _makeVillagers() {
  _makeNpc('banqueira', {'h': 0x2a2a3a, 'g': 0xd9b24a, 't': 0x5b3a8a, 'T': 0x3f2862, 's': 0xd9a273, 'm': 0xa8754a});
  _makeNpc('acougueiro', {'h': 0xf4efe0, 'H': 0xd8d0c0, 't': 0xf4efe0, 'T': 0xb8433a, 's': 0xf2c9a0});
}

// ---------- vila ----------

void _makeHouse(String key, int wall, int wallShade, int roof, int roofShade) {
  const w = 150.0, h = 160.0;
  Tex.put(key, gfxImage(150, 160, (g) {
    g.fillStyle(outline);
    g.fillRect(104, 6, 22, 44);
    g.fillStyle(0x8a5a3b);
    g.fillRect(107, 9, 16, 41);
    g.fillStyle(outline);
    g.fillRect(12, 58, w - 24, h - 58);
    g.fillStyle(wall);
    g.fillRect(15, 60, w - 30, h - 60);
    g.fillStyle(wallShade);
    for (var y = 72.0; y < h; y += 14) {
      g.fillRect(15, y, w - 30, 2);
    }
    g.fillStyle(outline);
    g.fillTriangle(0, 66, w / 2, 6, w, 66);
    g.fillStyle(roof);
    g.fillTriangle(6, 63, w / 2, 12, w - 6, 63);
    g.fillStyle(roofShade);
    g.fillRect(6, 58, w - 12, 6);
    g.fillStyle(outline);
    g.fillRect(58, 104, 34, 56);
    g.fillStyle(0x6b4423);
    g.fillRect(61, 107, 28, 53);
    g.fillStyle(0xd9b24a);
    g.fillRect(82, 132, 4, 4);
    for (final wx in [26.0, 102.0]) {
      g.fillStyle(outline);
      g.fillRect(wx, 84, 26, 26);
      g.fillStyle(0xffe9a3);
      g.fillRect(wx + 3, 87, 20, 20);
      g.fillStyle(outline);
      g.fillRect(wx + 12, 87, 2, 20);
      g.fillRect(wx + 3, 96, 20, 2);
    }
  }));
}

void _makeBank() {
  const w = 240.0, h = 190.0;
  Tex.put('banco', gfxImage(240, 190, (g) {
    g.fillStyle(outline);
    g.fillRect(14, 62, w - 28, h - 74);
    g.fillStyle(0xd8d4c8);
    g.fillRect(17, 64, w - 34, h - 76);
    g.fillStyle(0xbdb8aa);
    for (var y = 78.0; y < h - 12; y += 16) {
      g.fillRect(17, y, w - 34, 2);
    }
    g.fillStyle(outline);
    g.fillTriangle(4, 66, w / 2, 6, w - 4, 66);
    g.fillStyle(0xe8e4d8);
    g.fillTriangle(12, 62, w / 2, 13, w - 12, 62);
    g.fillStyle(0xbdb8aa);
    g.fillRect(8, 60, w - 16, 8);
    g.fillStyle(0x8a5a00);
    g.fillCircle(w / 2, 42, 14);
    g.fillStyle(0xffd34d);
    g.fillCircle(w / 2, 42, 11);
    g.fillStyle(0xfff4c0);
    g.fillRect(w / 2 - 4, 35, 3, 12);
    for (final cx in [34.0, 76.0, 164.0, 206.0]) {
      g.fillStyle(outline);
      g.fillRect(cx - 10, 70, 20, h - 84);
      g.fillStyle(0xf4f0e4);
      g.fillRect(cx - 7, 72, 14, h - 88);
      g.fillStyle(0xd8d4c8);
      g.fillRect(cx - 2, 72, 3, h - 88);
      g.fillStyle(outline);
      g.fillRect(cx - 13, 68, 26, 6);
    }
    g.fillStyle(outline);
    g.fillRect(w / 2 - 26, 100, 52, h - 112);
    g.fillStyle(0x5e3b20);
    g.fillRect(w / 2 - 23, 103, 46, h - 115);
    g.fillStyle(0x7a4f2c);
    g.fillRect(w / 2 - 1, 103, 2, h - 115);
    g.fillStyle(0xd9b24a);
    g.fillRect(w / 2 - 8, 140, 4, 4);
    g.fillRect(w / 2 + 4, 140, 4, 4);
    g.fillStyle(outline);
    g.fillRect(4, h - 12, w - 8, 12);
    g.fillStyle(0xbdb8aa);
    g.fillRect(7, h - 10, w - 14, 4);
    g.fillStyle(0xa8a294);
    g.fillRect(7, h - 5, w - 14, 5);
  }));
}

void _makeButcher() {
  const w = 200.0, h = 160.0;
  Tex.put('acougue', gfxImage(200, 160, (g) {
    g.fillStyle(outline);
    g.fillRect(10, 30, w - 20, h - 30);
    g.fillStyle(0x9a6a3a);
    g.fillRect(13, 32, w - 26, h - 32);
    g.fillStyle(0x7a4f2c);
    for (var x = 30.0; x < w - 13; x += 20) {
      g.fillRect(x, 32, 2, h - 32);
    }
    g.fillStyle(outline);
    g.fillRect(0, 18, w, 16);
    g.fillStyle(0x6b4423);
    g.fillRect(3, 20, w - 6, 11);
    for (var i = 0; i < 9; i++) {
      g.fillStyle(i % 2 == 0 ? 0xb8433a : 0xf4efe0);
      g.fillRect(8 + i * 20.5, 62, 21, 20);
    }
    g.fillStyle(outline);
    g.fillRect(8, 82, w - 16, 3);
    for (var i = 0; i < 9; i++) {
      g.fillStyle(i % 2 == 0 ? 0xb8433a : 0xf4efe0);
      g.fillTriangle(8 + i * 20.5, 85, 18.5 + i * 20.5, 94, 29 + i * 20.5, 85);
    }
    g.fillStyle(0x3a2616);
    g.fillRect(24, 96, w - 48, 34);
    for (final hx in [44.0, 78.0, 122.0, 156.0]) {
      g.fillStyle(outline);
      g.fillRect(hx, 96, 2, 8);
      g.fillEllipse(hx + 1, 114, 18, 22);
      g.fillStyle(0xa8463a);
      g.fillEllipse(hx + 1, 114, 14, 18);
      g.fillStyle(0xf4efe0);
      g.fillRect(hx - 1, 102, 4, 4);
    }
    g.fillStyle(outline);
    g.fillRect(16, 128, w - 32, 32);
    g.fillStyle(0xc8a070);
    g.fillRect(19, 130, w - 38, 9);
    g.fillStyle(0x8a5a2b);
    g.fillRect(19, 139, w - 38, 21);
    g.fillStyle(outline);
    g.fillRect(52, 36, w - 104, 22);
    g.fillStyle(0xe8d4b0);
    g.fillRect(55, 39, w - 110, 16);
  }));
}

void _makeVillageProps() {
  Tex.put('poco', gfxImage(70, 84, (g) {
    g.fillStyle(outline);
    g.fillRect(8, 4, 54, 8);
    g.fillRect(10, 10, 5, 46);
    g.fillRect(55, 10, 5, 46);
    g.fillStyle(0x8a5a3b);
    g.fillRect(10, 6, 50, 4);
    g.fillStyle(0x6b4423);
    g.fillRect(33, 12, 4, 26);
    g.fillStyle(outline);
    g.fillRoundedRect(4, 50, 62, 34, 6);
    g.fillStyle(0x8a90a8);
    g.fillRoundedRect(7, 53, 56, 28, 5);
    g.fillStyle(0x6a7088);
    for (var x = 13.0; x < 60; x += 14) {
      g.fillRect(x, 53, 2, 28);
    }
    g.fillRect(7, 66, 56, 2);
  }));
  Tex.put('poste', gfxImage(24, 96, (g) {
    g.fillStyle(0xffe9a3, 0.25);
    g.fillCircle(12, 14, 12);
    g.fillStyle(outline);
    g.fillRect(9, 20, 6, 74);
    g.fillRect(4, 90, 16, 6);
    g.fillRect(4, 4, 16, 18);
    g.fillStyle(0xffe066);
    g.fillRect(7, 7, 10, 12);
  }));
  Tex.put('cerca', gfxImage(96, 34, (g) {
    for (var x = 2.0; x < 96; x += 16) {
      g.fillStyle(outline);
      g.fillRect(x, 2, 10, 32);
      g.fillStyle(0xe8d4b0);
      g.fillRect(x + 2, 4, 6, 30);
    }
    g.fillStyle(outline);
    g.fillRect(0, 12, 96, 6);
    g.fillRect(0, 24, 96, 6);
    g.fillStyle(0xc8a070);
    g.fillRect(0, 13, 96, 4);
    g.fillRect(0, 25, 96, 4);
  }));
  _makeHouse('casa_1', 0xe8d4b0, 0xc8b490, 0xb8433a, 0x86302a);
  _makeHouse('casa_2', 0xc8dce8, 0xa8bccb, 0x3b6fb6, 0x2a4f86);
  _makeHouse('casa_3', 0xe8e0c8, 0xc8c0a8, 0x4f9d4a, 0x2f6b31);
  _makeHouse('casa_4', 0xf0c8a8, 0xd0a888, 0x7a3fb0, 0x552b7e);
  _makeBank();
  _makeButcher();
  Tex.put('barraca', gfxImage(160, 100, (g) {
    g.fillStyle(0x6b4423);
    g.fillRect(6, 30, 8, 70);
    g.fillRect(146, 30, 8, 70);
    g.fillStyle(0x8a5a2b);
    g.fillRect(0, 70, 160, 30);
    g.fillStyle(0x6b4423);
    g.fillRect(0, 70, 160, 5);
    for (var i = 0; i < 8; i++) {
      g.fillStyle(i % 2 == 0 ? 0xd94a3a : 0xf4efe0);
      g.fillRect(i * 20.0, 14, 20, 22);
    }
    g.fillStyle(0xd94a3a);
    g.fillTriangle(0, 14, 80, 0, 160, 14);
  }));
}

// ---------- braço e arma ----------

/// Desenha o braço (apontando para baixo, ombro no topo) e a arma da classe.
ui.Image _makeArm(String id, Appearance look, [int? sleeve]) {
  final skin = skinTones[look.skin];
  final tBase = sleeve ?? tunicColors[look.tunic].base;
  final tShade = sleeve ?? tunicColors[look.tunic].shade;
  const dims = {'guerreiro': [16, 48], 'arqueiro': [36, 24], 'mago': [18, 54], 'tras': [8, 15]};
  final w = dims[id]![0];
  final h = dims[id]![1];
  final cx = w / 2;
  return gfxImage(w, h, (g) {
    void drawArm(int sleeveC, int hand) {
      g.fillStyle(outline);
      g.fillRect(cx - 4, 0, 8, 15);
      g.fillStyle(sleeveC);
      g.fillRect(cx - 3, 1, 6, 8);
      g.fillStyle(hand);
      g.fillRect(cx - 3, 9, 6, 5);
    }

    if (id == 'tras') {
      drawArm(tShade, skin.shade);
    } else if (id == 'guerreiro') {
      drawArm(tBase, skin.base);
      g.fillStyle(outline);
      g.fillRect(1, 13, w - 2, 5);
      g.fillStyle(0xd9b24a);
      g.fillRect(2, 14, w - 4, 3);
      g.fillStyle(outline);
      g.fillRect(cx - 4, 18, 8, 26);
      g.fillTriangle(cx - 4, 44, cx + 4, 44, cx, h.toDouble());
      g.fillStyle(0xdfe6ee);
      g.fillRect(cx - 3, 18, 6, 25);
      g.fillTriangle(cx - 3, 43, cx + 3, 43, cx, h - 2);
      g.fillStyle(0xffffff);
      g.fillRect(cx - 3, 18, 2, 24);
    } else if (id == 'arqueiro') {
      drawArm(tBase, skin.base);
      g.lineStyle(5, outline);
      g.beginPath();
      g.arc(cx, 2, 16, degToRad(15), degToRad(165));
      g.strokePath();
      g.lineStyle(3, 0x9a6a35);
      g.beginPath();
      g.arc(cx, 2, 16, degToRad(17), degToRad(163));
      g.strokePath();
      g.lineStyle(1, 0xf4efe0);
      g.lineBetween(cx - 15.5, 6, cx + 15.5, 6);
      g.fillStyle(outline);
      g.fillRect(cx - 4, 13, 8, 7);
      g.fillStyle(skin.base);
      g.fillRect(cx - 3, 14, 6, 5);
    } else {
      g.fillStyle(outline);
      g.fillRect(cx - 3, 4, 6, 40);
      g.fillStyle(0x7a4f2c);
      g.fillRect(cx - 2, 4, 4, 40);
      drawArm(tBase, skin.base);
      g.fillStyle(0xffe066, 0.35);
      g.fillCircle(cx, 47, 8);
      g.fillStyle(outline);
      g.fillCircle(cx, 47, 6);
      g.fillStyle(0x8ad8ff);
      g.fillCircle(cx, 47, 5);
      g.fillStyle(0xffffff);
      g.fillRect(cx - 2, 44, 2, 2);
    }
  });
}

// ---------- herói com equipamento ----------

const Map<String, List<List<String>>> _helmetOrnaments = {
  'guerreiro': [
    ['', 'g.............g', 'gg...........gg', '.gg.........gg'],
    ['......gggg', '.....gggggg', 'gg..........ggg', '.gg.........gg'],
  ],
  'arqueiro': [
    ['', '...........gg', '............gg', '.............g'],
    ['.........g', '.........ggg', '...........ggg', '.............g'],
  ],
  'mago': [
    ['', '', '', '', '', '...g...g...g'],
    ['......g..g', '.......gg', '', '', '', '...g...g...g'],
  ],
};
const List<String> _wings = ['', '', '', '', 'gg............gg', 'ggg..........ggg', '.gg..........gg'];
final List<String> _pauldrons = [...List.filled(10, ''), '...kyyk..kyyk', '...kyyk..kyyk'];
final List<String> _emblem = [...List.filled(11, ''), '.......yy', '.......yy'];

List<String> _gearLegs(List<String> legs, int shorts, int boots) {
  final out = <String>[];
  for (var i = 0; i < legs.length; i++) {
    var r = legs[i];
    if (boots > 0) r = r.replaceAll('o', 'O');
    if (i < 2) {
      out.add(shorts > 0 ? r.replaceAll('p', 'q') : r);
    } else if (boots > 0) {
      out.add(r.replaceAll('p', 'U'));
    } else {
      out.add(shorts > 0 ? r.replaceAll('p', 's') : r);
    }
  }
  return out;
}

List<int> _kitColors(HelmetId helmet, int tier) => kits[helmet]![tier - 1].colors;

ui.Image _makeGearArm(HelmetId helmet, Appearance look, int tier, int chest) {
  if (tier == 0) return _makeArm(helmet.name, look, chest > 0 ? _kitColors(helmet, chest)[0] : null);
  final skin = skinTones[look.skin];
  final sleeve = chest > 0 ? _kitColors(helmet, chest)[0] : tunicColors[look.tunic].base;
  final cols = _kitColors(helmet, tier);
  final m = cols[0], l = cols[1], a = cols[2];
  late int w, h;
  late void Function(Gfx g) draw;
  void drawArm(Gfx g, double cx) {
    g.fillStyle(outline);
    g.fillRect(cx - 4, 0, 8, 15);
    g.fillStyle(sleeve);
    g.fillRect(cx - 3, 1, 6, 8);
    g.fillStyle(skin.base);
    g.fillRect(cx - 3, 9, 6, 5);
  }

  if (helmet == HelmetId.guerreiro) {
    final blade = 24 + tier * 2;
    w = tier >= 5 ? 22 : 16;
    h = 18 + blade + 6;
    draw = (g) {
      final cx = w / 2;
      if (tier >= 8) {
        g.fillStyle(l, 0.3);
        g.fillRect(cx - 6, 16, 12, blade + 6.0);
      }
      drawArm(g, cx);
      g.fillStyle(outline);
      g.fillRect(1, 13, w - 2.0, 5);
      g.fillStyle(a);
      g.fillRect(2, 14, w - 4.0, 3);
      g.fillStyle(outline);
      g.fillRect(cx - 4, 18, 8, blade.toDouble());
      g.fillTriangle(cx - 4, 18.0 + blade, cx + 4, 18.0 + blade, cx, h.toDouble());
      g.fillStyle(l);
      g.fillRect(cx - 3, 18, 6, blade - 1.0);
      g.fillTriangle(cx - 3, 17.0 + blade, cx + 3, 17.0 + blade, cx, h - 2.0);
      g.fillStyle(m);
      g.fillRect(cx, 20, 2, blade - 6.0);
      g.fillStyle(0xffffff);
      g.fillRect(cx - 3, 18, 1, blade - 2.0);
    };
  } else if (helmet == HelmetId.arqueiro) {
    final r = 16 + jsRound(tier * 0.8);
    w = r * 2 + 6;
    h = math.max(24, r + 8);
    draw = (g) {
      final cx = w / 2;
      (double, double) at(double deg) => (cx + math.cos(degToRad(deg)) * r, 2 + math.sin(degToRad(deg)) * r);
      drawArm(g, cx);
      g.lineStyle(5, outline);
      g.beginPath();
      g.arc(cx, 2, r.toDouble(), degToRad(15), degToRad(165));
      g.strokePath();
      g.lineStyle(3, m);
      g.beginPath();
      g.arc(cx, 2, r.toDouble(), degToRad(17), degToRad(163));
      g.strokePath();
      for (final deg in [17.0, 163.0]) {
        final (tx, ty) = at(deg);
        g.fillStyle(a);
        g.fillCircle(tx, ty, tier >= 6 ? 3 : 2);
      }
      final (x1, y1) = at(15);
      final (x2, _) = at(165);
      g.lineStyle(1, l);
      g.lineBetween(x2 + 0.5, y1, x1 - 0.5, y1);
      g.fillStyle(outline);
      g.fillRect(cx - 4, 13, 8, 7);
      g.fillStyle(skin.base);
      g.fillRect(cx - 3, 14, 6, 5);
    };
  } else {
    final staff = 40 + jsRound(tier * 1.5);
    final orb = 5 + jsRound(tier * 0.3);
    w = orb * 2 + 12;
    h = staff + orb + 6;
    draw = (g) {
      final cx = w / 2;
      final oy = staff + 2.0;
      g.fillStyle(outline);
      g.fillRect(cx - 3, 4, 6, staff.toDouble());
      g.fillStyle(a);
      g.fillRect(cx - 2, 4, 4, staff.toDouble());
      drawArm(g, cx);
      g.fillStyle(l, 0.35);
      g.fillCircle(cx, oy, orb + 3.0);
      if (tier >= 5) {
        g.fillStyle(outline);
        g.fillTriangle(cx - orb - 3, oy - orb, cx - orb + 1, oy - 1, cx - orb - 1, oy + orb + 2);
        g.fillTriangle(cx + orb + 3, oy - orb, cx + orb - 1, oy - 1, cx + orb + 1, oy + orb + 2);
      }
      g.fillStyle(outline);
      g.fillCircle(cx, oy, orb + 1.0);
      g.fillStyle(m);
      g.fillCircle(cx, oy, orb.toDouble());
      g.fillStyle(l);
      g.fillRect(cx - 2, oy - 3, 2, 2);
    };
  }
  return gfxImage(w, h, draw);
}

/// Quanto a ponta da arma do kit vai além da arma inicial.
double weaponReachBonus(HelmetId helmet, String key) {
  final t = gearTiersOf(key)[0];
  if (t == 0) return 0;
  if (helmet == HelmetId.guerreiro) return t * 2.0;
  if (helmet == HelmetId.mago) return (jsRound(t * 1.5) + jsRound(t * 0.3)).toDouble();
  return 0;
}

/// Texturas do herói com o equipamento vestido. Cada combinação ganha um prefixo
/// próprio e é gerada uma vez só. Retorna o prefixo: `<p>idle`, `<p>run0`..., `<p>arm` e `<p>back`.
String ensureHeroSet(HelmetId helmet, Appearance look, String gearKey) {
  final key = gearKeyValid(gearKey) ? gearKey : noGear;
  final prefix = 'hs_${helmet.name}_${look.skin}${look.tunic}_${key}_';
  if (Tex.has('${prefix}idle')) return prefix;
  final t = gearTiersOf(key);
  final arma = t[0], elmo = t[1], peitoral = t[2], shorts = t[3], bota = t[4];
  final pal = {..._heroPalette(helmet.name, look)};
  final helmetLayers = <List<String>>[_helmetArt[helmet.name]!];
  if (elmo > 0) {
    final c = _kitColors(helmet, elmo);
    pal.addAll({'h': c[0], 'H': c[2], 'g': c[1]});
    if (elmo >= 4) helmetLayers.add(_helmetOrnaments[helmet.name]![elmo >= 7 ? 1 : 0]);
    if (elmo >= 10) helmetLayers.add(_wings);
  }
  final torsoLayers = <List<String>>[];
  if (peitoral > 0) {
    final c = _kitColors(helmet, peitoral);
    pal.addAll({'t': c[0], 'T': c[2], 'y': c[1], 'b': c[2]});
    if (peitoral >= 4) torsoLayers.add(_pauldrons);
    if (peitoral >= 7) torsoLayers.add(_emblem);
  }
  if (shorts > 0) pal['q'] = _kitColors(helmet, shorts)[0];
  if (bota > 0) {
    final c = _kitColors(helmet, bota);
    pal.addAll({'O': c[0], 'U': c[2]});
  }
  for (final e in heroFrames.entries) {
    final body = [..._head, ..._torso, ..._gearLegs(e.value, shorts, bota)];
    Tex.put('$prefix${e.key}', drawPixels([body, ...torsoLayers, ...helmetLayers], pal, 16, 2));
  }
  Tex.put('${prefix}arm', _makeGearArm(helmet, look, arma, peitoral));
  Tex.put('${prefix}back', _makeArm('tras', look, peitoral > 0 ? _kitColors(helmet, peitoral)[2] : null));
  return prefix;
}

// ---------- Inimigos ----------

const _slime = [
  '......kkkk',
  '....kkggggkk',
  '...kgwwgggggk',
  '..kgwwggggggGk',
  '..kgggggggggGk',
  '.kggekggekgggGk',
  '.kggekggekgggGk',
  '.kggggggggggGGk',
  'kgggggggggggGGGk',
  'kGGGGGGGGGGGGGGk',
  '.kkkkkkkkkkkkkk',
];
const _beetleBody = ['', '.....kkkkkk', '...kkhhhhhhkk', '..khhHhhhhHhhk', '.khhhHhhhhHhhhk', '.khhhHhhhhHhhhkk', '.kHHHHHHHHHHHkek', '..kkkkkkkkkkkkk'];
const _batUp = [
  'k..............k',
  'kk............kk',
  'kHk...k..k...kHk',
  'kHHk..kkkk..kHHk',
  'kHHHkkhhhhkkHHHk',
  '.kHHHhrhhrhHHHk',
  '..kkHhhhhhhHkk',
  '....kkhwwhkk',
  '......kkkk',
  '',
];
const _batDown = [
  '',
  '',
  '......k..k',
  '......kkkk',
  '....kkhhhhkk',
  '..kHHhrhhrhHHk',
  '.kHHHhhhhhhHHHk',
  'kHHHkkhwwhkkHHHk',
  'kHkk..kkkk..kkHk',
  'kk............kk',
];
const _mushroomTop = [
  '',
  '....kkkkkkkk',
  '..kkmmmwwmmmkk',
  '.kmmwwmmmmmmmmk',
  'kmmwwmmmmmwwmmk',
  'kmmmmmmmmmwwmmmk',
  'kMMMMMMMMMMMMMMk',
  '.kkkkkkkkkkkkkk',
  '....ksessesk',
  '....kssssssk',
  '....kssssssk',
];
const _wolfBody = ['', '', '..............kk', '.............kMk', '.k.kkkkkkkkkkmmk', 'kMkmmmmmmmmmmmek', '.kmMmmmmmmmmmmmk', '.kMMmmmmmmmmmwwk', '..kMMMMMMMMMMMk'];
const _skeletonBody = [
  '....kkkkkk',
  '...kbbbbbbk',
  '...kbkebkek',
  '...kbbbbbbk',
  '....kbkbkbk',
  '.....kkkk',
  '....kkbbkk',
  '..kkbbbbbbkk',
  '..kbkbbbbkbk',
  '..kbkkbbkkbk',
  '..kk.kbbk.kk',
  '.....kbbk',
  '....kbkkbk',
];
const _ghostBody = [
  '',
  '.....kkkkk',
  '...kkwwwwwkk',
  '..kwwwwwwwwwk',
  '.kwwekwwekwwwk',
  '.kwwwwwwwwwwwk',
  '.kwwwwmmwwwwwk',
  '.kwwwwwwwwwwwk',
  '.kWwwwwwwwwwWk',
  '.kWWwWWwWWwWWk',
];
const _spiderBody = ['', '', '', '.....kkkkkk', '...kkmmmmmmkk', '..kmmMmmmmMmmk', '.kmmmmmmmmmmmeek', '.kMMMMMMMMMMMk'];

void _drawGolem(String key, int stone, int moss, int eye) {
  for (var f = 0; f < 2; f++) {
    final lift = f == 0 ? 0.0 : 3.0;
    Tex.put('${key}_$f', gfxImage(80, 96, (g) {
      g.fillStyle(shade(stone, 0.6));
      g.fillRect(14, 70 - lift, 18, 26 + lift);
      g.fillRect(48, 70 + lift, 18, 26 - lift);
      g.fillStyle(outline);
      g.fillRoundedRect(2, 8, 76, 68, 12);
      g.fillStyle(stone);
      g.fillRoundedRect(5, 11, 70, 62, 10);
      g.fillStyle(shade(stone, 0.75));
      g.fillRect(10, 50, 60, 6);
      g.fillRect(36, 14, 6, 34);
      g.fillStyle(moss);
      g.fillRoundedRectCorners(5, 11, 70, 14, tl: 10, tr: 10);
      g.fillCircle(16, 27, 6);
      g.fillCircle(58, 26, 8);
      g.fillStyle(shade(moss, 1.3));
      g.fillCircle(30, 14, 5);
      g.fillCircle(64, 16, 4);
      g.fillStyle(eye);
      g.fillRect(46, 32, 10, 6);
      g.fillRect(62, 32, 8, 6);
      g.fillStyle(outline);
      g.fillRoundedRect(0, 34 + lift, 14, 34, 6);
      g.fillStyle(stone);
      g.fillRoundedRect(2, 36 + lift, 10, 30, 5);
    }));
  }
}

void _makeEnemies() {
  for (final m in monsters.values) {
    final c = m.color;
    final dark = shade(c, 0.62);
    final light = shade(c, 1.55);
    final eye = accent(c);
    final k = m.id;
    void two(List<String> a, List<String> b, Map<String, int> pal) {
      Tex.put('${k}_0', drawPixels([a], pal, 16, 2));
      Tex.put('${k}_1', drawPixels([b], pal, 16, 2));
    }

    switch (m.archetype) {
      case Archetype.gosma:
        two(['', ..._slime], ['', '', ..._slime.sublist(2, 9), _slime[8], _slime[9], _slime[10]], {'k': outline, 'g': c, 'G': dark, 'w': light, 'e': outline});
      case Archetype.besouro:
        two([..._beetleBody, '..k.k..k..k.k'], [..._beetleBody, '...k.k..k..k.k'], {'k': outline, 'h': c, 'H': dark, 'e': m.phase == 1 ? 0xffe066 : eye});
      case Archetype.morcego:
        two(_batUp, _batDown, {'k': outline, 'h': c, 'H': dark, 'r': eye, 'w': 0xffffff});
      case Archetype.cogumelo:
        two([..._mushroomTop, '...kkk..kkk'], ['', ..._mushroomTop.sublist(0, _mushroomTop.length - 1), '....kkkkkk', '....kk..kk'],
            {'k': outline, 'm': c, 'M': dark, 'w': 0xf4efe0, 's': 0xe8d8b8, 'e': outline});
      case Archetype.lobo:
        two([..._wolfBody, '..kk.kk...kk.kk'], [..._wolfBody, '.kk...kk.kk...kk'], {'k': outline, 'm': c, 'M': dark, 'e': eye, 'w': 0xffffff});
      case Archetype.esqueleto:
        two([..._skeletonBody, '....kbkkbk', '....kk..kk'], [..._skeletonBody, '.....kbbk', '.....kkkk'], {'k': outline, 'b': shade(c, 1.75), 'e': eye});
      case Archetype.espirito:
        two([..._ghostBody, '..kk.kk.kk.kk'], [..._ghostBody, '.kk.kk.kk.kk.'], {'k': outline, 'w': shade(c, 1.6), 'W': shade(c, 1.1), 'e': eye, 'm': outline});
      case Archetype.aranha:
        two([..._spiderBody, 'k.k.k.kk.k.k.k', '.k..k....k..k'], [..._spiderBody, '.k.k.k..k.k.k.', 'k..k......k..k'], {'k': outline, 'm': c, 'M': dark, 'e': eye});
      case Archetype.golem:
        if (m.phase == 5) {
          _drawGolem(k, 0x7b828c, 0x4f9d4a, 0xffe066);
        } else {
          _drawGolem(k, shade(c, 0.7), c, eye);
        }
    }
  }
}

// ---------- Itens, projéteis e efeitos ----------

void _makeProps() {
  Tex.put(
      'moeda',
      drawPixels([
        ['..kkkk', '.kyyyyk', 'kywyyyyk', 'kywyyyyk', 'kyyyyyyk', 'kyyyyyyk', '.kyyyyk', '..kkkk']
      ], {'k': 0x8a5a00, 'y': 0xffd34d, 'w': 0xfff4c0}, 8, 2));
  const potion = ['...kk', '...ww', '..kwwk', '.kccck', 'kccwcck', 'kcccccck', 'kcccccck', '.kkkkkk'];
  Tex.put('pocao_vida', drawPixels([potion], {'k': outline, 'w': 0xd8d8e8, 'c': 0xe0414f}, 8, 2));
  Tex.put('pocao_mana', drawPixels([potion], {'k': outline, 'w': 0xd8d8e8, 'c': 0x3f7fe0}, 8, 2));
  Tex.put('flecha', gfxImage(28, 8, (g) {
    g.fillStyle(0x8a5a2b);
    g.fillRect(0, 3, 22, 2);
    g.fillStyle(0xd8d8e8);
    g.fillTriangle(22, 0, 28, 4, 22, 8);
    g.fillStyle(0xf2e6a0);
    g.fillTriangle(0, 0, 6, 4, 0, 8);
  }));
  Tex.put('bola_fogo', gfxImage(24, 24, (g) {
    g.fillStyle(0xff7a1a, 0.5);
    g.fillCircle(12, 12, 12);
    g.fillStyle(0xffb03a);
    g.fillCircle(12, 12, 8);
    g.fillStyle(0xfff1a0);
    g.fillCircle(13, 11, 4);
  }));
  Tex.put('corte', gfxImage(44, 64, (g) {
    g.lineStyle(6, 0xffffff, 0.9);
    g.beginPath();
    g.arc(4, 32, 34, degToRad(-70), degToRad(70));
    g.strokePath();
    g.lineStyle(3, 0xbfe3ff);
    g.beginPath();
    g.arc(4, 32, 28, degToRad(-60), degToRad(60));
    g.strokePath();
  }));
  Tex.put('px', gfxImage(4, 4, (g) {
    g.fillStyle(0xffffff);
    g.fillRect(0, 0, 4, 4);
  }));
  Tex.put('anel', gfxImage(128, 128, (g) {
    g.lineStyle(4, 0xb08cff);
    g.strokeCircle(64, 64, 60);
    g.lineStyle(2, 0xffffff, 0.8);
    g.strokeCircle(64, 64, 52);
  }));
  Tex.put('portal', gfxImage(56, 88, (g) {
    g.fillStyle(0x3a2f94, 0.35);
    g.fillEllipse(28, 44, 56, 88);
    g.fillStyle(0x7a5bff, 0.6);
    g.fillEllipse(28, 44, 42, 72);
    g.fillStyle(0xc6b8ff, 0.8);
    g.fillEllipse(28, 44, 22, 46);
    g.fillStyle(0xffffff, 0.9);
    g.fillEllipse(28, 44, 8, 20);
  }));
  Tex.put('gelo', gfxImage(36, 12, (g) {
    g.fillStyle(0x8ad8ff, 0.4);
    g.fillTriangle(0, 6, 22, 0, 22, 12);
    g.fillStyle(0xc8f0ff);
    g.fillTriangle(4, 6, 30, 2, 30, 10);
    g.fillStyle(0xffffff);
    g.fillTriangle(30, 2, 36, 6, 30, 10);
  }));
}

void _makeTiles() {
  final rng = SeededRandom(['elmos']);
  void speckle(Gfx g, int color, int count, int y0) {
    g.fillStyle(color);
    for (var i = 0; i < count; i++) {
      g.fillRect(rng.between(0, 28).toDouble(), rng.between(y0, 28).toDouble(), 4, 4);
    }
  }

  Tex.put('grama', gfxImage(32, 32, (g) {
    g.fillStyle(0x7a4f2c);
    g.fillRect(0, 0, 32, 32);
    speckle(g, 0x5e3b20, 6, 10);
    g.fillStyle(0x4fae4a);
    g.fillRect(0, 0, 32, 10);
    g.fillStyle(0x6fd36a);
    g.fillRect(0, 0, 32, 4);
    g.fillStyle(0x3d8a3a);
    for (var x = 0.0; x < 32; x += 8) {
      g.fillRect(x + 2, 10, 4, 4);
    }
  }));
  Tex.put('terra', gfxImage(32, 32, (g) {
    g.fillStyle(0x7a4f2c);
    g.fillRect(0, 0, 32, 32);
    speckle(g, 0x5e3b20, 8, 0);
  }));
  Tex.put('pedra', gfxImage(32, 32, (g) {
    g.fillStyle(0x4a4f63);
    g.fillRect(0, 0, 32, 32);
    speckle(g, 0x3a3e4f, 7, 6);
    g.fillStyle(0x6a7088);
    g.fillRect(0, 0, 32, 6);
    g.fillStyle(0x8a90a8);
    g.fillRect(0, 0, 32, 2);
  }));
  Tex.put('pedra_fundo', gfxImage(32, 32, (g) {
    g.fillStyle(0x4a4f63);
    g.fillRect(0, 0, 32, 32);
    speckle(g, 0x3a3e4f, 9, 0);
  }));
  Tex.put('tabua', gfxImage(32, 14, (g) {
    g.fillStyle(0x6b4423);
    g.fillRect(0, 0, 32, 14);
    g.fillStyle(0xa8743f);
    g.fillRect(0, 0, 32, 9);
    g.fillStyle(0x6b4423);
    g.fillRect(30, 0, 2, 9);
  }));
}

void _makeItems() {
  const potion = ['...kk', '...ww', '..kwwk', '.kccck', 'kccwcck', 'kcccccck', 'kcccccck', '.kkkkkk'];
  void it(String id, List<String> rows, Map<String, int> pal) => Tex.put('item_$id', drawPixels([rows], {'k': outline, ...pal}, 8, 2));
  it('pocao_vida', potion, {'w': 0xd8d8e8, 'c': 0xe0414f});
  it('pocao_mana', potion, {'w': 0xd8d8e8, 'c': 0x3f7fe0});
  it('pocao_grande', ['...kk', '..kyyk', '..kwwk', '.kccck', 'kccwcck', 'kcyccyck', 'kcccccck', '.kkkkkk'], {'w': 0xfff4c0, 'c': 0xe6b422, 'y': 0xfff1a0});
  it('gel_gosma', ['', '..kkkk', '.kgwggk', 'kgwgggGk', 'kggggGGk', '.kGGGGk', '..kkkk'], {'g': 0x6fd36a, 'G': 0x3f9a46, 'w': 0xe8ffe0});
  it('casca_besouro', ['', '..kkkk', '.khhhhk', 'khHhhHhk', 'khHhhHhk', 'khhhhhhk', '.kkkkkk'], {'h': 0x9a5b2e, 'H': 0x6b3b1b});
  it('asa_morcego', ['k', 'kk', 'kHk..k', 'kHHkkk', 'kHHHHk', '.kHHHk', '..kkHk', '....kk'], {'H': 0x5a4a7a});
  it('nucleo_musgo', ['..kkkk', '.kggGGk', 'kgyggGGk', 'kgggggGk', 'kGgggggk', 'kGGgggGk', '.kGGGGk', '..kkkk'], {'g': 0x6fd36a, 'G': 0x3f9a46, 'y': 0xffe066});
  it('esporo_cogumelo', ['...y', '.y..y', '..kkk.y', '.kpppk', 'kpwppwk', 'kppppk', '.kppk', '..kk'], {'p': 0xc87ad8, 'w': 0xf4efe0, 'y': 0xfff1a0});
  it('pelo_lobo', ['', '.kkkkk', 'kfFffFk', 'kffFffFk', 'kFffFffk', '.kFffFk', '..kkkk'], {'f': 0x9a8a7a, 'F': 0x6b5e52});
  it('osso_antigo', ['', 'kk....kk', 'kbk..kbk', '.kbbbbk', '.kbbbbk', 'kbk..kbk', 'kk....kk'], {'b': 0xf4efe0});
  it('essencia_espectral', ['..kk', '..ww', '.kwwk', 'keEeek', 'kEeeEek', 'keeEeek', 'keeeeek', '.kkkkk'], {'w': 0xd8d8e8, 'e': 0xb8e8ff, 'E': 0xffffff});
  it('seda_aranha', ['', '..kkkk', '.kswssk', 'kswsswsk', 'kssswssk', '.kswssk', '..kkkk'], {'s': 0xe8e8f0, 'w': 0xb8b8c8});
  it('pao', ['', '..kkkk', '.kbbbbk', 'kbwbwbbk', 'kbbbbbbk', 'kBBBBBBk', '.kkkkkk'], {'b': 0xd9a25a, 'B': 0xa8743f, 'w': 0xf2d29a});
  it('linguica', ['', '', '.kkkkkk', 'krrwrrrk', 'krrrrRRk', '.kkkkkk', 'k......k'], {'r': 0xb8433a, 'R': 0x86302a, 'w': 0xe88070});
  it('pernil', ['......kk', '.....kwk', '..kkkkk', '.krrrrk', 'krrwrrk', 'krrrRRk', 'kRRRRk', '.kkkk'], {'r': 0xb85a3a, 'R': 0x86402a, 'w': 0xf4efe0});
  it('ensopado', ['..w.w', '...w', 'kkkkkkkk', 'koccocok', 'kccccccck', '.kbbbbk', '..kkkk'], {'c': 0xc8743a, 'o': 0xe8a060, 'b': 0x8a5a3b, 'w': 0xd8d8e8});
}

const Map<String, List<String>> _gearShapes = {
  'espada': ['........kk', '.......klk', '......kmk.', '.....kmk..', '..k.kmk...', '..kkmk....', '...kak....', '..kakk....', '.kak......', '.kk.......'],
  'arco': ['...kk.....', '..kmk.l...', '.kmk..l...', '.km...l...', 'kma...l...', 'kma...l...', '.km...l...', '.kmk..l...', '..kmk.l...', '...kk.....'],
  'cajado': ['.....kkk..', '....kaalk.', '....kaaak.', '.....kkk..', '.....km...', '....km....', '....km....', '...km.....', '...km.....', '..kk......'],
  'elmo_guerreiro': ['', '..kkkkkk..', '.kmmlmmmk.', 'kmmlmmmmmk', 'kmmmmmmmmk', 'kaaaaaaaak', 'kmk.kk.kmk', 'kmk....kmk', '.kk....kk.'],
  'elmo_arqueiro': ['...kkkk...', '..kmmmmk..', '.kmmlmmmk.', '.kmk..kmk.', 'kmk....kmk', 'kmk....kmk', 'kmmk..kmmk', '.kaaaaaak.', '..kkkkkk..'],
  'elmo_mago': ['.....kk...', '....kmk...', '...kmmk...', '...kmlmk..', '..kmmmmk..', '..kmmmmmk.', 'kkaaaaaakk', 'kmmmmmmmmk', '.kkkkkkkk.'],
  'peitoral': ['.kk....kk.', 'kmmkkkkmmk', 'kmmmaammmk', 'kmlmaammmk', '.kmmaammk.', '.kmmmmmmk.', '.kmmmmmmk.', '.kaaaaaak.', '..kkkkkk..'],
  'shorts': ['', '.kkkkkkkk.', '.kaaaaaak.', '.kmmmmmmk.', 'kmmlmmmmmk', 'kmmmkkmmmk', 'kmmk..kmmk', 'kmmk..kmmk', 'kkkk..kkkk'],
  'bota': ['..kkkk....', '..kmmk....', '..kmlk....', '..kmmk....', '..kmmk....', '.kmmmkkk..', 'kmmmmmmmk.', 'kaaaaaaaak', '.kkkkkkkk.'],
};

void _makeGearIcons() {
  const weapon = {HelmetId.guerreiro: 'espada', HelmetId.arqueiro: 'arco', HelmetId.mago: 'cajado'};
  for (final g in gear.values) {
    final c = kits[g.helmet]![g.tier - 1].colors;
    final shape = g.slot == GearSlot.arma ? weapon[g.helmet]! : (g.slot == GearSlot.elmo ? 'elmo_${g.helmet.name}' : g.slot.name);
    Tex.put('item_${g.id}', drawPixels([_gearShapes[shape]!], {'k': outline, 'm': c[0], 'l': c[1], 'a': c[2]}, 10, 2));
  }
}

void _makeEffects() {
  Tex.put('estocada', gfxImage(70, 16, (g) {
    g.fillStyle(0xbfe3ff, 0.5);
    g.fillTriangle(0, 4, 70, 0, 70, 16);
    g.fillTriangle(0, 12, 70, 0, 70, 16);
    g.fillStyle(0xffffff, 0.9);
    g.fillTriangle(10, 8, 70, 4, 70, 12);
  }));
  Tex.put('linha', gfxImage(26, 2, (g) {
    g.fillStyle(0xffffff);
    g.fillRect(0, 0, 26, 2);
  }));
  Tex.put('poeira', gfxImage(12, 12, (g) {
    g.fillStyle(0xffffff);
    g.fillCircle(6, 6, 6);
  }));
  Tex.put('brilho', gfxImage(32, 32, (g) {
    g.fillStyle(0xffffff, 0.35);
    g.fillCircle(16, 16, 16);
    g.fillStyle(0xffffff, 0.7);
    g.fillCircle(16, 16, 9);
    g.fillStyle(0xffffff);
    g.fillCircle(16, 16, 4);
  }));
}
