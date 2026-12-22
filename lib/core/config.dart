import 'dart:math' as math;

import '../i18n/i18n.dart';

/// Altura lógica do jogo; a largura acompanha a proporção da tela do celular.
const double gameHeight = 540;
const double tile = 32;
const double gravity = 1100;

/// `Math.round` do JavaScript (metade sempre para cima, inclusive nos negativos).
int jsRound(num x) => (x + 0.5).floor();

double clampD(double v, double min, double max) => v < min ? min : (v > max ? max : v);

enum HelmetId { guerreiro, arqueiro, mago }

HelmetId? helmetFromName(String? s) {
  for (final h in HelmetId.values) {
    if (h.name == s) return h;
  }
  return null;
}

class HelmetDef {
  final HelmetId id;
  final String _name;
  final String _description;
  String get name => t(_name);
  String get description => t(_description);
  String get skillName => t(_skillName);
  final int price;
  final double baseHp, hpPerLevel, baseMp, mpPerLevel, baseAtk, atkPerLevel;
  final double speed, jump;
  final double attackCooldown;
  final String _skillName;
  final double skillCooldown, skillMpCost;
  final int color;

  const HelmetDef({
    required this.id,
    required String name,
    required String description,
    required this.price,
    required this.baseHp,
    required this.hpPerLevel,
    required this.baseMp,
    required this.mpPerLevel,
    required this.baseAtk,
    required this.atkPerLevel,
    required this.speed,
    required this.jump,
    required this.attackCooldown,
    required String skillName,
    required this.skillCooldown,
    required this.skillMpCost,
    required this.color,
  })  : _name = name,
        _description = description,
        _skillName = skillName;
}

const Map<HelmetId, HelmetDef> helmets = {
  HelmetId.guerreiro: HelmetDef(
    id: HelmetId.guerreiro,
    name: 'Elmo de Ferro',
    description: 'Golpes corpo a corpo e muita vida.',
    price: 0,
    baseHp: 120,
    hpPerLevel: 18,
    baseMp: 30,
    mpPerLevel: 4,
    baseAtk: 14,
    atkPerLevel: 3,
    speed: 210,
    jump: 520,
    attackCooldown: 380,
    skillName: 'Investida',
    skillCooldown: 3500,
    skillMpCost: 10,
    color: 0xb8c4d6,
  ),
  HelmetId.arqueiro: HelmetDef(
    id: HelmetId.arqueiro,
    name: 'Capuz da Floresta',
    description: 'Flechas à distância e mais velocidade.',
    price: 150,
    baseHp: 90,
    hpPerLevel: 12,
    baseMp: 40,
    mpPerLevel: 5,
    baseAtk: 11,
    atkPerLevel: 2.5,
    speed: 245,
    jump: 560,
    attackCooldown: 450,
    skillName: 'Leque de Flechas',
    skillCooldown: 3000,
    skillMpCost: 12,
    color: 0x4f9d4a,
  ),
  HelmetId.mago: HelmetDef(
    id: HelmetId.mago,
    name: 'Chapéu Estrelado',
    description: 'Bolas de fogo e explosão em área. Gasta mana.',
    price: 300,
    baseHp: 75,
    hpPerLevel: 10,
    baseMp: 80,
    mpPerLevel: 9,
    baseAtk: 17,
    atkPerLevel: 3.5,
    speed: 200,
    jump: 500,
    attackCooldown: 550,
    skillName: 'Nova Arcana',
    skillCooldown: 5000,
    skillMpCost: 25,
    color: 0x5b4bd1,
  ),
};

const List<HelmetId> helmetOrder = HelmetId.values;

const Map<HelmetId, String> _classLabel = {
  HelmetId.guerreiro: 'Guerreiro',
  HelmetId.arqueiro: 'Arqueiro',
  HelmetId.mago: 'Mago',
};

/// Nome da classe ligada a cada capacete, no idioma do jogador.
String classLabel(HelmetId h) => t(_classLabel[h]!);

const int mageAttackMp = 6;
const int maxLevel = 100;

int xpToNext(int level) => (25 * math.pow(level, 1.55)).floor();

enum Archetype { gosma, besouro, morcego, cogumelo, lobo, esqueleto, espirito, aranha, golem }

class Drop {
  final String item;
  final double chance;
  const Drop(this.item, this.chance);
}

class MonsterDef {
  final String id;

  /// O nome é montado na hora de mostrar, para seguir o idioma escolhido.
  final String Function() _name;
  String get name => _name();
  final Archetype archetype;
  final int phase;
  final int level;
  final int hp;
  final int damage;
  final double speed;
  final int xp;
  final List<int> gold;
  final bool flying;
  final double aggroRange;
  final int respawnMs;
  final double scale;
  final bool boss;
  final int color;
  final List<Drop> drops;

  MonsterDef({
    required this.id,
    required String Function() name,
    required this.archetype,
    required this.phase,
    required this.level,
    required this.hp,
    required this.damage,
    required this.speed,
    required this.xp,
    required this.gold,
    required this.flying,
    required this.aggroRange,
    required this.respawnMs,
    required this.scale,
    required this.boss,
    required this.color,
    required this.drops,
  }) : _name = name;
}

enum ThemeId { campos, floresta, pantano, gruta, deserto, neve, vulcao }

enum PlatformKind { ground, pillar, plank, step, bridge }

class Platform {
  final int x, y, w;
  final bool oneWay;
  final PlatformKind kind;
  const Platform({required this.x, required this.y, required this.w, this.oneWay = false, this.kind = PlatformKind.ground});
}

class PortalDef {
  /// 0 = começo da área (volta), 1 = fim da área (avança).
  final int index;
  final int x;
  final int? y;
  const PortalDef(this.index, this.x, [this.y]);
}

class Spawn {
  final String monster;
  final int x, y, range;
  const Spawn(this.monster, this.x, this.y, this.range);
}

enum NpcId { bento, aurelia, joaquim, iara, zefa }

enum BuildingKind { casa_1, casa_2, casa_3, casa_4, banco, acougue, barraca, poco, poste, cerca, quadro }

class Building {
  final BuildingKind kind;
  final int x;
  final NpcId? npc;
  final String? sign;
  const Building(this.kind, this.x, {this.npc, this.sign});
}

class NpcDef {
  final String _name;
  final String texture;
  final String _prompt;
  const NpcDef(this._name, this.texture, this._prompt);
  String get name => t(_name);

  /// Texto da interação, sem a tecla (no celular o botão já diz o que faz).
  String get prompt => t(_prompt).replaceFirst(RegExp(r'^E\s+'), '');
}

const Map<NpcId, NpcDef> npcs = {
  NpcId.bento: NpcDef('Mercador Bento', 'mercador', 'E  Falar com o mercador'),
  NpcId.aurelia: NpcDef('Dona Aurélia', 'banqueira', 'E  Entrar no banco'),
  NpcId.joaquim: NpcDef('Seu Joaquim', 'acougueiro', 'E  Comprar no açougue'),
  NpcId.iara: NpcDef('Capitã Iara', 'capita', 'E  Ver missões'),
  NpcId.zefa: NpcDef('Dona Zefa', 'feirante', 'E  Ver a banca dos jogadores'),
};

class SignDef {
  final int x;
  final String text;
  const SignDef(this.x, this.text);
}

class ZoneDef {
  final String id;
  final String _name;
  String get name => t(_name);
  final int phase;
  final int? area;
  final int widthTiles;
  final ThemeId theme;
  final bool safe;

  /// Lugar coberto: sem céu nem clima, com parede e piso próprios.
  final bool interior;
  final int? safeUntil;
  final List<Platform> platforms;
  final List<PortalDef> portals;
  final List<Spawn> spawns;
  final List<Building> buildings;

  /// Placas de madeira fincadas no chão (tutorial), com o texto de cada uma.
  final List<SignDef> signs;

  const ZoneDef({
    required this.id,
    required String name,
    required this.phase,
    this.area,
    required this.widthTiles,
    required this.theme,
    required this.safe,
    this.interior = false,
    this.safeUntil,
    required this.platforms,
    required this.portals,
    required this.spawns,
    this.buildings = const [],
    this.signs = const [],
  }) : _name = name;
}

const int groundRow = 15;
