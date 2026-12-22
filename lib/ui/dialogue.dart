import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../audio/sfx.dart';
import '../core/config.dart';
import '../i18n/i18n.dart';
import 'theme.dart';

class _Story {
  final String _role, _action;
  final double pitch;
  final List<String> _lines;
  const _Story(this._role, this._action, this.pitch, this._lines);
  String get role => t(_role);
  String get action => t(_action);
  List<String> get lines => _lines.map(t).toList();
}

/// Primeira conversa com cada morador: quem é, de onde veio e o que faz nas vilas.
const Map<NpcId, _Story> _stories = {
  NpcId.bento: _Story('Mercador', 'Ver a mercadoria', 0.9, [
    'Ora, ora, um rosto novo! Mercador Bento, ao seu dispor. Cheguei nestas terras há muitos invernos, com uma carroça cheia de panelas... e uma roda quebrada.',
    'A roda nunca foi consertada. Mas descobri que aventureiro compra muito mais que panela! Desde então sigo vocês de vila em vila, de acampamento em acampamento.',
    'Comigo tem poção e tem equipamento: elmo, peitoral, shorts, bota e arma, kits de 10 em 10 níveis, para guerreiro, arqueiro e mago. Vestiu o kit inteiro, ganha mais dano e mais vida.',
    'E não jogue fora o que os monstros deixam cair! Gel de gosma, casca de besouro, osso velho... eu compro tudo. Quando precisar, é só me chamar.',
  ]),
  NpcId.aurelia: _Story('Banqueira', 'Abrir o cofre', 1.15, [
    'Boa tarde, jovem. Sou Aurélia. Por trinta anos cuidei do tesouro do rei... até o dia em que o rei sumiu, levando metade dele junto.',
    'Desde então guardo o que é dos outros com mais zelo do que ele guardava o que era dele. Este cofre nunca foi arrombado. Nem uma vez.',
    'Um conselho de quem já viu muito herói voltar de bolso vazio: quem desmaia lá fora perde setenta por cento das moedas que carrega.',
    'O que fica aqui comigo, moedas ou itens, não se perde nunca. E o mesmo cofre te espera em toda vila e em todo acampamento.',
  ]),
  NpcId.joaquim: _Story('Açougueiro', 'Ver a comida', 0.75, [
    'Opa! Joaquim, açougueiro. Antigamente eu era caçador, sabe? Até que um javali me ensinou que é melhor ficar do lado de cá do balcão.',
    'Hoje eu cozinho pra quem vai lá fora. Barriga vazia não segura espada, não puxa arco e não conjura nem faísca!',
    'Comida daqui recupera a vida. Leva umas na mochila e põe nos atalhos: na hora do aperto, é só apertar 1 ou 2.',
    'E não liga pro cheiro, não. É receita de família!',
  ]),
  NpcId.zefa: _Story('Feirante', 'Ver a banca', 1.1, [
    'Chega mais, freguês! Sou Dona Zefa. Nasci embaixo de uma barraca de fruta e, se Deus quiser, é embaixo de uma que eu vou ficar.',
    'Este é o Mercadão dos Moradores. Tem porta em toda vila, mas o salão é um só: entrou por qualquer lugar, chegou aqui.',
    'As outras barracas são do pessoal daqui. Esta aqui é de vocês: ponha o que quiser à venda, com o seu preço e o seu estoque.',
    'Fica uma semana na banca. Vendeu, as moedas vão para o seu bolso, mesmo se você estiver longe. Não vendeu, eu devolvo tudo direitinho.',
  ]),
  NpcId.iara: _Story('Capitã da Guarda', 'Ver as missões', 1, [
    'Alto lá! Capitã Iara, da Guarda do Elmo. Desde que os golens acordaram nas montanhas, os monstros descem para as estradas e nenhuma vila dorme tranquila.',
    'Minha guarda é pequena e o caminho é longo, do gramado até o vulcão. Por isso dou trabalho a quem tem coragem.',
    'Trabalho nunca falta: quanto mais tempo você fica num lugar, mais pedidos chegam, de caçadas a encomendas e recados. Cumpriu, receba moedas, experiência e às vezes uns presentes.',
    'Você me encontra em toda vila e acampamento. E no meio da estrada, o botão Missões mostra como você está indo. Boa sorte, aventureiro.',
  ]),
};

/// Velocidade do texto: caracteres por segundo.
const int _charsPerSecond = 55;

/// Caixa de diálogo com o retrato do morador e o texto aparecendo aos poucos.
class DialoguePanel extends StatefulWidget {
  final NpcId npc;
  final void Function(bool accepted) onDone;
  const DialoguePanel({super.key, required this.npc, required this.onDone});
  @override
  State<DialoguePanel> createState() => _DialoguePanelState();
}

class _DialoguePanelState extends State<DialoguePanel> {
  late final _Story _story = _stories[widget.npc]!;
  late final List<String> _lines = _story.lines;
  int _page = 0;
  int _shown = 0;
  Timer? _timer;
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _startLine();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _focus.dispose();
    super.dispose();
  }

  void _startLine() {
    _timer?.cancel();
    _shown = 0;
    final line = _lines[_page];
    final step = (_charsPerSecond / 25).round().clamp(1, 99);
    _timer = Timer.periodic(const Duration(milliseconds: 40), (tm) {
      if (_shown >= line.length) {
        tm.cancel();
        return;
      }
      setState(() => _shown = (_shown + step).clamp(0, line.length));
      // a "voz" do morador: um toque baixinho a cada pedaço de fala
      if (_shown % (step * 3) == 0 && line[_shown - 1] != ' ') sfx.play('tick', volume: 0.35, rate: _story.pitch);
    });
  }

  /// Toque ou tecla: completa a fala que ainda está aparecendo, ou passa para a próxima.
  void _advance() {
    final line = _lines[_page];
    if (_shown < line.length) {
      setState(() => _shown = line.length);
      return;
    }
    if (_page < _lines.length - 1) {
      sfx.play('tick');
      setState(() => _page++);
      _startLine();
    } else {
      _close(true);
    }
  }

  void _close(bool accepted) {
    _timer?.cancel();
    widget.onDone(accepted);
  }

  @override
  Widget build(BuildContext context) {
    final def = npcs[widget.npc]!;
    final last = _page == _lines.length - 1;
    final line = _lines[_page];
    final size = MediaQuery.sizeOf(context);
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (node, e) {
        if (e is! KeyDownEvent) return KeyEventResult.ignored;
        final k = e.logicalKey;
        if (k == LogicalKeyboardKey.escape) {
          _close(false);
          return KeyEventResult.handled;
        }
        if (k == LogicalKeyboardKey.keyE || k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.space) {
          _advance();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + MediaQuery.paddingOf(context).bottom),
          child: GestureDetector(
            onTap: _advance,
            child: WoodPanel(
              width: size.width > 760 ? 720 : size.width - 24,
              padding: const EdgeInsets.all(12),
              child: Material(
                color: Colors.transparent,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 84,
                      height: 96,
                      decoration: BoxDecoration(
                        color: const Color(0x55000000),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Palette.wood3, width: 2),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(6),
                        child: SizedBox.expand(child: FittedBox(child: TexImage('${def.texture}_0'))),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text.rich(
                                  TextSpan(
                                    text: def.name,
                                    style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold, fontSize: 16),
                                    children: [
                                      TextSpan(
                                        text: '  ${_story.role}',
                                        style: const TextStyle(color: Palette.muted, fontSize: 12, fontWeight: FontWeight.normal),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () => _close(false),
                                child: const Icon(Icons.close, color: Palette.muted),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          SizedBox(
                            height: 80,
                            child: SingleChildScrollView(
                              child: Text(line.substring(0, _shown), style: const TextStyle(fontSize: 14, height: 1.35)),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Hint('${_page + 1}/${_lines.length}'),
                              const SizedBox(width: 10),
                              Expanded(child: Hint(t('toque para seguir'), size: 11)),
                              WoodButton(
                                last ? _story.action : t('Continuar ▸'),
                                kind: last ? BtnKind.primary : BtnKind.normal,
                                onPressed: _advance,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
