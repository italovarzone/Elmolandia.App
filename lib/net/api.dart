import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/appearance.dart';
import '../core/config.dart';
import '../core/gear.dart';
import '../core/phases.dart';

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
    final owned = (j['owned'] is List ? j['owned'] as List : const []).map((e) => helmetFromName(e?.toString())).whereType<HelmetId>().toList();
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
      zone: j['zone']?.toString() ?? 'vila',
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
}

const String _offlineMsg = 'Servidor indisponível. Confira o endereço do servidor ou jogue no modo offline.';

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
      final msg = data is Map && data['error'] is String ? data['error'] as String : (res.statusCode >= 500 ? _offlineMsg : 'Erro ${res.statusCode}.');
      if (res.statusCode == 401 && _token != null && path != '/auth/login') {
        _token = null;
        _username = null;
      }
      throw ApiError(res.statusCode, msg);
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
        'progress': {for (final h in HelmetId.values) h.name: {'level': 1, 'xp': 0}},
        'zone': 'vila',
        'attributes': {'vida': 0, 'mana': 0, 'recuperacao': 0, 'velocidade': 0, 'agilidade': 0, 'forca': 0},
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
      'zone': save['zone'] ?? 'vila',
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
      throw ApiError(400, 'O nome deve ter de 3 a 14 letras ou números, sem espaços.');
    }
    if (list.length >= maxCharacters) throw ApiError(400, 'Limite de $maxCharacters personagens.');
    if (list.any((c) => (c['name'] as String).toLowerCase() == name.toLowerCase())) {
      throw ApiError(409, 'Já existe um personagem com esse nome.');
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
    if (c == null) throw ApiError(404, 'Personagem não encontrado.');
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
}

/// Nome da zona, para os cartões de personagem.
String zoneLabel(String zone) => zoneName(zone);
