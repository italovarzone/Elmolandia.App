import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../core/items.dart';
import '../core/phases.dart';
import '../core/quests.dart';
import '../core/state.dart';
import '../i18n/i18n.dart';
import 'theme.dart';
import 'toast.dart';

String questKindLabel(QuestKind k) => switch (k) {
  QuestKind.caca => t('Caçada'),
  QuestKind.dupla => t('Caçada dupla'),
  QuestKind.limpeza => t('Limpeza'),
  QuestKind.coleta => t('Coleta'),
  QuestKind.chefe => t('Chefe'),
  QuestKind.ouro => t('Moedas'),
  QuestKind.intacto => t('Desafio'),
  QuestKind.jornada => t('Jornada'),
};

IconData _kindIcon(QuestKind k) => switch (k) {
  QuestKind.caca || QuestKind.dupla || QuestKind.intacto => Icons.gps_fixed,
  QuestKind.limpeza || QuestKind.chefe => Icons.campaign,
  QuestKind.coleta || QuestKind.ouro => Icons.backpack_outlined,
  QuestKind.jornada => Icons.flag_outlined,
};

/// Imagem que representa a missão: o alvo da caçada/chefe ou o item da coleta.
Widget questArt(QuestDef q, {double size = 36}) {
  if (q.item != null) return ItemIcon(q.item!, size: size);
  if (q.monsters.isNotEmpty) return MonsterIcon(q.monsters.first, size: size);
  return Icon(Icons.flag_outlined, color: Palette.gold, size: size * 0.7);
}

/// Primeiro quadro de um monstro, cabendo numa caixa.
class MonsterIcon extends StatelessWidget {
  final String id;
  final double size;
  const MonsterIcon(this.id, {super.key, this.size = 36});
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: FittedBox(child: TexImage('${id}_0', scale: 2)),
  );
}

/// Missões (botão Missões ou Capitã Iara): ativas com o progresso, ofertas e quantas já foram feitas.
class QuestPanel extends StatefulWidget {
  final VoidCallback onClose;
  final void Function(int levels) onLevels;
  const QuestPanel({super.key, required this.onClose, required this.onLevels});
  @override
  State<QuestPanel> createState() => _QuestPanelState();
}

class _QuestPanelState extends State<QuestPanel> {
  String _note = '';

  void _say(String text) => setState(() => _note = text);

  Widget _target(Widget art, String name, String note) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: const Color(0x33000000), borderRadius: BorderRadius.circular(6)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        art,
        const SizedBox(width: 6),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
            Hint(note, size: 11),
          ],
        ),
      ],
    ),
  );

  Widget? _targets(QuestDef q) {
    Widget monster(String id, String note) => _target(MonsterIcon(id, size: 30), monsters[id]?.name ?? id, note);
    final list = <Widget>[];
    if (q.kind == QuestKind.jornada || q.kind == QuestKind.ouro) return null;
    if (q.kind == QuestKind.coleta) {
      list.add(_target(ItemIcon(q.item!, size: 30), items[q.item!]!.name, t('Junte {n}', {'n': q.goal})));
      if (q.source != null) list.add(monster(q.source!, t('Solta esse item')));
    } else if (q.kind == QuestKind.chefe) {
      list.add(monster(q.monsters.first, t('Chefe')));
    } else if (q.monsters.length == 1) {
      list.add(monster(q.monsters.first, t('Derrote {n}', {'n': q.goal})));
    } else {
      final ids = q.monsters.isNotEmpty ? q.monsters : phaseMonsters[q.phase - 1].where((id) => !monsters[id]!.boss);
      list.addAll(ids.map((id) => monster(id, t('Conta para a missão'))));
    }
    return Wrap(spacing: 6, runSpacing: 6, children: list);
  }

  Widget _reward(QuestDef q) => Wrap(
    spacing: 10,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(
        '● ${q.reward.gold}',
        style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold),
      ),
      Text('${q.reward.xp} XP', style: const TextStyle(color: Palette.sky)),
      for (final it in q.reward.items)
        Tooltip(
          message: items[it.id]?.name ?? it.id,
          child: Row(mainAxisSize: MainAxisSize.min, children: [ItemIcon(it.id, size: 22), Text('×${it.qty}')]),
        ),
    ],
  );

  Widget _card(QuestDef q) {
    final status = state.questStatus(q);
    final progress = state.questProgress(q);
    final goalLabel = q.kind == QuestKind.coleta ? '${items[q.item!]!.name}: $progress/${q.goal}' : '$progress/${q.goal}';
    final active = status == QuestStatus.ativa || status == QuestStatus.pronta;
    final actions = <Widget>[
      if (status == QuestStatus.disponivel) ...[
        WoodButton(t('Aceitar'), kind: BtnKind.primary, fontSize: 12, onPressed: () => _say(state.acceptQuest(q))),
        WoodButton(t('Dispensar'), kind: BtnKind.link, fontSize: 12, onPressed: () => state.declineQuest(q)),
      ],
      if (status == QuestStatus.pronta)
        WoodButton(
          t('Entregar'),
          kind: BtnKind.primary,
          fontSize: 12,
          onPressed: () {
            final (_, text, levels) = state.claimQuest(q);
            if (levels > 0) widget.onLevels(levels);
            _say(text);
          },
        ),
      if (active)
        WoodButton(
          t('Abandonar'),
          kind: BtnKind.link,
          fontSize: 12,
          onPressed: () async {
            if (await confirmDialog(
              context,
              t('Abandonar "{title}"? O progresso dela volta a zero.', {'title': q.title}),
              ok: t('Abandonar'),
            )) {
              state.abandonQuest(q);
            }
          },
        ),
    ];
    final targets = _targets(q);
    return boxed(
      border: status == QuestStatus.pronta ? Palette.gold : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(_kindIcon(q.kind), color: Palette.gold, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(q.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    Hint('${phaseName(q.phase)} · ${questKindLabel(q.kind)}', size: 11),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(q.text, style: const TextStyle(fontSize: 12)),
          if (targets != null) ...[const SizedBox(height: 6), targets],
          if (active) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress / q.goal,
                minHeight: 8,
                backgroundColor: const Color(0xff1c130d),
                color: status == QuestStatus.pronta ? Palette.ok : Palette.gold,
              ),
            ),
            const SizedBox(height: 2),
            Hint(
              status == QuestStatus.pronta ? t('{label} · pronta!', {'label': goalLabel}) : goalLabel,
              color: status == QuestStatus.pronta ? Palette.ok : Palette.muted,
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: _reward(q)),
              Wrap(spacing: 4, children: actions),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final d = state.data;
        final active = d.questsActive.keys.map(questById).whereType<QuestDef>().toList();
        final offers = d.questOffers.reversed.map(questById).whereType<QuestDef>().toList();
        Widget heading(String text) => Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Text(
            text,
            style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold, fontSize: 15),
          ),
        );
        return GameFrame(
          maxWidth: 760,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PanelTop(
                onClose: widget.onClose,
                title: Text.rich(
                  TextSpan(
                    text: t('Missões'),
                    children: [
                      TextSpan(
                        text: '  ${d.questCount == 1 ? t('1 concluída') : t('{n} concluídas', {'n': d.questCount})}',
                        style: const TextStyle(fontSize: 13, color: Palette.muted, fontWeight: FontWeight.normal),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  children: [
                    heading(t('Ativas ({a}/{b})', {'a': active.length, 'b': maxActiveQuests})),
                    if (active.isEmpty) Hint(t('Nenhuma missão ativa. Aceite uma abaixo.')),
                    for (final q in active) Padding(padding: const EdgeInsets.only(bottom: 6), child: _card(q)),
                    heading(t('Disponíveis')),
                    if (offers.isEmpty) Hint(t('Nada por enquanto. Fique por aqui: novas missões aparecem com o tempo.')),
                    for (final q in offers) Padding(padding: const EdgeInsets.only(bottom: 6), child: _card(q)),
                  ],
                ),
              ),
              PanelNote(_note),
            ],
          ),
        );
      },
    );
  }
}

// missões já avisadas: ao trocar de zona o aviso volta, mas sem som nem animação
String _seenBy = '';
final Set<String> _seen = {};

/// Avisa na lateral quando uma missão fica pronta (com o botão de receber) e quando chega oferta nova.
class QuestNotices {
  final void Function(int levels) onLevels;
  final Map<String, void Function()> _cards = {};
  StreamSubscription<QuestDef>? _sub;

  QuestNotices(this.onLevels) {
    if (_seenBy != state.character.id) {
      _seenBy = state.character.id;
      _seen.clear();
    }
    state.addListener(_sync);
    _sub = state.questOffered.listen(_offer);
    _sync();
  }

  void _sync() {
    for (final id in state.data.questsActive.keys) {
      final q = questById(id);
      if (q != null && !_cards.containsKey(id) && state.questStatus(q) == QuestStatus.pronta) _show(q);
    }
    for (final id in _cards.keys.toList()) {
      final q = questById(id);
      if (q != null && state.questStatus(q) == QuestStatus.pronta) continue;
      _cards.remove(id)!();
      _seen.remove(id);
    }
  }

  void _offer(QuestDef q) {
    toasts.show(
      q.title,
      title: t('Nova missão'),
      ms: 15000,
      media: questArt(q),
      actions: [
        ToastAction(t('Aceitar'), () {
          final text = state.acceptQuest(q);
          final ok = state.data.questsActive.containsKey(q.id);
          state.message(text, ok ? 0xffcf5a : 0xff9f8a);
          return ok;
        }, primary: true),
      ],
    );
  }

  void _show(QuestDef q) {
    final close = toasts.show(
      q.title,
      title: t('Missão completa!'),
      ms: 0,
      quiet: _seen.contains(q.id),
      media: questArt(q),
      actions: [
        ToastAction(t('Receber recompensa'), () {
          final (ok, text, levels) = state.claimQuest(q);
          state.message(text, ok ? 0xffcf5a : 0xff9f8a);
          if (levels > 0) onLevels(levels);
          return ok;
        }, primary: true),
      ],
    );
    _seen.add(q.id);
    _cards[q.id] = close;
  }

  void dispose() {
    state.removeListener(_sync);
    _sub?.cancel();
    for (final c in _cards.values) {
      c();
    }
    _cards.clear();
  }
}
