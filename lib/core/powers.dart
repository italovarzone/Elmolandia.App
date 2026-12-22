import 'dart:math' as math;

import '../i18n/i18n.dart';
import 'config.dart';

enum PowerId {
  investida,
  giro,
  grito,
  pele_ferro,
  vampirismo,
  tripla,
  perfurante,
  chuva,
  olho_aguia,
  pes_leves,
  nova,
  gelo,
  meteoro,
  mente_clara,
  chama_viva,
}

PowerId? powerFromName(String s) {
  for (final p in PowerId.values) {
    if (p.name == s) return p;
  }
  return null;
}

enum PowerKey { K, R, F }

/// Tecla que usa cada poder: o primeiro (id 'K', como fica salvo) agora é a tecla C.
const Map<PowerKey, String> powerKeyLabel = {PowerKey.K: 'C', PowerKey.R: 'R', PowerKey.F: 'F'};

/// O roubo de vida cura no máximo esta fração da vida máxima por segundo.
const double lifeStealCap = 0.04;

typedef Stats = Map<String, double>;

class PowerDef {
  final PowerId id;
  final HelmetId helmet;
  final String _name;
  final String _short;
  String get name => t(_name);

  /// Nome curto, para o atalho no rodapé.
  String get short => t(_short);
  final bool active;
  final PowerKey? key;

  /// Poder inicial da classe: já começa no nível 1 sem gastar ponto.
  final bool base;
  final int unlockLevel;
  final int maxLevel;
  final int color;
  final Stats Function(int level) stats;
  final String Function(Stats s) describe;

  const PowerDef({
    required this.id,
    required this.helmet,
    required String name,
    required String short,
    required this.active,
    this.key,
    this.base = false,
    required this.unlockLevel,
    this.maxLevel = maxPowerLevel,
    required this.color,
    required this.stats,
    required this.describe,
  }) : _name = name,
       _short = short;
}

/// Todo poder vai do nível 1 ao 100.
const int maxPowerLevel = 100;

/// Pontos para subir o poder ao nível dado: 1 ponto do 1 ao 5 e +3 a cada 5 níveis.
int powerLevelCost(int level) => 1 + 3 * ((level - 1) ~/ 5);

/// Pontos gastos para levar o poder do nível [from] até o [to].
int powerPointsBetween(int from, int to) {
  var sum = 0;
  for (var l = from + 1; l <= to; l++) {
    sum += powerLevelCost(l);
  }
  return sum;
}

// os números crescem rápido nos primeiros níveis e vão desacelerando até o 100
double _curve(int l) => math.log(math.max(1, l)) / math.log(maxPowerLevel);
double _lv(int l, double a, double b) => a + (b - a) * _curve(l);
double _r(double v) => jsRound(v).toDouble();

String _pct(double v) => '${jsRound(v * 100)}%';
String _sec(double ms) {
  final t = (ms / 1000).toStringAsFixed(1).replaceAll('.0', '');
  return '${t.replaceAll('.', ',')}s';
}

String _n(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(0);

PowerDef _p(
  PowerId id,
  HelmetId h,
  String name,
  String short,
  PowerKey? key,
  int unlock,
  int color,
  Stats Function(int) stats,
  String Function(Stats s) describe, {
  bool base = false,
}) => PowerDef(
  id: id,
  helmet: h,
  name: name,
  short: short,
  active: key != null,
  key: key,
  base: base,
  unlockLevel: unlock,
  color: color,
  stats: stats,
  describe: describe,
);

final Map<PowerId, PowerDef> powers = {
  // ---------- Guerreiro ----------
  PowerId.investida: _p(
    PowerId.investida,
    HelmetId.guerreiro,
    'Investida',
    'Investida',
    PowerKey.K,
    1,
    0xbfe3ff,
    (l) => {'mult': _lv(l, 1.8, 6), 'duration': _lv(l, 280, 520), 'cooldown': _lv(l, 3500, 1400), 'mp': _lv(l, 16, 60)},
    (s) => t('Avança com a espada à frente, causando {a} do ataque em quem atravessar. Recarga {b}.', {
      'a': _pct(s['mult']!),
      'b': _sec(s['cooldown']!),
    }),
    base: true,
  ),
  PowerId.giro: _p(
    PowerId.giro,
    HelmetId.guerreiro,
    'Giro de Aço',
    'Giro',
    PowerKey.R,
    3,
    0xd9e2ee,
    (l) => {
      'mult': _lv(l, 1.2, 2.6),
      'hits': _r(_lv(l, 2, 7)),
      'radius': _lv(l, 82, 140),
      'cooldown': _lv(l, 6000, 2500),
      'mp': _lv(l, 22, 80),
    },
    (s) => t('Gira a espada {a} vezes ao redor do corpo; cada volta causa {b} do ataque. Recarga {c}.', {
      'a': _n(s['hits']!),
      'b': _pct(s['mult']!),
      'c': _sec(s['cooldown']!),
    }),
  ),
  PowerId.grito: _p(
    PowerId.grito,
    HelmetId.guerreiro,
    'Grito de Guerra',
    'Grito',
    PowerKey.F,
    6,
    0xff7a5a,
    (l) => {
      'bonus': _lv(l, 0.25, 1),
      'reduce': _lv(l, 0.15, 0.45),
      'duration': _lv(l, 6000, 15000),
      'cooldown': _lv(l, 20000, 12000),
      'mp': _lv(l, 32, 110),
    },
    (s) => t('Por {a}: +{b} de dano e −{c} de dano recebido. Recarga {d}.', {
      'a': _sec(s['duration']!),
      'b': _pct(s['bonus']!),
      'c': _pct(s['reduce']!),
      'd': _sec(s['cooldown']!),
    }),
  ),
  PowerId.pele_ferro: _p(
    PowerId.pele_ferro,
    HelmetId.guerreiro,
    'Pele de Ferro',
    'Pele',
    null,
    2,
    0x9aa0aa,
    (l) => {'reduce': _lv(l, 0.04, 0.35)},
    (s) => t('Recebe {a} menos dano enquanto usa o Elmo de Ferro.', {'a': _pct(s['reduce']!)}),
  ),
  PowerId.vampirismo: _p(
    PowerId.vampirismo,
    HelmetId.guerreiro,
    'Sede de Batalha',
    'Sede',
    null,
    8,
    0xd94a3a,
    (l) => {'steal': _lv(l, 0.01, 0.06)},
    (s) => t('Recupera vida igual a {a}% do dano causado, até {b} da vida máxima por segundo.', {
      'a': (s['steal']! * 100).toStringAsFixed(1).replaceAll('.', ','),
      'b': _pct(lifeStealCap),
    }),
  ),

  // ---------- Arqueiro ----------
  PowerId.tripla: _p(
    PowerId.tripla,
    HelmetId.arqueiro,
    'Leque de Flechas',
    'Leque',
    PowerKey.K,
    1,
    0xf2e6a0,
    (l) => {'arrows': _r(_lv(l, 3, 9)), 'mult': _lv(l, 1.25, 2.4), 'cooldown': _lv(l, 3000, 1300), 'mp': _lv(l, 20, 70)},
    (s) => t('Salta para trás disparando {a} flechas em leque, cada uma com {b} do ataque. Recarga {c}.', {
      'a': _n(s['arrows']!),
      'b': _pct(s['mult']!),
      'c': _sec(s['cooldown']!),
    }),
    base: true,
  ),
  PowerId.perfurante: _p(
    PowerId.perfurante,
    HelmetId.arqueiro,
    'Flecha Perfurante',
    'Perfurante',
    PowerKey.R,
    3,
    0xffcf5a,
    (l) => {'mult': _lv(l, 1.6, 6), 'pierce': _r(_lv(l, 2, 12)), 'cooldown': _lv(l, 4000, 1600), 'mp': _lv(l, 16, 60)},
    (s) => t('Flecha rápida e reta que atravessa até {a} inimigos, com {b} do ataque. Recarga {c}.', {
      'a': _n(s['pierce']!),
      'b': _pct(s['mult']!),
      'c': _sec(s['cooldown']!),
    }),
  ),
  PowerId.chuva: _p(
    PowerId.chuva,
    HelmetId.arqueiro,
    'Chuva de Flechas',
    'Chuva',
    PowerKey.F,
    6,
    0xa8743f,
    (l) => {
      'arrows': _r(_lv(l, 7, 24)),
      'mult': _lv(l, 0.9, 2.2),
      'radius': _lv(l, 110, 200),
      'cooldown': _lv(l, 12000, 5000),
      'mp': _lv(l, 35, 120),
    },
    (s) => t('{a} flechas caem do céu no ponto mirado, cada uma com {b} do ataque. Recarga {c}.', {
      'a': _n(s['arrows']!),
      'b': _pct(s['mult']!),
      'c': _sec(s['cooldown']!),
    }),
  ),
  PowerId.olho_aguia: _p(
    PowerId.olho_aguia,
    HelmetId.arqueiro,
    'Olho de Águia',
    'Olho',
    null,
    2,
    0x4f9d4a,
    (l) => {'crit': _lv(l, 0.05, 0.4)},
    (s) => t('+{a} de chance de crítico enquanto usa o Capuz da Floresta.', {'a': _pct(s['crit']!)}),
  ),
  PowerId.pes_leves: _p(
    PowerId.pes_leves,
    HelmetId.arqueiro,
    'Pés Leves',
    'Pés Leves',
    null,
    5,
    0x9fe0ff,
    (l) => {'speed': _lv(l, 0.04, 0.3), 'dash': _lv(l, 0.08, 0.5)},
    (s) => t('+{a} de velocidade e esquiva {b} mais rápida de recarregar.', {'a': _pct(s['speed']!), 'b': _pct(s['dash']!)}),
  ),

  // ---------- Mago ----------
  PowerId.nova: _p(
    PowerId.nova,
    HelmetId.mago,
    'Nova Arcana',
    'Nova',
    PowerKey.K,
    1,
    0xb08cff,
    (l) => {'mult': _lv(l, 2.2, 7), 'radius': _lv(l, 140, 260), 'cooldown': _lv(l, 5000, 2200), 'mp': _lv(l, 40, 140)},
    (s) => t('Explosão ao redor do mago com {a}px de raio e {b} do ataque. Recarga {c}.', {
      'a': jsRound(s['radius']!),
      'b': _pct(s['mult']!),
      'c': _sec(s['cooldown']!),
    }),
    base: true,
  ),
  PowerId.gelo: _p(
    PowerId.gelo,
    HelmetId.mago,
    'Lança de Gelo',
    'Gelo',
    PowerKey.R,
    3,
    0x8ad8ff,
    (l) => {
      'mult': _lv(l, 2, 7),
      'slow': _lv(l, 2000, 5000),
      'radius': _lv(l, 80, 180),
      'splash': _lv(l, 0.5, 0.8),
      'cooldown': _lv(l, 3500, 1500),
      'mp': _lv(l, 20, 70),
    },
    (s) => t(
      'Lança de gelo com {a} do ataque que estilhaça ao bater: monstros num raio de {d}px levam {e} do dano e ficam 60% mais lentos por {b}. Recarga {c}.',
      {'a': _pct(s['mult']!), 'b': _sec(s['slow']!), 'c': _sec(s['cooldown']!), 'd': jsRound(s['radius']!), 'e': _pct(s['splash']!)},
    ),
  ),
  PowerId.meteoro: _p(
    PowerId.meteoro,
    HelmetId.mago,
    'Meteoro',
    'Meteoro',
    PowerKey.F,
    6,
    0xff7a1a,
    (l) => {'mult': _lv(l, 3, 10), 'radius': _lv(l, 90, 200), 'cooldown': _lv(l, 14000, 6000), 'mp': _lv(l, 48, 160)},
    (s) => t('Um meteoro cai no ponto mirado: {a} do ataque num raio de {b}px. Recarga {c}.', {
      'a': _pct(s['mult']!),
      'b': jsRound(s['radius']!),
      'c': _sec(s['cooldown']!),
    }),
  ),
  PowerId.mente_clara: _p(
    PowerId.mente_clara,
    HelmetId.mago,
    'Mente Clara',
    'Mente',
    null,
    2,
    0x3f7fe0,
    (l) => {'regen': _lv(l, 0.15, 1.5), 'cost': _lv(l, 0.04, 0.35)},
    (s) => t('+{a} de regeneração de mana e poderes custam {b} menos.', {'a': _pct(s['regen']!), 'b': _pct(s['cost']!)}),
  ),
  PowerId.chama_viva: _p(
    PowerId.chama_viva,
    HelmetId.mago,
    'Chama Viva',
    'Chama',
    null,
    5,
    0xffb03a,
    (l) => {'splash': _lv(l, 10, 120), 'bonus': _lv(l, 0.06, 0.8)},
    (s) => t('Bola de fogo com +{a}px de explosão e +{b} de dano.', {'a': jsRound(s['splash']!), 'b': _pct(s['bonus']!)}),
  ),
};

/// Poderes de uma classe, na ordem: ativos (K, R, F) e depois passivos.
List<PowerDef> powersOf(HelmetId helmet) {
  int order(PowerDef p) => p.key?.index ?? 9;
  final list = powers.values.where((p) => p.helmet == helmet).toList();
  list.sort((a, b) {
    final c = order(a).compareTo(order(b));
    return c != 0 ? c : a.unlockLevel.compareTo(b.unlockLevel);
  });
  return list;
}

PowerDef activePower(HelmetId helmet, PowerKey key) => powersOf(helmet).firstWhere((p) => p.key == key);
