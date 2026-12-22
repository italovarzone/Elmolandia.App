import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../audio/sfx.dart';
import '../core/config.dart';
import '../core/graphics.dart';
import '../core/items.dart';
import '../core/powers.dart';
import '../core/state.dart';
import '../i18n/i18n.dart';
import '../i18n/server.dart';
import '../core/transfer.dart';
import '../net/api.dart';
import '../net/realtime.dart';
import '../game/world.dart';
import 'dialogue.dart';
import 'options.dart';
import 'panels.dart';
import 'quests.dart';
import 'social.dart';
import 'theme.dart';
import 'toast.dart';

enum _Overlay { none, character, shop, bank, options, chat, quests, market, dialogue, friends, profile, trade, elmoney, help, changelog }

/// Tela do jogo: o mundo (Flame) com a HUD, os controles de toque e os painéis por cima.
/// Online o mundo nunca pausa: os painéis só tiram os comandos do herói.
class GameScreen extends StatefulWidget {
  final Future<void> Function() onExit;
  final Future<void> Function(Lang lang) onLanguage;
  const GameScreen({super.key, required this.onExit, required this.onLanguage});
  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with WidgetsBindingObserver {
  final WorldGame game = WorldGame();
  final FocusNode _focus = FocusNode();
  _Overlay _overlay = _Overlay.none;
  PanelTab _tab = PanelTab.inventario;
  ShopVendor _vendor = ShopVendor.bento;
  int _shopPhase = 0;
  NpcId _npc = NpcId.bento;
  void Function(bool accepted)? _dialogueDone;
  String _profile = '';
  String _partner = '';
  final ValueNotifier<TradeState> _trade = ValueNotifier(const TradeState(TradeOffer.empty, TradeOffer.empty, false, false));
  bool _shopOn = false;
  bool _started = false;
  final Set<LogicalKeyboardKey> _held = {};
  QuestNotices? _notices;
  StreamSubscription<NetEvent>? _netSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    game.hooks = WorldHooks(
      openShop: (vendor, phase) {
        _vendor = vendor;
        _shopPhase = phase;
        _open(_Overlay.shop);
      },
      openBank: () => _open(_Overlay.bank),
      openQuests: () => _open(_Overlay.quests),
      openMarket: () => _open(_Overlay.market),
      openDialogue: (npc, done) {
        _npc = npc;
        _dialogueDone = done;
        _open(_Overlay.dialogue);
      },
      openProfile: (name) {
        _profile = name;
        _open(_Overlay.profile);
      },
      onLevelUp: game.celebrateLevel,
    );
    state.lookVersion.addListener(_onLook);
    _notices = QuestNotices(game.celebrateLevel);
    _netSub = net.events.listen(_onNet);
    _checkShop();
  }

  void _onLook() => game.refreshLook();

  /// A loja só aparece quando o servidor está vendendo.
  Future<void> _checkShop() async {
    final api = state.backend;
    if (api == null || api.isLocal) return;
    try {
      final info = await api.shop();
      if (mounted) setState(() => _shopOn = info.enabled);
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    state.lookVersion.removeListener(_onLook);
    _notices?.dispose();
    _netSub?.cancel();
    toasts.clear();
    game.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused || s == AppLifecycleState.detached || s == AppLifecycleState.hidden) {
      game.input.releaseAll();
      sfx.stopAll();
      state.save();
      unawaited(state.flush());
    } else if (s == AppLifecycleState.resumed && _started) {
      sfx.setAmbience(game.zone.theme);
      sfx.music(game.zone.theme);
    }
  }

  void _start() {
    if (_started) return;
    _started = true;
    game.start(zoneId: state.data.zone, spot: state.data.spot);
  }

  bool get _busy => _overlay != _Overlay.none && _overlay != _Overlay.chat;

  void _open(_Overlay o, {PanelTab? tab}) {
    game.input.releaseAll();
    if (o != _Overlay.chat && o != _Overlay.dialogue) {
      sfx.play(switch (o) {
        _Overlay.shop || _Overlay.market => 'shopOpen',
        _Overlay.bank => 'bankOpen',
        _Overlay.quests => 'questOpen',
        _ => 'open',
      });
    }
    setState(() {
      _overlay = o;
      if (tab != null) _tab = tab;
    });
    game.uiOpen = o != _Overlay.none && o != _Overlay.chat;
  }

  void _close() {
    if (_overlay == _Overlay.trade) net.tradeCancel();
    if (_overlay != _Overlay.none && _overlay != _Overlay.chat && _overlay != _Overlay.dialogue) {
      sfx.play(_overlay == _Overlay.bank ? 'bankClose' : 'close');
    }
    setState(() => _overlay = _Overlay.none);
    game.uiOpen = false;
    _focus.requestFocus();
  }

  Future<void> _logout() async {
    state.save();
    await state.flush();
    net.disconnect();
    sfx.stopAll();
    await widget.onExit();
  }

  // ---------- eventos sociais do multijogador ----------

  void _onNet(NetEvent e) {
    if (!mounted) return;
    switch (e) {
      case NetSocial(type: 'friend-on', :final name):
        toasts.show(
          t('{name} entrou no jogo.', {'name': name}),
          title: t('Amigo online'),
          ms: 10000,
          media: const Icon(Icons.people, color: Palette.gold),
          actions: [
            ToastAction(t('Ver amigos'), () {
              if (!_busy) _open(_Overlay.friends);
              return true;
            }, primary: true),
          ],
        );
      case NetSocial(type: 'friend-ok', :final name):
        toasts.show(t('Você e {name} agora são amigos!', {'name': name}), title: t('Amizade'));
      case NetSocial(type: 'friend-req', :final name):
        toasts.show(
          t('{name} quer ser seu amigo.', {'name': name}),
          title: t('Pedido de amizade'),
          actions: [
            ToastAction(t('Ver'), () {
              if (!_busy) _open(_Overlay.friends);
              return true;
            }, primary: true),
          ],
        );
      case NetSocial(type: 'trade-invite', :final name):
        toasts.show(
          t('{name} quer trocar com você.', {'name': name}),
          title: t('Convite de troca'),
          actions: [
            ToastAction(t('Aceitar'), () {
              if (_busy) {
                state.message(t('Feche a janela aberta antes de aceitar a troca.'), 0xff9f8a);
                net.tradeAnswer(name, false);
              } else {
                net.tradeAnswer(name, true);
              }
              return true;
            }, primary: true),
            ToastAction(t('Recusar'), () {
              net.tradeAnswer(name, false);
              return true;
            }),
          ],
        );
      case NetSocial(type: 'trade-open', :final name):
        // outra janela aberta (o jogador abriu algo enquanto esperava): cancela para não embolar
        if (_busy) {
          net.tradeCancel();
          state.message(t('Feche a janela aberta para poder trocar.'), 0xff9f8a);
          return;
        }
        _partner = name;
        _trade.value = const TradeState(TradeOffer.empty, TradeOffer.empty, false, false);
        _open(_Overlay.trade);
      case NetTradeState(:final state):
        _trade.value = state;
      case NetTransfer(type: 'trade-done', :final tx):
        _tradeDone(tx);
      case NetTransfer(type: 'market-tx', :final tx):
        // alguém comprou da sua banca, ou o anúncio venceu: chega na hora, onde quer que você esteja
        if (tx.note != null) toasts.show(serverText(tx.note), title: t('Mercadão'), ms: 9000);
        sfx.play('coins');
        state.settleTransfer(tx).catchError((_) {});
      case NetTradeClosed(:final reason):
        if (_overlay == _Overlay.trade) {
          setState(() => _overlay = _Overlay.none);
          game.uiOpen = false;
        }
        state.message(reason != null ? t('Troca cancelada: {reason}', {'reason': reason}) : t('Troca cancelada.'), 0xff9f8a);
      case NetVersion(:final min):
        if (_older(appVersion, min)) {
          toasts.show(
            t('Saiu uma versão nova do jogo. Atualize o aplicativo para continuar jogando online.'),
            title: t('Atualização'),
            ms: 0,
          );
        }
      default:
        break;
    }
  }

  /// a < b em versões "x.y.z".
  static bool _older(String a, String b) {
    final pa = a.split('.').map((x) => int.tryParse(x) ?? 0).toList();
    final pb = b.split('.').map((x) => int.tryParse(x) ?? 0).toList();
    for (var i = 0; i < 3; i++) {
      final x = i < pa.length ? pa[i] : 0, y = i < pb.length ? pb[i] : 0;
      if (x != y) return x < y;
    }
    return false;
  }

  Future<void> _tradeDone(Transfer tx) async {
    if (_overlay == _Overlay.trade) {
      setState(() => _overlay = _Overlay.none);
      game.uiOpen = false;
    }
    state.applyTransfer(tx);
    sfx.play('coins');
    final got = tx.items.where((it) => it.qty > 0).length;
    final gold = tx.gold;
    state.message(
      '${t('Troca com {name} concluída!', {'name': tx.partner})}${gold != 0 ? t(' Moedas: {n}.', {'n': '${gold > 0 ? '+' : ''}$gold'}) : ''}${got > 0 ? t(' {n} item(ns) recebido(s).', {'n': got}) : ''}',
      0xffcf5a,
    );
    // grava já e confirma no servidor (se cair antes, ela é aplicada no próximo login, uma vez só)
    try {
      await state.flush();
      await state.backend?.ackTransfer(state.character.id, tx.id);
    } catch (_) {}
  }

  void _requestTrade(String name) {
    _close();
    net.tradeRequest(name);
    state.message(t('Convite de troca enviado para {name}.', {'name': name}), 0x9fe0ff);
  }

  // ---------- teclado (para jogar no navegador ou com teclado físico) ----------

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    final down = e is KeyDownEvent || e is KeyRepeatEvent;
    final first = e is KeyDownEvent;
    final k = e.logicalKey;
    final input = game.input;
    if (_overlay != _Overlay.none) {
      if (first && k == LogicalKeyboardKey.escape) _close();
      return KeyEventResult.ignored;
    }
    bool any(List<LogicalKeyboardKey> ks) => ks.contains(k);
    // um toque rápido (aperta e solta no mesmo quadro) ainda precisa chegar ao jogo
    void hold(void Function(bool v) set) {
      if (down) {
        _held.add(k);
        set(true);
      } else {
        _held.remove(k);
        Future<void>.delayed(const Duration(milliseconds: 40), () {
          if (!_held.contains(k)) set(false);
        });
      }
    }

    if (any([LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.keyA])) {
      hold((v) => input.left = v);
    } else if (any([LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.keyD])) {
      hold((v) => input.right = v);
    } else if (any([LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.keyW])) {
      hold((v) => input.up = v);
    } else if (any([LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.keyS])) {
      hold((v) => input.down = v);
    } else if (k == LogicalKeyboardKey.space) {
      hold((v) => input.jump = v);
    } else if (any([LogicalKeyboardKey.keyJ, LogicalKeyboardKey.keyZ])) {
      hold((v) => input.attack = v);
    } else if (!first) {
      return KeyEventResult.handled;
    } else if (any([LogicalKeyboardKey.keyC, LogicalKeyboardKey.keyK])) {
      input.powers.add(PowerKey.K);
    } else if (k == LogicalKeyboardKey.keyR) {
      input.powers.add(PowerKey.R);
    } else if (k == LogicalKeyboardKey.keyF) {
      input.powers.add(PowerKey.F);
    } else if (any([LogicalKeyboardKey.shiftLeft, LogicalKeyboardKey.shiftRight, LogicalKeyboardKey.keyL])) {
      input.dash = true;
    } else if (k == LogicalKeyboardKey.keyE) {
      input.interact = true;
    } else if (k == LogicalKeyboardKey.digit1) {
      input.quick.add(0);
    } else if (k == LogicalKeyboardKey.digit2) {
      input.quick.add(1);
    } else if (k == LogicalKeyboardKey.keyI) {
      _open(_Overlay.character, tab: PanelTab.inventario);
    } else if (k == LogicalKeyboardKey.keyO) {
      _open(_Overlay.character, tab: PanelTab.atributos);
    } else if (k == LogicalKeyboardKey.keyP) {
      _open(_Overlay.character, tab: PanelTab.poderes);
    } else if (k == LogicalKeyboardKey.keyB) {
      _open(_Overlay.character, tab: PanelTab.bestiario);
    } else if (k == LogicalKeyboardKey.keyM) {
      _open(_Overlay.quests);
    } else if (k == LogicalKeyboardKey.keyH) {
      _open(_Overlay.help);
    } else if (k == LogicalKeyboardKey.enter) {
      _openChat();
    } else if (k == LogicalKeyboardKey.escape) {
      _open(_Overlay.options);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _openChat() {
    if (!net.online) {
      state.message(t('Chat indisponível: multijogador desconectado.'), 0xaaaaaa);
      return;
    }
    _open(_Overlay.chat);
  }

  void _openFriends() {
    if (state.backend?.isLocal ?? true) {
      state.message(t('Amigos e trocas precisam do servidor: entre com uma conta online.'), 0xaaaaaa);
      return;
    }
    _open(_Overlay.friends);
  }

  @override
  Widget build(BuildContext context) {
    final overlay = switch (_overlay) {
      _Overlay.none => null,
      _Overlay.character => CharacterPanel(initial: _tab, onClose: _close, onDrop: net.online ? game.dropSlot : null),
      _Overlay.shop => ShopPanel(vendor: _vendor, phase: _shopPhase, onClose: _close),
      _Overlay.bank => BankPanel(onClose: _close),
      _Overlay.quests => QuestPanel(onClose: _close, onLevels: game.celebrateLevel),
      _Overlay.market => MarketPanel(onClose: _close),
      _Overlay.friends => FriendsPanel(onClose: _close, onTrade: _requestTrade),
      _Overlay.profile => ProfilePanel(name: _profile, onClose: _close, onTrade: _requestTrade),
      _Overlay.trade => TradePanel(partner: _partner, view: _trade),
      _Overlay.elmoney => ElmoneyShopPanel(onClose: _close),
      _Overlay.help => HelpPanel(onClose: _close),
      _Overlay.changelog => ChangelogPanel(onClose: _close),
      _Overlay.dialogue => DialoguePanel(
        npc: _npc,
        onDone: (accepted) {
          final done = _dialogueDone;
          _close();
          done?.call(accepted);
        },
      ),
      _Overlay.options => OptionsPanel(
        onResume: _close,
        onLogout: _logout,
        onHelp: () => _open(_Overlay.help),
        onChangelog: () => _open(_Overlay.changelog),
        onLanguage: (l) async {
          if (!await confirmDialog(context, t('Para trocar o idioma, o jogo volta ao login. Seu progresso fica salvo.'), ok: t('Trocar'))) {
            return;
          }
          state.save();
          await state.flush();
          net.disconnect();
          sfx.stopAll();
          await widget.onLanguage(l);
        },
      ),
      _Overlay.chat => ChatInput(onClose: _close, onSend: (text) => net.chat(text)),
    };
    final dim = overlay != null && _overlay != _Overlay.chat && _overlay != _Overlay.dialogue;
    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: false,
      body: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: LayoutBuilder(
          builder: (context, c) {
            WidgetsBinding.instance.addPostFrameCallback((_) => _start());
            return Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTapUp: (d) => game.tapAt(d.localPosition.dx, d.localPosition.dy),
                  child: RepaintBoundary(child: GameWidget(game: game, autofocus: false)),
                ),
                RepaintBoundary(child: Hud(game: game)),
                if ((_overlay == _Overlay.none || _overlay == _Overlay.chat))
                  TouchControls(
                    game: game,
                    shopOn: _shopOn,
                    onMenu: (tab) => _open(_Overlay.character, tab: tab),
                    onQuests: () => _open(_Overlay.quests),
                    onFriends: _openFriends,
                    onOptions: () => _open(_Overlay.options),
                    onChat: _openChat,
                    onShop: () => _open(_Overlay.elmoney),
                  ),
                if (dim) const ModalBarrier(color: Color(0x8c000000), dismissible: false),
                ?overlay,
                const ToastHost(),
              ],
            );
          },
        ),
      ),
    );
  }
}

// ---------- HUD ----------

class _LogLine {
  final String text;
  final int color;
  int count = 1;
  DateTime at = DateTime.now();
  _LogLine(this.text, this.color);
}

class Hud extends StatefulWidget {
  final WorldGame game;
  const Hud({super.key, required this.game});
  @override
  State<Hud> createState() => _HudState();
}

class _HudState extends State<Hud> {
  final List<_LogLine> _log = [];
  StreamSubscription<GameMessage>? _sub;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _sub = state.messages.listen(_push);
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      final before = _log.length;
      _log.removeWhere((l) => DateTime.now().difference(l.at).inMilliseconds > 5300);
      if (_log.length != before && mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  void _push(GameMessage m) {
    setState(() {
      if (_log.isNotEmpty && _log.first.text == m.text) {
        _log.first
          ..count += 1
          ..at = DateTime.now();
        return;
      }
      _log.insert(0, _LogLine(m.text, m.color));
      while (_log.length > 5) {
        _log.removeLast();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    return IgnorePointer(
      child: ListenableBuilder(
        listenable: Listenable.merge([state, game.hudTick, game.zoneLabel, game.roomCount, game.netOnline, state.syncStatus]),
        builder: (context, _) {
          final h = state.helmet;
          final p = state.progress;
          final maxed = p.level >= maxLevel;
          final a = state.attrPointsFree;
          final pw = state.powerPointsFree;
          final now = game.now;
          final count = game.roomCount.value;
          final pad = MediaQuery.paddingOf(context);
          return Stack(
            children: [
              // painel do herói
              Positioned(
                left: 8 + pad.left,
                top: 8,
                child: Container(
                  width: 286,
                  padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
                  decoration: BoxDecoration(color: const Color(0x73000000), borderRadius: BorderRadius.circular(8)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          TexImage('icone_${h.id.name}', scale: 1.2),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${state.character.name} · ${h.name} ${t('Nv {n}', {'n': p.level})}',
                              overflow: TextOverflow.ellipsis,
                              style: _stroke(12, const Color(0xfffff7c2)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      _Bar(state.hp / state.maxHp, const Color(0xffe0414f), 'HP ${state.hp.ceil()}/${state.maxHp}'),
                      _Bar(state.mp / state.maxMp, const Color(0xff3f7fe0), 'MP ${state.mp.floor()}/${state.maxMp}'),
                      _Bar(
                        maxed ? 1 : p.xp / state.xpNeeded,
                        const Color(0xffe6c34d),
                        maxed ? t('XP máximo') : 'XP ${p.xp}/${state.xpNeeded}',
                      ),
                      Row(
                        children: [
                          Text('● ${state.data.gold}', style: _stroke(13, Palette.gold)),
                          const SizedBox(width: 10),
                          if (a > 0 || pw > 0)
                            Flexible(
                              child: Text(
                                '★ ${a > 0 ? t('{n} atributo', {'n': a}) : ''}${a > 0 && pw > 0 ? ' · ' : ''}${pw > 0 ? t('{n} poder', {'n': pw}) : ''}',
                                overflow: TextOverflow.ellipsis,
                                style: _stroke(11, Palette.focus),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              // mensagens
              Positioned(
                left: 10 + pad.left,
                top: 122,
                width: 420,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final l in _log)
                      AnimatedOpacity(
                        duration: const Duration(milliseconds: 600),
                        opacity: DateTime.now().difference(l.at).inMilliseconds > 4500 ? 0 : 1,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 2),
                          child: Text(l.count > 1 ? '${l.text} (×${l.count})' : l.text, style: _stroke(12, hexColor(l.color))),
                        ),
                      ),
                  ],
                ),
              ),
              // fase e conexão
              Positioned(
                top: 8,
                left: 0,
                right: 0,
                child: Column(
                  children: [
                    Text(game.zoneLabel.value, style: _stroke(15, Palette.sky)),
                    Text(
                      game.netOnline.value
                          ? '● ${count == 1 ? t('1 jogador aqui') : t('{n} jogadores aqui', {'n': count})}'
                          : (state.backend?.isLocal ?? true)
                          ? t('Modo offline')
                          : t('○ Multijogador desconectado'),
                      style: _stroke(11, game.netOnline.value ? Palette.sky : const Color(0xffaaaaaa)),
                    ),
                    if (state.syncStatus.value.isNotEmpty) Text(state.syncStatus.value, style: _stroke(10, const Color(0xffaaaaaa))),
                  ],
                ),
              ),
              // bônus ativo
              if (game.buffUntil > now)
                Positioned(
                  bottom: 70,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Text(
                      '${t('Grito de Guerra')} ${((game.buffUntil - now) / 1000).toStringAsFixed(1)}s',
                      style: _stroke(13, const Color(0xffff9f8a)),
                    ),
                  ),
                ),
              if (graphics.showFps)
                Positioned(
                  bottom: 4,
                  left: 0,
                  right: 0,
                  child: Center(child: Text('${game.fps.round()} FPS', style: _stroke(11, Palette.ok))),
                ),
            ],
          );
        },
      ),
    );
  }
}

TextStyle _stroke(double size, Color color) => TextStyle(
  fontSize: size,
  color: color,
  fontWeight: FontWeight.w600,
  shadows: const [
    Shadow(color: Colors.black, offset: Offset(1, 1)),
    Shadow(color: Colors.black, offset: Offset(-1, -1)),
    Shadow(color: Colors.black, offset: Offset(1, -1)),
    Shadow(color: Colors.black, offset: Offset(-1, 1)),
  ],
);

class _Bar extends StatelessWidget {
  final double ratio;
  final Color color;
  final String label;
  const _Bar(this.ratio, this.color, this.label);
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 15,
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 3),
      decoration: BoxDecoration(color: const Color(0xb3000000), borderRadius: BorderRadius.circular(3)),
      padding: const EdgeInsets.all(2),
      child: Stack(
        children: [
          FractionallySizedBox(
            widthFactor: ratio.isFinite ? ratio.clamp(0, 1).toDouble() : 0,
            child: Container(
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(label, style: _stroke(10, Colors.white)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- controles de toque ----------

class TouchControls extends StatelessWidget {
  final WorldGame game;
  final bool shopOn;
  final void Function(PanelTab tab) onMenu;
  final VoidCallback onQuests, onFriends, onOptions, onChat, onShop;
  const TouchControls({
    super.key,
    required this.game,
    required this.shopOn,
    required this.onMenu,
    required this.onQuests,
    required this.onFriends,
    required this.onOptions,
    required this.onChat,
    required this.onShop,
  });

  @override
  Widget build(BuildContext context) {
    final input = game.input;
    final pad = MediaQuery.paddingOf(context);
    final size = MediaQuery.sizeOf(context);
    // botões um pouco menores em telas baixas
    final u = (size.height / 400).clamp(0.8, 1.25);
    final b = (38 * u).clamp(34, 44).toDouble();
    return Stack(
      children: [
        // analógico
        Positioned(
          left: 18 + pad.left,
          bottom: 18,
          child: Joystick(input: input, radius: 62 * u),
        ),
        // menu no topo
        Positioned(
          top: 8,
          right: 8 + pad.right,
          child: ListenableBuilder(
            listenable: Listenable.merge([state, game.netOnline]),
            builder: (_, _) {
              final active = state.data.questsActive.length;
              return Wrap(
                spacing: 6,
                children: [
                  if (game.netOnline.value) _RoundIcon(Icons.chat_bubble_outline, onChat, size: b, tip: t('Chat')),
                  if (shopOn) _RoundIcon(Icons.diamond_outlined, onShop, size: b, tip: t('Loja')),
                  _RoundIcon(Icons.people_outline, onFriends, size: b, tip: t('Amigos')),
                  _RoundIcon(Icons.assignment_outlined, onQuests, size: b, badge: active, badgeColor: Palette.sky, tip: t('Missões')),
                  _RoundIcon(Icons.auto_awesome, () => onMenu(PanelTab.poderes), size: b, badge: state.powerPointsFree, tip: t('Poderes')),
                  _RoundIcon(
                    Icons.backpack_outlined,
                    () => onMenu(PanelTab.inventario),
                    size: b + 4,
                    badge: state.attrPointsFree,
                    tip: t('Personagem'),
                  ),
                  _RoundIcon(Icons.settings, onOptions, size: b, tip: t('Opções')),
                ],
              );
            },
          ),
        ),
        // atalhos de item
        Positioned(
          bottom: 10,
          left: 0,
          right: 0,
          child: Center(
            child: ValueListenableBuilder<int>(
              valueListenable: game.hudTick,
              builder: (_, _, _) => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < quickSlots; i++) ...[
                    _QuickButton(game: game, slot: i, size: 50 * u),
                    if (i < quickSlots - 1) const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          ),
        ),
        // ações
        Positioned(
          right: 14 + pad.right,
          bottom: 14,
          child: ValueListenableBuilder<int>(
            valueListenable: game.hudTick,
            builder: (_, _, _) => Opacity(
              opacity: 0.82,
              child: _ActionCluster(game: game, u: u),
            ),
          ),
        ),
      ],
    );
  }
}

class _ActionCluster extends StatelessWidget {
  final WorldGame game;
  final double u;
  const _ActionCluster({required this.game, required this.u});

  @override
  Widget build(BuildContext context) {
    final input = game.input;
    final big = 84 * u, mid = 64 * u, small = 54 * u;
    final w = 300 * u, h = 250 * u;
    final keys = [PowerKey.K, PowerKey.R, PowerKey.F];
    final dashLeft = (game.dashReadyAt - game.now).clamp(0, 99999).toDouble();
    return SizedBox(
      width: w,
      height: h,
      child: ValueListenableBuilder<String?>(
        valueListenable: game.hint,
        builder: (_, hint, _) => Stack(
          clipBehavior: Clip.none,
          children: [
            // ataque (segurar = continuar atacando)
            Positioned(
              right: mid + 14 * u,
              bottom: 0,
              child: HoldButton(
                size: big,
                color: const Color(0xffc0463a),
                onChange: (v) => input.attack = v,
                child: Icon(Icons.gavel, color: Colors.white, size: big * 0.42),
              ),
            ),
            // pulo
            Positioned(
              right: 0,
              bottom: big * 0.35,
              child: HoldButton(
                size: mid,
                color: const Color(0xff3f7fe0),
                onChange: (v) => input.jump = v,
                child: Icon(Icons.keyboard_double_arrow_up, color: Colors.white, size: mid * 0.5),
              ),
            ),
            // esquiva
            Positioned(
              right: mid * 0.1,
              bottom: big * 0.35 + mid + 10 * u,
              child: HoldButton(
                size: small,
                color: const Color(0xff6b7080),
                onChange: (v) {
                  if (v) input.dash = true;
                },
                cooldown: dashLeft > 0 ? (dashLeft / 1000).toStringAsFixed(1) : null,
                child: Icon(Icons.air, color: Colors.white, size: small * 0.5),
              ),
            ),
            // poderes K R F em arco acima do ataque
            for (var i = 0; i < 3; i++)
              Positioned(
                right: [mid + 22 * u + big, mid + 14 * u + big * 0.85, mid + 14 * u + (big - small) / 2][i],
                bottom: [4 * u, big * 0.85, big + 14 * u][i],
                child: _PowerButton(game: game, keyName: keys[i], size: small),
              ),
            // interação contextual (portal, mercador)
            if (hint != null)
              Positioned(
                right: 0,
                bottom: big * 0.35 + mid + small + 22 * u,
                child: HoldButton(
                  size: small,
                  wide: true,
                  color: const Color(0xffc9873a),
                  onChange: (v) {
                    if (v) input.interact = true;
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text(
                      hint.replaceAll('↑ ', '').replaceAll('W', '').trim(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _stroke(13, Colors.white),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PowerButton extends StatelessWidget {
  final WorldGame game;
  final PowerKey keyName;
  final double size;
  const _PowerButton({required this.game, required this.keyName, required this.size});

  @override
  Widget build(BuildContext context) {
    final def = activePower(state.data.current, keyName);
    final level = state.powerLevel(def.id);
    final left = ((game.cooldownsUntil[def.id] ?? 0) - game.now).clamp(0, 999999).toDouble();
    final total = game.cooldownsTotal[def.id] ?? def.stats(level < 1 ? 1 : level)['cooldown'] ?? 1;
    final frac = left > 0 ? (left / total).clamp(0, 1).toDouble() : 0.0;
    return HoldButton(
      size: size,
      color: hexColor(def.color, level > 0 ? 0.85 : 0.25),
      border: level > 0 ? hexColor(def.color) : const Color(0xff555555),
      fill: frac,
      cooldown: level == 0 ? null : (left > 0 ? (left / 1000).toStringAsFixed(1) : null),
      onChange: (v) {
        if (v) game.input.powers.add(keyName);
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(powerKeyLabel[keyName]!, style: _stroke(size * 0.3, Palette.focus)),
          if (level == 0) Icon(Icons.lock, size: size * 0.26, color: Colors.white70),
          if (level > 0)
            Text(def.name.split(' ').first, maxLines: 1, overflow: TextOverflow.clip, style: _stroke(size * 0.16, Colors.white)),
        ],
      ),
    );
  }
}

class _QuickButton extends StatelessWidget {
  final WorldGame game;
  final int slot;
  final double size;
  const _QuickButton({required this.game, required this.slot, required this.size});
  @override
  Widget build(BuildContext context) {
    final id = state.data.quick[slot];
    final n = id == null ? 0 : state.countItem(id);
    final wait = (game.itemReadyAt - game.now).clamp(0, 99999).toDouble();
    return HoldButton(
      size: size,
      color: const Color(0x99000000),
      border: const Color(0xff8a6a3a),
      radius: 8,
      fill: wait > 0 ? (wait / itemCooldown).clamp(0, 1).toDouble() : 0,
      onChange: (v) {
        if (v) game.input.quick.add(slot);
      },
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (id != null) ItemIcon(id, size: size * 0.62, opacity: n > 0 ? 1 : 0.35),
          Positioned(left: 3, top: 1, child: Text('${slot + 1}', style: _stroke(10, Palette.focus))),
          Positioned(
            right: 3,
            bottom: 1,
            child: Text(id == null ? t('vazio') : '×$n', style: _stroke(10, n > 0 ? Colors.white : const Color(0xff888888))),
          ),
        ],
      ),
    );
  }
}

/// Botão de toque com suporte a vários dedos ao mesmo tempo (Listener, não gesto).
class HoldButton extends StatefulWidget {
  final double size;
  final Color color;
  final Color? border;
  final Widget child;
  final void Function(bool down) onChange;
  final String? cooldown;
  final double fill;
  final bool wide;
  final double? radius;
  const HoldButton({
    super.key,
    required this.size,
    required this.color,
    required this.onChange,
    required this.child,
    this.border,
    this.cooldown,
    this.fill = 0,
    this.wide = false,
    this.radius,
  });
  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton> {
  final Set<int> _pointers = {};

  void _set(int pointer, bool down) {
    final was = _pointers.isNotEmpty;
    if (down) {
      _pointers.add(pointer);
    } else {
      _pointers.remove(pointer);
    }
    final now = _pointers.isNotEmpty;
    if (was != now) {
      if (now) HapticFeedback.selectionClick();
      widget.onChange(now);
      setState(() {});
    }
  }

  @override
  void dispose() {
    if (_pointers.isNotEmpty) widget.onChange(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pressed = _pointers.isNotEmpty;
    final r = widget.radius ?? (widget.wide ? widget.size / 2 : widget.size / 2);
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => _set(e.pointer, true),
      onPointerUp: (e) => _set(e.pointer, false),
      onPointerCancel: (e) => _set(e.pointer, false),
      child: AnimatedScale(
        scale: pressed ? 0.9 : 1,
        duration: const Duration(milliseconds: 60),
        child: Container(
          width: widget.wide ? null : widget.size,
          height: widget.size,
          constraints: widget.wide ? BoxConstraints(minWidth: widget.size, maxWidth: 190) : null,
          decoration: BoxDecoration(
            color: pressed ? Color.lerp(widget.color, Colors.white, 0.25) : widget.color,
            borderRadius: BorderRadius.circular(r),
            border: Border.all(color: widget.border ?? const Color(0xccffffff), width: 2.5),
            boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 6, offset: Offset(0, 2))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(r),
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (widget.fill > 0)
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: widget.size * widget.fill,
                    child: const ColoredBox(color: Color(0x99000000)),
                  ),
                Center(child: widget.child),
                if (widget.cooldown != null) Text(widget.cooldown!, style: _stroke(widget.size * 0.28, Colors.white)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final double size;
  final int badge;
  final Color badgeColor;
  final String? tip;
  const _RoundIcon(this.icon, this.onTap, {this.size = 40, this.badge = 0, this.badgeColor = Palette.gold, this.tip});
  @override
  Widget build(BuildContext context) {
    final btn = GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: const Color(0xb32a1d14),
              shape: BoxShape.circle,
              border: Border.all(color: Palette.border, width: 2),
            ),
            child: Icon(icon, color: Palette.text, size: size * 0.52),
          ),
          if (badge > 0)
            Positioned(
              right: -4,
              top: -4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(color: badgeColor, borderRadius: BorderRadius.circular(9)),
                child: Text(
                  '$badge',
                  style: const TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
            ),
        ],
      ),
    );
    return tip == null ? btn : Tooltip(message: tip!, child: btn);
  }
}

/// Analógico virtual: esquerda/direita andam, cima usa portal/pula, baixo desce.
class Joystick extends StatefulWidget {
  final GameInput input;
  final double radius;
  const Joystick({super.key, required this.input, this.radius = 62});
  @override
  State<Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<Joystick> {
  int? _pointer;
  Offset _knob = Offset.zero;

  void _update(Offset local) {
    final r = widget.radius;
    var d = local - Offset(r, r);
    if (d.distance > r) d = d / d.distance * r;
    final nx = d.dx / r, ny = d.dy / r;
    final input = widget.input;
    input.left = nx < -0.32;
    input.right = nx > 0.32;
    input.up = ny < -0.62;
    input.down = ny > 0.62;
    setState(() => _knob = d);
  }

  void _release() {
    _pointer = null;
    final input = widget.input;
    input.left = input.right = input.up = input.down = false;
    setState(() => _knob = Offset.zero);
  }

  @override
  void dispose() {
    final input = widget.input;
    input.left = input.right = input.up = input.down = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.radius;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) {
        if (_pointer != null) return;
        _pointer = e.pointer;
        _update(e.localPosition);
      },
      onPointerMove: (e) {
        if (e.pointer == _pointer) _update(e.localPosition);
      },
      onPointerUp: (e) {
        if (e.pointer == _pointer) _release();
      },
      onPointerCancel: (e) {
        if (e.pointer == _pointer) _release();
      },
      child: SizedBox(
        width: r * 2,
        height: r * 2,
        child: Stack(
          children: [
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0x40000000),
                border: Border.all(color: const Color(0x99ffffff), width: 2.5),
              ),
            ),
            Positioned(
              left: r + _knob.dx - r * 0.42,
              top: r + _knob.dy - r * 0.42,
              child: Container(
                width: r * 0.84,
                height: r * 0.84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _pointer != null ? const Color(0xccffe9a3) : const Color(0x99ffffff),
                  boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 6)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
