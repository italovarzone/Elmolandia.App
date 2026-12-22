import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/appearance.dart';
import '../core/config.dart';
import '../core/gear.dart';
import '../core/phases.dart';
import '../core/transfer.dart';
import '../i18n/i18n.dart';
import '../i18n/server.dart';

/// Versão do jogo mandada ao servidor (ele recusa versões antigas demais).
const String appVersion = '0.29.0';

class ApiError implements Exception {
  final int status;
  final String message;
  ApiError(this.status, this.message);
  @override
  String toString() => message;
}

class CharacterSummary {
  final String id;
  final String name;
  final HelmetId helmet;
  final Appearance appearance;
  final int level;
  final HelmetId current;
  final List<HelmetId> owned;
  final Map<HelmetId, String> gear;
  final String zone;
  final int gold;
  final Object? save;

  CharacterSummary({
    required this.id,
    required this.name,
    required this.helmet,
    required this.appearance,
    required this.level,
    required this.current,
    required this.owned,
    required this.gear,
    required this.zone,
    required this.gold,
    this.save,
  });

  factory CharacterSummary.fromJson(Map<String, dynamic> j) {
    final helmet = helmetFromName(j['helmet']?.toString()) ?? HelmetId.guerreiro;
    final owned = (j['owned'] is List ? j['owned'] as List : const [])
        .map((e) => helmetFromName(e?.toString()))
        .whereType<HelmetId>()
        .toList();
    final gearMap = <HelmetId, String>{};
    if (j['gear'] is Map) {
      for (final e in (j['gear'] as Map).entries) {
        final h = helmetFromName(e.key.toString());
        if (h != null && e.value is String && gearKeyValid(e.value as String)) gearMap[h] = e.value as String;
      }
    }
    return CharacterSummary(
      id: j['id'].toString(),
      name: j['name']?.toString() ?? '',
      helmet: helmet,
      appearance: Appearance.clamp(j['appearance']),
      level: (j['level'] as num?)?.toInt() ?? 1,
      current: helmetFromName(j['current']?.toString()) ?? helmet,
      owned: owned.isEmpty ? [helmet] : owned,
      gear: gearMap,
      zone: j['zone']?.toString() ?? 'tutorial',
      gold: (j['gold'] as num?)?.toInt() ?? 0,
      save: j['save'],
    );
  }
}

/// De onde vêm as contas e os saves: o servidor do jogo ou o próprio celular (offline).
abstract class Backend {
  bool get isLocal;
  bool get loggedIn;
  String get username;
  String get token;

  /// Endereço do multijogador (null no modo offline).
  Uri? get realtimeUri;

  Future<(bool, int)> health();
  Future<void> login(String user, String password);
  Future<void> register(String user, String password);
  Future<void> logout({Map<String, Object?>? save});
  Future<List<CharacterSummary>> listCharacters();
  Future<CharacterSummary> createCharacter(String name, HelmetId helmet, Appearance look);
  Future<void> deleteCharacter(String id);
  Future<CharacterSummary> getCharacter(String id);
  Future<void> putSave(String id, Object? save);

  /// Versão publicada e a mínima aceita; null se o servidor não respondeu.
  Future<(String, String)?> version();

  // loja de elmoneys
  Future<ShopInfo> shop();
  Future<String> shopCheckout(String pack);
  Future<(int, List<String>)> shopPerk(String perk);

  // Mercadão
  Future<(List<MarketListing>, List<MarketListing>)> market(String id);
  Future<(Transfer, MarketListing)> marketCreate(String id, String item, int qty, int price);
  Future<Transfer> marketBuy(String id, String listing, int qty);
  Future<Transfer> marketCancel(String id, String listing);

  Future<PlayerProfile> playerProfile(String name);

  // amigos (do personagem)
  Future<List<FriendInfo>> friends(String id);
  Future<(String, bool)> addFriend(String id, String name);
  Future<void> acceptFriend(String id, String fid);
  Future<void> removeFriend(String id, String fid);

  // transferências das trocas ainda não aplicadas
  Future<List<Transfer>> transfers(String id);
  Future<void> ackTransfer(String id, String tid);
}

class ShopInfo {
  final bool enabled;
  final String contact;
  final int elmoney;
  final List<String> owned;
  final Map<String, (int, int)> packs;
  final Map<String, int> perks;
  const ShopInfo(this.enabled, this.contact, this.elmoney, this.owned, this.packs, this.perks);

  static ShopInfo fromJson(Object? j) {
    final m = j is Map ? j : const {};
    final packs = <String, (int, int)>{};
    if (m['packs'] is Map) {
      for (final e in (m['packs'] as Map).entries) {
        final v = e.value;
        if (v is Map) packs[e.key.toString()] = ((v['cents'] as num?)?.toInt() ?? 0, (v['elmoney'] as num?)?.toInt() ?? 0);
      }
    }
    final perks = <String, int>{};
    if (m['perks'] is Map) {
      for (final e in (m['perks'] as Map).entries) {
        final v = e.value;
        if (v is Map) perks[e.key.toString()] = (v['price'] as num?)?.toInt() ?? 0;
      }
    }
    return ShopInfo(
      m['enabled'] == true,
      m['contact']?.toString() ?? '',
      (m['elmoney'] as num?)?.toInt() ?? 0,
      (m['owned'] is List ? (m['owned'] as List).map((e) => e.toString()).toList() : <String>[]),
      packs,
      perks,
    );
  }
}

class MarketListing {
  final String id;
  final String item;
  final int qty;
  final int price;
  final String seller;
  final bool mine;
  final int expiresAt;
  const MarketListing(this.id, this.item, this.qty, this.price, this.seller, this.mine, this.expiresAt);

  static MarketListing fromJson(Object? j) {
    final m = j as Map;
    return MarketListing(
      m['id'].toString(),
      m['item'].toString(),
      (m['qty'] as num).toInt(),
      (m['price'] as num).toInt(),
      m['seller']?.toString() ?? '',
      m['mine'] == true,
      (m['expiresAt'] as num?)?.toInt() ?? 0,
    );
  }
}

/// O que os outros veem de um jogador (ver publicProfile no servidor).
class PlayerProfile {
  final String name;
  final HelmetId helmet;
  final Appearance appearance;
  final int level;
  final Map<String, Object?> equipment;
  final Map<String, Object?> attributes;
  final Map<String, Object?> powers;
  final int kills;
  final int quests;
  const PlayerProfile(
    this.name,
    this.helmet,
    this.appearance,
    this.level,
    this.equipment,
    this.attributes,
    this.powers,
    this.kills,
    this.quests,
  );

  static PlayerProfile fromJson(Object? j) {
    final m = j as Map;
    Map<String, Object?> map(Object? v) => v is Map ? v.map((k, v) => MapEntry(k.toString(), v)) : {};
    return PlayerProfile(
      m['name']?.toString() ?? '',
      helmetFromName(m['helmet']?.toString()) ?? HelmetId.guerreiro,
      Appearance.clamp(m['appearance']),
      (m['level'] as num?)?.toInt() ?? 1,
      map(m['equipment']),
      map(m['attributes']),
      map(m['powers']),
      (m['kills'] as num?)?.toInt() ?? 0,
      (m['quests'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Um amigo (ou pedido de amizade) e se está jogando agora.
class FriendInfo {
  final String id;
  final String characterId;
  final String name;
  final HelmetId helmet;
  final int level;
  final bool pending;

  /// Pedido recebido (não enviado por você).
  final bool incoming;

  /// Fim da última sessão (ms) ou null.
  final int? lastSeen;
  final bool online;
  final String? zone;
  const FriendInfo(
    this.id,
    this.characterId,
    this.name,
    this.helmet,
    this.level,
    this.pending,
    this.incoming,
    this.lastSeen,
    this.online,
    this.zone,
  );

  static FriendInfo fromJson(Object? j) {
    final m = j as Map;
    return FriendInfo(
      m['id'].toString(),
      m['characterId']?.toString() ?? '',
      m['name']?.toString() ?? '',
      helmetFromName(m['helmet']?.toString()) ?? HelmetId.guerreiro,
      (m['level'] as num?)?.toInt() ?? 1,
      m['status'] == 'pending',
      m['incoming'] == true,
      (m['lastSeen'] as num?)?.toInt(),
      m['online'] == true,
      m['zone']?.toString(),
    );
  }
}

String get _offlineMsg => t('Servidor indisponível. Confira o endereço do servidor ou jogue no modo offline.');

/// Chamado quando o servidor recusa esta versão do jogo.
void Function()? onOutdated;

/// Chamado quando a sessão expira (401).
void Function()? onUnauthorized;

/// Cliente da API do Elmos Lendários (mesmo servidor da versão web).
class RemoteBackend implements Backend {
  final Uri base;
  String? _token;
  String? _username;

  RemoteBackend(String url) : base = normalizeServerUrl(url);

  /// Aceita "meusite.com", "http://ip:3001" ou "https://meusite.com/".
  static Uri normalizeServerUrl(String raw) {
    var s = raw.trim();
    if (s.isEmpty) s = 'http://10.0.2.2:3001';
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'https://$s';
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return Uri.parse(s);
  }

  @override
  bool get isLocal => false;
  @override
  bool get loggedIn => _token != null;
  @override
  String get username => _username ?? '';
  @override
  String get token => _token ?? '';

  @override
  Uri? get realtimeUri => base.replace(scheme: base.scheme == 'https' ? 'wss' : 'ws', path: '${base.path}/ws');

  Uri _u(String path) => base.replace(path: '${base.path}/api$path');

  Map<String, String> _headers(bool json) => {
    'X-Client-Version': appVersion,
    if (json) 'Content-Type': 'application/json',
    if (_token != null) 'Authorization': 'Bearer $_token',
  };

  Future<dynamic> _request(String method, String path, [Object? body, Duration timeout = const Duration(seconds: 8)]) async {
    http.Response res;
    try {
      final req = http.Request(method, _u(path))..headers.addAll(_headers(body != null));
      if (body != null) req.body = jsonEncode(body);
      res = await http.Response.fromStream(await req.send().timeout(timeout)).timeout(timeout);
    } catch (_) {
      throw ApiError(0, _offlineMsg);
    }
    if (res.statusCode == 204) return null;
    dynamic data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      data = null;
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final msg = data is Map && data['error'] is String
          ? data['error'] as String
          : (res.statusCode >= 500 ? _offlineMsg : t('Erro {n}.', {'n': res.statusCode}));
      if (res.statusCode == 426) onOutdated?.call();
      if (res.statusCode == 401 && _token != null && path != '/auth/login') {
        _token = null;
        _username = null;
        onUnauthorized?.call();
      }
      throw ApiError(res.statusCode, serverText(msg));
    }
    return data;
  }

  @override
  Future<(bool, int)> health() async {
    try {
      final res = await http.get(_u('/health')).timeout(const Duration(seconds: 5));
      final data = jsonDecode(res.body);
      return (data['ok'] == true, (data['online'] as num?)?.toInt() ?? 0);
    } catch (_) {
      return (false, 0);
    }
  }

  @override
  Future<void> login(String user, String password) async {
    final r = await _request('POST', '/auth/login', {'username': user, 'password': password});
    _token = r['token'] as String;
    _username = r['username'] as String;
  }

  @override
  Future<void> register(String user, String password) async {
    final r = await _request('POST', '/auth/register', {'username': user, 'password': password});
    _token = r['token'] as String;
    _username = r['username'] as String;
  }

  @override
  Future<void> logout({Map<String, Object?>? save}) async {
    try {
      if (_token != null) await _request('POST', '/auth/logout', save ?? {});
    } catch (_) {
      // mesmo sem servidor, a sessão local é descartada
    }
    _token = null;
    _username = null;
  }

  @override
  Future<List<CharacterSummary>> listCharacters() async {
    final list = await _request('GET', '/characters') as List;
    return list.map((e) => CharacterSummary.fromJson(e as Map<String, dynamic>)).toList();
  }

  @override
  Future<CharacterSummary> createCharacter(String name, HelmetId helmet, Appearance look) async {
    final r = await _request('POST', '/characters', {'name': name, 'helmet': helmet.name, 'appearance': look.toJson()});
    return CharacterSummary.fromJson(r as Map<String, dynamic>);
  }

  @override
  Future<void> deleteCharacter(String id) => _request('DELETE', '/characters/$id');

  @override
  Future<CharacterSummary> getCharacter(String id) async =>
      CharacterSummary.fromJson(await _request('GET', '/characters/$id') as Map<String, dynamic>);

  @override
  Future<void> putSave(String id, Object? save) => _request('PUT', '/characters/$id/save', save, const Duration(seconds: 6));

  @override
  Future<(String, String)?> version() async {
    try {
      final res = await http.get(_u('/version')).timeout(const Duration(seconds: 5));
      if (res.statusCode != 200) return null;
      final d = jsonDecode(res.body);
      return (d['version'].toString(), d['min'].toString());
    } catch (_) {
      return null;
    }
  }

  @override
  Future<ShopInfo> shop() async => ShopInfo.fromJson(await _request('GET', '/shop'));
  @override
  Future<String> shopCheckout(String pack) async =>
      (await _request('POST', '/shop/checkout', {'pack': pack, 'accepted': true}, const Duration(seconds: 15)))['url'].toString();
  @override
  Future<(int, List<String>)> shopPerk(String perk) async {
    final r = await _request('POST', '/shop/perk', {'perk': perk});
    return ((r['elmoney'] as num).toInt(), (r['owned'] as List).map((e) => e.toString()).toList());
  }

  @override
  Future<(List<MarketListing>, List<MarketListing>)> market(String id) async {
    final r = await _request('GET', '/characters/$id/market');
    return ((r['listings'] as List).map(MarketListing.fromJson).toList(), (r['mine'] as List).map(MarketListing.fromJson).toList());
  }

  @override
  Future<(Transfer, MarketListing)> marketCreate(String id, String item, int qty, int price) async {
    final r = await _request('POST', '/characters/$id/market', {'item': item, 'qty': qty, 'price': price});
    return (Transfer.fromJson(r['tx'])!, MarketListing.fromJson(r['listing']));
  }

  @override
  Future<Transfer> marketBuy(String id, String listing, int qty) async =>
      Transfer.fromJson((await _request('POST', '/characters/$id/market/$listing/buy', {'qty': qty}))['tx'])!;
  @override
  Future<Transfer> marketCancel(String id, String listing) async =>
      Transfer.fromJson((await _request('DELETE', '/characters/$id/market/$listing'))['tx'])!;

  @override
  Future<PlayerProfile> playerProfile(String name) async =>
      PlayerProfile.fromJson(await _request('GET', '/players/${Uri.encodeComponent(name)}'));

  @override
  Future<List<FriendInfo>> friends(String id) async =>
      (await _request('GET', '/characters/$id/friends') as List).map(FriendInfo.fromJson).toList();
  @override
  Future<(String, bool)> addFriend(String id, String name) async {
    final r = await _request('POST', '/characters/$id/friends', {'name': name});
    return (r['name'].toString(), r['accepted'] == true);
  }

  @override
  Future<void> acceptFriend(String id, String fid) => _request('POST', '/characters/$id/friends/$fid/accept');
  @override
  Future<void> removeFriend(String id, String fid) => _request('DELETE', '/characters/$id/friends/$fid');

  @override
  Future<List<Transfer>> transfers(String id) async =>
      (await _request('GET', '/characters/$id/transfers') as List).map(Transfer.fromJson).whereType<Transfer>().toList();
  @override
  Future<void> ackTransfer(String id, String tid) => _request('POST', '/characters/$id/transfers/$tid/ack');
}

/// Modo offline: os personagens ficam guardados no próprio celular.
class LocalBackend implements Backend {
  static const _key = 'elmolandia-offline-characters';
  static const maxCharacters = 3;
  SharedPreferences? _prefs;

  @override
  bool get isLocal => true;
  @override
  bool get loggedIn => true;
  @override
  String get username => 'Aventureiro';
  @override
  String get token => '';
  @override
  Uri? get realtimeUri => null;

  Future<List<Map<String, dynamic>>> _load() async {
    _prefs ??= await SharedPreferences.getInstance();
    final raw = _prefs!.getString(_key);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }

  Future<void> _store(List<Map<String, dynamic>> list) async {
    _prefs ??= await SharedPreferences.getInstance();
    await _prefs!.setString(_key, jsonEncode(list));
  }

  static Map<String, dynamic> initialSave(HelmetId helmet) => {
    'gold': 20,
    'owned': [helmet.name],
    'current': helmet.name,
    'progress': {
      for (final h in HelmetId.values) h.name: {'level': 1, 'xp': 0},
    },
    'zone': 'tutorial',
    'attributes': {'vida': 0, 'mana': 0, 'recuperacao': 0, 'velocidade': 0, 'agilidade': 0, 'forca': 0, 'defesa': 0},
    'powers': <String, int>{},
    'inventory': [
      {'id': 'pocao_vida', 'qty': 3},
      {'id': 'pocao_mana', 'qty': 1},
      for (var i = 0; i < 22; i++) null,
    ],
    'quick': ['pocao_vida', 'pocao_mana'],
    'bank': {'gold': 0, 'items': List<Object?>.filled(36, null)},
    'updatedAt': DateTime.now().millisecondsSinceEpoch,
  };

  static CharacterSummary _summary(Map<String, dynamic> c, {bool withSave = false}) {
    final save = c['save'] as Map<String, dynamic>? ?? {};
    final current = save['current']?.toString() ?? c['helmet'];
    final progress = save['progress'] as Map? ?? {};
    final equipment = save['equipment'] as Map? ?? {};
    return CharacterSummary.fromJson({
      'id': c['id'],
      'name': c['name'],
      'helmet': c['helmet'],
      'appearance': c['appearance'],
      'level': (progress[current] as Map?)?['level'] ?? 1,
      'current': current,
      'owned': save['owned'] ?? [c['helmet']],
      'gear': {
        for (final h in HelmetId.values)
          h.name: gearSlots.map((slot) {
            final id = (equipment[h.name] as Map?)?[slot.name];
            return id is String && gear.containsKey(id) ? gear[id]!.tier.toRadixString(36) : '0';
          }).join(),
      },
      'zone': save['zone'] ?? 'tutorial',
      'gold': save['gold'] ?? 0,
      if (withSave) 'save': save,
    });
  }

  @override
  Future<(bool, int)> health() async => (true, 0);

  @override
  Future<void> login(String user, String password) async {}
  @override
  Future<void> register(String user, String password) async {}
  @override
  Future<void> logout({Map<String, Object?>? save}) async {
    if (save != null && save['character'] is String) await putSave(save['character'] as String, save['save']);
  }

  @override
  Future<List<CharacterSummary>> listCharacters() async => (await _load()).map(_summary).toList();

  @override
  Future<CharacterSummary> createCharacter(String name, HelmetId helmet, Appearance look) async {
    final list = await _load();
    if (!RegExp(r'^[\p{L}\p{N}_]{3,14}$', unicode: true).hasMatch(name)) {
      throw ApiError(400, t('O nome deve ter de 3 a 14 letras ou números, sem espaços.'));
    }
    if (list.length >= maxCharacters) throw ApiError(400, t('Limite de {n} personagens por conta.', {'n': maxCharacters}));
    if (list.any((c) => (c['name'] as String).toLowerCase() == name.toLowerCase())) {
      throw ApiError(409, t('Já existe um personagem com esse nome.'));
    }
    final rnd = math.Random();
    final id = List.generate(32, (_) => rnd.nextInt(16).toRadixString(16)).join();
    final doc = {
      'id': '${id.substring(0, 8)}-${id.substring(8, 12)}-${id.substring(12, 16)}-${id.substring(16, 20)}-${id.substring(20)}',
      'name': name,
      'helmet': helmet.name,
      'appearance': look.toJson(),
      'save': initialSave(helmet),
    };
    list.add(doc);
    await _store(list);
    return _summary(doc);
  }

  @override
  Future<void> deleteCharacter(String id) async {
    final list = await _load();
    list.removeWhere((c) => c['id'] == id);
    await _store(list);
  }

  @override
  Future<CharacterSummary> getCharacter(String id) async {
    final c = (await _load()).where((c) => c['id'] == id).firstOrNull;
    if (c == null) throw ApiError(404, t('Personagem não encontrado.'));
    return _summary(c, withSave: true);
  }

  @override
  Future<void> putSave(String id, Object? save) async {
    final list = await _load();
    for (final c in list) {
      if (c['id'] == id && save is Map) {
        final old = (c['save'] as Map?)?['updatedAt'] as num? ?? 0;
        final now = save['updatedAt'] as num? ?? 0;
        if (now > old) c['save'] = save;
      }
    }
    await _store(list);
  }

  static ApiError get _onlineOnly => ApiError(0, t('Disponível só jogando online.'));

  @override
  Future<(String, String)?> version() async => null;
  @override
  Future<ShopInfo> shop() async => throw _onlineOnly;
  @override
  Future<String> shopCheckout(String pack) async => throw _onlineOnly;
  @override
  Future<(int, List<String>)> shopPerk(String perk) async => throw _onlineOnly;
  @override
  Future<(List<MarketListing>, List<MarketListing>)> market(String id) async => throw _onlineOnly;
  @override
  Future<(Transfer, MarketListing)> marketCreate(String id, String item, int qty, int price) async => throw _onlineOnly;
  @override
  Future<Transfer> marketBuy(String id, String listing, int qty) async => throw _onlineOnly;
  @override
  Future<Transfer> marketCancel(String id, String listing) async => throw _onlineOnly;
  @override
  Future<PlayerProfile> playerProfile(String name) async => throw _onlineOnly;
  @override
  Future<List<FriendInfo>> friends(String id) async => [];
  @override
  Future<(String, bool)> addFriend(String id, String name) async => throw _onlineOnly;
  @override
  Future<void> acceptFriend(String id, String fid) async => throw _onlineOnly;
  @override
  Future<void> removeFriend(String id, String fid) async => throw _onlineOnly;
  @override
  Future<List<Transfer>> transfers(String id) async => [];
  @override
  Future<void> ackTransfer(String id, String tid) async {}
}

/// Nome da zona, para os cartões de personagem.
String zoneLabel(String zone) => zoneName(zone);
