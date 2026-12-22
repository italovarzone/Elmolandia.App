import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../audio/sfx.dart';
import '../core/config.dart';
import '../core/gear.dart';
import '../core/items.dart';
import '../core/phases.dart';
import '../core/powers.dart';
import '../core/state.dart';
import '../core/transfer.dart';
import '../i18n/i18n.dart';
import '../net/api.dart';
import '../net/realtime.dart';
import 'theme.dart';

Backend get _api => state.backend!;

String _err(Object e) => e is ApiError ? e.message : t('Algo deu errado. Tente de novo.');
String _offline(Object e) => e is ApiError ? e.message : t('Sem conexão com o servidor.');

/// Campo numérico pequeno.
class _NumField extends StatelessWidget {
  final TextEditingController ctrl;
  final String label;
  final double width;
  const _NumField(this.ctrl, this.label, {this.width = 90});
  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: TextField(
      controller: ctrl,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      decoration: InputDecoration(labelText: label, isDense: true),
    ),
  );
}

Widget _row(String id, String title, String detail, List<Widget> actions) => Padding(
  padding: const EdgeInsets.only(bottom: 6),
  child: boxed(
    child: Row(
      children: [
        ItemIcon(id, size: 36),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              Hint(detail, size: 11),
            ],
          ),
        ),
        Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: actions),
      ],
    ),
  ),
);

// ======================================================================
// Banca dos jogadores (Mercadão)
// ======================================================================

const int _maxListings = 10;
const int _maxUnitPrice = 1000000;

String _timeLeft(int at) {
  final min = math.max(0, ((at - DateTime.now().millisecondsSinceEpoch) / 60000).floor());
  if (min >= 2880) return t('{n} dias', {'n': (min / 1440).ceil()});
  if (min >= 120) return '${min ~/ 60} h';
  return '$min min';
}

/// O que a peça é, para quem olha o anúncio.
String _describe(String id) {
  final g = gear[id];
  if (g != null) return '${slotLabel(g.slot)} · ${g.kit} · ${t('Nv {n}', {'n': g.level})} · ${describeStats(g.stats)}';
  return items[id]!.description;
}

enum _MarketTab { comprar, vender, minhas }

class MarketPanel extends StatefulWidget {
  final VoidCallback onClose;
  const MarketPanel({super.key, required this.onClose});
  @override
  State<MarketPanel> createState() => _MarketPanelState();
}

class _MarketPanelState extends State<MarketPanel> {
  _MarketTab _tab = _MarketTab.comprar;
  List<MarketListing> _listings = [];
  List<MarketListing> _mine = [];
  bool _loaded = false;
  String _filter = '';
  String? _selected;
  String _note = '';
  bool _noteError = false;
  bool _busy = false;
  Timer? _timer;
  StreamSubscription<NetEvent>? _sub;
  final _qty = TextEditingController();
  final _price = TextEditingController();
  final Map<String, TextEditingController> _buyQty = {};

  @override
  void initState() {
    super.initState();
    _load();
    // outros jogadores compram e anunciam enquanto a janela está aberta
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _load());
    _sub = net.events.listen((e) {
      if (e is NetTransfer && e.type == 'market-tx') _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final (listings, mine) = await _api.market(state.character.id);
      _listings = listings;
      _mine = mine;
      _loaded = true;
    } catch (e) {
      _note = _offline(e);
      _noteError = true;
    }
    if (mounted) setState(() {});
  }

  void _say(String text, [bool error = false]) {
    sfx.play(error ? 'error' : 'coins');
    setState(() {
      _note = text;
      _noteError = error;
    });
  }

  /// Grava o save, pede ao servidor, aplica a transferência devolvida e recarrega a lista.
  Future<bool> _act(Future<Transfer> Function() task, String done) async {
    if (_busy) return false;
    _busy = true;
    var ok = false;
    try {
      await state.flush();
      final tx = await task();
      await state.settleTransfer(tx);
      _say(done);
      ok = true;
    } catch (e) {
      _say(_err(e), true);
    } finally {
      _busy = false;
    }
    await _load();
    return ok;
  }

  Widget _buyTab() {
    final words = _filter.toLowerCase().trim();
    final list = _listings
        .where((l) => items.containsKey(l.item) && (words.isEmpty || '${items[l.item]!.name} ${l.seller}'.toLowerCase().contains(words)))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          decoration: InputDecoration(hintText: t('Buscar item ou vendedor'), prefixIcon: const Icon(Icons.search)),
          onChanged: (v) => setState(() => _filter = v),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: list.isEmpty
              ? Hint(
                  !_loaded
                      ? t('Carregando...')
                      : words.isNotEmpty
                      ? t('Nada com esse nome.')
                      : t('A banca está vazia. Que tal ser o primeiro a vender?'),
                )
              : ListView(
                  children: [
                    for (final l in list)
                      () {
                        final qty = l.qty > 1 ? (_buyQty[l.id] ??= TextEditingController(text: '1')) : null;
                        Future<void> buy() async {
                          final n = qty != null ? int.tryParse(qty.text) ?? 0 : 1;
                          final name = items[l.item]!.name;
                          if (n < 1 || n > l.qty) return _say(t('Escolha de 1 a {n}.', {'n': l.qty}), true);
                          final total = n * l.price;
                          if (state.data.gold < total) return _say(t('Moedas insuficientes.'), true);
                          if (!state.canReceive([], [TransferItem(l.item, n)])) {
                            return _say(t('Abra espaço na mochila para comprar.'), true);
                          }
                          if (!await confirmDialog(
                            context,
                            t('Comprar {n}× {name} de {seller} por {total} moedas?', {
                              'n': n,
                              'name': name,
                              'seller': l.seller,
                              'total': fmtInt(total),
                            }),
                            ok: t('Comprar'),
                          )) {
                            return;
                          }
                          await _act(
                            () => _api.marketBuy(state.character.id, l.id, n),
                            t('Você comprou {n}× {name}.', {'n': n, 'name': name}),
                          );
                        }

                        return _row(
                          l.item,
                          '${items[l.item]!.name} ×${l.qty}',
                          t('{seller} · sai em {time} · {info}', {
                            'seller': l.seller,
                            'time': _timeLeft(l.expiresAt),
                            'info': _describe(l.item),
                          }),
                          [
                            if (qty != null) _NumField(qty, t('Quantidade'), width: 70),
                            WoodButton('● ${t('{n} cada', {'n': fmtInt(l.price)})}', kind: BtnKind.primary, fontSize: 12, onPressed: buy),
                          ],
                        );
                      }(),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _sellTab() {
    final counts = <String, int>{};
    for (final s in state.data.inventory) {
      if (s != null) counts[s.id] = (counts[s.id] ?? 0) + s.qty;
    }
    if (_selected != null && !counts.containsKey(_selected)) _selected = null;
    if (counts.isEmpty) return Hint(t('Sua mochila está vazia. Peças vestidas precisam ser tiradas antes de vender.'));
    final bag = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final e in counts.entries)
          GestureDetector(
            onTap: () => setState(() {
              _selected = e.key;
              _qty.text = '${e.value}';
              _price.text = '${math.max(1, items[e.key]!.sell * 2)}';
            }),
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: Palette.wood2,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: _selected == e.key ? Palette.gold : Palette.wood3, width: 2),
              ),
              child: Stack(
                children: [
                  Center(child: ItemIcon(e.key, size: 36)),
                  if (e.value > 1)
                    Positioned(
                      right: 3,
                      bottom: 1,
                      child: Text('${e.value}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
    Widget form = Hint(t('Escolha um item da mochila para anunciar.'));
    final id = _selected;
    if (id != null) {
      final have = counts[id]!;
      Future<void> sell() async {
        final q = int.tryParse(_qty.text) ?? 0;
        final p = int.tryParse(_price.text) ?? 0;
        if (q < 1 || q > have) return _say(t('Estoque: escolha de 1 a {n}.', {'n': have}), true);
        if (p < 1 || p > _maxUnitPrice) return _say(t('Preço: de 1 a {n} moedas.', {'n': fmtInt(_maxUnitPrice)}), true);
        if (_mine.length >= _maxListings) return _say(t('Limite de {n} anúncios.', {'n': _maxListings}), true);
        final ok = await _act(
          () async => (await _api.marketCreate(state.character.id, id, q, p)).$1,
          t('{name} à venda por 7 dias.', {'name': items[id]!.name}),
        );
        if (ok && mounted) setState(() => _selected = null);
      }

      form = boxed(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              items[id]!.name,
              style: const TextStyle(fontWeight: FontWeight.bold, color: Palette.gold),
            ),
            Hint(t('{info} O Mercador Bento paga {n}.', {'info': _describe(id), 'n': fmtInt(items[id]!.sell)}), size: 11),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                _NumField(_qty, t('Estoque')),
                _NumField(_price, t('Preço por unidade'), width: 140),
                WoodButton(t('Pôr à venda por 7 dias'), kind: BtnKind.primary, onPressed: sell),
              ],
            ),
          ],
        ),
      );
    }
    return ListView(
      children: [
        Hint(
          t(
            'O item sai da mochila e fica na banca por 7 dias. Não vendeu, ele volta para você. As moedas chegam mesmo com você fora do jogo.',
          ),
        ),
        const SizedBox(height: 8),
        bag,
        const SizedBox(height: 10),
        form,
      ],
    );
  }

  Widget _mineTab() {
    if (_mine.isEmpty) return Hint(_loaded ? t('Você não tem nada à venda agora.') : t('Carregando...'));
    return ListView(
      children: [
        for (final l in _mine.where((l) => items.containsKey(l.item)))
          _row(
            l.item,
            '${items[l.item]!.name} ×${l.qty}',
            t('{n} moedas cada · sai em {time}', {'n': fmtInt(l.price), 'time': _timeLeft(l.expiresAt)}),
            [
              WoodButton(
                t('Retirar'),
                fontSize: 12,
                onPressed: () {
                  if (!state.canReceive([], [TransferItem(l.item, l.qty)])) return _say(t('Abra espaço na mochila para retirar.'), true);
                  _act(() => _api.marketCancel(state.character.id, l.id), t('{name} voltou para você.', {'name': items[l.item]!.name}));
                },
              ),
            ],
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        Widget tab(_MarketTab id, String label) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: WoodButton(
              label,
              fontSize: 12,
              expand: true,
              selected: _tab == id,
              onPressed: () => setState(() {
                _tab = id;
                _note = '';
              }),
            ),
          ),
        );
        return GameFrame(
          maxWidth: 760,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PanelTop(
                onClose: widget.onClose,
                title: Row(
                  children: [
                    Expanded(child: Text(t('Banca dos Jogadores'))),
                    Text('● ${fmtInt(state.data.gold)}  ', style: const TextStyle(fontSize: 14)),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  tab(_MarketTab.comprar, t('Comprar')),
                  tab(_MarketTab.vender, t('Vender')),
                  tab(_MarketTab.minhas, t('Minhas vendas ({a}/{b})', {'a': _mine.length, 'b': _maxListings})),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: switch (_tab) {
                  _MarketTab.comprar => _buyTab(),
                  _MarketTab.vender => _sellTab(),
                  _MarketTab.minhas => _mineTab(),
                },
              ),
              PanelNote(_note, color: _noteError ? Palette.danger : Palette.ok),
            ],
          ),
        );
      },
    );
  }
}

// ======================================================================
// Amigos
// ======================================================================

/// Trocas só valem no mesmo lugar (qualquer trecho dele).
bool _samePlace(String? a, String b) {
  if (a == null) return false;
  final pa = phaseOf(a), pb = phaseOf(b);
  return pa != 0 || pb != 0 ? pa == pb : a == b;
}

/// "há 5 min", "há 3 h", "há 2 dias".
String _ago(int? ms) {
  if (ms == null || ms == 0) return t('nunca entrou');
  final min = ((DateTime.now().millisecondsSinceEpoch - ms) / 60000).floor();
  if (min < 2) return t('visto agora há pouco');
  if (min < 60) return t('visto há {n} min', {'n': min});
  final hours = min ~/ 60;
  if (hours < 24) return t('visto há {n} h', {'n': hours});
  final days = hours ~/ 24;
  return days == 1 ? t('visto há 1 dia') : t('visto há {n} dias', {'n': days});
}

class FriendsPanel extends StatefulWidget {
  final VoidCallback onClose;
  final void Function(String name) onTrade;
  const FriendsPanel({super.key, required this.onClose, required this.onTrade});
  @override
  State<FriendsPanel> createState() => _FriendsPanelState();
}

class _FriendsPanelState extends State<FriendsPanel> {
  List<FriendInfo> _list = [];
  bool _loaded = false;
  String _note = '';
  Timer? _timer;
  StreamSubscription<NetEvent>? _sub;
  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _load());
    _sub = net.events.listen((e) {
      if (e is NetSocial || e is NetJoin || e is NetLeave) _load();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      _list = await _api.friends(state.character.id);
      _loaded = true;
    } catch (e) {
      _note = _offline(e);
    }
    if (mounted) setState(() {});
  }

  Future<void> _act(Future<String?> Function() task) async {
    try {
      final msg = await task();
      if (msg != null) _note = msg;
      await _load();
    } catch (e) {
      if (mounted) setState(() => _note = _err(e));
    }
  }

  Future<void> _add(String name) => _act(() async {
    final (n, accepted) = await _api.addFriend(state.character.id, name);
    return accepted ? t('Agora você e {name} são amigos!', {'name': n}) : t('Pedido de amizade enviado para {name}.', {'name': n});
  });

  Widget _who(String name, String detail, bool online) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(shape: BoxShape.circle, color: online ? Palette.ok : const Color(0xff6a5a48)),
      ),
      const SizedBox(width: 6),
      Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(width: 6),
      Hint(detail, size: 11),
    ],
  );

  Widget _line(Widget who, String? where, List<Widget> actions) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: boxed(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 4,
        children: [
          who,
          if (where != null) Hint(where, size: 11),
          Wrap(spacing: 6, children: actions),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final me = state.character.id;
    final friends = _list.where((f) => !f.pending).toList()
      ..sort(
        (a, b) =>
            (b.online ? 1 : 0) - (a.online ? 1 : 0) != 0 ? (b.online ? 1 : 0) - (a.online ? 1 : 0) : (b.lastSeen ?? 0) - (a.lastSeen ?? 0),
      );
    final incoming = _list.where((f) => f.pending && f.incoming).toList();
    final outgoing = _list.where((f) => f.pending && !f.incoming).toList();
    final friendNames = _list.map((f) => f.name.toLowerCase()).toSet();
    final nearby = net.roster.values.where((p) => p.id != net.myId).toList();
    Widget section(String title, List<Widget> rows, [String? empty]) {
      if (rows.isEmpty && empty == null) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: Text(
              title,
              style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold, fontSize: 15),
            ),
          ),
          if (rows.isEmpty) Hint(empty!) else ...rows,
        ],
      );
    }

    void submit() {
      final n = _name.text.trim();
      if (n.isNotEmpty) _add(n);
    }

    return GameFrame(
      maxWidth: 720,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelTop(
            onClose: widget.onClose,
            title: Text.rich(
              TextSpan(
                text: t('Amigos'),
                children: [
                  TextSpan(
                    text: '  ${t('{n} online', {'n': friends.where((f) => f.online).length})}',
                    style: const TextStyle(fontSize: 13, color: Palette.muted, fontWeight: FontWeight.normal),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _name,
                  maxLength: 14,
                  decoration: InputDecoration(hintText: t('nome do personagem'), counterText: ''),
                  onSubmitted: (_) => submit(),
                ),
              ),
              const SizedBox(width: 8),
              WoodButton(t('Adicionar'), kind: BtnKind.primary, onPressed: submit),
            ],
          ),
          Expanded(
            child: ListView(
              children: [
                section(t('Pedidos recebidos'), [
                  for (final f in incoming)
                    _line(_who(f.name, '${classLabel(f.helmet)} · ${t('Nv {n}', {'n': f.level})}', f.online), null, [
                      WoodButton(
                        t('Aceitar'),
                        kind: BtnKind.primary,
                        fontSize: 12,
                        onPressed: () => _act(() async {
                          await _api.acceptFriend(me, f.id);
                          return t('Agora você e {name} são amigos!', {'name': f.name});
                        }),
                      ),
                      WoodButton(
                        t('Recusar'),
                        fontSize: 12,
                        onPressed: () => _act(() async {
                          await _api.removeFriend(me, f.id);
                          return null;
                        }),
                      ),
                    ]),
                ]),
                section(t('Seus amigos'), [
                  for (final f in friends)
                    _line(
                      _who(f.name, '${classLabel(f.helmet)} · ${t('Nv {n}', {'n': f.level})}', f.online),
                      f.online ? t('jogando em {place}', {'place': f.zone != null ? zoneName(f.zone!) : '...'}) : _ago(f.lastSeen),
                      [
                        if (f.online)
                          WoodButton(
                            t('Trocar item'),
                            fontSize: 12,
                            onPressed: _samePlace(f.zone, state.data.zone) ? () => widget.onTrade(f.name) : null,
                          ),
                        WoodButton(
                          t('Remover'),
                          kind: BtnKind.danger,
                          fontSize: 12,
                          onPressed: () async {
                            if (await confirmDialog(context, t('Desfazer a amizade com {name}?', {'name': f.name}), ok: t('Remover'))) {
                              await _act(() async {
                                await _api.removeFriend(me, f.id);
                                return null;
                              });
                            }
                          },
                        ),
                      ],
                    ),
                ], _loaded ? t('Nenhum amigo ainda. Adicione alguém pelo nome do personagem.') : t('Carregando...')),
                section(t('Pedidos enviados'), [
                  for (final f in outgoing)
                    _line(_who(f.name, '${classLabel(f.helmet)} · ${t('Nv {n}', {'n': f.level})}', false), t('esperando resposta'), [
                      WoodButton(
                        t('Cancelar'),
                        fontSize: 12,
                        onPressed: () => _act(() async {
                          await _api.removeFriend(me, f.id);
                          return null;
                        }),
                      ),
                    ]),
                ]),
                section(t('Aqui por perto'), [
                  for (final p in nearby)
                    _line(_who(p.name, classLabel(p.h), true), null, [
                      if (!friendNames.contains(p.name.toLowerCase()))
                        WoodButton(t('Adicionar'), fontSize: 12, onPressed: () => _add(p.name)),
                      WoodButton(t('Trocar item'), fontSize: 12, onPressed: () => widget.onTrade(p.name)),
                    ]),
                ], net.online ? t('Ninguém mais aqui agora.') : t('Sem conexão com o servidor de jogo.')),
              ],
            ),
          ),
          PanelNote(_note),
        ],
      ),
    );
  }
}

// ======================================================================
// Troca entre jogadores
// ======================================================================

const int _maxStacks = 8;

class TradePanel extends StatefulWidget {
  final String partner;
  final ValueListenable<TradeState> view;
  const TradePanel({super.key, required this.partner, required this.view});
  @override
  State<TradePanel> createState() => _TradePanelState();
}

class _TradePanelState extends State<TradePanel> {
  int _gold = 0;
  final List<TransferItem> _items = [];
  String _note = '';
  bool _waiting = false;
  Timer? _send;
  final _goldCtrl = TextEditingController(text: '0');

  @override
  void initState() {
    super.initState();
    widget.view.addListener(_onView);
  }

  @override
  void dispose() {
    widget.view.removeListener(_onView);
    _send?.cancel();
    super.dispose();
  }

  void _onView() => setState(() => _waiting = false);

  int _offered(String id) => _items.where((x) => x.id == id).fold(0, (a, x) => a + x.qty);

  /// Mudou a oferta: manda ao servidor logo em seguida (junta toques rápidos).
  void _changed() {
    setState(() => _note = '');
    _send?.cancel();
    _send = Timer(const Duration(milliseconds: 250), () => net.tradeOffer(TradeOffer(_gold, List.of(_items))));
  }

  void _addStack(String id, int qty) {
    final have = state.countItem(id) - _offered(id);
    final add = math.min(qty, have);
    if (add <= 0) return;
    final i = _items.indexWhere((x) => x.id == id);
    if (i >= 0) {
      _items[i] = TransferItem(id, _items[i].qty + add);
    } else if (_items.length >= _maxStacks) {
      setState(() => _note = t('No máximo {n} tipos de item por troca.', {'n': _maxStacks}));
      return;
    } else {
      _items.add(TransferItem(id, add));
    }
    _changed();
  }

  void _take(String id, int qty) {
    final i = _items.indexWhere((x) => x.id == id);
    if (i < 0) return;
    final left = _items[i].qty - qty;
    if (left <= 0) {
      _items.removeAt(i);
    } else {
      _items[i] = TransferItem(id, left);
    }
    _changed();
  }

  Future<void> _confirm() async {
    if (!state.canReceive(_items, widget.view.value.theirs.items)) {
      setState(() => _note = t('Sem espaço na mochila para o que vai chegar.'));
      return;
    }
    setState(() => _waiting = true);
    // o servidor confere o save salvo: manda o mais recente antes de confirmar
    await state.flush();
    net.tradeOk();
  }

  Widget _list(int gold, List<TransferItem> list, bool mine) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '● ${t('{n} moedas', {'n': fmtInt(gold)})}',
        style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold),
      ),
      if (list.isEmpty) Hint(mine ? t('Toque nos itens da mochila para oferecer.') : t('Nada ainda.')),
      for (final it in list)
        Row(
          children: [
            ItemIcon(it.id, size: 26),
            const SizedBox(width: 6),
            Expanded(child: Text(items[it.id]?.name ?? it.id, overflow: TextOverflow.ellipsis)),
            Text('×${it.qty}'),
            if (mine) ...[
              if (it.qty > 1)
                IconButton(icon: const Icon(Icons.remove, size: 18), onPressed: () => _take(it.id, 1), tooltip: t('Tirar um')),
              IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => _take(it.id, it.qty), tooltip: t('Tirar da oferta')),
            ],
          ],
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final v = widget.view.value;
    final bag = Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        for (final s in state.data.inventory)
          if (s == null)
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: const Color(0x33000000), borderRadius: BorderRadius.circular(5)),
            )
          else
            Opacity(
              opacity: state.countItem(s.id) - _offered(s.id) > 0 ? 1 : 0.4,
              child: GestureDetector(
                onTap: () => _addStack(s.id, s.qty),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Palette.wood2,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: Palette.wood3),
                  ),
                  child: Stack(
                    children: [
                      Center(child: ItemIcon(s.id, size: 30)),
                      if (s.qty > 1)
                        Positioned(
                          right: 2,
                          bottom: 0,
                          child: Text('${s.qty}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
                        ),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
    Widget side(String title, bool ok, List<Widget> children) => boxed(
      border: ok ? Palette.ok : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold),
                ),
              ),
              if (ok) Text(t('✓ confirmado'), style: const TextStyle(color: Palette.ok)),
            ],
          ),
          const SizedBox(height: 6),
          ...children,
        ],
      ),
    );
    final mine = side(t('Você oferece'), v.okMine, [
      Row(
        children: [
          _NumField(_goldCtrl, t('Moedas'), width: 120),
          const SizedBox(width: 8),
          Hint(t('de {n}', {'n': fmtInt(state.data.gold)})),
          const SizedBox(width: 8),
          WoodButton(
            'OK',
            fontSize: 12,
            onPressed: () {
              _gold = (int.tryParse(_goldCtrl.text) ?? 0).clamp(0, state.data.gold);
              _goldCtrl.text = '$_gold';
              _changed();
            },
          ),
        ],
      ),
      const SizedBox(height: 6),
      _list(_gold, _items, true),
      const SizedBox(height: 8),
      Text(t('Sua mochila'), style: const TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 4),
      bag,
    ]);
    final theirs = side(t('{name} oferece', {'name': widget.partner}), v.okTheirs, [_list(v.theirs.gold, v.theirs.items, false)]);
    final wide = MediaQuery.sizeOf(context).width > 700;
    return GameFrame(
      maxWidth: 860,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelTop(
            onClose: net.tradeCancel,
            title: Text.rich(
              TextSpan(
                text: t('Troca'),
                children: [
                  TextSpan(
                    text: '  ${t('com {name}', {'name': widget.partner})}',
                    style: const TextStyle(fontSize: 13, color: Palette.muted, fontWeight: FontWeight.normal),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView(
              children: [
                if (wide)
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: mine),
                        const SizedBox(width: 8),
                        Expanded(child: theirs),
                      ],
                    ),
                  )
                else ...[
                  mine,
                  const SizedBox(height: 8),
                  theirs,
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),
          Hint(t('Mudou a oferta, as confirmações caem. A troca fecha quando os dois confirmam.')),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              WoodButton(t('Cancelar'), kind: BtnKind.danger, onPressed: net.tradeCancel),
              const SizedBox(width: 8),
              WoodButton(
                v.okMine ? t('Esperando o outro...') : t('Confirmar troca'),
                kind: BtnKind.primary,
                onPressed: v.okMine || _waiting ? null : _confirm,
              ),
            ],
          ),
          PanelNote(_note, color: Palette.danger),
        ],
      ),
    );
  }
}

// ======================================================================
// Perfil de outro jogador
// ======================================================================

class ProfilePanel extends StatefulWidget {
  final String name;
  final VoidCallback onClose;
  final void Function(String name) onTrade;
  const ProfilePanel({super.key, required this.name, required this.onClose, required this.onTrade});
  @override
  State<ProfilePanel> createState() => _ProfilePanelState();
}

class _ProfilePanelState extends State<ProfilePanel> {
  PlayerProfile? _p;
  String _error = '';
  String _note = '';

  @override
  void initState() {
    super.initState();
    _api
        .playerProfile(widget.name)
        .then((p) {
          if (mounted) setState(() => _p = p);
        })
        .catchError((Object e) {
          if (mounted) setState(() => _error = _offline(e));
        });
  }

  Future<void> _add(PlayerProfile p) async {
    try {
      final (n, accepted) = await _api.addFriend(state.character.id, p.name);
      _note = accepted ? t('Agora você e {name} são amigos!', {'name': n}) : t('Pedido de amizade enviado para {name}.', {'name': n});
    } catch (e) {
      _note = _err(e);
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    Widget body;
    if (p == null) {
      body = Hint(_error.isNotEmpty ? _error : t('Carregando...'));
    } else {
      final s = statsOf(p.helmet, p.level, p.equipment, p.attributes, p.powers);
      final worn = [
        for (final slot in gearSlots)
          (slot, p.equipment[slot.name] is String && isGearId(p.equipment[slot.name] as String) ? gear[p.equipment[slot.name]]! : null),
      ];
      final gearKey = worn.map((w) => w.$2 != null ? w.$2!.tier.toRadixString(36) : '0').join();
      final pw = powers.values
          .where((d) => d.helmet == p.helmet && (d.base || ((p.powers[d.id.name] as num?) ?? 0) > 0))
          .map((d) => d.name)
          .join(' · ');
      Widget stat(String label, String value) => SizedBox(
        width: 200,
        child: Row(
          children: [
            Expanded(child: Hint(label)),
            Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
      );
      body = ListView(
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 10,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: const Color(0x55000000), borderRadius: BorderRadius.circular(10)),
                child: HeroPreview(helmet: p.helmet, look: p.appearance, gearKey: gearKey, scale: 3),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${classLabel(p.helmet)} · ${t('Nv {n}', {'n': p.level})}',
                    style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 12,
                    runSpacing: 2,
                    direction: Axis.vertical,
                    children: [
                      stat(t('Vida'), fmtInt(s.hp)),
                      stat(t('Mana'), fmtInt(s.mp)),
                      stat(t('Ataque'), fmtInt(s.attack)),
                      stat(t('Crítico'), pct(s.crit)),
                      stat(t('Dano recebido'), pct(s.taken)),
                      stat(t('Velocidade'), fmtInt(s.speed)),
                      stat(t('Ataques'), '+${pct(s.attackSpeed)}'),
                      stat(t('Mana por segundo'), s.regen.toStringAsFixed(1).replaceAll('.', ',')),
                      stat(t('Monstros derrotados'), fmtInt(p.kills)),
                      stat(t('Missões concluídas'), fmtInt(p.quests)),
                    ],
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            s.fullKit ? t('Equipamento (kit completo)') : t('Equipamento'),
            style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          for (final (slot, g) in worn)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  if (g != null) ItemIcon(g.id, size: 28) else const SizedBox(width: 28),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(g?.name ?? t('Nada vestido'), style: const TextStyle(fontWeight: FontWeight.bold)),
                        Hint(g != null ? '${slotLabel(slot)} · ${describeStats(g.stats)}' : slotLabel(slot), size: 11),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Text(
            t('Poderes'),
            style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold),
          ),
          Text(pw),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              WoodButton(t('Adicionar amigo'), onPressed: () => _add(p)),
              WoodButton(t('Trocar item'), kind: BtnKind.primary, onPressed: () => widget.onTrade(p.name)),
            ],
          ),
        ],
      );
    }
    return GameFrame(
      maxWidth: 640,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelTop(onClose: widget.onClose, title: Text(widget.name)),
          const SizedBox(height: 6),
          Expanded(child: body),
          PanelNote(_note),
        ],
      ),
    );
  }
}

// ======================================================================
// Loja de elmoneys
// ======================================================================

class ElmoneyShopPanel extends StatefulWidget {
  final VoidCallback onClose;
  final void Function(int elmoney)? onBalance;
  const ElmoneyShopPanel({super.key, required this.onClose, this.onBalance});
  @override
  State<ElmoneyShopPanel> createState() => _ElmoneyShopPanelState();
}

class _ElmoneyShopPanelState extends State<ElmoneyShopPanel> {
  ShopInfo? _info;
  String _note = '';
  bool _busy = false;
  bool _accepted = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    // o pagamento acontece fora do jogo: o saldo aparece aqui assim que for confirmado
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      _info = await _api.shop();
      widget.onBalance?.call(_info!.elmoney);
    } catch (e) {
      _note = _offline(e);
    }
    if (mounted) setState(() {});
  }

  Future<void> _buyPack(String id) async {
    if (_busy || !_accepted) return;
    setState(() => _busy = true);
    try {
      final url = await _api.shopCheckout(id);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      _note = t('Pague na aba da LivePix. Os elmoneys aparecem aqui assim que o pagamento for confirmado.');
    } catch (e) {
      _note = _err(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _buyPerk(String id) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await _api.shopPerk(id);
      _note = t('Teleporte liberado para sempre! Use na aba Extras, na janela do personagem.');
      await _load();
    } catch (e) {
      _note = _err(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    Widget body;
    if (info == null) {
      body = Hint(t('Carregando...'));
    } else {
      final owned = info.owned.contains('teleporte');
      final price = info.perks['teleporte'] ?? 0;
      final missing = math.max(0, price - info.elmoney);
      final packs = info.packs.entries.toList();
      body = ListView(
        children: [
          boxed(
            child: Row(
              children: [
                const Icon(Icons.diamond, color: Color(0xff7fe0ff), size: 40),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Hint(t('Seu saldo')),
                    Text(
                      fmtInt(info.elmoney),
                      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold, color: Palette.gold),
                    ),
                    Hint(t('elmoneys')),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            t('Vantagens permanentes'),
            style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 4),
          boxed(
            border: owned ? Palette.ok : null,
            child: Row(
              children: [
                const Icon(Icons.auto_awesome, color: Color(0xffb08cff), size: 36),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Hint(t('Para sempre'), size: 11, color: Palette.gold),
                      Text(t('Teleporte permanente'), style: const TextStyle(fontWeight: FontWeight.bold)),
                      Hint(
                        t(
                          'Viaje na hora para o acampamento de qualquer lugar que você já explorou. Vale para sempre, em todos os personagens da conta.',
                        ),
                        size: 11,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (owned)
                  Hint(t('Comprado: use na aba Extras'), color: Palette.ok)
                else
                  Column(
                    children: [
                      WoodButton(
                        '◆ ${fmtInt(price)}',
                        kind: BtnKind.primary,
                        onPressed: missing > 0 || _busy ? null : () => _buyPerk('teleporte'),
                      ),
                      if (missing > 0) Hint(t('Faltam {n} elmoneys', {'n': fmtInt(missing)}), size: 11),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            t('Comprar elmoneys'),
            style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold, fontSize: 15),
          ),
          CheckboxListTile(
            value: _accepted,
            onChanged: (v) => setState(() => _accepted = v ?? false),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(
              t(
                'Li e concordo: elmoneys são itens digitais, entregues logo após a confirmação do pagamento, e só valem dentro do jogo. Esta compra não tem reembolso, exceto nos casos previstos em lei. Menores de idade precisam da autorização dos responsáveis.',
              ),
              style: const TextStyle(fontSize: 12),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < packs.length; i++)
                Opacity(
                  opacity: _accepted ? 1 : 0.5,
                  child: Container(
                    width: 140,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Palette.wood2,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Palette.wood3, width: 2),
                    ),
                    child: Column(
                      children: [
                        if (packs[i].value.$2 == price) Hint(t('Paga o teleporte'), size: 10, color: Palette.gold),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (var k = 0; k < math.min(i + 1, 4); k++) const Icon(Icons.diamond, color: Color(0xff7fe0ff), size: 20),
                          ],
                        ),
                        Text(fmtInt(packs[i].value.$2), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                        Hint(t('elmoneys'), size: 11),
                        const SizedBox(height: 6),
                        WoodButton(
                          'R\$ ${(packs[i].value.$1 / 100).toStringAsFixed(2).replaceAll('.', ',')}',
                          kind: BtnKind.primary,
                          fontSize: 12,
                          onPressed: !_accepted || _busy ? null : () => _buyPack(packs[i].key),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          if (!_accepted) Padding(padding: const EdgeInsets.only(top: 6), child: Hint(t('Marque a caixa acima para liberar a compra.'))),
          const SizedBox(height: 8),
          Hint(t('O pagamento é feito na LivePix, em outra aba. Elmoneys ficam na sua conta e só valem dentro do jogo.')),
          if (info.contact.isNotEmpty) Hint(t('Problema com uma compra? Fale com {email}', {'email': info.contact})),
        ],
      );
    }
    return GameFrame(
      maxWidth: 720,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelTop(
            onClose: widget.onClose,
            title: Row(
              children: [
                Expanded(child: Text(t('Loja'))),
                const Icon(Icons.diamond, color: Color(0xff7fe0ff), size: 18),
                Text(' ${fmtInt(info?.elmoney ?? 0)}  ', style: const TextStyle(fontSize: 14)),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Expanded(child: body),
          PanelNote(_note),
        ],
      ),
    );
  }
}
