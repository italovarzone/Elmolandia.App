import 'dart:convert';
import 'dart:io';

import 'package:elmolandia/core/config.dart';
import 'package:elmolandia/core/gear.dart';
import 'package:elmolandia/core/phases.dart';
import 'package:elmolandia/core/items.dart';
import 'package:elmolandia/core/powers.dart';
import 'package:elmolandia/core/quests.dart';
import 'package:elmolandia/core/rng.dart';
import 'package:flutter_test/flutter_test.dart';

/// Os dados de referência (test/golden.json) foram gerados pela versão web (TypeScript).
/// As fases precisam ser idênticas para que jogadores do celular e do navegador
/// vejam o mesmo mapa no multijogador.
void main() {
  final golden = jsonDecode(File('test/golden.json').readAsStringSync());

  test('gerador com semente igual ao Phaser', () {
    final r = SeededRandom(['elmos']);
    final got = [r.frac(), r.frac(), r.between(0, 10), r.between(3, 7), r.frac()];
    final want = golden['rng'] as List;
    for (var i = 0; i < want.length; i++) {
      expect((got[i]).toDouble(), closeTo((want[i] as num).toDouble(), 1e-12));
    }
  });

  test('monstros iguais', () {
    final want = golden['monsters'];
    expect(monsters.keys.toSet(), want.keys.toSet());
    for (final e in want.entries) {
      final m = monsters[e.key]!;
      final w = e.value;
      expect(m.name, w['name'], reason: e.key);
      expect(m.level, w['level'], reason: e.key);
      expect(m.hp, w['hp'], reason: e.key);
      expect(m.damage, w['damage'], reason: e.key);
      expect(m.xp, w['xp'], reason: e.key);
      expect(m.color, w['color'], reason: e.key);
      expect(m.gold, w['gold'], reason: e.key);
      expect(m.speed, closeTo((w['speed'] as num).toDouble(), 1e-9), reason: e.key);
      expect(m.scale, closeTo((w['scale'] as num).toDouble(), 1e-9), reason: e.key);
    }
  });

  test('mapas das 126 áreas, tutorial e mercadão iguais', () {
    final zones = golden['zones'];
    for (final e in zones.entries) {
      final z = getZone(e.key);
      final w = e.value;
      expect(z.name, w['name']);
      expect(z.safeUntil, w['safeUntil']);
      final plats = (w['platforms'] as List).cast<Map<String, dynamic>>();
      expect(z.platforms.length, plats.length, reason: e.key);
      for (var i = 0; i < plats.length; i++) {
        final p = z.platforms[i];
        final q = plats[i];
        expect([p.x, p.y, p.w, p.oneWay, p.kind.name], [q['x'], q['y'], q['w'], q['oneWay'] ?? false, q['kind'] ?? 'ground'], reason: '${e.key} plat $i');
      }
      final spawns = (w['spawns'] as List).cast<Map<String, dynamic>>();
      expect(z.spawns.length, spawns.length, reason: e.key);
      for (var i = 0; i < spawns.length; i++) {
        final s = z.spawns[i];
        final q = spawns[i];
        expect([s.monster, s.x, s.y, s.range], [q['monster'], q['x'], q['y'], q['range']], reason: '${e.key} spawn $i');
      }
      final portals = (w['portals'] as List).cast<Map<String, dynamic>>();
      expect(z.portals.length, portals.length, reason: e.key);
      final builds = (w['buildings'] as List).cast<Map<String, dynamic>>();
      expect(z.buildings.length, builds.length, reason: e.key);
      for (var i = 0; i < builds.length; i++) {
        final b = z.buildings[i];
        final q = builds[i];
        expect([b.kind.name, b.x, b.npc?.name, b.sign], [q['kind'], q['x'], q['npc'], q['sign']], reason: '${e.key} building $i');
      }
      final signs = (w['signs'] as List).cast<Map<String, dynamic>>();
      expect(z.signs.map((s) => [s.x, s.text]).toList(), signs.map((s) => [s['x'], s['text']]).toList(), reason: e.key);
      for (var i = 0; i < portals.length; i++) {
        expect([z.portals[i].index, z.portals[i].x, z.portals[i].y], [portals[i]['index'], portals[i]['x'], portals[i]['y']]);
      }
    }
  });

  test('poderes iguais', () {
    final want = golden['powers'];
    for (final e in want.entries) {
      final def = powers[powerFromName(e.key)!]!;
      final levels = [1, 7, 50, 100];
      final list = (e.value as List).cast<Map<String, dynamic>>();
      for (var i = 0; i < levels.length; i++) {
        final got = def.stats(levels[i]);
        for (final s in list[i].entries) {
          expect(got[s.key], closeTo((s.value as num).toDouble(), 1e-9), reason: '${e.key} ${s.key} L${levels[i]}');
        }
      }
    }
  });

  test('equipamentos iguais', () {
    final want = golden['gear'];
    expect(gear.length, want.length);
    for (final e in want.entries) {
      final g = gear[e.key]!;
      final w = e.value;
      expect(g.price, w['price'], reason: e.key);
      expect(g.phase, w['phase'], reason: e.key);
      final s = w['stats'];
      expect(g.stats.atk, closeTo((s['atk'] as num).toDouble(), 1e-9));
      expect(g.stats.hp, closeTo((s['hp'] as num).toDouble(), 1e-9));
      expect(g.stats.def, closeTo((s['def'] as num).toDouble(), 1e-9));
    }
  });

  test('missões iguais', () {
    final want = golden['quests'] as Map<String, dynamic>;
    expect(want.length, greaterThan(50));
    for (final e in want.entries) {
      final q = questById(e.key);
      expect(q, isNotNull, reason: e.key);
      final w = e.value;
      expect([q!.title, q.text, q.goal, q.monsters, q.item, q.source], [w['title'], w['text'], w['goal'], w['monsters'], w['item'], w['source']], reason: e.key);
      expect([q.reward.gold, q.reward.xp], [w['reward']['gold'], w['reward']['xp']], reason: e.key);
      expect(q.reward.items.map((i) => [i.id, i.qty]).toList(), (w['reward']['items'] as List).map((i) => [i['id'], i['qty']]).toList(), reason: e.key);
    }
  });

  test('preços dos itens iguais', () {
    final want = golden['sells'] as Map<String, dynamic>;
    for (final e in want.entries) {
      expect([items[e.key]!.price, items[e.key]!.sell], e.value, reason: e.key);
    }
  });

  test('xp por nível', () {
    expect(xpToNext(1), 25);
    expect(xpToNext(10), (25 * 35.48133892335755).floor());
  });

  test('gerador do cenário', () {
    final r = sceneryRng('camadas-floresta');
    const want = [0.3306327140890062, 0.6515278844162822, 0.970100705511868, 0.1265960498712957];
    for (final w in want) {
      expect(r(), closeTo(w, 1e-15));
    }
  });
}
