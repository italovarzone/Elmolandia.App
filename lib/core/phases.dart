import 'dart:math' as math;

import '../i18n/i18n.dart';
import 'config.dart';
import 'rng.dart';

/// Gera as fases do jogo a partir de tabelas pequenas. A geração usa uma semente
/// por fase, então cada fase é sempre igual (mesmo mapa e mesmos monstros) e
/// idêntica à versão web.

const int phaseCount = 21;
const int areasPerPhase = 6;
const int _areaWidth = 100;
const int _campTiles = 58;
int get campTiles => _campTiles;
const List<int> bossPhases = [5, 10, 15, 20, 21];

class ThemeDef {
  final String _label;
  String get label => t(_label);
  final bool cave;
  final List<Archetype> pool;
  const ThemeDef(this._label, this.cave, this.pool);
}

const Map<ThemeId, ThemeDef> themes = {
  ThemeId.campos: ThemeDef('Campos', false, [Archetype.gosma, Archetype.besouro, Archetype.cogumelo]),
  ThemeId.floresta: ThemeDef('Floresta', false, [Archetype.lobo, Archetype.aranha, Archetype.cogumelo, Archetype.besouro]),
  ThemeId.pantano: ThemeDef('Pântano', false, [Archetype.gosma, Archetype.espirito, Archetype.aranha]),
  ThemeId.gruta: ThemeDef('Gruta', true, [Archetype.morcego, Archetype.esqueleto, Archetype.aranha]),
  ThemeId.deserto: ThemeDef('Deserto', false, [Archetype.besouro, Archetype.esqueleto, Archetype.lobo]),
  ThemeId.neve: ThemeDef('Neve', false, [Archetype.lobo, Archetype.espirito, Archetype.morcego]),
  ThemeId.vulcao: ThemeDef('Vulcão', true, [Archetype.gosma, Archetype.esqueleto, Archetype.espirito, Archetype.morcego]),
};

class _PhaseInfo {
  final String name;
  final ThemeId theme;
  final String suffix;
  const _PhaseInfo(this.name, this.theme, this.suffix);
}

const List<_PhaseInfo> _phaseInfo = [
  _PhaseInfo('Campos Verdes', ThemeId.campos, ''),
  _PhaseInfo('Colinas do Vento', ThemeId.campos, 'da Colina'),
  _PhaseInfo('Vale das Flores', ThemeId.campos, 'do Vale'),
  _PhaseInfo('Bosque Sereno', ThemeId.floresta, 'do Bosque'),
  _PhaseInfo('Floresta Úmida', ThemeId.floresta, 'da Floresta'),
  _PhaseInfo('Coração da Mata', ThemeId.floresta, 'da Mata Antiga'),
  _PhaseInfo('Brejo Nebuloso', ThemeId.pantano, 'do Brejo'),
  _PhaseInfo('Pântano Podre', ThemeId.pantano, 'do Pântano'),
  _PhaseInfo('Lagoa Escura', ThemeId.pantano, 'da Lagoa'),
  _PhaseInfo('Gruta Sombria', ThemeId.gruta, 'da Gruta'),
  _PhaseInfo('Minas Abandonadas', ThemeId.gruta, 'das Minas'),
  _PhaseInfo('Abismo de Cristal', ThemeId.gruta, 'de Cristal'),
  _PhaseInfo('Dunas Douradas', ThemeId.deserto, 'das Dunas'),
  _PhaseInfo('Ruínas do Sol', ThemeId.deserto, 'das Ruínas'),
  _PhaseInfo('Oásis Perdido', ThemeId.deserto, 'do Oásis'),
  _PhaseInfo('Picos Gelados', ThemeId.neve, 'dos Picos'),
  _PhaseInfo('Tundra Silenciosa', ThemeId.neve, 'da Tundra'),
  _PhaseInfo('Fortaleza de Gelo', ThemeId.neve, 'de Gelo'),
  _PhaseInfo('Encosta Fumegante', ThemeId.vulcao, 'de Cinzas'),
  _PhaseInfo('Rio de Lava', ThemeId.vulcao, 'de Lava'),
  _PhaseInfo('Trono de Magma', ThemeId.vulcao, 'de Magma'),
];

class ArchetypeDef {
  final String name;
  final double hp, damage, speed, aggro, xp;
  final bool flying;
  final String drop;
  const ArchetypeDef(this.name, this.hp, this.damage, this.speed, this.aggro, this.xp, this.flying, this.drop);
}

const Map<Archetype, ArchetypeDef> archetypes = {
  Archetype.gosma: ArchetypeDef('Gosma', 0.9, 0.9, 55, 170, 0.9, false, 'gel_gosma'),
  Archetype.besouro: ArchetypeDef('Besouro', 1.3, 1, 78, 220, 1.1, false, 'casca_besouro'),
  Archetype.morcego: ArchetypeDef('Morcego', 0.8, 1.1, 110, 260, 1.1, true, 'asa_morcego'),
  Archetype.cogumelo: ArchetypeDef('Cogumelo', 1, 0.9, 48, 160, 1, false, 'esporo_cogumelo'),
  Archetype.lobo: ArchetypeDef('Lobo', 1, 1.2, 140, 300, 1.2, false, 'pelo_lobo'),
  Archetype.esqueleto: ArchetypeDef('Esqueleto', 1.2, 1.15, 72, 240, 1.2, false, 'osso_antigo'),
  Archetype.espirito: ArchetypeDef('Espírito', 0.85, 1.2, 92, 280, 1.2, true, 'essencia_espectral'),
  Archetype.aranha: ArchetypeDef('Aranha', 1, 1.1, 100, 240, 1.1, false, 'seda_aranha'),
  Archetype.golem: ArchetypeDef('Golem', 1, 1, 60, 400, 1, false, 'nucleo_musgo'),
};

const Map<int, String> _bossNames = {
  5: 'Golem de Musgo',
  10: 'Golem de Cristal',
  15: 'Colosso das Dunas',
  20: 'Titã de Lava',
  21: 'Senhor do Magma',
};

// ---------- monstros ----------

int _phaseBaseLevel(int phase) => 1 + jsRound((phase - 1) * 4.7);

int _speciesColor(int phase, int index, Archetype archetype) {
  if (phase == 1) return archetype == Archetype.gosma ? 0x6fd36a : 0x9a5b2e;
  const themeHue = {
    ThemeId.campos: 100,
    ThemeId.floresta: 130,
    ThemeId.pantano: 80,
    ThemeId.gruta: 260,
    ThemeId.deserto: 38,
    ThemeId.neve: 200,
    ThemeId.vulcao: 10,
  };
  final hue = (themeHue[_phaseInfo[phase - 1].theme]! + index * 70 + phase * 17) % 360;
  return hsvToRgb(hue / 360, 0.55, 0.82);
}

MonsterDef _makeMonster(int phase, Archetype archetype, int index, bool boss) {
  final a = archetypes[archetype]!;
  final level = _phaseBaseLevel(phase) + (boss ? 4 : index);
  final growth = phase >= 10 ? 1 + (phase - 9) * 0.06 : 1.0;
  final info = _phaseInfo[phase - 1];
  // a ordem muda com o idioma: "Lobo do Bosque", "Grove Wolf"
  String name() {
    if (boss) return t(_bossNames[phase]!);
    if (phase == 1 && archetype == Archetype.besouro) return t('Besouro Casca-Dura');
    return info.suffix.isNotEmpty ? t('{bicho} {lugar}', {'bicho': t(a.name), 'lugar': t(info.suffix)}) : t(a.name);
  }

  // A força do herói cresce mais rápido que o nível dos monstros: a dificuldade sobe em curva
  // (~1,3x de vida na fase 5, 2x na 10 e 4,4x na 21; dano 1,2x, 1,5x e 2,7x).
  final n = phase - 1;
  final hpScale = 1 + 0.06 * n + 0.0055 * n * n;
  final dmgScale = 1 + 0.03 * n + 0.0027 * n * n;
  final hp = jsRound((22 + 14 * math.pow(level, 1.15)) * hpScale * a.hp * (boss ? 7 : 1));
  final damage = jsRound((6 + 2.6 * level) * dmgScale * a.damage * (boss ? 1.4 : 1));
  // experiência escassa e cada vez mais lenta (sempre ao menos 1 de XP)
  final xp = math.max(1, jsRound(2 * math.pow(level, 0.9) * a.xp * (boss ? 10 : 1)));
  final goldMult = boss ? 10 : 1;
  return MonsterDef(
    id: boss ? 'chefe_$phase' : '${archetype.name}_$phase',
    name: name,
    archetype: archetype,
    phase: phase,
    level: level,
    hp: hp,
    damage: damage,
    speed: a.speed * (boss ? 1 : 1 + phase * 0.01),
    xp: xp,
    gold: [math.max(1, jsRound((0.3 + level * 0.48) * goldMult)), math.max(1, jsRound((1.2 + level * 0.96) * goldMult))],
    flying: a.flying,
    aggroRange: a.aggro,
    respawnMs: boss ? 60000 : 9000,
    scale: growth * (boss && phase >= 10 ? 1.1 : 1),
    boss: boss,
    color: boss ? _speciesColor(phase, 3, Archetype.golem) : _speciesColor(phase, index, archetype),
    drops: boss
        ? const [Drop('nucleo_musgo', 1), Drop('pocao_grande', 1), Drop('pocao_vida', 0.3)]
        : [
            Drop(a.drop, 0.15),
            const Drop('pocao_vida', 0.03),
            Drop('pocao_mana', archetype == Archetype.morcego || archetype == Archetype.espirito ? 0.04 : 0.02),
          ],
  );
}

List<Archetype> _speciesOf(int phase) {
  if (phase == 1) return const [Archetype.gosma, Archetype.besouro];
  final theme = _phaseInfo[phase - 1].theme;
  final pool = themes[theme]!.pool;
  final indexInTheme = _phaseInfo.sublist(0, phase - 1).where((p) => p.theme == theme).length;
  return [for (var i = 0; i < 3; i++) pool[(indexInTheme + i) % pool.length]];
}

final (Map<String, MonsterDef>, List<List<String>>) _table = _buildMonsters();

/// Todas as espécies, por id.
Map<String, MonsterDef> get monsters => _table.$1;

/// Ids das espécies de cada fase (inclui o chefe, se houver).
List<List<String>> get phaseMonsters => _table.$2;

(Map<String, MonsterDef>, List<List<String>>) _buildMonsters() {
  final monsters = <String, MonsterDef>{};
  final out = <List<String>>[];
  for (var p = 1; p <= phaseCount; p++) {
    final ids = <String>[];
    final species = _speciesOf(p);
    for (var i = 0; i < species.length; i++) {
      final m = _makeMonster(p, species[i], i, false);
      monsters[m.id] = m;
      ids.add(m.id);
    }
    if (bossPhases.contains(p)) {
      final b = _makeMonster(p, Archetype.golem, 0, true);
      monsters[b.id] = b;
      ids.add(b.id);
    }
    out.add(ids);
  }
  return (monsters, out);
}

// ---------- mapas ----------

String phaseName(int phase) => phase >= 1 && phase <= phaseCount ? t(_phaseInfo[phase - 1].name) : '';

ThemeId phaseTheme(int phase) => phase >= 1 && phase <= phaseCount ? _phaseInfo[phase - 1].theme : ThemeId.campos;

List<int> levelRange(int phase) {
  final levels = phaseMonsters[phase - 1].map((id) => monsters[id]!.level);
  return [levels.reduce(math.min), levels.reduce(math.max)];
}

ZoneDef _buildArea(int phase, int area) {
  final rng = SeededRandom(['fase-$phase-$area']);
  const width = _areaWidth;
  final camp = area == 1;
  final boss = area == areasPerPhase && bossPhases.contains(phase);
  final safeUntil = camp ? _campTiles : 6;
  const arenaFrom = width - 28;
  final towerPortal = !boss && rng.frac() < 0.5;
  const towerFrom = width - 7;
  const towerTop = groundRow - 7;

  final ground = List<int?>.filled(width, groundRow);
  final platforms = <Platform>[];
  final noSpawn = <int>{};
  void block(int from, int to) {
    for (var x = from; x < to; x++) {
      noSpawn.add(x);
    }
  }

  int climb(int x, int toRow) {
    var row = groundRow;
    var cx = x;
    while (row - toRow > 2) {
      row -= 2;
      final w = rng.between(2, 3);
      platforms.add(Platform(x: cx, y: row, w: w, oneWay: true, kind: PlatformKind.step));
      cx += w + rng.between(1, 2);
    }
    return cx;
  }

  int climbTo(int edge, int toRow) {
    var row = toRow + 2;
    var right = edge - 1;
    while (row <= groundRow - 3) {
      final w = rng.between(2, 3);
      platforms.add(Platform(x: right - w, y: row, w: w, oneWay: true, kind: PlatformKind.step));
      right -= w + rng.between(1, 2);
      row += 2;
    }
    return right;
  }

  final featureEnd = boss ? arenaFrom - 4 : (towerPortal ? towerFrom - 14 : width - 8);
  var x = safeUntil + (camp ? 10 : 6);
  while (x < featureEnd - 6) {
    final roll = rng.frac();
    final room = featureEnd - x;
    if (roll < 0.3 && room > 12) {
      final len = rng.between(6, math.min(12, room - 2));
      final up = rng.between(1, 2);
      for (var i = 0; i < len; i++) {
        ground[x + i] = groundRow - (up == 2 && i > 1 && i < len - 2 ? 2 : 1);
      }
      x += len;
    } else if (roll < 0.52 && room > 8) {
      final w = rng.between(2, 4);
      for (var i = 0; i < w; i++) {
        ground[x + i] = null;
      }
      if (rng.frac() < 0.5) platforms.add(Platform(x: x - 1, y: groundRow, w: w + 2, oneWay: true, kind: PlatformKind.bridge));
      block(x - 1, x + w + 1);
      x += w;
    } else if (roll < 0.74 && room > 16) {
      final pillars = rng.between(2, 3);
      var cx = x;
      for (var p = 0; p < pillars; p++) {
        final gap = rng.between(2, 3);
        for (var i = 0; i < gap; i++) {
          ground[cx + i] = null;
        }
        cx += gap;
        final pw = rng.between(1, 2);
        final top = groundRow - rng.between(0, 2);
        for (var i = 0; i < pw; i++) {
          ground[cx + i] = top;
        }
        platforms.add(Platform(x: cx, y: top, w: pw, kind: PlatformKind.pillar));
        cx += pw;
      }
      final gap = rng.between(2, 3);
      for (var i = 0; i < gap; i++) {
        ground[cx + i] = null;
      }
      cx += gap;
      block(x - 1, cx + 1);
      x = cx;
    } else if (roll < 0.9 && room > 18) {
      final end = climb(x, 9);
      final len = rng.between(5, 8);
      platforms.add(Platform(x: end, y: 9, w: len, oneWay: true, kind: PlatformKind.plank));
      block(x, end);
      x = end + len + 2;
    }
    x += rng.between(3, 6);
  }

  if (towerPortal) {
    for (var i = towerFrom; i < width; i++) {
      ground[i] = towerTop;
    }
    final foot = climbTo(towerFrom, towerTop);
    block(foot - 1, width);
  }

  // terreno: junta colunas seguidas de mesma altura em blocos
  var start = 0;
  for (var i = 1; i <= width; i++) {
    if (i < width && ground[i] == ground[start]) continue;
    final top = ground[start];
    if (top != null && !platforms.any((p) => p.kind == PlatformKind.pillar && p.x == start)) {
      platforms.add(Platform(x: start, y: top, w: i - start));
    }
    start = i;
  }

  // tábuas soltas no alto
  final floating = <Platform>[];
  for (var fx = safeUntil + 4; fx < featureEnd - 4; fx += rng.between(8, 13)) {
    if (rng.frac() < 0.55) continue;
    final w = rng.between(4, 6);
    final row = rng.between(10, 12);
    if (platforms.any((p) => p.oneWay && fx < p.x + p.w + 2 && p.x < fx + w + 2 && (p.y - row).abs() < 3)) continue;
    floating.add(Platform(x: fx, y: row, w: w, oneWay: true, kind: PlatformKind.plank));
  }
  platforms.addAll(floating);

  // ---- monstros ----
  final species = phaseMonsters[phase - 1].where((id) => !monsters[id]!.boss).toList();
  final spawns = <Spawn>[];
  String pick() => species[rng.between(0, species.length - 1)];
  final walkers = species.where((id) => !monsters[id]!.flying).toList();
  final step = phase >= 10 ? [3, 4] : [3, 5];
  bool flat(int cx, int range) {
    final h = ground[cx];
    if (h == null) return false;
    for (var t = cx - range - 1; t <= cx + range + 1; t++) {
      if (t < 0 || t >= width || ground[t] != h || noSpawn.contains(t)) return false;
    }
    return true;
  }

  for (var sx = safeUntil + (camp ? 10 : 4); sx < (boss ? arenaFrom - 2 : width - 6); sx += rng.between(step[0], step[1])) {
    final id = pick();
    if (monsters[id]!.flying) {
      if (!(towerPortal && sx >= towerFrom - 4)) spawns.add(Spawn(id, sx, rng.between(7, 10), 4));
      continue;
    }
    int? range;
    for (final r in [rng.between(2, 4), 2, 1]) {
      if (flat(sx, r)) {
        range = r;
        break;
      }
    }
    if (range != null) spawns.add(Spawn(id, sx, ground[sx]! - 1, range));
  }
  for (final p in platforms) {
    if (!p.oneWay || p.kind == PlatformKind.step || p.kind == PlatformKind.bridge || p.w < 4 || rng.frac() < 0.3 || walkers.isEmpty) {
      continue;
    }
    spawns.add(Spawn(walkers[rng.between(0, walkers.length - 1)], p.x + p.w ~/ 2, p.y - 1, math.max(1, (p.w - 2) ~/ 2)));
  }
  if (boss) spawns.add(Spawn('chefe_$phase', width - 14, groundRow - 2, 7));

  final portals = [
    // o começo de tudo não tem para onde voltar
    if (!(phase == 1 && area == 1)) const PortalDef(0, 2),
    PortalDef(1, width - 3, towerPortal ? towerTop : null),
  ];
  final buildings = camp
      ? const [
          Building(BuildingKind.poste, 6),
          Building(BuildingKind.banco, 12, npc: NpcId.aurelia, sign: 'BANCO DO ELMO'),
          Building(BuildingKind.poste, 18),
          Building(BuildingKind.barraca, 23, npc: NpcId.bento),
          Building(BuildingKind.acougue, 31, npc: NpcId.joaquim, sign: 'AÇOUGUE'),
          Building(BuildingKind.poste, 35),
          Building(BuildingKind.quadro, 43, npc: NpcId.iara, sign: 'MISSÕES'),
          Building(BuildingKind.cerca, _campTiles - 2),
        ]
      : const <Building>[];

  return ZoneDef(
    id: areaId(phase, area),
    name: _phaseInfo[phase - 1].name,
    phase: phase,
    area: area,
    widthTiles: width,
    theme: phaseTheme(phase),
    safe: false,
    safeUntil: camp ? _campTiles : null,
    platforms: platforms,
    portals: portals,
    spawns: spawns,
    buildings: buildings,
  );
}

/// Área do tutorial: onde todo personagem novo começa. Placas ao longo do caminho
/// ensinam a andar, pular, descer das tábuas, correr, desviar, atacar e usar os
/// poderes; no fim, o portal leva ao acampamento de Campos Verdes.
const ZoneDef tutorialZone = ZoneDef(
  id: 'tutorial',
  name: 'Trilha do Aprendiz',
  phase: 0,
  widthTiles: 116,
  theme: ThemeId.campos,
  safe: false,
  platforms: [
    Platform(x: 0, y: groundRow, w: 18),
    // morrinho de dois degraus para treinar o pulo
    Platform(x: 18, y: groundRow - 1, w: 4),
    Platform(x: 22, y: groundRow - 2, w: 4),
    Platform(x: 26, y: groundRow - 1, w: 3),
    Platform(x: 29, y: groundRow, w: 6),
    // buraco de 3 tiles (x 35 a 37)
    Platform(x: 38, y: groundRow, w: 78),
    // tábuas em escada: sobe pulando, desce com ↓ + pulo
    Platform(x: 46, y: groundRow - 3, w: 4, oneWay: true, kind: PlatformKind.plank),
    Platform(x: 51, y: groundRow - 5, w: 4, oneWay: true, kind: PlatformKind.plank),
    Platform(x: 56, y: groundRow - 3, w: 3, oneWay: true, kind: PlatformKind.plank),
  ],
  portals: [PortalDef(1, 113)],
  // duas gosmas para treinar o ataque
  spawns: [Spawn('gosma_1', 89, groundRow - 1, 2), Spawn('gosma_1', 95, groundRow - 1, 2)],
  signs: [
    SignDef(6, 'Bem-vindo, aventureiro!\nAndar: A e D (ou ← →)'),
    SignDef(15, 'Pular: Espaço (ou W)\nSegure para pular mais alto'),
    SignDef(31, 'Buraco à frente!\nCorra e pule com Espaço'),
    SignDef(42, 'Tábuas: suba pulando\nPara descer: ↓ + Espaço'),
    SignDef(63, 'Correr: toque duas vezes em A ou D\nCorrer gasta mana'),
    SignDef(74, 'Esquiva: Shift\nPor um instante, nada te acerta'),
    SignDef(84, 'Atacar: clique (ou J)\nO mouse mira o golpe'),
    SignDef(100, 'Poderes: C, R e F\n(ou botão direito do mouse)'),
    SignDef(107, '1 e 2: poções · I: inventário\nE: falar e usar o portal'),
  ],
);

/// Mercadão dos Moradores: um salão só, com a mesma sala para quem entra por qualquer vila.
const ZoneDef marketHall = ZoneDef(
  id: 'mercadao',
  name: 'Mercadão dos Moradores',
  phase: 0,
  widthTiles: 60,
  theme: ThemeId.campos,
  safe: true,
  interior: true,
  platforms: [Platform(x: 0, y: groundRow, w: 60)],
  portals: [],
  spawns: [],
);

final Map<String, ZoneDef> _cache = {};

String areaId(int phase, int area) => 'fase_${phase}_$area';

final RegExp _zoneRe = RegExp(r'^fase_(\d{1,2})(?:_(\d))?$');

(int, int) _parseZone(String? id) {
  final m = _zoneRe.firstMatch(id ?? '');
  final phase = m != null ? int.parse(m.group(1)!) : 0;
  final area = m != null && m.group(2) != null ? int.parse(m.group(2)!) : 1;
  if (phase < 1 || phase > phaseCount || area < 1 || area > areasPerPhase) return (0, 0);
  return (phase, area);
}

/// Número da fase de um id de zona (0 para o tutorial, o mercadão ou id inválido).
int phaseOf(String id) => _parseZone(id).$1;

/// Área (1 a 6) de um id de zona (0 fora das fases).
int areaOf(String id) => _parseZone(id).$2;

/// Converte ids antigos ('campos', 'gruta', 'fase_N', 'vila') e garante um id válido.
String normalizeZoneId(String? id) {
  if (id == 'tutorial' || id == 'mercadao') return id!;
  if (id == 'campos') return areaId(1, 1);
  if (id == 'gruta') return areaId(3, 1);
  final (phase, area) = _parseZone(id);
  // a Vila do Elmo saiu do jogo: quem estava nela (ou em id inválido) vai para o primeiro acampamento
  return phase > 0 ? areaId(phase, area) : areaId(1, 1);
}

ZoneDef getZone(String id) {
  final key = normalizeZoneId(id);
  if (key == 'tutorial') return tutorialZone;
  if (key == 'mercadao') return marketHall;
  final (phase, area) = _parseZone(key);
  return _cache.putIfAbsent(key, () => _buildArea(phase, area));
}

String zoneName(String id) => getZone(normalizeZoneId(id)).name;

/// Para onde leva cada portal: (zona, portal de chegada). Portal -1 = entra pelo começo.
(String, int) portalDestination(ZoneDef zone, int index) {
  // fim do tutorial: chega no primeiro acampamento
  if (zone.id == 'tutorial') return (areaId(1, 1), -1);
  final phase = zone.phase;
  final area = zone.area ?? 1;
  if (index == 0) {
    if (area > 1) return (areaId(phase, area - 1), 1);
    return (areaId(phase - 1, areasPerPhase), 1);
  }
  if (area < areasPerPhase) return (areaId(phase, area + 1), 0);
  if (phase < phaseCount) return (areaId(phase + 1, 1), 0);
  return (areaId(1, 1), -1);
}
