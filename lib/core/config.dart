import 'dart:math' as math;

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
  final String name;
  final String description;
  final int price;
  final double baseHp, hpPerLevel, baseMp, mpPerLevel, baseAtk, atkPerLevel;
  final double speed, jump;
  final double attackCooldown;
  final String skillName;
  final int color;

  const HelmetDef({
    required this.id,
    required this.name,
    required this.description,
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
    required this.skillName,
    required this.color,
  });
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
    skillName: 'Chuva Tripla',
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
    color: 0x5b4bd1,
  ),
};

const List<HelmetId> helmetOrder = HelmetId.values;

const Map<HelmetId, String> classLabel = {
  HelmetId.guerreiro: 'Guerreiro',
  HelmetId.arqueiro: 'Arqueiro',
  HelmetId.mago: 'Mago',
};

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
  final String name;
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

  const MonsterDef({
    required this.id,
    required this.name,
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
  });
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

enum NpcId { bento, aurelia, joaquim }

enum BuildingKind { casa_1, casa_2, casa_3, casa_4, banco, acougue, barraca, poco, poste, cerca }

class Building {
  final BuildingKind kind;
  final int x;
  final NpcId? npc;
  final String? sign;
  const Building(this.kind, this.x, {this.npc, this.sign});
}

class NpcDef {
  final String name;
  final String texture;
  final String prompt;
  const NpcDef(this.name, this.texture, this.prompt);
}

const Map<NpcId, NpcDef> npcs = {
  NpcId.bento: NpcDef('Mercador Bento', 'mercador', 'Falar com o mercador'),
  NpcId.aurelia: NpcDef('Dona Aurélia', 'banqueira', 'Entrar no banco'),
  NpcId.joaquim: NpcDef('Seu Joaquim', 'acougueiro', 'Comprar no açougue'),
};

class ZoneDef {
  final String id;
  final String name;
  final int phase;
  final int? area;
  final int widthTiles;
  final ThemeId theme;
  final bool safe;
  final int? safeUntil;
  final List<Platform> platforms;
  final List<PortalDef> portals;
  final List<Spawn> spawns;
  final List<Building> buildings;

  const ZoneDef({
    required this.id,
    required this.name,
    required this.phase,
    this.area,
    required this.widthTiles,
    required this.theme,
    required this.safe,
    this.safeUntil,
    required this.platforms,
    required this.portals,
    required this.spawns,
    this.buildings = const [],
  });
}

const int groundRow = 15;

const ZoneDef village = ZoneDef(
  id: 'vila',
  name: 'Vila do Elmo',
  phase: 0,
  widthTiles: 72,
  theme: ThemeId.campos,
  safe: true,
  platforms: [Platform(x: 0, y: groundRow, w: 72)],
  portals: [PortalDef(0, 69)],
  spawns: [],
  buildings: [
    Building(BuildingKind.poste, 1),
    Building(BuildingKind.casa_1, 7),
    Building(BuildingKind.banco, 16, npc: NpcId.aurelia, sign: 'BANCO DO ELMO'),
    Building(BuildingKind.poste, 22),
    Building(BuildingKind.casa_2, 26),
    Building(BuildingKind.barraca, 33, npc: NpcId.bento),
    Building(BuildingKind.poco, 38),
    Building(BuildingKind.acougue, 44, npc: NpcId.joaquim, sign: 'AÇOUGUE'),
    Building(BuildingKind.poste, 50),
    Building(BuildingKind.casa_3, 54),
    Building(BuildingKind.casa_4, 60),
    Building(BuildingKind.cerca, 65),
  ],
);
