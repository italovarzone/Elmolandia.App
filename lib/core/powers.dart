import 'dart:math' as math;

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

typedef Stats = Map<String, double>;

class PowerDef {
  final PowerId id;
  final HelmetId helmet;
  final String name;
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
    required this.name,
    required this.active,
    this.key,
    this.base = false,
    required this.unlockLevel,
    this.maxLevel = maxPowerLevel,
    required this.color,
    required this.stats,
    required this.describe,
  });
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

final Map<PowerId, PowerDef> powers = {
  // ---------- Guerreiro ----------
  PowerId.investida: PowerDef(
    id: PowerId.investida,
    helmet: HelmetId.guerreiro,
    name: 'Investida',
    active: true,
    key: PowerKey.K,
    base: true,
    unlockLevel: 1,
    color: 0xbfe3ff,
    stats: (l) => {'mult': _lv(l, 1.8, 6), 'duration': _lv(l, 280, 520), 'cooldown': _lv(l, 3500, 1400), 'mp': _lv(l, 16, 60)},
    describe: (s) => 'Avança com a espada à frente, causando ${_pct(s['mult']!)} do ataque em quem atravessar. Recarga ${_sec(s['cooldown']!)}.',
  ),
  PowerId.giro: PowerDef(
    id: PowerId.giro,
    helmet: HelmetId.guerreiro,
    name: 'Giro de Aço',
    active: true,
    key: PowerKey.R,
    unlockLevel: 3,
    color: 0xd9e2ee,
    stats: (l) => {'mult': _lv(l, 1.2, 4), 'hits': _r(_lv(l, 2, 7)), 'radius': _lv(l, 82, 140), 'cooldown': _lv(l, 6000, 2500), 'mp': _lv(l, 22, 80)},
    describe: (s) => 'Gira a espada ${_n(s['hits']!)} vezes ao redor do corpo; cada volta causa ${_pct(s['mult']!)} do ataque. Recarga ${_sec(s['cooldown']!)}.',
  ),
  PowerId.grito: PowerDef(
    id: PowerId.grito,
    helmet: HelmetId.guerreiro,
    name: 'Grito de Guerra',
    active: true,
    key: PowerKey.F,
    unlockLevel: 6,
    color: 0xff7a5a,
    stats: (l) => {'bonus': _lv(l, 0.25, 1), 'reduce': _lv(l, 0.15, 0.45), 'duration': _lv(l, 6000, 15000), 'cooldown': _lv(l, 20000, 12000), 'mp': _lv(l, 32, 110)},
    describe: (s) => 'Por ${_sec(s['duration']!)}: +${_pct(s['bonus']!)} de dano e −${_pct(s['reduce']!)} de dano recebido. Recarga ${_sec(s['cooldown']!)}.',
  ),
  PowerId.pele_ferro: PowerDef(
    id: PowerId.pele_ferro,
    helmet: HelmetId.guerreiro,
    name: 'Pele de Ferro',
    active: false,
    unlockLevel: 2,
    color: 0x9aa0aa,
    stats: (l) => {'reduce': _lv(l, 0.04, 0.35)},
    describe: (s) => 'Recebe ${_pct(s['reduce']!)} menos dano enquanto usa o Elmo de Ferro.',
  ),
  PowerId.vampirismo: PowerDef(
    id: PowerId.vampirismo,
    helmet: HelmetId.guerreiro,
    name: 'Sede de Batalha',
    active: false,
    unlockLevel: 8,
    color: 0xd94a3a,
    stats: (l) => {'steal': _lv(l, 0.03, 0.2)},
    describe: (s) => 'Recupera vida igual a ${_pct(s['steal']!)} do dano causado.',
  ),

  // ---------- Arqueiro ----------
  PowerId.tripla: PowerDef(
    id: PowerId.tripla,
    helmet: HelmetId.arqueiro,
    name: 'Chuva Tripla',
    active: true,
    key: PowerKey.K,
    base: true,
    unlockLevel: 1,
    color: 0xf2e6a0,
    stats: (l) => {'arrows': _r(_lv(l, 3, 9)), 'mult': _lv(l, 1.25, 4), 'cooldown': _lv(l, 3000, 1300), 'mp': _lv(l, 20, 70)},
    describe: (s) =>
        'Salta para trás disparando ${_n(s['arrows']!)} flechas em leque, cada uma com ${_pct(s['mult']!)} do ataque. Recarga ${_sec(s['cooldown']!)}.',
  ),
  PowerId.perfurante: PowerDef(
    id: PowerId.perfurante,
    helmet: HelmetId.arqueiro,
    name: 'Flecha Perfurante',
    active: true,
    key: PowerKey.R,
    unlockLevel: 3,
    color: 0xffcf5a,
    stats: (l) => {'mult': _lv(l, 1.6, 6), 'pierce': _r(_lv(l, 2, 12)), 'cooldown': _lv(l, 4000, 1600), 'mp': _lv(l, 16, 60)},
    describe: (s) =>
        'Flecha rápida e reta que atravessa até ${_n(s['pierce']!)} inimigos, com ${_pct(s['mult']!)} do ataque. Recarga ${_sec(s['cooldown']!)}.',
  ),
  PowerId.chuva: PowerDef(
    id: PowerId.chuva,
    helmet: HelmetId.arqueiro,
    name: 'Chuva de Flechas',
    active: true,
    key: PowerKey.F,
    unlockLevel: 6,
    color: 0xa8743f,
    stats: (l) => {'arrows': _r(_lv(l, 7, 24)), 'mult': _lv(l, 0.9, 3.5), 'radius': _lv(l, 110, 200), 'cooldown': _lv(l, 12000, 5000), 'mp': _lv(l, 35, 120)},
    describe: (s) => '${_n(s['arrows']!)} flechas caem do céu no ponto mirado, cada uma com ${_pct(s['mult']!)} do ataque. Recarga ${_sec(s['cooldown']!)}.',
  ),
  PowerId.olho_aguia: PowerDef(
    id: PowerId.olho_aguia,
    helmet: HelmetId.arqueiro,
    name: 'Olho de Águia',
    active: false,
    unlockLevel: 2,
    color: 0x4f9d4a,
    stats: (l) => {'crit': _lv(l, 0.05, 0.4)},
    describe: (s) => '+${_pct(s['crit']!)} de chance de crítico enquanto usa o Capuz da Floresta.',
  ),
  PowerId.pes_leves: PowerDef(
    id: PowerId.pes_leves,
    helmet: HelmetId.arqueiro,
    name: 'Pés Leves',
    active: false,
    unlockLevel: 5,
    color: 0x9fe0ff,
    stats: (l) => {'speed': _lv(l, 0.04, 0.3), 'dash': _lv(l, 0.08, 0.5)},
    describe: (s) => '+${_pct(s['speed']!)} de velocidade e esquiva ${_pct(s['dash']!)} mais rápida de recarregar.',
  ),

  // ---------- Mago ----------
  PowerId.nova: PowerDef(
    id: PowerId.nova,
    helmet: HelmetId.mago,
    name: 'Nova Arcana',
    active: true,
    key: PowerKey.K,
    base: true,
    unlockLevel: 1,
    color: 0xb08cff,
    stats: (l) => {'mult': _lv(l, 2.2, 7), 'radius': _lv(l, 140, 260), 'cooldown': _lv(l, 5000, 2200), 'mp': _lv(l, 40, 140)},
    describe: (s) => 'Explosão ao redor do mago com ${jsRound(s['radius']!)}px de raio e ${_pct(s['mult']!)} do ataque. Recarga ${_sec(s['cooldown']!)}.',
  ),
  PowerId.gelo: PowerDef(
    id: PowerId.gelo,
    helmet: HelmetId.mago,
    name: 'Lança de Gelo',
    active: true,
    key: PowerKey.R,
    unlockLevel: 3,
    color: 0x8ad8ff,
    stats: (l) => {'mult': _lv(l, 1.2, 4.5), 'slow': _lv(l, 1500, 4000), 'cooldown': _lv(l, 3500, 1500), 'mp': _lv(l, 20, 70)},
    describe: (s) =>
        'Projétil de gelo com ${_pct(s['mult']!)} do ataque que deixa o alvo 60% mais lento por ${_sec(s['slow']!)}. Recarga ${_sec(s['cooldown']!)}.',
  ),
  PowerId.meteoro: PowerDef(
    id: PowerId.meteoro,
    helmet: HelmetId.mago,
    name: 'Meteoro',
    active: true,
    key: PowerKey.F,
    unlockLevel: 6,
    color: 0xff7a1a,
    stats: (l) => {'mult': _lv(l, 3, 10), 'radius': _lv(l, 90, 200), 'cooldown': _lv(l, 14000, 6000), 'mp': _lv(l, 48, 160)},
    describe: (s) => 'Um meteoro cai no ponto mirado: ${_pct(s['mult']!)} do ataque num raio de ${jsRound(s['radius']!)}px. Recarga ${_sec(s['cooldown']!)}.',
  ),
  PowerId.mente_clara: PowerDef(
    id: PowerId.mente_clara,
    helmet: HelmetId.mago,
    name: 'Mente Clara',
    active: false,
    unlockLevel: 2,
    color: 0x3f7fe0,
    stats: (l) => {'regen': _lv(l, 0.15, 1.5), 'cost': _lv(l, 0.04, 0.35)},
    describe: (s) => '+${_pct(s['regen']!)} de regeneração de mana e poderes custam ${_pct(s['cost']!)} menos.',
  ),
  PowerId.chama_viva: PowerDef(
    id: PowerId.chama_viva,
    helmet: HelmetId.mago,
    name: 'Chama Viva',
    active: false,
    unlockLevel: 5,
    color: 0xffb03a,
    stats: (l) => {'splash': _lv(l, 10, 120), 'bonus': _lv(l, 0.06, 0.8)},
    describe: (s) => 'Bola de fogo com +${jsRound(s['splash']!)}px de explosão e +${_pct(s['bonus']!)} de dano.',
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
