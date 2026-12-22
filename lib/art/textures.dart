import 'dart:math' as math;
import 'dart:ui' as ui;

import '../core/appearance.dart';
import '../core/config.dart';
import '../core/gear.dart';
import '../core/phases.dart';
import '../core/rng.dart';
import 'painter.dart';
import 'scenery.dart';
import 'villages.dart';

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
    yield 0.2;
    _makeEnemies();
    yield 0.35;
    _makeItems();
    _makeGearIcons();
    yield 0.45;
    _makeTiles();
    var i = 0;
    for (final t in ThemeId.values) {
      makeSceneryTheme(t);
      i++;
      yield 0.45 + 0.4 * i / ThemeId.values.length;
    }
    makeParticles();
    makeVillageCommon();
    yield 0.9;
    // o herói padrão já pronto para a tela de criação
    ensureHeroSet(HelmetId.guerreiro, defaultAppearance, noGear, motion: false);
    _ready = true;
    yield 1;
  }
}

const int outline = outlineColor;

List<String> _blank(int n) => List.filled(n, '');

// ---------- Herói ----------

const List<String> _head = ['', '', '', '', '....kkkkkkkk', '....kssssssk', '....ksssesek', '....kssssssk', '....ksssmssk', '.....kkkkkk'];

// tronco do mercador (com braços desenhados junto)
const List<String> _torsoArmed = [
  '....kttttttk',
  '...kTttttttTk',
  '..ksTttttttTsk',
  '..ksTttttttTsk',
  '..kkTttttttTkk',
  '...kbbbbybbbk',
  '...kTttttttTk',
];

// tronco do herói: os braços são sprites separados que giram nos ataques
const List<String> _torso = [
  '....kttttttk',
  '....kTttttTk',
  '....kTttttTk',
  '....kTttttTk',
  '....kTttttTk',
  '....kbbbybbk',
  '....kTttttTk',
];

const List<String> _legStand = ['....kppkkppk', '....kppkkppk', '....kppkkppk', '....kookkook', '....kkkkkkkk'];
const List<String> _legWide = ['....kppkkppk', '...kppk..kppk', '..kppk....kppk', '..kook....kook', '..kkkk....kkkk'];
const List<String> _legTogether = ['.....kpppk', '.....kpppk', '.....kpppk', '.....kooook', '.....kkkkkk'];
const List<List<String>> _legs = [_legStand, _legWide, _legTogether];

// ---------- pernas articuladas: quadril, joelho, tornozelo e pé, em pixels já ampliados ----------

const int walkFrames = 8;

double _legReach(Leg l) => heroBone * math.cos(l.a * math.pi / 180) + heroBone * math.cos((l.a - l.k) * math.pi / 180) + heroFootH;

LegPose _poseOf(Leg near, Leg far, [int air = 0]) {
  final drop = (heroH - heroHipY - math.max(_legReach(near), _legReach(far)) + 0.5).floor();
  return LegPose(near, far, math.max(0, drop - air));
}

/// Passada: a perna vai à frente com o joelho dobrado e volta esticada, apoiada no chão.
LegPose _stride(int i, double swing, double bend, double air) {
  Leg leg(double t) => Leg(swing * math.sin(t), 6 + bend * math.pow(math.max(0, math.cos(t + 0.3)), 1.5));
  final t = i / walkFrames * math.pi * 2;
  return _poseOf(leg(t), leg(t + math.pi), (air * math.sin(t).abs() + 0.5).floor());
}

final Map<String, LegPose> heroPoses = () {
  final m = <String, LegPose>{
    'idle': _poseOf(const Leg(7, 5), const Leg(-7, 2)),
    'blink': _poseOf(const Leg(7, 5), const Leg(-7, 2)),
    // no ar o corpo não desce: quem encolhe são as pernas
    'jump': _poseOf(const Leg(62, 95), const Leg(12, 70), heroH),
    'fall': _poseOf(const Leg(26, 30), const Leg(-24, 22), heroH),
  };
  for (var i = 0; i < walkFrames; i++) {
    m['w$i'] = _stride(i, 30, 62, 0);
    m['r$i'] = _stride(i, 50, 104, 2);
  }
  return m;
}();

/// Quadros do corpo do herói: parado, piscando, pulo, queda, passos (`w`) e corrida (`r`).
List<String> get heroFrameNames => heroPoses.keys.toList();

/// Quadro do ciclo de passos para uma fase em radianos.
String stepFrame(String kind, double phase) {
  final i = ((phase / (math.pi * 2)) * walkFrames).floor() % walkFrames;
  return '$kind${(i + walkFrames) % walkFrames}';
}

/// Quantos pixels o tronco desce neste quadro (os braços e a capa acompanham).
int heroDrop(String frame) => heroPoses[frame]?.drop ?? 0;

const Map<String, List<String>> _helmetArt = {
  'guerreiro': [
    '.......gg',
    '......gggg',
    '....kkhhhhkk',
    '...khhhhhhhHk',
    '...khhhhhhhHk',
    '...khkkkkkkhk',
    '...kh......hk',
    '...kH......Hk',
    '....kk....kk',
  ],
  'arqueiro': [
    '......kkkk',
    '....kkhhhhkg',
    '...khhhhhhhkg',
    '..khhhhhhhhhk',
    '.kHhhhhhhhhhk',
    '..kHhk.....hk',
    '..kHhk......k',
    '..kHHk......k',
    '...kk',
  ],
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
  final merchant = id == 'mercador';
  final tBase = merchant ? 0xa8463a : tunicColors[look.tunic].base;
  final tShade = merchant ? 0x7a3128 : tunicColors[look.tunic].shade;
  final hair = hairColors[look.hairColor];
  final cape = capeColors[look.cape];
  return {
    'k': outline,
    's': skin.base,
    'e': merchant ? outline : eyeColors[look.eyeColor].base,
    'm': skin.shade,
    'u': mix(skin.base, 0xe0604a, 0.3),
    'b': 0x6b4423,
    'y': 0xffd34d,
    'p': merchant ? 0x3a3a4a : pantsColors[look.pants].base,
    'o': merchant ? 0x5a3a22 : bootColors[look.boots].base,
    't': tBase,
    'T': tShade,
    // cabelo, sobrancelha, óculos, estampa da roupa e capa
    'r': hair.base,
    'R': hair.shade,
    'z': hair.shade,
    'G': 0x2a2a30,
    'L': 0x16161e,
    'W': 0xffffff,
    'V': mix(tBase, 0xffffff, 0.35),
    'X': mix(tShade, 0x000000, 0.25),
    'C': cape.base,
    'c': cape.shade,
    ..._helmetPalettes[id]!,
  };
}

// ---------- detalhes em alta resolução: rosto e dobras da roupa, nas cores da paleta ----------

/// Nariz, bochecha e sombra do queixo e do pescoço.
final List<String> _faceDetail = [
  ..._blank(15),
  '......................m',
  '.................uu',
  '',
  '..........mmmmmmmmmmmmm',
  '',
  '............mmmmmmmm',
];

/// Orelha, para quem está sem capacete.
final List<String> _earDetail = [..._blank(14), '............mm', '............mm', '.............m'];

/// Gola, luz no peito, dobras e barra da roupa.
final List<String> _outfitDetail = [
  ..._blank(21),
  '.............VVVVVV',
  '..............VVVV',
  '...................V.V',
  '...................V',
  '............T',
  '............TT....T',
  '.............T...TT',
  '..................T',
  '',
  '',
  '',
  '..........TTTTTTTTTTTT',
];

/// Olhos fechados, por um instante.
final List<String> _blinkDetail = [
  ..._blank(12),
  '................ss..ss',
  '................ss..ss',
  '................mm..mm',
  '................ss..ss',
];

// ---------- traços do rosto e roupa (linhas 0-9 cabeça, 10-16 tronco) ----------

/// Cabelo aparecendo por baixo do capacete (o herói olha para a direita: a nuca fica à esquerda).
final List<List<String>> _hairLayers = [
  [],
  [..._blank(6), '.....r', '.....r'],
  [..._blank(5), '...rr', '...rr', '...rr', '...rr', '...rR', '...RR', '...RR', '....R'],
  [..._blank(5), '...r', '..rry', '..r', '..r', '..R', '..R'],
  [..._blank(5), '...r', '...rr', '...R', '...r', '...R', '...r', '...R', '...r', '...y'],
  [..._blank(5), '......rrrrr'],
];
final List<List<String>> _eyeLayers = [
  [],
  [..._blank(7), '........e.e'],
  [..._blank(6), '........W.W', '........e.e'],
];
final List<List<String>> _browLayers = [
  [],
  [..._blank(5), '........z.z'],
  [..._blank(5), '.......zz.zz'],
  [..._blank(5), '.......zzzz'],
];
final List<String> _beardFull = [..._blank(7), '......r...r', '.....rrr.rr', '.....rrrrrr', '......rrrr'];
final List<List<String>> _beardLayers = [
  [],
  [..._blank(7), '.......rrr'],
  [..._blank(9), '........rr', '........r'],
  _beardFull,
  [..._blank(7), '......rrrrr', ..._beardFull.sublist(8)],
];
final List<List<String>> _glassesLayers = [
  [],
  [..._blank(6), '.......GeGeG'],
  [..._blank(6), '.......GLGLG'],
  [..._blank(5), '..........G', '.........GeG', '..........G', '...........y'],
];
final List<List<String>> _outfitLayers = [
  [],
  [..._blank(11), '.....VVVVVV', '', '.....VVVVVV', '', '.....VVVVVV'],
  [..._blank(10), '..........b', '.........b', '........b', '.......b', '......b'],
  [..._blank(10), '.....X....X', '.....X.y..X', '.....X....X', '.....X.y..X', '.....X....X'],
];

/// Capa: desenhada antes do corpo, aparece atrás das costas.
final List<String> _capeLayer = [..._blank(10), '....C', '..CCC', '..CCc', '..CCc', '..CCc', '..CCc', '..CCc', '..CCc', '..CCc', '..cc'];

/// Capa solta, em quadros: balança parada e esvoaça em movimento.
const List<List<String>> _capeFrames = [
  ['...C', '.CCC', '.CCc', '.CCc', '.CCc', '.CCc', '.CCc', '.CCc', '.CCc', '.cc.'],
  ['...C', '.CCC', '.CCc', '.CCc', '.CCc', 'CCCc', 'CCc.', 'CCc.', 'CCc.', 'cc..'],
  ['...C', '.CCC', '.CCc', 'CCCc', 'CCCc', 'CCc.', 'CCc.', 'Ccc.', 'cc..', 'c...'],
];

/// Onde a capa se prende no corpo (pixels do rig, a partir do pé do herói no centro).
const double capeAnchorX = -6, capeAnchorY = -28;

const List<String> _hairTop = [
  '',
  '',
  '',
  '',
  '..........kkkkkkk',
  '........kkrrrrrrrkk',
  '.......krrrrrrrrrrrk',
  '......krrrrrrrrrrrrrk',
  '......krRrrrrrrrrrrrrkk',
  '......kRRrrrrrrrrrrrrrrk',
];

/// Penteados sem capacete, já na resolução dobrada (32 colunas).
final List<List<String>> _hairHi = [
  // Curto: topete repicado na testa
  [..._hairTop, '......kRRRrrRrRrrRrRk', '.......kRRRk..k.k.k', '.......kRRk', '........kk'],
  // Costeletas
  [..._hairTop, '......kRRRrrRrrrrrrk', '.......kRRRkRk', '.......kRRkkRk', '........kk.kRk', '...........kRk', '............k'],
  // Longo: cai pelas costas até os ombros
  [
    ..._hairTop,
    '.....krRRrrRrrRrrrrRk',
    '.....kRRRRk..k',
    '....krRRRRk',
    '....krRRRRk',
    '....krRRRk',
    '....krRRRk',
    '....kRRRRk',
    '....kRRRk',
    '.....kRRk',
    '.....kRk',
    '......k',
  ],
  // Rabo de cavalo
  [..._hairTop, '...kkkRRrrRrrRrrrrRk', '..krryyRRk..k', '..krRRyyk', '.krRRk', '.krRRk', '.kRRk', '..kRRk', '..kRk', '...k'],
  // Trança
  [
    ..._hairTop,
    '......kRRRrrRrrrrrrk',
    '......kRRRk',
    '......krRk',
    '.....krRRk',
    '.....kRrRk',
    '.....krRRk',
    '.....kRrRk',
    '.....krRRk',
    '.....kRrRk',
    '......kyyk',
    '......kRRk',
    '.......kk',
  ],
  // Franja
  [..._hairTop, '......kRRRrrrrrrrrrrrrrk', '.......kRRRkrrRrrRRkkk', '.......kRRk.kRRkk', '........kk...kk'],
];

/// Brilho nos olhos (resolução dobrada), para os olhos normais.
final List<String> _eyeSparkle = [..._blank(12), '.................W...W'];

void _makeMerchant() {
  for (var f = 0; f < _legs.length; f++) {
    final body = [..._head, ..._torsoArmed, ..._legs[f]];
    Tex.put('mercador_$f', drawPixels([body, _helmetArt['mercador']!], _heroPalette('mercador', defaultAppearance), 16, 2, [_faceDetail]));
  }
}

// cabeças dos moradores
const Map<String, List<String>> _npcHeads = {
  'banqueira': ['.....kkkkkk', '.....khhhhk', '.....khhhhk', '.....kggggk', '...kkkkkkkkkk'],
  'acougueiro': ['', '', '....kkkkkkk', '...khhhhhhhk', '...khhhhhhhk', '....kHHHHHk'],
  'feirante': ['', '', '....kkkkkkk', '...khhhhhhhk', '...kHHHHHHHk', '..kk'],
  'capita': ['.......gg', '......gggg', '....kkhhhhkk', '...khhhhhhhhk', '...kHHHHHHHHk'],
};

/// Moradores: mesmo corpo do mercador, com chapéu e roupa próprios.
void _makeNpc(String key, Map<String, int> pal) {
  final base = _heroPalette('mercador', defaultAppearance);
  final full = {...base, ...pal, 'u': mix(pal['s'] ?? skinTones[defaultAppearance.skin].base, 0xe0604a, 0.3)};
  for (var f = 0; f < _legs.length; f++) {
    final body = [..._head, ..._torsoArmed, ..._legs[f]];
    Tex.put('${key}_$f', drawPixels([body, _npcHeads[key]!], full, 16, 2, [_faceDetail]));
  }
}

void _makeVillagers() {
  _makeNpc('banqueira', {'h': 0x2a2a3a, 'g': 0xd9b24a, 't': 0x5b3a8a, 'T': 0x3f2862, 's': 0xd9a273, 'm': 0xa8754a});
  // avental branco por cima da roupa
  _makeNpc('acougueiro', {'h': 0xf4efe0, 'H': 0xd8d0c0, 't': 0xf4efe0, 'T': 0xb8433a, 's': 0xf2c9a0});
  _makeNpc('feirante', {'h': 0xd8602a, 'H': 0xa8401c, 't': 0x3f8a6a, 'T': 0x2a6a4e, 's': 0xd9a273, 'm': 0xa8754a});
  // capitã da guarda: elmo com pluma vermelha e uniforme azul
  _makeNpc('capita', {'h': 0xb8c4d6, 'H': 0x7d8aa1, 'g': 0xd94a3a, 't': 0x3f5fa0, 'T': 0x2a4070, 's': 0xc88a5a, 'm': 0x9a6438});
}

/// Manga no topo do braço (o braço aponta para baixo, ombro no topo).
void _drawSleeve(Gfx g, double cx, int sleeve) {
  g.fillStyle(outline);
  g.fillRect(cx - 4, 0, 8, 10);
  g.fillStyle(sleeve);
  g.fillRect(cx - 3, 1, 6, 8);
  // punho da manga, um tom mais escuro
  g.fillStyle(mix(sleeve, 0x000000, 0.3));
  g.fillRect(cx - 3, 7, 6, 2);
}

/// Mão fechada: punho arredondado com os nós dos dedos, polegar de lado, sombra e brilho.
void _drawFist(Gfx g, double cx, double y, int base, int shadeC) {
  g.fillStyle(outline);
  g.fillRoundedRect(cx - 5, y, 10, 8, 3);
  g.fillRect(cx + 3, y + 2, 3, 4);
  g.fillStyle(base);
  g.fillRoundedRect(cx - 4, y + 1, 8, 6, 2);
  g.fillRect(cx + 4, y + 3, 1, 2);
  g.fillStyle(shadeC);
  g.fillRect(cx - 4, y + 5, 8, 1);
  g.fillRect(cx - 3, y + 6, 6, 1);
  for (final dx in [-3, -1, 1]) {
    g.fillRect(cx + dx, y + 3, 1, 2);
  }
  g.fillStyle(mix(base, 0xffffff, 0.35));
  g.fillRect(cx - 3, y + 1, 3, 1);
}

/// Braço (apontando para baixo, ombro no topo) com a arma inicial da classe.
ui.Image _makeArm(String id, Appearance look, [int? sleeve]) {
  final skin = skinTones[look.skin];
  final tBase = sleeve ?? tunicColors[look.tunic].base;
  final tShade = sleeve ?? tunicColors[look.tunic].shade;
  const dims = {
    'guerreiro': [16, 48],
    'arqueiro': [36, 24],
    'mago': [18, 54],
    'tras': [10, 16],
  };
  final w = dims[id]![0], h = dims[id]![1];
  final cx = w / 2;
  return gfxImage(w, h, (g) {
    if (id == 'tras') {
      // braço de trás, mais escuro (fica na sombra do corpo)
      _drawSleeve(g, cx, tShade);
      _drawFist(g, cx, 8, skin.shade, mix(skin.shade, 0x000000, 0.25));
    } else if (id == 'guerreiro') {
      _drawSleeve(g, cx, tBase);
      g.fillStyle(outline);
      g.fillRect(1, 14, w - 2.0, 5);
      g.fillStyle(0xd9b24a);
      g.fillRect(2, 15, w - 4.0, 3);
      g.fillStyle(outline);
      g.fillRect(cx - 4, 18, 8, 26);
      g.fillTriangle(cx - 4, 44, cx + 4, 44, cx, h.toDouble());
      g.fillStyle(0xdfe6ee);
      g.fillRect(cx - 3, 18, 6, 25);
      g.fillTriangle(cx - 3, 43, cx + 3, 43, cx, h - 2.0);
      g.fillStyle(0xffffff);
      g.fillRect(cx - 3, 18, 2, 24);
      _drawFist(g, cx, 8, skin.base, skin.shade);
    } else if (id == 'arqueiro') {
      _drawSleeve(g, cx, tBase);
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
      _drawFist(g, cx, 12, skin.base, skin.shade);
    } else {
      g.fillStyle(outline);
      g.fillRect(cx - 3, 4, 6, 40);
      g.fillStyle(0x7a4f2c);
      g.fillRect(cx - 2, 4, 4, 40);
      _drawSleeve(g, cx, tBase);
      _drawFist(g, cx, 8, skin.base, skin.shade);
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

// enfeites do elmo, que crescem com o kit: chifres/penas (Nv 40+), crista (Nv 70+), asas (Nv 100)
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

// ombreiras (Nv 40+) e brasão no peito (Nv 70+), por cima do tronco
final List<String> _pauldrons = [..._blank(10), '...kyyk..kyyk', '...kyyk..kyyk'];
final List<String> _emblem = [..._blank(11), '.......yy', '.......yy'];

List<int> _kitColors(HelmetId helmet, int tier) => kits[helmet]![tier - 1].colors;

/// Braço da frente com a arma do kit (ou a arma inicial) e manga na cor do peitoral.
ui.Image _makeGearArm(HelmetId helmet, Appearance look, int tier, int chest) {
  if (tier == 0) return _makeArm(helmet.name, look, chest > 0 ? _kitColors(helmet, chest)[0] : null);
  final skin = skinTones[look.skin];
  final sleeve = chest > 0 ? _kitColors(helmet, chest)[0] : tunicColors[look.tunic].base;
  final c = _kitColors(helmet, tier);
  final m = c[0], l = c[1], a = c[2];
  late int w, h;
  late void Function(Gfx g) draw;
  if (helmet == HelmetId.guerreiro) {
    // lâmina mais longa e guarda mais larga a cada kit
    final blade = 24 + tier * 2.0;
    w = tier >= 5 ? 22 : 16;
    h = (18 + blade + 6).toInt();
    final cx = w / 2;
    draw = (g) {
      if (tier >= 8) {
        g.fillStyle(l, 0.3);
        g.fillRect(cx - 6, 16, 12, blade + 6);
      }
      _drawSleeve(g, cx, sleeve);
      g.fillStyle(outline);
      g.fillRect(1, 14, w - 2.0, 5);
      g.fillStyle(a);
      g.fillRect(2, 15, w - 4.0, 3);
      g.fillStyle(outline);
      g.fillRect(cx - 4, 18, 8, blade);
      g.fillTriangle(cx - 4, 18 + blade, cx + 4, 18 + blade, cx, h.toDouble());
      g.fillStyle(l);
      g.fillRect(cx - 3, 18, 6, blade - 1);
      g.fillTriangle(cx - 3, 17 + blade, cx + 3, 17 + blade, cx, h - 2.0);
      g.fillStyle(m);
      g.fillRect(cx, 20, 2, blade - 6);
      g.fillStyle(0xffffff);
      g.fillRect(cx - 3, 18, 1, blade - 2);
      _drawFist(g, cx, 8, skin.base, skin.shade);
    };
  } else if (helmet == HelmetId.arqueiro) {
    // arco maior, com pontas na cor de detalhe
    final r = 16 + jsRound(tier * 0.8);
    w = r * 2 + 6;
    h = math.max(24, r + 8);
    final cx = w / 2;
    (double, double) at(double deg) => (cx + math.cos(degToRad(deg)) * r, 2 + math.sin(degToRad(deg)) * r);
    draw = (g) {
      _drawSleeve(g, cx, sleeve);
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
      _drawFist(g, cx, 12, skin.base, skin.shade);
    };
  } else {
    // cajado mais alto e orbe maior; a partir do Nv 50, garras em volta do orbe
    final staff = 40 + jsRound(tier * 1.5);
    final orb = 5 + jsRound(tier * 0.3);
    w = orb * 2 + 12;
    h = staff + orb + 6;
    final cx = w / 2;
    final oy = staff + 2.0;
    draw = (g) {
      g.fillStyle(outline);
      g.fillRect(cx - 3, 4, 6, staff.toDouble());
      g.fillStyle(a);
      g.fillRect(cx - 2, 4, 4, staff.toDouble());
      _drawSleeve(g, cx, sleeve);
      _drawFist(g, cx, 8, skin.base, skin.shade);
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

/// Quanto a ponta da arma do kit vai além da arma inicial (para flechas e magias saírem da ponta).
double weaponReachBonus(HelmetId helmet, String key) {
  final t = gearTiersOf(key)[0];
  if (t == 0) return 0;
  if (helmet == HelmetId.guerreiro) return t * 2.0;
  if (helmet == HelmetId.mago) return (jsRound(t * 1.5) + jsRound(t * 0.3)).toDouble();
  return 0;
}

/// Texturas do herói com o equipamento vestido. Cada combinação de classe, aparência e
/// equipamento ganha um prefixo próprio e é gerada uma vez só. Retorna o prefixo:
/// `<p>idle` (com a capa, para retratos), `<p>n_idle`, `<p>n_w0`... (sem a capa),
/// `<p>cape0..2` (quadros da capa, se houver), `<p>arm` (braço com arma) e `<p>back`.
/// Retratos passam `motion: false`: não precisam dos quadros de movimento.
String ensureHeroSet(HelmetId helmet, Appearance look, String gearKey, {bool motion = true}) {
  final key = gearKeyValid(gearKey) ? gearKey : noGear;
  final prefix = 'hs_${helmet.name}_${look.key}_${key}_';
  final hasStill = Tex.has('${prefix}idle');
  if (hasStill && (!motion || Tex.has('${prefix}n_w0'))) return prefix;
  final t = gearTiersOf(key);
  final arma = t[0], elmo = t[1], peitoral = t[2], shorts = t[3], bota = t[4];
  final pal = {..._heroPalette(helmet.name, look)};
  // ninguém começa de capacete: ele só aparece com a peça "elmo" vestida
  final helmetLayers = <List<String>>[if (elmo > 0) _helmetArt[helmet.name]!];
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
  // camadas da aparência: atrás do corpo, por cima dele e o cabelo em alta resolução
  final helmeted = elmo > 0;
  final front = <List<String>>[
    if (peitoral == 0) _outfitLayers[look.outfit],
    _eyeLayers[look.eyes],
    _browLayers[look.brows],
    _beardLayers[look.beard],
    _glassesLayers[look.glasses],
    // com capacete só aparece a nuca; sem ele, o penteado inteiro (em alta resolução)
    if (helmeted) _hairLayers[look.hair],
  ].where((l) => l.isNotEmpty).toList();
  final hi = <List<String>>[if (!helmeted) _hairHi[look.hair], if (look.eyes == 0 && look.glasses == 0) _eyeSparkle];
  final behind = <List<String>>[if (look.cape > 0) _capeLayer];
  final detail = [_faceDetail, if (!helmeted) _earDetail, if (peitoral < 4) _outfitDetail];
  final pants = pal['p']!;
  final thigh = shorts > 0 ? pal['q']! : pants;
  final shin = bota > 0 ? pal['U']! : (shorts > 0 ? pal['s']! : pants);
  final boot = bota > 0 ? pal['O']! : pal['o']!;
  final body = [..._head, ..._torso, ..._blank(7)];
  final layers = [body, ...front, ...torsoLayers, ...helmetLayers];
  final allHi = [...detail, ...hi];
  void draw(String name, String frame, List<List<String>> base, [List<List<String>> extra = const []]) =>
      Tex.put('$prefix$name', drawPixels(base, pal, 16, 2, [...allHi, ...extra], LegPaint(heroPoses[frame]!, thigh, shin, boot)));
  // `<p>idle`: com a capa pintada (retratos); `<p>n_*`: sem ela, para a capa animada do jogo
  if (!hasStill) {
    draw('idle', 'idle', [...behind, ...layers]);
    draw('n_idle', 'idle', layers);
  }
  if (motion) {
    for (final frame in heroFrameNames) {
      if (frame != 'idle') draw('n_$frame', frame, layers, frame == 'blink' && look.glasses == 0 ? [_blinkDetail] : const []);
    }
  }
  if (hasStill) return prefix;
  if (look.cape > 0) {
    for (var i = 0; i < _capeFrames.length; i++) {
      Tex.put('${prefix}cape$i', drawPixels([_capeFrames[i]], pal, 4, 2));
    }
  }
  Tex.put('${prefix}arm', _makeGearArm(helmet, look, arma, peitoral));
  Tex.put('${prefix}back', _makeArm('tras', look, peitoral > 0 ? _kitColors(helmet, peitoral)[2] : null));
  return prefix;
}

/// Ícone da classe (cabeça com o capacete), para seletores.
String helmetIcon(HelmetId h) {
  final key = 'icone_${h.name}';
  if (!Tex.has(key)) Tex.put(key, drawPixels([_head, _helmetArt[h.name]!], _heroPalette(h.name, defaultAppearance), 16, 2, [_faceDetail]));
  return key;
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

// Besouro de lado, olhando para a direita: carapaça em domo com brilho, cabeça, pinças e antena.
const _beetleBody = [
  '..................k.',
  '......kkkkkkk....k..',
  '....kkllllmmmkk.k...',
  '...klllmmmmmmMMkkk..',
  '..kllmmMmmmmmMMkddk.',
  '..kmmmmMmmmmmMMkdedk',
  '..kmmmmMmmmmMMMkdddk',
  '..kMMMMMMMMMMMMkddwk',
  '...kkkkkkkkkkkkkkkw.',
];
const _beetleLegs = [
  ['...kk..kk..kk.......', '..kk..kk..kk........'],
  ['....kk..kk..kk......', '.....kk..kk..kk.....'],
];

// Morcego de frente: orelhas, olhos vermelhos, presas e asas com nervuras, batendo.
const _batUp = [
  'k..................k',
  'kk................kk',
  'kMk.....k..k.....kMk',
  'kmMk....kkkk....kMmk',
  'kmmMk..kbbbbk..kMmmk',
  'kmmmMkkbrbbrbkkMmmmk',
  '.kmMmmMbbbbbbMmmMmk.',
  '..kmkmmkbwwbkmmkmk..',
  '...k.kk.kbbk.kk.k...',
  '.........kk.........',
  '',
];
const _batDown = [
  '',
  '',
  '........k..k........',
  '........kkkk........',
  '.......kbbbbk.......',
  '...kkkkbrbbrbkkkk...',
  '.kkmmmMbbbbbbMmmmkk.',
  'kmmMmMkkbwwbkkMmMmmk',
  'kmmMkk..kbbk..kkMmmk',
  'kMkk.....kk.....kkMk',
  'k..................k',
];

// Cogumelo: chapéu largo com pintas, lamelas e um talo com carinha e pezinhos.
const _mushroomCap = [
  '.......kkkkkk.......',
  '.....kkmmmmmmkk.....',
  '....kmmwwmmmmmmk....',
  '...kmmwwwmmmwwmmk...',
  '..kmmmwwmmmmwwwmmk..',
  '..kmmmmmmwwmmwwmmk..',
  '.kmmmmmmmwwmmmmmmmk.',
  '.kMMMMMMMMMMMMMMMMk.',
  '..kkggggggggggggkk..',
  '....kkkkkkkkkkkk....',
];
const _mushroomStem = ['......ksessesk......', '......ksssssskk.....', '......kssMMssk......', '......kssssssk......'];

// Lobo de lado: orelhas em pé, focinho com nariz e presa, cauda erguida, barriga clara.
const _wolfBody = [
  '................k..k....',
  '...............kmkkmk...',
  'kk.............kmmmmmk..',
  'kmk...........kmmmmemkkk',
  '.kmk.kkkkkkkkkmmmmmmmmnk',
  '..kmkmmmmmmmmmmmmmmwwkkk',
  '...kmmlmmlmmlmmmmmwwvk..',
  '...kmmmmmmmmmmmmmmkkk...',
  '...kMmmmmmmmmmmmMMk.....',
  '...kMMwwwwwwwwwMMMk.....',
];
const _wolfLegs = [
  ['...kMk.kMk...kMk.kMk....', '...kMk.kMk...kMk.kMk....', '..kkkk.kkk..kkkk.kkk....'],
  ['..kMk...kMk.kMk...kMk...', '.kMk.....kMkMk.....kMk..', 'kkk.......kkkk......kkk.'],
];

// Esqueleto em pé: crânio com olhos acesos, dentes, costelas, braços de osso e pernas.
const _skeletonBody = [
  '.....kkkkkk.....',
  '....kbbbbbbk....',
  '...kbbbbbbbbk...',
  '...kbkkbbkkbk...',
  '...kbkebbkebk...',
  '...kbbbkkbbbk...',
  '....kbkbbkbk....',
  '.....kkkkkk.....',
  '......kbbk......',
  '..kkkkbbbbkkkk..',
  '.kbbkbkkkkbkbbk.',
  '.kbk.kbbbbk.kbk.',
  '.kbk.kkkkkk.kbk.',
  '.kbk.kbbbbk.kbk.',
  '.kbk..kkkk..kbk.',
  '.kk..kbbbbk..kk.',
  '.....kbkkbk.....',
];
const _skeletonLegs = [
  ['.....kbkkbk.....', '.....kbkkbk.....', '....kkbkkbkk....'],
  ['....kbk..kbk....', '....kbk..kbk....', '...kkbk..kbkk...'],
];

// Espírito: fantasma de olhos vazados e boca aberta, braços fumaça e cauda ondulada.
const _ghostBody = [
  '......kkkkkk......',
  '....kkwwwwwwkk....',
  '...kwwwwwwwwwwk...',
  '..kwwkkwwwwkkwWk..',
  '..kwwkekwwkekwWk..',
  '..kwwkkwwwwkkwWk..',
  '..kwwwwwkkwwwwWk..',
  'k.kwwwwkkkkwwwWk.k',
  'kkkwwwwwkkwwwwWkkk',
  'kwwwwwwwwwwwwwWWWk',
  '.kkkwwwwwwwwwWkkk.',
  '...kwwwwwwwwwWk...',
  '...kWwwwwwwwWWk...',
];
const _ghostTail = [
  ['...kWWkWWkWWkWk...', '...kk.kk.kk.kk....'],
  ['...kWkWWkWWkWWk...', '....k.kk.kk.kk....'],
];

// Aranha de frente: abdômen com marca, oito olhos... e as patas arqueadas de cada lado.
const _spiderBody = [
  '...kk..........kk...',
  '..kMMk.kkkkkk.kMMk..',
  '.kMkkkkmmmmmmkkkkMk.',
  '.kMk.kmmllmmmmk.kMk.',
  'kMkkkkmlmmrrmmkkkkMk',
  'kMk.kkmmmrrmmmkk.kMk',
  'kk.kMkkmmrrmmkkMk.kk',
  '..kMkkmeemmeemkkMk..',
  '.kMk.kmmmmmmmmk.kMk.',
  '.kMk..kvmmmmvk..kMk.',
];
const _spiderLegs = [
  ['kk......kkkk......kk', 'k..................k'],
  ['.kk.....kkkk.....kk.', '.k................k.'],
];

void _drawGolem(String key, int stone, int moss, int eye) {
  final dark = shade(stone, 0.68);
  final lit = shade(stone, 1.22);
  for (var f = 0; f < 2; f++) {
    final lift = f == 0 ? 0.0 : 3.0;
    Tex.put(
      '${key}_$f',
      gfxImage(80, 96, (g) {
        /// Bloco de pedra com contorno, topo claro e base escura.
        void rock(double x, double y, double w, double h, [double r = 5]) {
          g.fillStyle(outline);
          g.fillRoundedRect(x, y, w, h, r);
          g.fillStyle(stone);
          g.fillRoundedRect(x + 3, y + 3, w - 6, h - 6, math.max(1, r - 2));
          g.fillStyle(lit);
          g.fillRect(x + 5, y + 4, w - 10, 3);
          g.fillStyle(dark);
          g.fillRect(x + 5, y + h - 7, w - 10, 3);
        }

        // pernas e pés
        rock(16, 66 - lift, 20, 24 + lift);
        rock(46, 66 + lift, 20, 24 - lift);
        rock(11, 84, 28, 12, 4);
        rock(43, 84, 28, 12, 4);
        // tronco largo nos ombros, com placas e rachaduras
        rock(12, 24, 58, 48, 10);
        g.fillStyle(dark);
        g.fillRect(40, 30, 3, 14);
        g.fillRect(36, 44, 7, 3);
        g.fillRect(24, 56, 12, 3);
        g.fillRect(52, 52, 3, 12);
        // núcleo que brilha no peito
        g.fillStyle(outline);
        g.fillCircle(41, 50, 8);
        g.fillStyle(eye);
        g.fillCircle(41, 50, 5);
        g.fillStyle(0xffffff, 0.8);
        g.fillRect(39, 47, 3, 2);
        // cabeça pequena afundada nos ombros, olhando para a direita
        rock(28, 4, 34, 28, 7);
        g.fillStyle(outline);
        g.fillRect(42, 13, 18, 9);
        g.fillStyle(eye);
        g.fillRect(44, 15, 6, 5);
        g.fillRect(53, 15, 5, 5);
        // braços enormes com punhos
        rock(0, 24 + lift, 18, 34);
        rock(0, 54 + lift, 22, 22, 7);
        rock(62, 24 - lift, 18, 34);
        rock(58, 54 - lift, 22, 22, 7);
        // musgo (ou cristal, areia, gelo, brasa, conforme a fase) sobre a cabeça e os ombros
        g.fillStyle(moss);
        g.fillRoundedRect(29, 5, 32, 7, 3);
        g.fillRect(1, 25, 16, 6);
        g.fillRect(63, 25, 16, 6);
        g.fillCircle(34, 13, 3);
        g.fillCircle(56, 12, 3);
        g.fillCircle(6, 33, 3);
        g.fillCircle(74, 33, 3);
        g.fillStyle(shade(moss, 1.3));
        g.fillRect(33, 6, 8, 2);
        g.fillRect(4, 26, 6, 2);
      }),
    );
  }
}

/// Gera as duas texturas de animação (`<id>_0` e `<id>_1`) de cada espécie.
void _makeEnemies() {
  for (final m in monsters.values) {
    final c = m.color;
    final dark = shade(c, 0.62);
    final light = shade(c, 1.55);
    final eye = accent(c);
    final k = m.id;
    switch (m.archetype) {
      case Archetype.gosma:
        final pal = {'k': outline, 'g': c, 'G': dark, 'w': light, 'e': outline};
        Tex.put(
          '${k}_0',
          drawPixels(
            [
              ['', ..._slime],
            ],
            pal,
            16,
            2,
          ),
        );
        Tex.put(
          '${k}_1',
          drawPixels(
            [
              ['', '', ..._slime.sublist(2, 9), _slime[8], _slime[9], _slime[10]],
            ],
            pal,
            16,
            2,
          ),
        );
      case Archetype.besouro:
        final pal = {'k': outline, 'm': c, 'M': dark, 'l': light, 'd': shade(c, 0.45), 'e': m.phase == 1 ? 0xffe066 : eye, 'w': 0xf4efe0};
        for (var f = 0; f < 2; f++) {
          Tex.put(
            '${k}_$f',
            drawPixels(
              [
                [..._beetleBody, ..._beetleLegs[f]],
              ],
              pal,
              20,
              2,
            ),
          );
        }
      case Archetype.morcego:
        // sempre escuro: a cor da fase só tinge as asas
        final fur = mix(c, 0x2a2233, 0.8);
        final pal = {'k': outline, 'b': fur, 'm': mix(c, 0x3a2f48, 0.7), 'M': shade(fur, 0.65), 'r': 0xff4a3a, 'w': 0xffffff};
        Tex.put('${k}_0', drawPixels([_batUp], pal, 20, 2));
        Tex.put('${k}_1', drawPixels([_batDown], pal, 20, 2));
      case Archetype.cogumelo:
        final pal = {'k': outline, 'm': c, 'M': dark, 'w': 0xfff4e0, 'g': 0xd8c8a8, 's': 0xf0e4c8, 'e': outline};
        Tex.put(
          '${k}_0',
          drawPixels(
            [
              [..._mushroomCap, ..._mushroomStem, '.....kkkk..kkkk.....'],
            ],
            pal,
            20,
            2,
          ),
        );
        // agachado: o chapéu desce uma linha e os pés abrem
        Tex.put(
          '${k}_1',
          drawPixels(
            [
              ['', ..._mushroomCap, ..._mushroomStem.sublist(0, 3), '....kkkkk..kkkkk....'],
            ],
            pal,
            20,
            2,
          ),
        );
      case Archetype.lobo:
        // pelo de verdade: cinza ou castanho, só puxado para a cor da fase
        final fur = mix(c, m.phase % 2 == 1 ? 0x7d7468 : 0x8a6a48, 0.65);
        final pal = {
          'k': outline,
          'm': fur,
          'M': shade(fur, 0.62),
          'l': shade(fur, 0.8),
          'e': 0xffd34d,
          'w': 0xe8e0d0,
          'n': 0x1b1b2a,
          'v': 0xffffff,
        };
        for (var f = 0; f < 2; f++) {
          Tex.put(
            '${k}_$f',
            drawPixels(
              [
                [..._wolfBody, ..._wolfLegs[f]],
              ],
              pal,
              24,
              2,
            ),
          );
        }
      case Archetype.esqueleto:
        // osso é sempre cor de osso; a fase só muda os olhos acesos
        final pal = {'k': outline, 'b': mix(c, 0xeee6d0, 0.85), 'e': eye};
        for (var f = 0; f < 2; f++) {
          Tex.put(
            '${k}_$f',
            drawPixels(
              [
                [..._skeletonBody, ..._skeletonLegs[f]],
              ],
              pal,
              16,
              2,
            ),
          );
        }
      case Archetype.espirito:
        final pal = {'k': shade(c, 0.4), 'w': mix(c, 0xe8f4ff, 0.75), 'W': mix(c, 0xa8c0e0, 0.6), 'e': eye};
        for (var f = 0; f < 2; f++) {
          Tex.put(
            '${k}_$f',
            drawPixels(
              [
                [..._ghostBody, ..._ghostTail[f]],
              ],
              pal,
              18,
              2,
            ),
          );
        }
      case Archetype.aranha:
        final body = mix(c, 0x2a2230, 0.55);
        final pal = {
          'k': outline,
          'm': body,
          'M': shade(body, 0.75),
          'r': mix(c, 0xd8342a, 0.7),
          'l': shade(body, 1.35),
          'e': 0xff4a3a,
          'v': 0xf4efe0,
        };
        for (var f = 0; f < 2; f++) {
          Tex.put(
            '${k}_$f',
            drawPixels(
              [
                [..._spiderBody, ..._spiderLegs[f]],
              ],
              pal,
              20,
              2,
            ),
          );
        }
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
    drawPixels(
      [
        ['..kkkk', '.kyyyyk', 'kywyyyyk', 'kywyyyyk', 'kyyyyyyk', 'kyyyyyyk', '.kyyyyk', '..kkkk'],
      ],
      {'k': 0x8a5a00, 'y': 0xffd34d, 'w': 0xfff4c0},
      8,
      2,
    ),
  );
  const potion = ['...kk', '...ww', '..kwwk', '.kccck', 'kccwcck', 'kcccccck', 'kcccccck', '.kkkkkk'];
  Tex.put('pocao_vida', drawPixels([potion], {'k': outline, 'w': 0xd8d8e8, 'c': 0xe0414f}, 8, 2));
  Tex.put('pocao_mana', drawPixels([potion], {'k': outline, 'w': 0xd8d8e8, 'c': 0x3f7fe0}, 8, 2));
  Tex.put(
    'flecha',
    gfxImage(28, 8, (g) {
      g.fillStyle(0x8a5a2b);
      g.fillRect(0, 3, 22, 2);
      g.fillStyle(0xd8d8e8);
      g.fillTriangle(22, 0, 28, 4, 22, 8);
      g.fillStyle(0xf2e6a0);
      g.fillTriangle(0, 0, 6, 4, 0, 8);
    }),
  );
  Tex.put(
    'bola_fogo',
    gfxImage(24, 24, (g) {
      g.fillStyle(0xff7a1a, 0.5);
      g.fillCircle(12, 12, 12);
      g.fillStyle(0xffb03a);
      g.fillCircle(12, 12, 8);
      g.fillStyle(0xfff1a0);
      g.fillCircle(13, 11, 4);
    }),
  );
  Tex.put(
    'corte',
    gfxImage(44, 64, (g) {
      g.lineStyle(6, 0xffffff, 0.9);
      g.beginPath();
      g.arc(4, 32, 34, degToRad(-70), degToRad(70));
      g.strokePath();
      g.lineStyle(3, 0xbfe3ff);
      g.beginPath();
      g.arc(4, 32, 28, degToRad(-60), degToRad(60));
      g.strokePath();
    }),
  );
  Tex.put(
    'px',
    gfxImage(4, 4, (g) {
      g.fillStyle(0xffffff);
      g.fillRect(0, 0, 4, 4);
    }),
  );
  Tex.put(
    'anel',
    gfxImage(128, 128, (g) {
      g.lineStyle(4, 0xb08cff);
      g.strokeCircle(64, 64, 60);
      g.lineStyle(2, 0xffffff, 0.8);
      g.strokeCircle(64, 64, 52);
    }),
  );
  // portal: arco de pedra antiga com runas acesas...
  Tex.put(
    'portal',
    gfxImage(96, 124, (g) {
      const stone = 0x6f7484, stoneD = 0x4a4e5e, stoneL = 0x9398a8, rune = 0xc6a8ff;
      void archArc(double width, int color, double r) {
        g.lineStyle(width, color);
        g.beginPath();
        g.arc(48, 50, r, math.pi, math.pi * 2);
        g.strokePath();
      }

      archArc(26, outline, 33);
      archArc(20, stone, 33);
      archArc(3, stoneL, 41);
      // juntas das pedras do arco
      g.lineStyle(2, stoneD);
      for (var a = 200; a < 350; a += 25) {
        final r = degToRad(a.toDouble());
        g.lineBetween(48 + math.cos(r) * 24, 50 + math.sin(r) * 24, 48 + math.cos(r) * 43, 50 + math.sin(r) * 43);
      }
      // colunas em blocos
      for (final px in [2.0, 72.0]) {
        g.fillStyle(outline);
        g.fillRect(px, 48, 22, 72);
        for (var b = 0; b < 4; b++) {
          final by = 50 + b * 17.0;
          g.fillStyle(stone);
          g.fillRect(px + 3, by, 16, 15);
          g.fillStyle(stoneL);
          g.fillRect(px + 3, by, 16, 2);
          g.fillStyle(stoneD);
          g.fillRect(px + 3, by + 13, 16, 2);
        }
        // runas acesas
        g.fillStyle(rune);
        g.fillRect(px + 10, 56, 2, 7);
        g.fillRect(px + 7, 58, 8, 2);
        g.fillRect(px + 8, 73, 6, 2);
        g.fillRect(px + 8, 73, 2, 7);
        g.fillRect(px + 8, 90, 6, 2);
        g.fillRect(px + 12, 90, 2, 7);
      }
      // pedra de fecho com a gema, degraus e musgo
      g.fillStyle(outline);
      g.fillRoundedRect(37, 0, 22, 26, 4);
      g.fillStyle(stoneL);
      g.fillRoundedRect(40, 3, 16, 20, 3);
      g.fillStyle(0x7a5bff);
      g.fillCircle(48, 13, 6);
      g.fillStyle(0xffffff, 0.9);
      g.fillRect(45, 9, 3, 3);
      g.fillStyle(outline);
      g.fillRect(0, 112, 96, 12);
      g.fillStyle(stoneD);
      g.fillRect(3, 115, 90, 9);
      g.fillStyle(stoneL);
      g.fillRect(3, 115, 90, 2);
      g.fillStyle(0x4f9d4a);
      for (final m in const [
        [3.0, 113.0, 10.0],
        [80.0, 113.0, 13.0],
        [4.0, 96.0, 5.0],
        [88.0, 64.0, 5.0],
        [20.0, 22.0, 7.0],
      ]) {
        g.fillRect(m[0], m[1], m[2], 3);
      }
    }),
  );
  // ... e o redemoinho de energia que gira dentro dele
  Tex.put(
    'portal_vortice',
    gfxImage(64, 64, (g) {
      g.fillStyle(0x1a0f4a);
      g.fillCircle(32, 32, 32);
      g.fillStyle(0x3a2f94);
      g.fillCircle(32, 32, 27);
      g.fillStyle(0x6a4be0);
      g.fillCircle(32, 32, 18);
      for (var arm = 0; arm < 3; arm++) {
        final start = arm * math.pi * 2 / 3;
        for (var t = 0.0; t < 1; t += 0.03) {
          final a = start + t * 4.2;
          final r = 4 + t * 27;
          g.fillStyle(t < 0.5 ? 0xe6dcff : 0xa88cff, 1 - t * 0.55);
          g.fillCircle(32 + math.cos(a) * r, 32 + math.sin(a) * r, 3.4 - t * 1.6);
        }
      }
      g.fillStyle(0xffffff, 0.95);
      g.fillCircle(32, 32, 5);
    }),
  );
  Tex.put(
    'gelo',
    gfxImage(36, 12, (g) {
      g.fillStyle(0x8ad8ff, 0.4);
      g.fillTriangle(0, 6, 22, 0, 22, 12);
      g.fillStyle(0xc8f0ff);
      g.fillTriangle(4, 6, 30, 2, 30, 10);
      g.fillStyle(0xffffff);
      g.fillTriangle(30, 2, 36, 6, 30, 10);
    }),
  );
}

void _makeTiles() {
  final rng = SeededRandom(['elmos']);
  void speckle(Gfx g, int color, int count, int y0) {
    g.fillStyle(color);
    for (var i = 0; i < count; i++) {
      g.fillRect(rng.between(0, 28).toDouble(), rng.between(y0, 28).toDouble(), 4, 4);
    }
  }

  Tex.put(
    'grama',
    gfxImage(32, 32, (g) {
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
    }),
  );
  Tex.put(
    'terra',
    gfxImage(32, 32, (g) {
      g.fillStyle(0x7a4f2c);
      g.fillRect(0, 0, 32, 32);
      speckle(g, 0x5e3b20, 8, 0);
    }),
  );
  Tex.put(
    'pedra',
    gfxImage(32, 32, (g) {
      g.fillStyle(0x4a4f63);
      g.fillRect(0, 0, 32, 32);
      speckle(g, 0x3a3e4f, 7, 6);
      g.fillStyle(0x6a7088);
      g.fillRect(0, 0, 32, 6);
      g.fillStyle(0x8a90a8);
      g.fillRect(0, 0, 32, 2);
    }),
  );
  Tex.put(
    'pedra_fundo',
    gfxImage(32, 32, (g) {
      g.fillStyle(0x4a4f63);
      g.fillRect(0, 0, 32, 32);
      speckle(g, 0x3a3e4f, 9, 0);
    }),
  );
  Tex.put(
    'tabua',
    gfxImage(32, 14, (g) {
      g.fillStyle(0x6b4423);
      g.fillRect(0, 0, 32, 14);
      g.fillStyle(0xa8743f);
      g.fillRect(0, 0, 32, 9);
      g.fillStyle(0x6b4423);
      g.fillRect(30, 0, 2, 9);
    }),
  );
}

void _makeItems() {
  const potion = ['...kk', '...ww', '..kwwk', '.kccck', 'kccwcck', 'kcccccck', 'kcccccck', '.kkkkkk'];
  void it(String id, List<String> rows, Map<String, int> pal) => Tex.put('item_$id', drawPixels([rows], {'k': outline, ...pal}, 8, 2));
  it('pocao_vida', potion, {'w': 0xd8d8e8, 'c': 0xe0414f});
  it('pocao_mana', potion, {'w': 0xd8d8e8, 'c': 0x3f7fe0});
  it(
    'pocao_grande',
    ['...kk', '..kyyk', '..kwwk', '.kccck', 'kccwcck', 'kcyccyck', 'kcccccck', '.kkkkkk'],
    {'w': 0xfff4c0, 'c': 0xe6b422, 'y': 0xfff1a0},
  );
  it('gel_gosma', ['', '..kkkk', '.kgwggk', 'kgwgggGk', 'kggggGGk', '.kGGGGk', '..kkkk'], {'g': 0x6fd36a, 'G': 0x3f9a46, 'w': 0xe8ffe0});
  it('casca_besouro', ['', '..kkkk', '.khhhhk', 'khHhhHhk', 'khHhhHhk', 'khhhhhhk', '.kkkkkk'], {'h': 0x9a5b2e, 'H': 0x6b3b1b});
  it('asa_morcego', ['k', 'kk', 'kHk..k', 'kHHkkk', 'kHHHHk', '.kHHHk', '..kkHk', '....kk'], {'H': 0x5a4a7a});
  it(
    'nucleo_musgo',
    ['..kkkk', '.kggGGk', 'kgyggGGk', 'kgggggGk', 'kGgggggk', 'kGGgggGk', '.kGGGGk', '..kkkk'],
    {'g': 0x6fd36a, 'G': 0x3f9a46, 'y': 0xffe066},
  );
  it(
    'esporo_cogumelo',
    ['...y', '.y..y', '..kkk.y', '.kpppk', 'kpwppwk', 'kppppk', '.kppk', '..kk'],
    {'p': 0xc87ad8, 'w': 0xf4efe0, 'y': 0xfff1a0},
  );
  it('pelo_lobo', ['', '.kkkkk', 'kfFffFk', 'kffFffFk', 'kFffFffk', '.kFffFk', '..kkkk'], {'f': 0x9a8a7a, 'F': 0x6b5e52});
  it('osso_antigo', ['', 'kk....kk', 'kbk..kbk', '.kbbbbk', '.kbbbbk', 'kbk..kbk', 'kk....kk'], {'b': 0xf4efe0});
  it(
    'essencia_espectral',
    ['..kk', '..ww', '.kwwk', 'keEeek', 'kEeeEek', 'keeEeek', 'keeeeek', '.kkkkk'],
    {'w': 0xd8d8e8, 'e': 0xb8e8ff, 'E': 0xffffff},
  );
  it('seda_aranha', ['', '..kkkk', '.kswssk', 'kswsswsk', 'kssswssk', '.kswssk', '..kkkk'], {'s': 0xe8e8f0, 'w': 0xb8b8c8});
  it('pao', ['', '..kkkk', '.kbbbbk', 'kbwbwbbk', 'kbbbbbbk', 'kBBBBBBk', '.kkkkkk'], {'b': 0xd9a25a, 'B': 0xa8743f, 'w': 0xf2d29a});
  it('linguica', ['', '', '.kkkkkk', 'krrwrrrk', 'krrrrRRk', '.kkkkkk', 'k......k'], {'r': 0xb8433a, 'R': 0x86302a, 'w': 0xe88070});
  it(
    'pernil',
    ['......kk', '.....kwk', '..kkkkk', '.krrrrk', 'krrwrrk', 'krrrRRk', 'kRRRRk', '.kkkk'],
    {'r': 0xb85a3a, 'R': 0x86402a, 'w': 0xf4efe0},
  );
  it(
    'ensopado',
    ['..w.w', '...w', 'kkkkkkkk', 'koccocok', 'kccccccck', '.kbbbbk', '..kkkk'],
    {'c': 0xc8743a, 'o': 0xe8a060, 'b': 0x8a5a3b, 'w': 0xd8d8e8},
  );
}

const Map<String, List<String>> _gearShapes = {
  'espada': [
    '........kk',
    '.......klk',
    '......kmk.',
    '.....kmk..',
    '..k.kmk...',
    '..kkmk....',
    '...kak....',
    '..kakk....',
    '.kak......',
    '.kk.......',
  ],
  'arco': [
    '...kk.....',
    '..kmk.l...',
    '.kmk..l...',
    '.km...l...',
    'kma...l...',
    'kma...l...',
    '.km...l...',
    '.kmk..l...',
    '..kmk.l...',
    '...kk.....',
  ],
  'cajado': [
    '.....kkk..',
    '....kaalk.',
    '....kaaak.',
    '.....kkk..',
    '.....km...',
    '....km....',
    '....km....',
    '...km.....',
    '...km.....',
    '..kk......',
  ],
  'elmo_guerreiro': ['', '..kkkkkk..', '.kmmlmmmk.', 'kmmlmmmmmk', 'kmmmmmmmmk', 'kaaaaaaaak', 'kmk.kk.kmk', 'kmk....kmk', '.kk....kk.'],
  'elmo_arqueiro': [
    '...kkkk...',
    '..kmmmmk..',
    '.kmmlmmmk.',
    '.kmk..kmk.',
    'kmk....kmk',
    'kmk....kmk',
    'kmmk..kmmk',
    '.kaaaaaak.',
    '..kkkkkk..',
  ],
  'elmo_mago': [
    '.....kk...',
    '....kmk...',
    '...kmmk...',
    '...kmlmk..',
    '..kmmmmk..',
    '..kmmmmmk.',
    'kkaaaaaakk',
    'kmmmmmmmmk',
    '.kkkkkkkk.',
  ],
  'peitoral': [
    '.kk....kk.',
    'kmmkkkkmmk',
    'kmmmaammmk',
    'kmlmaammmk',
    '.kmmaammk.',
    '.kmmmmmmk.',
    '.kmmmmmmk.',
    '.kaaaaaak.',
    '..kkkkkk..',
  ],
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
  Tex.put(
    'estocada',
    gfxImage(70, 16, (g) {
      g.fillStyle(0xbfe3ff, 0.5);
      g.fillTriangle(0, 4, 70, 0, 70, 16);
      g.fillTriangle(0, 12, 70, 0, 70, 16);
      g.fillStyle(0xffffff, 0.9);
      g.fillTriangle(10, 8, 70, 4, 70, 12);
    }),
  );
  Tex.put(
    'linha',
    gfxImage(26, 2, (g) {
      g.fillStyle(0xffffff);
      g.fillRect(0, 0, 26, 2);
    }),
  );
  Tex.put(
    'poeira',
    gfxImage(12, 12, (g) {
      g.fillStyle(0xffffff);
      g.fillCircle(6, 6, 6);
    }),
  );
  Tex.put(
    'brilho',
    gfxImage(32, 32, (g) {
      g.fillStyle(0xffffff, 0.35);
      g.fillCircle(16, 16, 16);
      g.fillStyle(0xffffff, 0.7);
      g.fillCircle(16, 16, 9);
      g.fillStyle(0xffffff);
      g.fillCircle(16, 16, 4);
    }),
  );
}
