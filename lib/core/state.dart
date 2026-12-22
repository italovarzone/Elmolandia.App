import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../audio/sfx.dart';
import '../i18n/i18n.dart';
import '../i18n/server.dart';
import '../net/api.dart';
import 'appearance.dart';
import 'attributes.dart';
import 'config.dart';
import 'gear.dart';
import 'items.dart';
import 'phases.dart';
import 'powers.dart';
import 'powers.dart' as pwr;
import 'quests.dart';
import 'transfer.dart';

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
  String zone = 'tutorial';
  Map<AttrId, int> attributes = {for (final a in AttrId.values) a: 0};
  Map<PowerId, int> powers = {};
  List<Slot?> inventory = List<Slot?>.filled(bagSize, null);
  List<String?> quick = ['pocao_vida', 'pocao_mana'];
  int bankGold = 0;
  List<Slot?> bankItems = List<Slot?>.filled(bankSize, null);
  Map<String, int> kills = {};
  List<String> portals = [];

  /// Missões: as aceitas (com o progresso), as oferecidas e quantas já foram entregues.
  Map<String, int> questsActive = {};
  List<String> questOffers = [];
  int questCount = 0;

  /// Moradores com quem o herói já conversou (a história de cada um aparece só na primeira vez).
  List<NpcId> met = [];

  /// Transferências de trocas já aplicadas (ids recentes), para nenhuma valer duas vezes.
  List<String> txApplied = [];

  /// Acampamento de onde o herói entrou no Mercadão (a porta leva de volta para lá).
  String? marketFrom;

  /// Vida e mana de quando saiu do jogo: entrar de novo não cura.
  (int, int)? vitals;
  Map<HelmetId, Map<GearSlot, String>> equipment = {for (final h in HelmetId.values) h: {}};
  (int, int)? spot;
  int updatedAt = 0;

  SaveData.fresh([HelmetId helmet = HelmetId.guerreiro]) : owned = [helmet], current = helmet {
    inventory[0] = Slot('pocao_vida', 3);
    inventory[1] = Slot('pocao_mana', 1);
  }

  Map<String, Object?> toJson() => {
    'gold': gold,
    'owned': owned.map((h) => h.name).toList(),
    'current': current.name,
    'progress': {
      for (final e in progress.entries) e.key.name: {'level': e.value.level, 'xp': e.value.xp},
    },
    'zone': zone,
    'attributes': {for (final e in attributes.entries) e.key.name: e.value},
    'powers': {for (final e in powers.entries) e.key.name: e.value},
    'inventory': inventory.map((s) => s?.toJson()).toList(),
    'quick': quick,
    'bank': {'gold': bankGold, 'items': bankItems.map((s) => s?.toJson()).toList()},
    'kills': kills,
    'quests': {'active': questsActive, 'offers': questOffers, 'count': questCount},
    'portals': portals,
    'met': met.map((n) => n.name).toList(),
    'txApplied': txApplied,
    if (marketFrom != null) 'marketFrom': marketFrom,
    if (vitals != null) 'vitals': {'hp': vitals!.$1, 'mp': vitals!.$2},
    'equipment': {
      for (final e in equipment.entries) e.key.name: {for (final s in e.value.entries) s.key.name: s.value},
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
    final owned = (p['owned'] is List ? p['owned'] as List : const [])
        .map((e) => helmetFromName(e?.toString()))
        .whereType<HelmetId>()
        .toSet()
        .toList();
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
    // saves antigos tinham `done`, a lista fixa de entregues: vira a contagem (e as missões fixas saem)
    final q = p['quests'];
    if (q is Map) {
      d.questCount = asInt(q['count']) ?? 0;
      if (q['done'] is List) d.questCount += (q['done'] as List).length;
      final act = q['active'];
      if (act is Map) {
        for (final e in act.entries) {
          final def = questById(e.key.toString());
          final n = asInt(e.value);
          if (def != null && n != null && n >= 0) d.questsActive[def.id] = math.min(n, def.goal);
        }
      }
      if (q['offers'] is List) {
        final offers = (q['offers'] as List)
            .whereType<String>()
            .where((id) => questById(id) != null && !d.questsActive.containsKey(id))
            .toList();
        d.questOffers = offers.length > maxQuestOffers ? offers.sublist(offers.length - maxQuestOffers) : offers;
      }
    }
    if (p['met'] is List) {
      d.met = (p['met'] as List).map((e) => NpcId.values.where((n) => n.name == e).firstOrNull).whereType<NpcId>().toSet().toList();
    }
    if (p['txApplied'] is List) {
      final tx = (p['txApplied'] as List).whereType<String>().toList();
      d.txApplied = tx.length > 50 ? tx.sublist(tx.length - 50) : tx;
    }
    final mf = p['marketFrom'];
    if (mf is String && phaseOf(mf) > 0) d.marketFrom = normalizeZoneId(mf);
    final vit = p['vitals'];
    if (vit is Map) {
      final vh = asInt(vit['hp']);
      final vm = asInt(vit['mp']);
      if (vh != null && vm != null) d.vitals = (vh, vm);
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
  bool _vitalsDirty = false;

  /// Uma missão nova foi oferecida.
  final _questOffers = StreamController<QuestDef>.broadcast();
  Stream<QuestDef> get questOffered => _questOffers.stream;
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
    // save sem vida guardada (antigo ou novo) ou de quem saiu desmaiado começa cheio
    final v = data.vitals;
    hp = v != null && v.$1 > 0 ? math.min(v.$1, maxHp).toDouble() : maxHp.toDouble();
    mp = v != null && v.$1 > 0 ? math.min(math.max(0, v.$2), maxMp).toDouble() : maxMp.toDouble();
    lookVersion.value++;
    if (useLocal) unawaited(_pushRemote());
    notifyListeners();
    // trocas que fecharam enquanto o jogo estava fora do ar
    unawaited(syncTransfers());
  }

  /// Aplica as transferências pendentes no servidor e confirma cada uma.
  Future<void> syncTransfers() async {
    final api = backend;
    if (api == null || api.isLocal) return;
    final id = character.id;
    try {
      final list = await api.transfers(id);
      if (list.isEmpty) return;
      for (final tx in list) {
        applyTransfer(tx);
      }
      await flush();
      for (final tx in list) {
        await api.ackTransfer(id, tx.id);
      }
      // vendas e devoluções do Mercadão enquanto estava fora: avisa depois que o mundo abrir
      final notes = list.where((tx) => tx.note != null).map((tx) => serverText(tx.note)).toList();
      if (notes.isNotEmpty) {
        Timer(const Duration(seconds: 8), () {
          for (final n in notes) {
            message(n, 0xffcf5a);
          }
        });
      }
    } catch (_) {
      // sem conexão: tenta de novo no próximo login
    }
  }

  /// Aplica uma troca no save: moedas e itens que entram e saem. Vale uma vez só (o id
  /// fica guardado). O que não couber na mochila vai para o banco. Retorna se aplicou.
  bool applyTransfer(Transfer tx) {
    if (data.txApplied.contains(tx.id)) return false;
    data.gold = math.max(0, data.gold + tx.gold);
    // o bolso tem limite no save: o que passar vai para o cofre
    if (data.gold > maxPocketGold) {
      data.bankGold += data.gold - maxPocketGold;
      data.gold = maxPocketGold;
    }
    for (final it in tx.items) {
      if (!items.containsKey(it.id)) continue;
      if (it.qty < 0) {
        removeItem(it.id, math.min(-it.qty, countItem(it.id)));
      } else {
        final left = addItem(it.id, it.qty);
        if (left > 0) _addToBank(it.id, left);
      }
    }
    data.txApplied = [...data.txApplied, tx.id];
    if (data.txApplied.length > 50) data.txApplied = data.txApplied.sublist(data.txApplied.length - 50);
    save();
    notifyListeners();
    return true;
  }

  /// Aplica, grava e confirma: se cair no meio, o próximo login termina, uma vez só.
  Future<void> settleTransfer(Transfer tx) async {
    applyTransfer(tx);
    await flush();
    await backend?.ackTransfer(character.id, tx.id);
  }

  /// Guarda no banco o que não coube na mochila.
  void _addToBank(String id, int qty) {
    final max = items[id]!.stack;
    final bank = data.bankItems;
    var left = qty;
    for (final s in bank) {
      if (left > 0 && s != null && s.id == id && s.qty < max) {
        final add = math.min(left, max - s.qty);
        s.qty += add;
        left -= add;
      }
    }
    for (var i = 0; i < bank.length && left > 0; i++) {
      if (bank[i] == null) {
        bank[i] = Slot(id, math.min(left, max));
        left -= bank[i]!.qty;
      }
    }
  }

  /// Cabe na mochila o que vai chegar numa troca, depois de sair o que você dá?
  bool canReceive(List<TransferItem> give, List<TransferItem> get) {
    final inv = data.inventory.map((s) => s?.copy()).toList();
    for (final it in give) {
      var left = it.qty;
      for (var i = inv.length - 1; i >= 0 && left > 0; i--) {
        final s = inv[i];
        if (s?.id != it.id) continue;
        final take = math.min(left, s!.qty);
        s.qty -= take;
        left -= take;
        if (s.qty == 0) inv[i] = null;
      }
    }
    for (final it in get) {
      if (!items.containsKey(it.id)) return false;
      final max = items[it.id]!.stack;
      var left = it.qty;
      for (final s in inv) {
        if (left > 0 && s != null && s.id == it.id && s.qty < max) {
          final add = math.min(left, max - s.qty);
          s.qty += add;
          left -= add;
        }
      }
      for (var i = 0; i < inv.length && left > 0; i++) {
        if (inv[i] == null) {
          inv[i] = Slot(it.id, math.min(left, max));
          left -= inv[i]!.qty;
        }
      }
      if (left > 0) return false;
    }
    return true;
  }

  /// Copia a vida e a mana para o save.
  void _stampVitals() {
    data.vitals = (hp.ceil(), mp.floor());
  }

  /// Vida e mana mudam o tempo todo (a regeneração, a cada segundo): em vez de adiar o envio a cada
  /// mudança, como save(), garante só que um envio vai sair em breve.
  void _vitalsChanged() {
    _vitalsDirty = true;
    if (character.id.isNotEmpty && _syncTimer == null) {
      _syncTimer = Timer(const Duration(milliseconds: vitalsSaveMs), () => unawaited(_pushRemote()));
    }
  }

  void save() {
    if (character.id.isEmpty) return;
    _stampVitals();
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
      _stampVitals();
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
    _stampVitals();
    data.updatedAt = nowMs();
    _writeLocal();
    return {'character': character.id, 'save': data.toJson()};
  }

  Future<void> _pushRemote() {
    _syncTimer = null;
    final id = character.id;
    final api = backend;
    if (_vitalsDirty) {
      _vitalsDirty = false;
      _stampVitals();
      data.updatedAt = nowMs();
      _writeLocal();
    }
    final snapshot = jsonDecode(jsonEncode(data.toJson()));
    _pushing = _pushing.then((_) async {
      if (api == null) return;
      try {
        await api.putSave(id, snapshot);
        online = true;
      } catch (err) {
        // servidor pediu calma (salvamentos demais seguidos): tenta de novo daqui a pouco, sem alarde
        if (err is ApiError && err.status == 429) {
          _syncTimer ??= Timer(const Duration(seconds: 5), () => unawaited(_pushRemote()));
          return;
        }
        online = false;
        if (err is ApiError && err.status == 401) return;
      }
      syncStatus.value = api.isLocal
          ? t('Modo offline: progresso salvo no celular')
          : (online ? t('Progresso salvo no servidor') : t('Sem conexão: salvo só neste celular'));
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
    if (g.helmet != data.current) return t('Só para {name}.', {'name': helmets[g.helmet]!.name});
    if (level < g.level) return t('Requer nível {n}.', {'n': g.level});
    return null;
  }

  String equipFromBag(int index) {
    final s = data.inventory[index];
    if (s == null || !isGearId(s.id)) return t('Isso não é um equipamento.');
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
    sfx.play('equip');
    return fullKit > 0
        ? t('Kit completo! +{a}% de dano e +{b}% de vida.', {'a': jsRound(setBonusDamage * 100), 'b': jsRound(setBonusHp * 100)})
        : t('Você vestiu {name}.', {'name': g.name});
  }

  String unequip(GearSlot slot) {
    final id = equipped[slot];
    if (id == null) return t('Nada vestido aí.');
    final free = data.inventory.indexOf(null);
    if (free < 0) return t('Mochila cheia.');
    final hpRatio = hp / maxHp;
    equipped.remove(slot);
    data.inventory[free] = Slot(id, 1);
    hp = math.max(1, jsRound(maxHp * hpRatio)).toDouble();
    mp = math.min(mp, maxMp.toDouble());
    save();
    lookVersion.value++;
    notifyListeners();
    sfx.play('unequip');
    return t('{name} foi para a mochila.', {'name': gear[id]!.name});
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

  /// Correr é um embalo, não um foguete: 1,25x o passo, até 1,45x com Velocidade.
  double get runSpeed => moveSpeed * (1.25 + math.min(0.2, attr(AttrId.velocidade) * 0.01));
  double get runCost => 5 + maxMp * 0.06;

  double get manaRegen {
    final pct = 0.002 + attr(AttrId.recuperacao) * 0.0015;
    return maxMp * pct * (1 + passive(PowerId.mente_clara, 'regen'));
  }

  double get jumpPower => helmet.jump * (1 + math.min(0.15, attr(AttrId.velocidade) * 0.005));
  double get attackCooldownMult => 1 / (1 + attr(AttrId.agilidade) * 0.03);

  double get critChance => math.min(0.75, 0.1 + attr(AttrId.agilidade) * 0.005 + passive(PowerId.olho_aguia, 'crit') + gearStats.crit);

  double get dashCooldownMult => math.max(0.4, 1 - attr(AttrId.agilidade) * 0.015 - passive(PowerId.pes_leves, 'dash'));

  double get damageTakenMult =>
      math.max(0.35, 1 - passive(PowerId.pele_ferro, 'reduce') - gearStats.def) * defenseMult(attr(AttrId.defesa));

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
    sfx.play('attr');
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
    if (powerLevel(id) >= def.maxLevel) return t('Nível máximo');
    if (!data.owned.contains(def.helmet)) return t('Compre o {name}', {'name': hn});
    if (data.progress[def.helmet]!.level < def.unlockLevel) return t('Requer {name} Nv {n}', {'name': hn, 'n': def.unlockLevel});
    if (powerLevel(id) >= data.progress[def.helmet]!.level) return t('Requer Nv {n}', {'n': powerLevel(id) + 1});
    if (powerPointsFree < powerNextCost(id)) return t('Faltam pontos ({n})', {'n': powerNextCost(id)});
    return null;
  }

  bool learnPower(PowerId id) {
    if (learnBlocker(id) != null) return false;
    data.powers[id] = (data.powers[id] ?? 0) + 1;
    sfx.play('learn');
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

  /// Tira a pilha inteira de um slot da mochila (para largar no chão).
  Slot? takeSlot(int index) {
    final s = data.inventory[index];
    if (s == null) return null;
    data.inventory[index] = null;
    save();
    notifyListeners();
    return s;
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
    if (def.kind != ItemKind.consumivel) return (false, t('{name} não pode ser usado.', {'name': def.name}));
    if (countItem(id) <= 0) return (false, t('Sem {name}.', {'name': def.name}));
    final h = def.heal + jsRound(def.healPct * maxHp);
    final m = def.mana + jsRound(def.manaPct * maxMp);
    final hpUseful = h > 0 && hp < maxHp;
    final mpUseful = m > 0 && mp < maxMp;
    if (!hpUseful && !mpUseful) {
      return (false, h > 0 && m > 0 ? t('Vida e mana já estão cheias.') : (h > 0 ? t('Vida já está cheia.') : t('Mana já está cheia.')));
    }
    if (h > 0) heal(h.toDouble());
    if (m > 0) restoreMp(m.toDouble());
    final text = [if (h > 0) '+$h HP', if (m > 0) '+$m MP'].join(' ');
    removeItem(id, 1);
    sfx.play(id.startsWith('pocao') ? 'drink' : 'eat');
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

  /// Já conversou com o morador?
  bool hasMet(NpcId npc) => data.met.contains(npc);

  void meet(NpcId npc) {
    if (hasMet(npc)) return;
    data.met.add(npc);
    save();
  }

  // ---------- missões ----------

  int _questPlace = 0;
  double _questTimer = 0;

  /// Em que pé está a missão.
  QuestStatus questStatus(QuestDef q) {
    if (data.questsActive.containsKey(q.id)) return questProgress(q) >= q.goal ? QuestStatus.pronta : QuestStatus.ativa;
    return data.questOffers.contains(q.id) ? QuestStatus.disponivel : QuestStatus.encerrada;
  }

  /// O gerador de missões: conta o tempo do jogador no lugar e, de tempos em tempos, oferece
  /// uma missão nova de lá. Chamado a cada quadro do mundo (a vila e o tutorial não contam).
  void questClock(double deltaMs, int phase, int area) {
    if (phase <= 0) return;
    if (phase != _questPlace) {
      _questPlace = phase;
      _questTimer = (data.questOffers.any((id) => questById(id)?.phase == phase) ? questOfferMs : questFirstOfferMs).toDouble();
    }
    _questTimer -= deltaMs;
    if (_questTimer > 0) return;
    _questTimer = questOfferMs.toDouble();
    final here = [...data.questOffers, ...data.questsActive.keys].map((id) => questById(id)!).where((q) => q.phase == phase);
    final q = rollQuest(phase, area, here.map((o) => o.kind).toList());
    data.questOffers.add(q.id);
    if (data.questOffers.length > maxQuestOffers) data.questOffers.removeAt(0);
    save();
    _questOffers.add(q);
    notifyListeners();
  }

  /// Progresso: abates contados ou itens na mochila (coleta).
  int questProgress(QuestDef q) {
    if (q.kind == QuestKind.coleta) return math.min(q.goal, countItem(q.item!));
    return data.questsActive[q.id] ?? 0;
  }

  String acceptQuest(QuestDef q) {
    if (questStatus(q) != QuestStatus.disponivel) return t('Essa missão não está mais disponível.');
    if (data.questsActive.length >= maxActiveQuests) {
      return t('Você já tem {n} missões ativas. Entregue ou abandone uma antes.', {'n': maxActiveQuests});
    }
    data.questOffers.remove(q.id);
    // mensageiro aceito já no último trecho: o recado está entregue
    final there = q.kind == QuestKind.jornada && phaseOf(data.zone) == q.phase && areaOf(data.zone) == areasPerPhase;
    data.questsActive[q.id] = there ? q.goal : 0;
    sfx.play('questAccept');
    save();
    notifyListeners();
    return t('Missão aceita: {title}.', {'title': q.title});
  }

  /// Dispensa uma oferta.
  void declineQuest(QuestDef q) {
    data.questOffers.remove(q.id);
    save();
    notifyListeners();
  }

  void abandonQuest(QuestDef q) {
    data.questsActive.remove(q.id);
    save();
    notifyListeners();
  }

  /// Avança as missões ativas que [grow] escolher.
  void _questAdvance(int Function(QuestDef q, int n) grow) {
    var changed = false;
    for (final e in data.questsActive.entries.toList()) {
      final q = questById(e.key)!;
      if (e.value >= q.goal) continue;
      final next = math.min(q.goal, grow(q, e.value));
      if (next != e.value) {
        data.questsActive[e.key] = next;
        changed = true;
      }
    }
    if (changed) {
      save();
      notifyListeners();
    }
  }

  /// Tomou um golpe: "sem um arranhão" recomeça.
  void questHit() => _questAdvance((q, n) => q.kind == QuestKind.intacto ? 0 : n);

  /// Chegou a um trecho: "mensageiro" termina no último trecho do lugar.
  void questArrive(int phase, int area) =>
      _questAdvance((q, n) => q.kind == QuestKind.jornada && q.phase == phase && area == areasPerPhase ? q.goal : n);

  /// Um monstro caiu (abate ou ajuda): avança as missões que contam com ele.
  void questKill(String monsterId) => _questAdvance((q, n) => questCounts(q, monsterId) ? n + 1 : n);

  /// Entrega a missão: tira os itens da coleta e dá a recompensa.
  (bool, String, int) claimQuest(QuestDef q) {
    if (questStatus(q) != QuestStatus.pronta) return (false, t('A missão ainda não foi cumprida.'), 0);
    final room = q.reward.items.every((it) => roomFor(it.id) >= it.qty);
    if (!room) return (false, t('Abra espaço na mochila para receber a recompensa.'), 0);
    if (q.kind == QuestKind.coleta) removeItem(q.item!, q.goal);
    data.questsActive.remove(q.id);
    data.questCount++;
    sfx.play('questDone');
    for (final it in q.reward.items) {
      addItem(it.id, it.qty);
    }
    data.gold += q.reward.gold;
    final levels = gainXp(q.reward.xp);
    save();
    notifyListeners();
    return (true, t('Missão concluída: +{a} moedas e +{b} XP.', {'a': q.reward.gold, 'b': q.reward.xp}), levels);
  }

  // ---------- banco ----------

  int deposit(int amount) {
    final value = math.min(math.max(0, amount), data.gold);
    if (value == 0) return 0;
    data.gold -= value;
    data.bankGold += value;
    sfx.play('coins');
    save();
    notifyListeners();
    return value;
  }

  int withdraw(int amount) {
    final value = math.min(math.max(0, amount), data.bankGold);
    if (value == 0) return 0;
    data.bankGold -= value;
    data.gold += value;
    sfx.play('coins');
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
    if (amount > 0) _questAdvance((q, n) => q.kind == QuestKind.ouro ? n + amount : n);
  }

  void damage(double amount) {
    hp = math.max(0, hp - amount);
    _vitalsChanged();
    notifyListeners();
  }

  void heal(double amount) {
    if (hp < maxHp) _vitalsChanged();
    hp = math.min(maxHp.toDouble(), hp + amount);
    notifyListeners();
  }

  bool useMp(double amount) {
    if (mp < amount) return false;
    mp -= amount;
    if (amount > 0) {
      lastMpSpentAt = nowMs();
      _vitalsChanged();
    }
    notifyListeners();
    return true;
  }

  void restoreMp(double amount) {
    if (mp < maxMp) _vitalsChanged();
    mp = math.min(maxMp.toDouble(), mp + amount);
    notifyListeners();
  }

  void fullRestore() {
    hp = maxHp.toDouble();
    mp = maxMp.toDouble();
    _vitalsChanged();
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

enum QuestStatus { disponivel, ativa, pronta, encerrada }

const int maxPocketGold = 10000000;

/// Com vida ou mana mudando, o save vai ao servidor pelo menos a cada tanto.
const int vitalsSaveMs = 5000;

/// Números de outro jogador, calculados pelas mesmas contas do herói: monta um estado à parte
/// só para ler (sem salvar nem avisar nada), então o perfil não fica diferente do jogo.
class PlayerStats {
  final int hp, mp;
  final double attack, crit, taken, speed, attackSpeed, regen;
  final bool fullKit;
  const PlayerStats(this.hp, this.mp, this.attack, this.crit, this.taken, this.speed, this.attackSpeed, this.regen, this.fullKit);
}

PlayerStats statsOf(HelmetId helmet, int level, Object? equipment, Object? attributes, Object? powers) {
  final s = GameState();
  s.data = SaveData.normalize({
    'current': helmet.name,
    'owned': [helmet.name],
    'attributes': attributes,
    'powers': powers,
    'progress': {
      helmet.name: {'level': level, 'xp': 0},
    },
    'equipment': {helmet.name: equipment},
  }, helmet);
  return PlayerStats(
    s.maxHp,
    s.maxMp,
    s.attack * s.damageMult,
    s.critChance,
    s.damageTakenMult,
    s.moveSpeed,
    1 / s.attackCooldownMult - 1,
    s.manaRegen,
    s.fullKit > 0,
  );
}
