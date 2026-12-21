import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../net/api.dart';
import 'appearance.dart';
import 'attributes.dart';
import 'config.dart';
import 'gear.dart';
import 'items.dart';
import 'phases.dart';
import 'powers.dart';
import 'powers.dart' as pwr;

const String _localPrefix = 'elmolandia-char-';

class HelmetProgress {
  int level;
  int xp;
  HelmetProgress(this.level, this.xp);
}

/// Save do personagem. O formato JSON é o mesmo da versão web, então o mesmo
/// personagem pode ser jogado no navegador e no celular.
class SaveData {
  int gold = 20;
  List<HelmetId> owned;
  HelmetId current;
  Map<HelmetId, HelmetProgress> progress = {for (final h in HelmetId.values) h: HelmetProgress(1, 0)};
  String zone = 'vila';
  Map<AttrId, int> attributes = {for (final a in AttrId.values) a: 0};
  Map<PowerId, int> powers = {};
  List<Slot?> inventory = List<Slot?>.filled(bagSize, null);
  List<String?> quick = ['pocao_vida', 'pocao_mana'];
  int bankGold = 0;
  List<Slot?> bankItems = List<Slot?>.filled(bankSize, null);
  Map<String, int> kills = {};
  List<String> portals = [];
  Map<HelmetId, Map<GearSlot, String>> equipment = {for (final h in HelmetId.values) h: {}};
  (int, int)? spot;
  int updatedAt = 0;

  SaveData.fresh([HelmetId helmet = HelmetId.guerreiro])
      : owned = [helmet],
        current = helmet {
    inventory[0] = Slot('pocao_vida', 3);
    inventory[1] = Slot('pocao_mana', 1);
  }

  Map<String, Object?> toJson() => {
        'gold': gold,
        'owned': owned.map((h) => h.name).toList(),
        'current': current.name,
        'progress': {for (final e in progress.entries) e.key.name: {'level': e.value.level, 'xp': e.value.xp}},
        'zone': zone,
        'attributes': {for (final e in attributes.entries) e.key.name: e.value},
        'powers': {for (final e in powers.entries) e.key.name: e.value},
        'inventory': inventory.map((s) => s?.toJson()).toList(),
        'quick': quick,
        'bank': {'gold': bankGold, 'items': bankItems.map((s) => s?.toJson()).toList()},
        'kills': kills,
        'portals': portals,
        'equipment': {
          for (final e in equipment.entries) e.key.name: {for (final s in e.value.entries) s.key.name: s.value}
        },
        if (spot != null) 'spot': {'x': spot!.$1, 'y': spot!.$2},
        'updatedAt': updatedAt,
      };

  /// Lê um save de qualquer versão, corrigindo o que estiver fora do formato.
  static SaveData normalize(Object? raw, HelmetId helmet) {
    final p = raw is Map ? raw : const {};
    final d = SaveData.fresh(helmet);
    int? asInt(Object? v) => v is int ? v : (v is num && v == v.roundToDouble() ? v.toInt() : null);

    final gold = asInt(p['gold']);
    if (gold != null && gold >= 0) d.gold = gold;
    final owned = (p['owned'] is List ? p['owned'] as List : const []).map((e) => helmetFromName(e?.toString())).whereType<HelmetId>().toSet().toList();
    if (owned.isNotEmpty) d.owned = owned;
    final current = helmetFromName(p['current']?.toString());
    if (current != null && d.owned.contains(current)) d.current = current;
    if (!d.owned.contains(d.current)) d.current = d.owned.first;

    final prog = p['progress'];
    if (prog is Map) {
      for (final h in HelmetId.values) {
        final e = prog[h.name];
        if (e is Map) {
          final level = asInt(e['level']);
          final xp = asInt(e['xp']);
          if (level != null && level >= 1 && level <= maxLevel) d.progress[h]!.level = level;
          if (xp != null && xp >= 0) d.progress[h]!.xp = xp;
        }
      }
    }
    final attrs = p['attributes'];
    if (attrs is Map) {
      for (final a in AttrId.values) {
        final v = asInt(attrs[a.name]);
        if (v != null && v >= 0) d.attributes[a] = v;
      }
    }
    final pw = p['powers'];
    if (pw is Map) {
      for (final e in pw.entries) {
        final id = powerFromName(e.key.toString());
        final v = asInt(e.value);
        if (id == null || v == null || v < 0) continue;
        final def = pwr.powers[id]!;
        final start = def.base ? 1 : 0;
        // poderes não passam do nível da classe: o excedente volta como ponto livre
        final cap = math.max(0, math.min(def.maxLevel, d.progress[def.helmet]!.level) - start);
        if (v > 0) d.powers[id] = math.min(v, cap);
      }
    }
    if (p['inventory'] is List) {
      final inv = p['inventory'] as List;
      d.inventory = List<Slot?>.generate(bagSize, (i) => i < inv.length ? Slot.fromJson(inv[i]) : null);
    } else if (p['potions'] is Map) {
      final old = p['potions'] as Map;
      d.inventory = List<Slot?>.filled(bagSize, null);
      final vida = asInt(old['vida']) ?? 0;
      final mana = asInt(old['mana']) ?? 0;
      if (vida > 0) d.inventory[0] = Slot('pocao_vida', math.min(vida, 20));
      if (mana > 0) d.inventory[1] = Slot('pocao_mana', math.min(mana, 20));
    }
    if (p['quick'] is List) {
      final q = p['quick'] as List;
      d.quick = List<String?>.generate(quickSlots, (i) {
        final v = i < q.length ? q[i] : null;
        if (v == null && i < q.length) return null;
        return v is String && items.containsKey(v) ? v : d.quick[i];
      });
    }
    final bank = p['bank'];
    if (bank is Map) {
      final g = asInt(bank['gold']);
      if (g != null && g >= 0) d.bankGold = g;
      final its = bank['items'];
      if (its is List) d.bankItems = List<Slot?>.generate(bankSize, (i) => i < its.length ? Slot.fromJson(its[i]) : null);
    }
    final eq = p['equipment'];
    if (eq is Map) {
      for (final h in HelmetId.values) {
        final m = eq[h.name];
        if (m is! Map) continue;
        for (final slot in gearSlots) {
          final id = m[slot.name];
          if (id is String && isGearId(id) && gear[id]!.helmet == h && gear[id]!.slot == slot) d.equipment[h]![slot] = id;
        }
      }
    }
    final rawZone = p['zone']?.toString();
    d.zone = normalizeZoneId(rawZone);
    final spot = p['spot'];
    if (spot is Map && d.zone == rawZone) {
      final x = spot['x'];
      final y = spot['y'];
      if (x is num && y is num && x.isFinite && y.isFinite) d.spot = (x.round(), y.round());
    }
    final kills = p['kills'];
    if (kills is Map) {
      for (final e in kills.entries) {
        final n = asInt(e.value);
        if (monsters.containsKey(e.key) && n != null && n > 0) d.kills[e.key.toString()] = n;
      }
    }
    if (p['portals'] is List) {
      d.portals = (p['portals'] as List).whereType<String>().where((s) => RegExp(r'^\d{1,2}:[0-5]$').hasMatch(s)).toSet().toList();
    }
    d.updatedAt = asInt(p['updatedAt']) ?? 0;
    return d;
  }
}

class CharacterInfo {
  final String id;
  final String name;
  final HelmetId helmet;
  final Appearance appearance;
  const CharacterInfo(this.id, this.name, this.helmet, this.appearance);
}

class GameMessage {
  final String text;
  final int color;
  GameMessage(this.text, this.color);
}

/// Estado do personagem em jogo. O save mora no servidor (ou no próprio celular,
/// no modo offline) e tem uma cópia local para não perder progresso se a conexão cair.
class GameState extends ChangeNotifier {
  SaveData data = SaveData.fresh();
  CharacterInfo character = const CharacterInfo('', '', HelmetId.guerreiro, defaultAppearance);
  double hp = 0;
  double mp = 0;
  bool online = false;
  Backend? backend;

  final _messages = StreamController<GameMessage>.broadcast();
  Stream<GameMessage> get messages => _messages.stream;
  final ValueNotifier<String> syncStatus = ValueNotifier('');

  /// Equipamento ou classe mudaram (o herói precisa ser redesenhado).
  final ValueNotifier<int> lookVersion = ValueNotifier(0);

  Timer? _syncTimer;
  Future<void> _pushing = Future.value();
  SharedPreferences? _prefs;

  /// Quando a mana foi gasta pela última vez (ms do relógio do app).
  int lastMpSpentAt = 0;

  static int nowMs() => DateTime.now().millisecondsSinceEpoch;

  void changed() => notifyListeners();

  // ---------- carregar e salvar ----------

  Future<void> loadCharacter(Backend api, String id, HelmetId? helmet) async {
    backend = api;
    _prefs ??= await SharedPreferences.getInstance();
    final full = await api.getCharacter(id);
    character = CharacterInfo(full.id, full.name, full.helmet, full.appearance);
    final remote = SaveData.normalize(full.save, full.helmet);
    final local = _readLocal(id, full.helmet);
    final useLocal = local != null && local.updatedAt > remote.updatedAt;
    data = useLocal ? local : remote;
    if (helmet != null && helmet != data.current && data.owned.contains(helmet)) {
      data.current = helmet;
      data.updatedAt = nowMs();
      unawaited(_pushRemote());
    }
    online = true;
    hp = maxHp.toDouble();
    mp = maxMp.toDouble();
    lookVersion.value++;
    if (useLocal) unawaited(_pushRemote());
    notifyListeners();
  }

  void save() {
    if (character.id.isEmpty) return;
    data.updatedAt = nowMs();
    _writeLocal();
    _syncTimer?.cancel();
    _syncTimer = Timer(const Duration(milliseconds: 1500), () => unawaited(_pushRemote()));
  }

  void _writeLocal() {
    try {
      _prefs?.setString(_localPrefix + character.id, jsonEncode(data.toJson()));
    } catch (_) {
      // armazenamento indisponível: segue só com o servidor
    }
  }

  /// Envia o save pendente agora (antes de sair).
  Future<void> flush() async {
    if (_syncTimer != null) {
      _syncTimer!.cancel();
      _syncTimer = null;
      data.updatedAt = nowMs();
      _writeLocal();
      await _pushRemote();
    }
    await _pushing;
  }

  /// Último save, para mandar junto com o fim da sessão.
  Map<String, Object?>? exitPayload() {
    if (character.id.isEmpty) return null;
    _syncTimer?.cancel();
    _syncTimer = null;
    data.updatedAt = nowMs();
    _writeLocal();
    return {'character': character.id, 'save': data.toJson()};
  }

  Future<void> _pushRemote() {
    _syncTimer = null;
    final id = character.id;
    final api = backend;
    final snapshot = jsonDecode(jsonEncode(data.toJson()));
    _pushing = _pushing.then((_) async {
      if (api == null) return;
      try {
        await api.putSave(id, snapshot);
        online = true;
      } catch (err) {
        online = false;
        if (err is ApiError && err.status == 401) return;
      }
      syncStatus.value = api.isLocal
          ? 'Modo offline: progresso salvo no celular'
          : (online ? 'Progresso salvo no servidor' : 'Sem conexão: salvo só neste celular');
    });
    return _pushing;
  }

  SaveData? _readLocal(String id, HelmetId helmet) {
    try {
      final raw = _prefs?.getString(_localPrefix + id);
      return raw != null ? SaveData.normalize(jsonDecode(raw), helmet) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> forgetLocal(String id) async {
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.remove(_localPrefix + id);
  }

  void reset() {
    _syncTimer?.cancel();
    _syncTimer = null;
    character = const CharacterInfo('', '', HelmetId.guerreiro, defaultAppearance);
    data = SaveData.fresh();
  }

  // ---------- números do herói ----------

  HelmetDef get helmet => helmets[data.current]!;
  HelmetProgress get progress => data.progress[data.current]!;
  int get level => progress.level;
  int attr(AttrId id) => data.attributes[id] ?? 0;

  int get maxHp {
    final h = helmet;
    final base = h.baseHp + h.hpPerLevel * (level - 1) + attr(AttrId.vida) * 12 + gearStats.hp;
    return jsRound(base * (fullKit > 0 ? 1 + setBonusHp : 1));
  }

  int get maxMp {
    final h = helmet;
    return jsRound(h.baseMp + h.mpPerLevel * (level - 1) + attr(AttrId.mana) * 8 + gearStats.mp);
  }

  int get attack {
    final h = helmet;
    return jsRound(h.baseAtk + h.atkPerLevel * (level - 1) + gearStats.atk);
  }

  double get damageMult => (1 + attr(AttrId.forca) * 0.04) * (fullKit > 0 ? 1 + setBonusDamage : 1);

  // ---------- equipamento ----------

  Map<GearSlot, String> get equipped => data.equipment[data.current]!;

  GearStats get gearStats {
    final total = GearStats();
    for (final id in equipped.values) {
      total.add(gear[id]!.stats);
    }
    return total;
  }

  String get gearKey => gearKeyFor(data.current);

  String gearKeyFor(HelmetId h) =>
      gearSlots.map((slot) => data.equipment[h]![slot] != null ? gear[data.equipment[h]![slot]!]!.tier.toRadixString(36) : '0').join();

  /// Kit completo: as 5 peças do mesmo kit. Retorna o nível do kit ou 0.
  int get fullKit {
    final tiers = gearSlots.map((s) => equipped[s] != null ? gear[equipped[s]!]!.tier : 0).toList();
    return tiers.every((t) => t > 0 && t == tiers[0]) ? tiers[0] : 0;
  }

  String? gearBlock(String id) {
    final g = gear[id]!;
    if (g.helmet != data.current) return 'Só para ${helmets[g.helmet]!.name}.';
    if (level < g.level) return 'Requer nível ${g.level}.';
    return null;
  }

  String equipFromBag(int index) {
    final s = data.inventory[index];
    if (s == null || !isGearId(s.id)) return 'Isso não é um equipamento.';
    final block = gearBlock(s.id);
    if (block != null) return block;
    final g = gear[s.id]!;
    final hpRatio = hp / maxHp;
    final mpRatio = mp / maxMp;
    final old = equipped[g.slot];
    equipped[g.slot] = s.id;
    data.inventory[index] = old != null ? Slot(old, 1) : null;
    hp = math.max(1, jsRound(maxHp * hpRatio)).toDouble();
    mp = math.min(maxMp.toDouble(), maxMp * mpRatio);
    save();
    lookVersion.value++;
    notifyListeners();
    return fullKit > 0 ? 'Kit completo! +10% de dano e +10% de vida.' : 'Você vestiu ${g.name}.';
  }

  String unequip(GearSlot slot) {
    final id = equipped[slot];
    if (id == null) return 'Nada vestido aí.';
    final free = data.inventory.indexOf(null);
    if (free < 0) return 'Mochila cheia.';
    final hpRatio = hp / maxHp;
    equipped.remove(slot);
    data.inventory[free] = Slot(id, 1);
    hp = math.max(1, jsRound(maxHp * hpRatio)).toDouble();
    mp = math.min(mp, maxMp.toDouble());
    save();
    lookVersion.value++;
    notifyListeners();
    return '${gear[id]!.name} foi para a mochila.';
  }

  bool ownsGear(String id) {
    final all = [...data.inventory, ...data.bankItems];
    return all.any((s) => s?.id == id) || HelmetId.values.any((h) => data.equipment[h]!.values.contains(id));
  }

  // ---------- movimento e combate ----------

  double get moveSpeed {
    final bonus = math.min(0.6, attr(AttrId.velocidade) * 0.02) + passive(PowerId.pes_leves, 'speed') + gearStats.speed;
    return helmet.speed * (1 + bonus);
  }

  double get runSpeed => moveSpeed * (1.5 + math.min(0.5, attr(AttrId.velocidade) * 0.025));
  double get runCost => 5 + maxMp * 0.06;

  double get manaRegen {
    final pct = 0.002 + attr(AttrId.recuperacao) * 0.0015;
    return maxMp * pct * (1 + passive(PowerId.mente_clara, 'regen'));
  }

  double get jumpPower => helmet.jump * (1 + math.min(0.15, attr(AttrId.velocidade) * 0.005));
  double get attackCooldownMult => 1 / (1 + attr(AttrId.agilidade) * 0.03);

  double get critChance =>
      math.min(0.75, 0.1 + attr(AttrId.agilidade) * 0.005 + passive(PowerId.olho_aguia, 'crit') + gearStats.crit);

  double get dashCooldownMult => math.max(0.4, 1 - attr(AttrId.agilidade) * 0.015 - passive(PowerId.pes_leves, 'dash'));

  double get damageTakenMult => math.max(0.35, 1 - passive(PowerId.pele_ferro, 'reduce') - gearStats.def);

  int get xpNeeded => xpToNext(level);

  // ---------- pontos ----------

  int get levelsGained => HelmetId.values.fold(0, (sum, id) => sum + data.progress[id]!.level - 1);
  int get pointsEarned => levelsGained * pointsPerLevel;
  int get attrPointsFree => pointsEarned - AttrId.values.fold(0, (s, id) => s + attr(id));
  int get powerPointsFree => pointsEarned - PowerId.values.fold(0, (s, id) => s + powerSpent(id));

  int powerSpent(PowerId id) => powerPointsBetween(powers[id]!.base ? 1 : 0, powerLevel(id));
  int powerNextCost(PowerId id) => powerLevelCost(powerLevel(id) + 1);
  int get respecPrice => respecCost(levelsGained);

  bool addAttribute(AttrId id) {
    if (attrPointsFree <= 0) return false;
    final hpBefore = maxHp;
    final mpBefore = maxMp;
    data.attributes[id] = attr(id) + 1;
    hp += maxHp - hpBefore;
    mp += maxMp - mpBefore;
    save();
    notifyListeners();
    return true;
  }

  bool resetAttributes() {
    if (data.gold < respecPrice) return false;
    data.gold -= respecPrice;
    data.attributes = {for (final a in AttrId.values) a: 0};
    hp = math.min(hp, maxHp.toDouble());
    mp = math.min(mp, maxMp.toDouble());
    save();
    notifyListeners();
    return true;
  }

  int powerLevel(PowerId id) => (powers[id]!.base ? 1 : 0) + (data.powers[id] ?? 0);

  /// Valor de um passivo do capacete atual (passivos de outras classes não valem).
  double passive(PowerId id, String stat) {
    final def = powers[id]!;
    if (def.helmet != data.current) return 0;
    final lvl = powerLevel(id);
    return lvl > 0 ? (def.stats(lvl)[stat] ?? 0) : 0;
  }

  String? learnBlocker(PowerId id) {
    final def = powers[id]!;
    final hn = helmets[def.helmet]!.name;
    if (powerLevel(id) >= def.maxLevel) return 'Nível máximo';
    if (!data.owned.contains(def.helmet)) return 'Compre o $hn';
    if (data.progress[def.helmet]!.level < def.unlockLevel) return 'Requer $hn Nv ${def.unlockLevel}';
    if (powerLevel(id) >= data.progress[def.helmet]!.level) return 'Requer Nv ${powerLevel(id) + 1}';
    if (powerPointsFree < powerNextCost(id)) return 'Faltam pontos (${powerNextCost(id)})';
    return null;
  }

  bool learnPower(PowerId id) {
    if (learnBlocker(id) != null) return false;
    data.powers[id] = (data.powers[id] ?? 0) + 1;
    save();
    notifyListeners();
    return true;
  }

  bool resetPowers() {
    if (data.gold < respecPrice) return false;
    data.gold -= respecPrice;
    data.powers = {};
    save();
    notifyListeners();
    return true;
  }

  // ---------- inventário ----------

  int countItem(String id) => data.inventory.fold(0, (n, s) => n + (s?.id == id ? s!.qty : 0));

  int roomFor(String id) {
    final max = items[id]!.stack;
    return data.inventory.fold(0, (n, s) => n + (s == null ? max : (s.id == id ? max - s.qty : 0)));
  }

  /// Guarda o item; retorna o que não coube.
  int addItem(String id, [int qty = 1]) {
    final max = items[id]!.stack;
    final inv = data.inventory;
    var left = qty;
    for (final s in inv) {
      if (left <= 0) break;
      if (s != null && s.id == id && s.qty < max) {
        final add = math.min(left, max - s.qty);
        s.qty += add;
        left -= add;
      }
    }
    for (var i = 0; i < inv.length && left > 0; i++) {
      if (inv[i] == null) {
        final add = math.min(left, max);
        inv[i] = Slot(id, add);
        left -= add;
      }
    }
    if (left < qty) {
      save();
      notifyListeners();
    }
    return left;
  }

  bool removeItem(String id, [int qty = 1]) {
    if (countItem(id) < qty) return false;
    final inv = data.inventory;
    var left = qty;
    for (var i = inv.length - 1; i >= 0 && left > 0; i--) {
      final s = inv[i];
      if (s?.id != id) continue;
      final take = math.min(left, s!.qty);
      s.qty -= take;
      left -= take;
      if (s.qty == 0) inv[i] = null;
    }
    save();
    notifyListeners();
    return true;
  }

  void moveItem(int from, int to) {
    final inv = data.inventory;
    if (from == to || inv[from] == null) return;
    final a = inv[from]!;
    final b = inv[to];
    if (b != null && b.id == a.id) {
      final moved = math.min(a.qty, items[a.id]!.stack - b.qty);
      b.qty += moved;
      a.qty -= moved;
      if (a.qty == 0) inv[from] = null;
    } else {
      inv[to] = a;
      inv[from] = b;
    }
    save();
    notifyListeners();
  }

  void discardSlot(int index) {
    data.inventory[index] = null;
    save();
    notifyListeners();
  }

  void setQuick(int slot, String? id) {
    data.quick[slot] = id;
    save();
    notifyListeners();
  }

  (bool, String) useItem(String id) {
    final def = items[id]!;
    if (def.kind != ItemKind.consumivel) return (false, '${def.name} não pode ser usado.');
    if (countItem(id) <= 0) return (false, 'Sem ${def.name}.');
    final h = def.heal + jsRound(def.healPct * maxHp);
    final m = def.mana + jsRound(def.manaPct * maxMp);
    final hpUseful = h > 0 && hp < maxHp;
    final mpUseful = m > 0 && mp < maxMp;
    if (!hpUseful && !mpUseful) {
      return (false, h > 0 && m > 0 ? 'Vida e mana já estão cheias.' : (h > 0 ? 'Vida já está cheia.' : 'Mana já está cheia.'));
    }
    if (h > 0) heal(h.toDouble());
    if (m > 0) restoreMp(m.toDouble());
    final text = [if (h > 0) '+$h HP', if (m > 0) '+$m MP'].join(' ');
    removeItem(id, 1);
    return (true, text);
  }

  // ---------- bestiário e portais ----------

  bool recordKill(String id) {
    final first = (data.kills[id] ?? 0) == 0;
    data.kills[id] = (data.kills[id] ?? 0) + 1;
    save();
    return first;
  }

  bool discoverPortal(int phase, int index) {
    final key = '$phase:$index';
    if (data.portals.contains(key)) return false;
    data.portals.add(key);
    save();
    return true;
  }

  bool isPortalKnown(int phase, int index) => data.portals.contains('$phase:$index');

  // ---------- banco ----------

  int deposit(int amount) {
    final value = math.min(math.max(0, amount), data.gold);
    if (value == 0) return 0;
    data.gold -= value;
    data.bankGold += value;
    save();
    notifyListeners();
    return value;
  }

  int withdraw(int amount) {
    final value = math.min(math.max(0, amount), data.bankGold);
    if (value == 0) return 0;
    data.bankGold -= value;
    data.gold += value;
    save();
    notifyListeners();
    return value;
  }

  /// Passa a pilha de um slot da mochila para o cofre (ou o contrário).
  int transferSlot(int index, bool toBank) {
    final from = toBank ? data.inventory : data.bankItems;
    final to = toBank ? data.bankItems : data.inventory;
    final slot = from[index];
    if (slot == null) return 0;
    final max = items[slot.id]!.stack;
    var left = slot.qty;
    for (final s in to) {
      if (left <= 0) break;
      if (s != null && s.id == slot.id && s.qty < max) {
        final add = math.min(left, max - s.qty);
        s.qty += add;
        left -= add;
      }
    }
    for (var i = 0; i < to.length && left > 0; i++) {
      if (to[i] == null) {
        to[i] = Slot(slot.id, left);
        left = 0;
      }
    }
    final moved = slot.qty - left;
    if (left == 0) {
      from[index] = null;
    } else {
      slot.qty = left;
    }
    if (moved > 0) {
      save();
      notifyListeners();
    }
    return moved;
  }

  // ---------- progresso ----------

  int gainXp(int amount) {
    final p = progress;
    var ups = 0;
    if (p.level >= maxLevel) return 0;
    p.xp += amount;
    while (p.level < maxLevel && p.xp >= xpToNext(p.level)) {
      p.xp -= xpToNext(p.level);
      p.level++;
      ups++;
    }
    if (p.level >= maxLevel) p.xp = 0;
    if (ups > 0) {
      hp = maxHp.toDouble();
      mp = maxMp.toDouble();
    }
    save();
    notifyListeners();
    return ups;
  }

  void addGold(int amount) {
    data.gold = math.max(0, data.gold + amount);
    save();
    notifyListeners();
  }

  void damage(double amount) {
    hp = math.max(0, hp - amount);
    notifyListeners();
  }

  void heal(double amount) {
    hp = math.min(maxHp.toDouble(), hp + amount);
    notifyListeners();
  }

  bool useMp(double amount) {
    if (mp < amount) return false;
    mp -= amount;
    if (amount > 0) lastMpSpentAt = nowMs();
    notifyListeners();
    return true;
  }

  void restoreMp(double amount) {
    mp = math.min(maxMp.toDouble(), mp + amount);
    notifyListeners();
  }

  void fullRestore() {
    hp = maxHp.toDouble();
    mp = maxMp.toDouble();
    notifyListeners();
  }

  void setZone(String zone) {
    if (zone != data.zone) data.spot = null;
    data.zone = zone;
    save();
  }

  /// Guarda onde o herói está, sem disparar envio.
  void setSpot(double x, double y) {
    data.spot = (jsRound(x), jsRound(y));
  }

  void buyHelmet(HelmetId id) {
    data.owned.add(id);
    addGold(-helmets[id]!.price);
  }

  void message(String text, [int color = 0xffffff]) => _messages.add(GameMessage(text, color));
}

final GameState state = GameState();
