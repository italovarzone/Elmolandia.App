import 'dart:math' as math;

import '../i18n/i18n.dart';
import 'config.dart';
import 'items.dart';
import 'phases.dart';

// Missões sem fim: enquanto o jogador fica num lugar, o gerador oferece missões novas e variadas.
// O id guarda o lugar, o tipo e a semente (`g<lugar>_<tipo>_<semente>`), e a mesma semente sempre
// monta a mesma missão: o save só precisa guardar os ids.

enum QuestKind { caca, dupla, limpeza, coleta, chefe, ouro, intacto, jornada }

class QuestReward {
  final int gold;
  final int xp;
  final List<Slot> items;
  const QuestReward(this.gold, this.xp, this.items);
}

class QuestDef {
  final String id;
  final int phase;
  final QuestKind kind;
  final String title;
  final String text;

  /// Quantos monstros, itens ou moedas.
  final int goal;

  /// Monstros que contam (vazio: qualquer um do lugar, ou a missão não é de abate).
  final List<String> monsters;

  /// Coleta: o item entregue (sai da mochila ao concluir).
  final String? item;

  /// Coleta: quem solta o item.
  final String? source;
  final QuestReward reward;
  const QuestDef(this.id, this.phase, this.kind, this.title, this.text, this.goal, this.monsters, this.item, this.source, this.reward);
}

const int maxActiveQuests = 3;

/// Ofertas esperando resposta; chegando mais, a mais antiga sai.
const int maxQuestOffers = 5;

/// Tempo no lugar até a primeira oferta e entre as seguintes.
const int questFirstOfferMs = 20000;
const int questOfferMs = 120000;

const int _maxSeed = 9999999;

List<MonsterDef> _speciesOf(int phase) => phaseMonsters[phase - 1].map((id) => monsters[id]!).where((m) => !m.boss).toList();

/// Tipos que fazem sentido neste lugar (e neste trecho, para a jornada não pedir onde já se está).
List<QuestKind> _kindsFor(int phase, int area) {
  final kinds = [QuestKind.caca, QuestKind.limpeza, QuestKind.coleta, QuestKind.ouro, QuestKind.intacto];
  if (_speciesOf(phase).length > 1) kinds.add(QuestKind.dupla);
  if (bossPhases.contains(phase)) kinds.add(QuestKind.chefe);
  if (area < areasPerPhase) kinds.add(QuestKind.jornada);
  return kinds;
}

QuestDef _build(String id, int phase, QuestKind kind, int seed) {
  var s = seed;
  int roll(int n) {
    s = (s * 1664525 + 1013904223) & 0xffffffff;
    return (s >> 8) % n;
  }

  int between(int lo, int hi) => lo + roll(hi - lo + 1);
  T pick<T>(List<T> list) => list[roll(list.length)];

  final place = phaseName(phase);
  final species = _speciesOf(phase);
  final level = species[0].level;
  final avgXp = species.fold<double>(0, (sum, m) => sum + m.xp) / species.length;
  final scale = phase ~/ 3;

  var title = '';
  var text = '';
  var goal = 1;
  var mons = <String>[];
  String? item;
  String? source;
  // quantos abates comuns a missão vale, para a recompensa acompanhar o esforço
  num effort = 10;
  var goldShare = 1.0;

  switch (kind) {
    case QuestKind.caca:
      final m = pick(species);
      goal = between(6, 14) + scale;
      mons = [m.id];
      title = pick([
        t('Caçada: {name}', {'name': m.name}),
        t('Recompensa por {name}', {'name': m.name}),
        t('Fora daqui, {name}!', {'name': m.name}),
      ]);
      text = pick([
        t('Monstros do tipo {name} estão atacando quem passa por {place}. Derrote {n} deles.', {'name': m.name, 'place': place, 'n': goal}),
        t('Um viajante pagou para tirar {name} do caminho. Derrote {n}.', {'name': m.name, 'n': goal}),
      ]);
      effort = goal;
    case QuestKind.dupla:
      final a = pick(species);
      final b = pick(species.where((m) => m != a).toList());
      goal = between(10, 18) + scale;
      mons = [a.id, b.id];
      title = t('Praga dupla');
      text = t('{a} e {b} estão tomando conta de {place}. Derrote {n} deles, de qualquer um dos dois.', {
        'a': a.name,
        'b': b.name,
        'place': place,
        'n': goal,
      });
      effort = goal;
    case QuestKind.limpeza:
      goal = between(15, 30) + scale;
      title = pick([
        t('Limpeza de {place}', {'place': place}),
        t('Estrada segura'),
        t('Batida da guarda'),
      ]);
      text = t('Mostre que {place} é seguro: derrote {n} monstros quaisquer daqui.', {'place': place, 'n': goal});
      effort = goal;
    case QuestKind.coleta:
      final m = pick(species);
      item = archetypes[m.archetype]!.drop;
      source = m.id;
      goal = between(2, 4) + phase ~/ 6;
      title = pick([t('Encomenda da vila'), t('Pedido do mercador'), t('Material para a guarda')]);
      text = t('Precisam de {n} × {item}. Esse material cai de {name} em {place}.', {
        'n': goal,
        'item': items[item]!.name,
        'name': m.name,
        'place': place,
      });
      // o material é raro: em média um a cada 7 monstros
      effort = goal * 4;
    case QuestKind.chefe:
      final boss = monsters['chefe_$phase']!;
      mons = [boss.id];
      title = t('Derrube {name}', {'name': boss.name});
      text = t('{name} domina o fim de {place}. Derrote-o (ajudar outro jogador também vale).', {'name': boss.name, 'place': place});
      effort = 40;
    case QuestKind.ouro:
      final avgGold = species.fold<double>(0, (sum, m) => sum + (m.gold[0] + m.gold[1]) / 2) / species.length;
      effort = between(10, 20);
      goal = math.max(10, jsRound(avgGold * effort));
      title = pick([t('Bolsos cheios'), t('Tesouro da estrada')]);
      text = t('Recolha {n} moedas dos monstros que caírem. A bolsa é sua, e a guarda ainda paga um extra.', {'n': goal});
      goldShare = 0.5;
    case QuestKind.intacto:
      goal = between(3, 6);
      title = pick([t('Sem um arranhão'), t('Mão firme')]);
      text = t('Derrote {n} monstros de {place} seguidos sem levar nenhum golpe. Apanhou, a contagem zera.', {'n': goal, 'place': place});
      effort = goal * 3;
    case QuestKind.jornada:
      title = pick([t('Mensageiro'), t('Patrulha até o fim')]);
      text = t('Leve um recado até o portal do fim de {place}. Basta chegar ao último trecho do caminho.', {'place': place});
      effort = 8;
  }

  final potion = phase >= 10 ? 'pocao_grande' : 'pocao_vida';
  final List<Slot> rewardItems;
  if (kind == QuestKind.chefe) {
    rewardItems = [Slot('pocao_grande', 3)];
  } else if (roll(2) != 0) {
    final id = roll(2) != 0 ? potion : 'pocao_mana';
    rewardItems = [Slot(id, between(1, 2))];
  } else {
    rewardItems = [];
  }
  return QuestDef(
    id,
    phase,
    kind,
    title,
    text,
    goal,
    mons,
    item,
    source,
    QuestReward(jsRound(((20 + level * 9) * effort * goldShare) / 20), jsRound(avgXp * effort * 0.4), rewardItems),
  );
}

final Map<String, QuestDef> _cache = {};
String _cacheLang = '';
final RegExp _idRe = RegExp(r'^g(\d{1,2})_([a-z]+)_(\d{1,7})$');

/// Monta a missão a partir do id; null se o id não vale (inclusive as antigas, de lista fixa).
QuestDef? questById(String id) {
  // os textos dependem do idioma: troca de idioma refaz o cache
  if (_cacheLang != lang.name) {
    _cache.clear();
    _cacheLang = lang.name;
  }
  final hit = _cache[id];
  if (hit != null) return hit;
  final m = _idRe.firstMatch(id);
  if (m == null) return null;
  final phase = int.parse(m.group(1)!);
  final kind = QuestKind.values.where((k) => k.name == m.group(2)).firstOrNull;
  if (phase < 1 || phase > phaseCount || kind == null) return null;
  if (kind == QuestKind.dupla && _speciesOf(phase).length < 2) return null;
  if (kind == QuestKind.chefe && !bossPhases.contains(phase)) return null;
  final q = _build(id, phase, kind, int.parse(m.group(3)!));
  _cache[id] = q;
  return q;
}

final math.Random _rng = math.Random();

/// Gera uma missão para o lugar, evitando repetir os tipos em [avoid] enquanto houver outros.
QuestDef rollQuest(int phase, int area, [List<QuestKind> avoid = const []]) {
  final kinds = _kindsFor(phase, area);
  final fresh = kinds.where((k) => !avoid.contains(k)).toList();
  final from = fresh.isNotEmpty ? fresh : kinds;
  final kind = from[_rng.nextInt(from.length)];
  return questById('g${phase}_${kind.name}_${_rng.nextInt(_maxSeed)}')!;
}

/// Este monstro conta para a missão?
bool questCounts(QuestDef q, String monsterId) {
  if (q.kind == QuestKind.coleta || q.kind == QuestKind.ouro || q.kind == QuestKind.jornada) return false;
  if (q.monsters.isNotEmpty) return q.monsters.contains(monsterId);
  final m = monsters[monsterId];
  return m != null && m.phase == q.phase && !m.boss;
}
