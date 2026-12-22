import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/appearance.dart';
import '../core/config.dart';
import '../core/transfer.dart';
import '../i18n/i18n.dart';
import '../i18n/server.dart';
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

  /// Equipamento vestido (ver gearKey).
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
  final int x, y, f;
  final double arm;
  final String fr, h, g;
  const LocalNetState({
    required this.x,
    required this.y,
    required this.f,
    required this.fr,
    required this.arm,
    required this.h,
    required this.g,
  });
  Map<String, Object> toJson() => {'t': 's', 'x': x, 'y': y, 'f': f, 'fr': fr, 'arm': (arm * 100).round() / 100, 'h': h, 'g': g};
}

/// Posição de um monstro vinda do anfitrião: índice, x, y, direção, quadro e se está dando o bote.
class MobPos {
  final int i;
  final double x, y;
  final int f, frame;
  final bool lunge;
  const MobPos(this.i, this.x, this.y, this.f, this.frame, [this.lunge = false]);
  List<Object> toJson() => [i, x.round(), y.round(), f, frame, if (lunge) 1];
  static MobPos fromJson(List<dynamic> e) => MobPos(
    (e[0] as num).toInt(),
    (e[1] as num).toDouble(),
    (e[2] as num).toDouble(),
    (e[3] as num).toInt() == -1 ? -1 : 1,
    (e[4] as num).toInt(),
    e.length > 5 && e[5] == 1,
  );
}

/// Item largado no chão por algum jogador (some sozinho em 2 minutos).
class GroundItem {
  final String gid;
  final String item;
  final int qty;
  final double x, y;
  const GroundItem(this.gid, this.item, this.qty, this.x, this.y);
  static GroundItem fromJson(Object? j) {
    final m = j as Map;
    return GroundItem(
      m['gid'].toString(),
      m['item'].toString(),
      (m['qty'] as num).toInt(),
      (m['x'] as num).toDouble(),
      (m['y'] as num).toDouble(),
    );
  }
}

/// Oferta numa troca: moedas e pilhas de itens.
class TradeOffer {
  final int gold;
  final List<TransferItem> items;
  const TradeOffer(this.gold, this.items);
  static const empty = TradeOffer(0, []);
  static TradeOffer fromJson(Object? j) {
    if (j is! Map) return empty;
    return TradeOffer((j['gold'] as num?)?.toInt() ?? 0, [
      for (final it in (j['items'] is List ? j['items'] as List : const []))
        if (it is Map) TransferItem(it['id'].toString(), (it['qty'] as num).toInt()),
    ]);
  }
}

/// Situação da troca, do ponto de vista de quem recebe.
class TradeState {
  final TradeOffer mine, theirs;
  final bool okMine, okTheirs;
  const TradeState(this.mine, this.theirs, this.okMine, this.okTheirs);
}

/// Ataque ou poder de um jogador, para os outros da zona verem.
class HeroAction {
  /// slash, arrow, fan, pierce, rain, fire, ice, nova, meteor, spin, cry, charge, dash, power
  final String k;
  final Map<String, Object?> data;
  const HeroAction(this.k, [this.data = const {}]);
  double? num_(String key) => (data[key] as num?)?.toDouble();
  Map<String, Object?> toJson() => {'t': 'act', 'k': k, ...data};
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

class NetInfo extends NetEvent {
  final String text;
  NetInfo(this.text);
}

class NetVersion extends NetEvent {
  final String version, min;
  NetVersion(this.version, this.min);
}

class NetHost extends NetEvent {
  final int id;
  NetHost(this.id);
}

/// Golpe confirmado num monstro compartilhado.
class NetMobHit extends NetEvent {
  final int i, hp, by, d, slow, knock;
  NetMobHit(this.i, this.hp, this.by, this.d, this.slow, this.knock);
}

/// Monstro derrubado: quem deu o golpe final e quem ajudou.
class NetMobDead extends NetEvent {
  final int i, by;
  final List<int> assist;
  NetMobDead(this.i, this.by, this.assist);
}

class NetMobRespawn extends NetEvent {
  final int i;
  NetMobRespawn(this.i);
}

class NetMobPos extends NetEvent {
  final List<MobPos> list;
  NetMobPos(this.list);
}

class NetFx extends NetEvent {
  final String kind;
  final int i;
  NetFx(this.kind, this.i);
}

class NetAct extends NetEvent {
  final int id;
  final HeroAction action;
  NetAct(this.id, this.action);
}

class NetGround extends NetEvent {}

class NetGot extends NetEvent {
  final String item;
  final int qty;
  NetGot(this.item, this.qty);
}

/// friend-on, friend-req, friend-ok, trade-invite, trade-open: um nome.
class NetSocial extends NetEvent {
  final String type;
  final String name;
  NetSocial(this.type, this.name);
}

class NetTradeState extends NetEvent {
  final TradeState state;
  NetTradeState(this.state);
}

/// trade-done ou market-tx.
class NetTransfer extends NetEvent {
  final String type;
  final Transfer tx;
  NetTransfer(this.type, this.tx);
}

class NetTradeClosed extends NetEvent {
  final String? reason;
  NetTradeClosed(this.reason);
}

/// Conexão de tempo real com o servidor (/ws), no mesmo protocolo da versão web.
class Realtime {
  int myId = 0;
  bool online = false;

  /// Quem está na zona atual (mantido aqui porque a lista pode chegar antes do mundo estar pronto).
  final Map<int, RemoteInfo> roster = {};

  /// Zona cuja lista está em roster.
  String rosterZone = '';

  /// Quem move os monstros da zona (o anfitrião).
  int hostId = 0;

  /// Itens largados no chão da zona atual (por gid).
  final Map<String, GroundItem> ground = {};

  /// Estado dos monstros quando entramos na zona: [índice, vida, ms até renascer]; null se ninguém registrou ainda.
  List<List<int>>? mobs;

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
      _send({'t': 'join', 'character': characterId, 'zone': zone, 'v': appVersion});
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
    hostId = 0;
    mobs = null;
    ground.clear();
  }

  void setZone(String zone) {
    if (zone == _zone) return;
    _zone = zone;
    _send({'t': 'zone', 'zone': zone});
  }

  void sendState(LocalNetState s) => _send(s.toJson());
  void chat(String text) => _send({'t': 'chat', 'text': text});

  /// O anfitrião move os monstros, então os outros dependem dele.
  bool get isHost => online && hostId == myId;

  /// Lista dos monstros da zona (índice, vida máxima, renascimento), mandada por quem chega primeiro.
  void registerMobs(String zone, List<List<int>> list) => _send({'t': 'mobs', 'zone': zone, 'list': list});

  /// Golpe num monstro compartilhado; o servidor confirma a vida para todos.
  void mobHit(int i, double damage, double slowMs, int knockDir) =>
      _send({'t': 'hit', 'i': i, 'd': math.max(0, damage.round()), 's': slowMs.round(), 'k': knockDir});

  /// Anfitrião: posições dos monstros para os outros jogadores.
  void sendMobs(List<MobPos> list) => _send({'t': 'mp', 'p': list.map((m) => m.toJson()).toList()});

  /// Larga um item no chão da zona (o item já saiu da mochila).
  void dropItem(String item, int qty, double x, double y) => _send({'t': 'drop', 'item': item, 'qty': qty, 'x': x.round(), 'y': y.round()});

  /// Pede para pegar um item do chão; o servidor entrega ('got') a quem pedir primeiro.
  void pickItem(String gid) => _send({'t': 'pick', 'gid': gid});

  void tradeRequest(String name) => _send({'t': 'trade-req', 'name': name});
  void tradeAnswer(String from, bool yes) => _send({'t': 'trade-answer', 'from': from, 'yes': yes});
  void tradeOffer(TradeOffer offer) =>
      _send({'t': 'trade-offer', 'gold': offer.gold, 'items': offer.items.map((i) => i.toJson()).toList()});
  void tradeOk() => _send({'t': 'trade-ok'});
  void tradeCancel() => _send({'t': 'trade-cancel'});

  /// Anfitrião: efeito visível para todos (pisão do chefe).
  void mobFx(String kind, int i) => _send({'t': 'fx', 'k': kind, 'i': i});

  /// Ataque ou poder usado aqui, para quem está na mesma zona ver.
  void act(HeroAction action) => _send(action.toJson());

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
    // o token vai como subprotocolo para não aparecer na URL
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
    ws.sink.add(jsonEncode({'t': 'join', 'character': _characterId, 'zone': _zone, 'v': appVersion}));
    _sub = ws.stream.listen(
      (data) => _onMessage(data),
      onDone: () => _closed(ws, ws.closeCode),
      onError: (_) => _closed(ws, null),
      cancelOnError: true,
    );
  }

  int _i(Object? v) => (v as num?)?.toInt() ?? 0;

  void _onMessage(dynamic data) {
    Map<String, dynamic> msg;
    try {
      msg = jsonDecode(data.toString()) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final type = msg['t'];
    switch (type) {
      case 'welcome':
        myId = _i(msg['id']);
      case 'version':
        _events.add(NetVersion(msg['version'].toString(), msg['min'].toString()));
      case 'room':
        online = true;
        roster.clear();
        final players = (msg['players'] as List).map((p) => RemoteInfo.fromJson(p as Map<String, dynamic>)).toList();
        for (final p in players) {
          roster[p.id] = p;
        }
        rosterZone = msg['zone']?.toString() ?? '';
        hostId = _i(msg['host']);
        mobs = msg['mobs'] is List ? [for (final e in msg['mobs'] as List) (e as List).map(_i).toList()] : null;
        _events.add(NetStatus(true));
        _events.add(NetRoom(players));
        ground.clear();
        for (final g in (msg['ground'] is List ? msg['ground'] as List : const [])) {
          final gi = GroundItem.fromJson(g);
          ground[gi.gid] = gi;
        }
        _events.add(NetGround());
      case 'join':
        final p = RemoteInfo.fromJson(msg['player'] as Map<String, dynamic>);
        roster[p.id] = p;
        _events.add(NetJoin(p));
      case 'leave':
        final id = _i(msg['id']);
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
        _events.add(NetChat(_i(msg['id']), msg['name']?.toString() ?? '', msg['text']?.toString() ?? ''));
      case 'host':
        hostId = _i(msg['id']);
        _events.add(NetHost(hostId));
      case 'mh':
        _events.add(NetMobHit(_i(msg['i']), _i(msg['hp']), _i(msg['by']), _i(msg['d']), _i(msg['s']), _i(msg['k'])));
      case 'md':
        _events.add(NetMobDead(_i(msg['i']), _i(msg['by']), (msg['a'] is List ? (msg['a'] as List).map(_i).toList() : <int>[])));
      case 'mr':
        _events.add(NetMobRespawn(_i(msg['i'])));
      case 'mp':
        _events.add(NetMobPos([for (final e in msg['p'] as List) MobPos.fromJson(e as List)]));
      case 'fx':
        _events.add(NetFx(msg['k'].toString(), _i(msg['i'])));
      case 'act':
        final m = Map<String, Object?>.from(msg)..remove('t');
        final k = m.remove('k')?.toString() ?? '';
        _events.add(NetAct(_i(m.remove('id')), HeroAction(k, m)));
      case 'error':
        _events.add(NetError(serverText(msg['error']?.toString() ?? t('Erro no multijogador.'))));
      case 'gi':
        final g = GroundItem.fromJson(msg['g']);
        ground[g.gid] = g;
        _events.add(NetGround());
      case 'gr':
        ground.remove(msg['gid']);
        _events.add(NetGround());
      case 'got':
        _events.add(NetGot(msg['item'].toString(), _i(msg['qty'])));
      case 'friend-on' || 'friend-req' || 'friend-ok' || 'trade-invite':
        _events.add(NetSocial(type as String, (msg['name'] ?? msg['from']).toString()));
      case 'trade-open':
        _events.add(NetSocial('trade-open', msg['partner'].toString()));
      case 'trade-state':
        _events.add(
          NetTradeState(
            TradeState(
              TradeOffer.fromJson(msg['mine']),
              TradeOffer.fromJson(msg['theirs']),
              msg['okMine'] == true,
              msg['okTheirs'] == true,
            ),
          ),
        );
      case 'market-tx' || 'trade-done':
        final tx = Transfer.fromJson(msg['tx']);
        if (tx != null) _events.add(NetTransfer(type as String, tx));
      case 'trade-closed':
        _events.add(NetTradeClosed(msg['reason'] != null ? serverText(msg['reason'].toString()) : null));
      case 'info':
        _events.add(NetInfo(serverText(msg['text']?.toString() ?? '')));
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
    hostId = 0;
    mobs = null;
    ground.clear();
    _events.add(NetStatus(false));
    // 4000: o mesmo personagem entrou em outro aparelho; 4426: versão recusada; não insiste
    if (!_wantOpen || code == 4000 || code == 4426) {
      if (code == 4000) _events.add(NetError(t('Seu personagem entrou em outra aba ou dispositivo.')));
      return;
    }
    final delay = math.min(15000, 1000 * math.pow(2, _retries++).toInt());
    _retryTimer = Timer(Duration(milliseconds: delay), _open);
  }
}

final Realtime net = Realtime();
