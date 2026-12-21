import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/appearance.dart';
import '../core/config.dart';
import 'api.dart';

/// Dados públicos de outro jogador, como o servidor manda.
class RemoteInfo {
  final int id;
  final String name;
  final Appearance look;
  HelmetId h;
  double x, y;
  int f;
  String fr;
  double arm;
  String g;

  RemoteInfo({
    required this.id,
    required this.name,
    required this.look,
    required this.h,
    required this.x,
    required this.y,
    required this.f,
    required this.fr,
    required this.arm,
    required this.g,
  });

  factory RemoteInfo.fromJson(Map<String, dynamic> j) => RemoteInfo(
        id: (j['id'] as num).toInt(),
        name: j['name']?.toString() ?? '',
        look: Appearance.clamp(j['look']),
        h: helmetFromName(j['h']?.toString()) ?? HelmetId.guerreiro,
        x: (j['x'] as num?)?.toDouble() ?? 0,
        y: (j['y'] as num?)?.toDouble() ?? 0,
        f: (j['f'] as num?)?.toInt() == -1 ? -1 : 1,
        fr: j['fr']?.toString() ?? 'idle',
        arm: (j['arm'] as num?)?.toDouble() ?? 0,
        g: j['g']?.toString() ?? '00000',
      );
}

class LocalNetState {
  final int x, y, f, arm;
  final String fr, h, g;
  const LocalNetState({required this.x, required this.y, required this.f, required this.fr, required this.arm, required this.h, required this.g});
  Map<String, Object> toJson() => {'t': 's', 'x': x, 'y': y, 'f': f, 'fr': fr, 'arm': arm, 'h': h, 'g': g};
}

sealed class NetEvent {}

class NetStatus extends NetEvent {
  final bool online;
  NetStatus(this.online);
}

class NetRoom extends NetEvent {
  final List<RemoteInfo> players;
  NetRoom(this.players);
}

class NetJoin extends NetEvent {
  final RemoteInfo player;
  NetJoin(this.player);
}

class NetLeave extends NetEvent {
  final int id;
  NetLeave(this.id);
}

class NetState extends NetEvent {
  final List<List<dynamic>> list;
  NetState(this.list);
}

class NetChat extends NetEvent {
  final int id;
  final String name;
  final String text;
  NetChat(this.id, this.name, this.text);
}

class NetError extends NetEvent {
  final String text;
  NetError(this.text);
}

/// Conexão de tempo real com o servidor (/ws), no mesmo protocolo da versão web.
class Realtime {
  int myId = 0;
  bool online = false;
  final Map<int, RemoteInfo> roster = {};
  String rosterZone = '';

  final _events = StreamController<NetEvent>.broadcast();
  Stream<NetEvent> get events => _events.stream;

  WebSocketChannel? _ws;
  StreamSubscription<dynamic>? _sub;
  Backend? _backend;
  String _characterId = '';
  String _zone = '';
  bool _wantOpen = false;
  bool _ready = false;
  int _retries = 0;
  Timer? _retryTimer;

  void connect(Backend backend, String characterId, String zone) {
    _backend = backend;
    _characterId = characterId;
    _zone = zone;
    _wantOpen = backend.realtimeUri != null;
    if (!_wantOpen) return;
    if (_ws != null) {
      _send({'t': 'join', 'character': characterId, 'zone': zone});
      return;
    }
    _open();
  }

  void disconnect() {
    _wantOpen = false;
    _retryTimer?.cancel();
    _sub?.cancel();
    _ws?.sink.close(1000);
    _ws = null;
    _ready = false;
    online = false;
    roster.clear();
    rosterZone = '';
  }

  void setZone(String zone) {
    if (zone == _zone) return;
    _zone = zone;
    _send({'t': 'zone', 'zone': zone});
  }

  void sendState(LocalNetState s) => _send(s.toJson());
  void chat(String text) => _send({'t': 'chat', 'text': text});

  void _send(Map<String, Object?> msg) {
    if (_ws == null || !_ready) return;
    try {
      _ws!.sink.add(jsonEncode(msg));
    } catch (_) {}
  }

  Future<void> _open() async {
    final backend = _backend;
    final uri = backend?.realtimeUri;
    if (backend == null || uri == null || !_wantOpen || backend.token.isEmpty) return;
    final ws = WebSocketChannel.connect(uri, protocols: ['elmos', backend.token]);
    _ws = ws;
    try {
      await ws.ready;
    } catch (_) {
      if (_ws == ws) _closed(ws, null);
      return;
    }
    if (_ws != ws) return;
    _ready = true;
    _retries = 0;
    ws.sink.add(jsonEncode({'t': 'join', 'character': _characterId, 'zone': _zone}));
    _sub = ws.stream.listen(
      (data) => _onMessage(data),
      onDone: () => _closed(ws, ws.closeCode),
      onError: (_) => _closed(ws, null),
      cancelOnError: true,
    );
  }

  void _onMessage(dynamic data) {
    Map<String, dynamic> msg;
    try {
      msg = jsonDecode(data.toString()) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    switch (msg['t']) {
      case 'welcome':
        myId = (msg['id'] as num).toInt();
      case 'room':
        online = true;
        roster.clear();
        final players = (msg['players'] as List).map((p) => RemoteInfo.fromJson(p as Map<String, dynamic>)).toList();
        for (final p in players) {
          roster[p.id] = p;
        }
        rosterZone = msg['zone']?.toString() ?? '';
        _events.add(NetStatus(true));
        _events.add(NetRoom(players));
      case 'join':
        final p = RemoteInfo.fromJson(msg['player'] as Map<String, dynamic>);
        roster[p.id] = p;
        _events.add(NetJoin(p));
      case 'leave':
        final id = (msg['id'] as num).toInt();
        roster.remove(id);
        _events.add(NetLeave(id));
      case 's':
        final list = (msg['p'] as List).cast<List<dynamic>>();
        for (final e in list) {
          final r = roster[(e[0] as num).toInt()];
          if (r == null) continue;
          r.x = (e[1] as num).toDouble();
          r.y = (e[2] as num).toDouble();
          r.f = (e[3] as num).toInt();
          r.fr = e[4].toString();
          r.arm = (e[5] as num).toDouble();
          r.h = helmetFromName(e[6]?.toString()) ?? r.h;
          if (e.length > 7 && e[7] is String) r.g = e[7] as String;
        }
        _events.add(NetState(list));
      case 'chat':
        _events.add(NetChat((msg['id'] as num).toInt(), msg['name']?.toString() ?? '', msg['text']?.toString() ?? ''));
      case 'error':
        _events.add(NetError(msg['error']?.toString() ?? 'Erro no multijogador.'));
    }
  }

  void _closed(WebSocketChannel ws, int? code) {
    if (_ws != ws) return;
    _ws = null;
    _ready = false;
    _sub?.cancel();
    online = false;
    roster.clear();
    rosterZone = '';
    _events.add(NetStatus(false));
    if (!_wantOpen || code == 4000) {
      if (code == 4000) _events.add(NetError('Seu personagem entrou em outra aba ou dispositivo.'));
      return;
    }
    final delay = math.min(15000, 1000 * math.pow(2, _retries++).toInt());
    _retryTimer = Timer(Duration(milliseconds: delay), _open);
  }
}

final Realtime net = Realtime();
