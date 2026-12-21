import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/attributes.dart';
import '../core/config.dart';
import '../core/gear.dart';
import '../core/items.dart';
import '../core/phases.dart';
import '../core/powers.dart';
import '../core/state.dart';
import '../game/world.dart';
import 'theme.dart';

/// Moldura comum dos painéis: centralizada e do tamanho da tela.
class _Frame extends StatelessWidget {
  final double maxWidth;
  final Widget child;
  const _Frame({required this.child, this.maxWidth = 920});
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.fromLTRB(8 + pad.left, 8, 8 + pad.right, 8),
        child: SizedBox(
          width: math.min(maxWidth, size.width - 16 - pad.horizontal),
          height: size.height - 16,
          child: WoodPanel(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Material(color: Colors.transparent, child: DefaultTextStyle.merge(style: const TextStyle(color: Palette.text, fontSize: 13), child: child)),
          ),
        ),
      ),
    );
  }
}

class _Toast extends StatelessWidget {
  final String text;
  final Color color;
  const _Toast(this.text, {this.color = Palette.ok});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 20,
        child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: color, fontSize: 13)),
      );
}

Widget _box({required Widget child, Color? color, Color? border, EdgeInsets padding = const EdgeInsets.all(8)}) => Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? Palette.wood2,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border ?? Palette.wood3, width: 2),
      ),
      child: child,
    );

// ======================================================================
// Painel do personagem
// ======================================================================

List<String> shortStats(Stats s) {
  final out = <String>[];
  void add(String k, String Function(double v) text) {
    if (s[k] != null) out.add(text(s[k]!));
  }

  add('mult', (v) => '${pct(v)} dano');
  add('bonus', (v) => '+${pct(v)} dano');
  add('hits', (v) => '${v.round()} giros');
  add('arrows', (v) => '${v.round()} flechas');
  add('pierce', (v) => 'atravessa ${v.round()}');
  add('reduce', (v) => '−${pct(v)} dano recebido');
  add('steal', (v) => '${pct(v)} roubo de vida');
  add('crit', (v) => '+${pct(v)} crítico');
  add('speed', (v) => '+${pct(v)} velocidade');
  add('slow', (v) => 'lento ${sec(v)}');
  add('regen', (v) => '+${pct(v)} regen. de mana');
  add('cost', (v) => '−${pct(v)} custo');
  add('splash', (v) => '+${v.round()}px explosão');
  add('duration', (v) => 'dura ${sec(v)}');
  add('cooldown', (v) => '↻ ${sec(v)}');
  add('mp', (v) => '${v.round()} MP');
  return out.take(4).toList();
}

class CharacterPanel extends StatefulWidget {
  final PanelTab initial;
  final VoidCallback onClose;
  const CharacterPanel({super.key, required this.initial, required this.onClose});
  @override
  State<CharacterPanel> createState() => _CharacterPanelState();
}

class _CharacterPanelState extends State<CharacterPanel> {
  late PanelTab _tab = widget.initial;
  int? _selected;
  bool _moving = false;
  GearSlot? _gearSlot;
  String _toast = '';

  void _say(String t) => setState(() => _toast = t);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        Widget tab(PanelTab id, String label, IconData icon, [int badge = 0]) => Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Stack(clipBehavior: Clip.none, children: [
                  WoodButton(label,
                      fontSize: 12,
                      expand: true,
                      selected: _tab == id,
                      leading: Icon(icon, size: 16, color: _tab == id ? Palette.gold : Palette.muted),
                      onPressed: () => setState(() {
                            _tab = id;
                            _toast = '';
                          })),
                  if (badge > 0)
                    Positioned(
                      right: -2,
                      top: -6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        decoration: BoxDecoration(color: Palette.gold, borderRadius: BorderRadius.circular(8)),
                        child: Text('$badge', style: const TextStyle(color: Colors.black, fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                    ),
                ]),
              ),
            );
        final body = switch (_tab) {
          PanelTab.atributos => _attributes(),
          PanelTab.poderes => _powers(),
          PanelTab.equipamento => _equipment(),
          PanelTab.inventario => _inventory(),
          PanelTab.bestiario => _bestiary(),
        };
        return _Frame(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PanelTop(
              onClose: widget.onClose,
              title: Text.rich(TextSpan(text: state.character.name, children: [
                TextSpan(
                    text: '  ${classLabel[state.data.current]} · Nv ${state.level}',
                    style: const TextStyle(fontSize: 13, color: Palette.muted, fontWeight: FontWeight.normal)),
              ])),
            ),
            const SizedBox(height: 6),
            Row(children: [
              tab(PanelTab.atributos, 'Atributos', Icons.bar_chart, state.attrPointsFree),
              tab(PanelTab.poderes, 'Poderes', Icons.auto_awesome, state.powerPointsFree),
              tab(PanelTab.equipamento, 'Equipamento', Icons.shield_outlined),
              tab(PanelTab.inventario, 'Inventário', Icons.backpack_outlined),
              tab(PanelTab.bestiario, 'Bestiário', Icons.menu_book_outlined),
            ]),
            const SizedBox(height: 8),
            Expanded(child: body),
            _Toast(_toast),
          ]),
        );
      },
    );
  }

  Widget _pointsBar(int free, String note) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: free > 0 ? const Color(0xff5a4313) : Palette.wood2,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: free > 0 ? Palette.gold : Palette.wood3),
            ),
            child: Text('★ $free ${free == 1 ? 'ponto livre' : 'pontos livres'}',
                style: TextStyle(color: free > 0 ? Palette.gold : Palette.muted, fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Hint(note)),
        ]),
      );

  Widget _respec(String kind) {
    final cost = state.respecPrice;
    return Align(
      alignment: Alignment.centerRight,
      child: WoodButton('Redistribuir (● $cost)', kind: BtnKind.danger, onPressed: () async {
        if (!await confirmDialog(context, 'Devolver todos os pontos de $kind por $cost moedas?', ok: 'Redistribuir')) return;
        final ok = kind == 'atributos' ? state.resetAttributes() : state.resetPowers();
        _say(ok ? 'Pontos devolvidos. Distribua de novo.' : 'Você precisa de $cost moedas.');
      }),
    );
  }

  // ---------- atributos ----------

  Widget _attributes() {
    final free = state.attrPointsFree;
    String value(AttrId id) => switch (id) {
          AttrId.vida => '${state.maxHp} HP',
          AttrId.mana => '${state.maxMp} MP',
          AttrId.recuperacao => '${state.manaRegen.toStringAsFixed(1).replaceAll('.', ',')} MP/s',
          AttrId.velocidade => '${state.moveSpeed.round()} px/s · correndo ${state.runSpeed.round()}',
          AttrId.agilidade => 'ataques +${pct(1 / state.attackCooldownMult - 1)} · crítico ${pct(state.critChance)}',
          AttrId.forca => 'dano +${pct(state.damageMult - 1)}',
        };
    const icons = {
      AttrId.vida: Icons.favorite,
      AttrId.mana: Icons.water_drop,
      AttrId.recuperacao: Icons.autorenew,
      AttrId.velocidade: Icons.directions_run,
      AttrId.agilidade: Icons.bolt,
      AttrId.forca: Icons.fitness_center,
    };
    return ListView(children: [
      _pointsBar(free, '$pointsPerLevel por nível'),
      LayoutBuilder(builder: (context, c) {
        final w = c.maxWidth > 600 ? (c.maxWidth - 8) / 2 : c.maxWidth;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (final a in attributes)
            SizedBox(
              width: w,
              child: _box(
                child: Row(children: [
                  Icon(icons[a.id], color: Palette.border, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(a.name, style: const TextStyle(fontWeight: FontWeight.bold)),
                      Hint(value(a.id), size: 11),
                      Hint(a.effect, size: 10, color: const Color(0xff8f8270)),
                    ]),
                  ),
                  Text('${state.attr(a.id)}', style: const TextStyle(fontSize: 18, color: Palette.gold, fontWeight: FontWeight.bold)),
                  const SizedBox(width: 8),
                  WoodButton('+', kind: BtnKind.primary, onPressed: free <= 0 ? null : () {
                    if (state.addAttribute(a.id)) _say('+1 em ${a.name}.');
                  }),
                ]),
              ),
            ),
        ]);
      }),
      const SizedBox(height: 8),
      Wrap(spacing: 16, children: [
        Text('Ataque ${state.attack}'),
        Text('Dano recebido ${pct(state.damageTakenMult)}'),
        Text('Crítico ${pct(state.critChance)}'),
      ]),
      const SizedBox(height: 8),
      _respec('atributos'),
    ]);
  }

  // ---------- poderes ----------

  Widget _powers() {
    final list = powersOf(state.data.current);
    return ListView(children: [
      _pointsBar(state.powerPointsFree, 'do Nv 1 ao 5 custa 1 ponto; depois, +3 a cada 5 níveis'),
      LayoutBuilder(builder: (context, c) {
        final cols = c.maxWidth > 760 ? 3 : (c.maxWidth > 480 ? 2 : 1);
        final w = (c.maxWidth - (cols - 1) * 8) / cols;
        return Wrap(spacing: 8, runSpacing: 8, children: [for (final p in list) SizedBox(width: w, child: _powerCard(p))]);
      }),
      const SizedBox(height: 8),
      _respec('poderes'),
    ]);
  }

  Widget _powerCard(PowerDef p) {
    final level = state.powerLevel(p.id);
    final stats = p.stats(math.max(1, level));
    final blocker = state.learnBlocker(p.id);
    final cost = state.powerNextCost(p.id);
    final maxed = level >= p.maxLevel;
    final c = hexColor(p.color);
    return _box(
      border: level > 0 ? c : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(color: c.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(6), border: Border.all(color: c)),
            child: Center(child: Text(p.active ? p.key!.name : '∞', style: TextStyle(color: c, fontWeight: FontWeight.bold))),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
              Hint(p.active ? 'Botão ${p.key!.name}' : 'Passivo', size: 11),
            ]),
          ),
          Text('$level', style: const TextStyle(fontSize: 18, color: Palette.gold, fontWeight: FontWeight.bold)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(value: level / p.maxLevel, minHeight: 5, color: c, backgroundColor: const Color(0x55000000)),
        ),
        const SizedBox(height: 6),
        Wrap(spacing: 4, runSpacing: 4, children: [
          for (final t in shortStats(stats))
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: const Color(0x44000000), borderRadius: BorderRadius.circular(6)),
              child: Text(t, style: const TextStyle(fontSize: 11)),
            ),
        ]),
        const SizedBox(height: 4),
        Hint(p.describe(stats), size: 10.5),
        const SizedBox(height: 6),
        WoodButton(
          maxed ? 'Máximo' : blocker ?? (level == 0 ? 'Aprender · $cost pt' : '+1 nível · $cost pt${cost > 1 ? 's' : ''}'),
          kind: blocker == null ? BtnKind.primary : BtnKind.normal,
          fontSize: 12,
          expand: true,
          onPressed: blocker != null
              ? null
              : () {
                  if (state.learnPower(p.id)) _say('${p.name}: nível ${state.powerLevel(p.id)}.');
                },
        ),
      ]),
    );
  }

  // ---------- bestiário ----------

  Widget _bestiary() {
    final kills = state.data.kills;
    final all = monsters.keys.toList();
    final found = all.where((id) => (kills[id] ?? 0) > 0).length;
    final total = kills.values.fold(0, (a, b) => a + b);
    final visited = [
      for (var p = 1; p <= phaseCount; p++)
        if (List.generate(areasPerPhase, (k) => k).any((k) => state.isPortalKnown(p, k))) p
    ];
    final current = phaseOf(state.data.zone);
    return ListView(children: [
      Wrap(spacing: 20, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: '$found/${all.length}', style: const TextStyle(fontWeight: FontWeight.bold, color: Palette.gold)),
          const TextSpan(text: ' espécies descobertas'),
        ])),
        Text.rich(TextSpan(children: [
          TextSpan(text: '$total', style: const TextStyle(fontWeight: FontWeight.bold, color: Palette.gold)),
          const TextSpan(text: ' monstros derrotados'),
        ])),
        Text.rich(TextSpan(children: [
          TextSpan(text: '${visited.length}/$phaseCount', style: const TextStyle(fontWeight: FontWeight.bold, color: Palette.gold)),
          const TextSpan(text: ' fases visitadas'),
        ])),
      ]),
      const SizedBox(height: 6),
      for (var i = 0; i < phaseMonsters.length; i++) _phaseTile(i + 1, phaseMonsters[i], kills, i + 1 == current),
    ]);
  }

  Widget _phaseTile(int phase, List<String> ids, Map<String, int> kills, bool open) {
    final r = levelRange(phase);
    final seen = ids.where((id) => (kills[id] ?? 0) > 0).length;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        initiallyExpanded: open,
        tilePadding: const EdgeInsets.symmetric(horizontal: 4),
        collapsedIconColor: Palette.muted,
        iconColor: Palette.gold,
        title: Text('Fase $phase · ${phaseName(phase)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: Palette.text)),
        subtitle: Hint('Nv ${r[0]}–${r[1]} · $seen/${ids.length} espécies', size: 11),
        children: [
          LayoutBuilder(builder: (context, c) {
            final cols = c.maxWidth > 600 ? 3 : 2;
            final w = (c.maxWidth - (cols - 1) * 6) / cols;
            return Wrap(spacing: 6, runSpacing: 6, children: [
              for (final id in ids)
                SizedBox(
                  width: w,
                  child: () {
                    final m = monsters[id]!;
                    final n = kills[id] ?? 0;
                    final known = n > 0;
                    return _box(
                      border: m.boss ? const Color(0xffb8433a) : null,
                      child: Row(children: [
                        SizedBox(
                          width: 48,
                          height: 48,
                          child: FittedBox(
                            child: ColorFiltered(
                              colorFilter: known ? const ColorFilter.mode(Colors.transparent, BlendMode.dst) : const ColorFilter.mode(Colors.black, BlendMode.srcIn),
                              child: TexImage('${id}_0'),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(known ? m.name : (m.boss ? 'Chefe ???' : '???'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                            Text('Nv ${m.level}${known ? ' · ${m.hp} HP · ${m.damage} de dano' : ''}', style: const TextStyle(fontSize: 11)),
                            Hint(known ? 'Derrotados: $n${m.boss ? ' · chefe' : ''}' : 'Ainda não derrotado', size: 10.5),
                            if (known && m.drops.isNotEmpty) Hint('Solta: ${items[m.drops[0].item]!.name}', size: 10.5),
                          ]),
                        ),
                      ]),
                    );
                  }(),
                ),
            ]);
          }),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  // ---------- equipamento ----------

  Widget _equipment() {
    final helmet = state.data.current;
    final equipped = state.equipped;
    final slot = _gearSlot;
    final worn = slot != null ? equipped[slot] : null;
    final fits = <(int, GearDef)>[
      if (slot != null)
        for (var i = 0; i < state.data.inventory.length; i++)
          if (state.data.inventory[i] case final s? when isGearId(s.id) && gear[s.id]!.helmet == helmet && gear[s.id]!.slot == slot) (i, gear[s.id]!),
    ];
    final details = slot == null
        ? const Hint('Toque num slot para vestir ou tirar uma peça.')
        : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(slotLabel[slot]!, style: const TextStyle(fontWeight: FontWeight.bold, color: Palette.gold)),
            if (worn != null) ...[
              Text('${gear[worn]!.name} · ${gear[worn]!.kit}'),
              Hint(describeStats(gear[worn]!.stats)),
              const SizedBox(height: 4),
              WoodButton('Tirar (vai para a mochila)', fontSize: 12, onPressed: () => _say(state.unequip(slot))),
            ] else
              const Hint('Nada vestido aqui.'),
            const SizedBox(height: 6),
            Hint(fits.isNotEmpty ? 'Na mochila:' : 'Nenhuma peça para este slot na mochila. Compre no mercadinho das fases.'),
            for (final (i, g) in fits)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(children: [
                  ItemIcon(g.id, size: 32),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(g.name, style: const TextStyle(fontSize: 12)),
                      Hint('Nv ${g.level} · ${describeStats(g.stats)}', size: 10.5),
                    ]),
                  ),
                  WoodButton(state.gearBlock(g.id) != null ? 'Nv ${g.level}' : 'Vestir',
                      kind: BtnKind.primary, fontSize: 12, onPressed: state.gearBlock(g.id) != null ? null : () => _say(state.equipFromBag(i))),
                ]),
              ),
          ]);

    final kit = state.fullKit;
    return ListView(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: const Color(0x44000000), borderRadius: BorderRadius.circular(8)),
          child: HeroPreview(helmet: helmet, look: state.character.appearance, gearKey: state.gearKey, scale: 2.6),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 200,
          child: Column(children: [
            for (final s in gearSlots)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: GestureDetector(
                  onTap: () => setState(() => _gearSlot = s),
                  child: _box(
                    padding: const EdgeInsets.all(4),
                    border: _gearSlot == s ? Palette.gold : null,
                    child: Row(children: [
                      equipped[s] != null ? ItemIcon(equipped[s]!, size: 30) : const SizedBox(width: 30, height: 30, child: Center(child: Text('—'))),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Hint(slotLabel[s]!, size: 10),
                          Text(equipped[s] != null ? gear[equipped[s]]!.name : 'Nada vestido',
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                        ]),
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(width: 8),
        Expanded(child: _box(color: const Color(0x33000000), child: details)),
      ]),
      const SizedBox(height: 8),
      Text(describeStats(state.gearStats).isEmpty ? 'Sem bônus de equipamento.' : describeStats(state.gearStats)),
      Text(
        kit > 0
            ? 'Kit completo (${kits[helmet]![kit - 1].name}): +${(setBonusDamage * 100).round()}% de dano e +${(setBonusHp * 100).round()}% de vida'
            : 'Vista as 5 peças do mesmo kit: +${(setBonusDamage * 100).round()}% de dano e +${(setBonusHp * 100).round()}% de vida.',
        style: TextStyle(color: kit > 0 ? Palette.ok : Palette.muted, fontSize: 12),
      ),
      const SizedBox(height: 8),
      Text('Kits do ${classLabel[helmet]}', style: const TextStyle(fontWeight: FontWeight.bold, color: Palette.gold, fontSize: 15)),
      const Hint('Cada peça é vendida no mercadinho do acampamento de uma fase (toque para ver qual).'),
      const SizedBox(height: 4),
      for (var t = 0; t < kits[helmet]!.length; t++)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: _box(
            padding: const EdgeInsets.all(6),
            child: Row(children: [
              SizedBox(
                width: 170,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text.rich(TextSpan(children: [
                    TextSpan(text: 'Nv ${(t + 1) * 10} ', style: const TextStyle(fontWeight: FontWeight.bold, color: Palette.gold)),
                    TextSpan(text: kits[helmet]![t].name),
                  ])),
                  Hint(kits[helmet]![t].lore, size: 10),
                ]),
              ),
              Expanded(
                child: Wrap(spacing: 4, children: [
                  for (final s in gearSlots)
                    () {
                      final id = gearId(helmet, t + 1, s);
                      final g = gear[id]!;
                      final has = state.ownsGear(id);
                      return Tooltip(
                        message: '${g.name} (${slotLabel[s]})\nFase ${g.phase} · ${g.price} moedas\n${describeStats(g.stats)}',
                        triggerMode: TooltipTriggerMode.tap,
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: equipped[s] == id ? Palette.gold : (has ? Palette.ok : Colors.transparent), width: 2),
                          ),
                          child: ItemIcon(id, size: 34, opacity: has ? 1 : 0.35),
                        ),
                      );
                    }(),
                ]),
              ),
            ]),
          ),
        ),
    ]);
  }

  // ---------- inventário ----------

  Widget _inventory() {
    final inv = state.data.inventory;
    final used = inv.where((s) => s != null).length;
    final sel = _selected != null ? inv[_selected!] : null;
    if (sel == null && _selected != null) {
      _selected = null;
      _moving = false;
    }

    Widget cell(int i) {
      final s = inv[i];
      final selected = _selected == i;
      return GestureDetector(
        onTap: () {
          if (_moving && _selected != null && _selected != i) {
            state.moveItem(_selected!, i);
            setState(() {
              _selected = state.data.inventory[i] != null ? i : null;
              _moving = false;
            });
            return;
          }
          setState(() {
            _selected = s != null ? i : null;
            _moving = false;
          });
        },
        child: Container(
          decoration: BoxDecoration(
            color: _moving && !selected ? const Color(0xff3e3320) : const Color(0x55000000),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: selected ? Palette.gold : Palette.wood3, width: 2),
          ),
          child: Stack(children: [
            if (s != null) Center(child: ItemIcon(s.id, size: 32)),
            if (s != null && s.qty > 1) Positioned(right: 3, bottom: 1, child: Text('${s.qty}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
          ]),
        ),
      );
    }

    final quick = [
      for (var i = 0; i < quickSlots; i++)
        GestureDetector(
          onTap: () {
            if (sel != null) {
              if (items[sel.id]!.kind != ItemKind.consumivel) {
                _say('Só consumíveis podem ir para o atalho.');
                return;
              }
              state.setQuick(i, sel.id);
              _say('${items[sel.id]!.name} no atalho ${i + 1}.');
            }
          },
          child: Container(
            width: 52,
            height: 52,
            margin: const EdgeInsets.only(left: 6),
            decoration: BoxDecoration(
              color: const Color(0x55000000),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xff8a6a3a), width: 2),
            ),
            child: Stack(children: [
              Positioned(left: 3, top: 1, child: Text('${i + 1}', style: const TextStyle(color: Palette.focus, fontSize: 11))),
              if (state.data.quick[i] != null) Center(child: ItemIcon(state.data.quick[i]!, size: 30)),
              if (state.data.quick[i] != null)
                Positioned(right: 3, bottom: 1, child: Text('${state.countItem(state.data.quick[i]!)}', style: const TextStyle(fontSize: 11))),
              if (state.data.quick[i] != null)
                Positioned(
                  right: 0,
                  top: 0,
                  child: GestureDetector(
                    onTap: () => state.setQuick(i, null),
                    child: const Padding(padding: EdgeInsets.all(2), child: Icon(Icons.close, size: 13, color: Palette.danger)),
                  ),
                ),
            ]),
          ),
        ),
    ];

    final details = sel == null
        ? const Hint('Toque num item para ver os detalhes. Use "Mover" e toque em outro slot para mover ou juntar pilhas.')
        : () {
            final def = items[sel.id]!;
            final index = _selected!;
            final block = def.gear != null ? state.gearBlock(def.gear!.id) : null;
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                ItemIcon(sel.id, size: 36),
                const SizedBox(width: 6),
                Expanded(child: Text(def.name, style: const TextStyle(fontWeight: FontWeight.bold, color: Palette.gold, fontSize: 14))),
              ]),
              Hint('${switch (def.kind) {
                ItemKind.consumivel => 'Consumível',
                ItemKind.equipamento => 'Equipamento',
                ItemKind.material => 'Material',
              }} · ${sel.qty} de ${def.stack}'),
              const SizedBox(height: 4),
              Text(def.description),
              Hint('O mercador paga ● ${def.sell} cada.'),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (def.gear != null)
                  WoodButton(block ?? 'Vestir', kind: BtnKind.primary, fontSize: 12, onPressed: block != null ? null : () {
                    setState(() => _selected = null);
                    _say(state.equipFromBag(index));
                  }),
                if (def.kind == ItemKind.consumivel)
                  WoodButton('Usar', kind: BtnKind.primary, fontSize: 12, onPressed: () => _say(state.useItem(sel.id).$2)),
                if (def.kind == ItemKind.consumivel)
                  for (var i = 0; i < quickSlots; i++)
                    WoodButton('Atalho ${i + 1}', fontSize: 12, onPressed: () {
                      state.setQuick(i, sel.id);
                      _say('${def.name} no atalho ${i + 1}.');
                    }),
                WoodButton(_moving ? 'Toque no destino…' : 'Mover', fontSize: 12, selected: _moving, onPressed: () => setState(() => _moving = !_moving)),
                WoodButton('Descartar', kind: BtnKind.danger, fontSize: 12, onPressed: () async {
                  if (!await confirmDialog(context, 'Jogar fora ${sel.qty}× ${def.name}?', ok: 'Descartar')) return;
                  setState(() => _selected = null);
                  state.discardSlot(index);
                }),
              ]),
            ]);
          }();

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        const Hint('Atalhos (escolha um consumível e toque):'),
        ...quick,
        const Spacer(),
        Text('● ${state.data.gold} · $used/$bagSize slots', style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold)),
      ]),
      const SizedBox(height: 8),
      Expanded(
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            flex: 3,
            child: GridView.count(
              crossAxisCount: 8,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              children: [for (var i = 0; i < inv.length; i++) cell(i)],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(flex: 2, child: SingleChildScrollView(child: _box(color: const Color(0x33000000), child: details))),
        ]),
      ),
    ]);
  }
}

// ======================================================================
// Loja
// ======================================================================

class _Entry {
  final String icon;
  final String Function() label;
  final String Function() detail;
  final void Function() action;
  _Entry({required this.icon, required this.label, required this.detail, required this.action});
}

class ShopPanel extends StatefulWidget {
  final ShopVendor vendor;
  final int phase;
  final VoidCallback onClose;
  const ShopPanel({super.key, required this.vendor, required this.phase, required this.onClose});
  @override
  State<ShopPanel> createState() => _ShopPanelState();
}

class _ShopPanelState extends State<ShopPanel> {
  String _feedback = '';
  Color _color = const Color(0xffc6f5c2);
  DateTime _sellGearArmed = DateTime(0);
  late final List<_Entry> _entries = _build();

  void _say(String t, [Color c = const Color(0xffc6f5c2)]) => setState(() {
        _feedback = t;
        _color = c;
      });
  static const _bad = Color(0xffff9f8a);

  List<_Entry> _build() {
    if (widget.vendor == ShopVendor.acougue) return [for (final id in itemIds) if (items[id]!.food) _buy(id)];
    return [
      for (final g in gear.values)
        if (g.phase == widget.phase && g.helmet == state.data.current) _gear(g),
      for (final id in helmetOrder) _helmet(id),
      _buy('pocao_vida'),
      _buy('pocao_mana'),
      _buy('pocao_grande'),
      _sell(),
      _sellGear(),
    ];
  }

  _Entry _helmet(HelmetId id) {
    final h = helmets[id]!;
    return _Entry(
      icon: 'icone_${id.name}',
      label: () {
        if (state.data.current == id) return '${h.name}  [em uso]';
        if (state.data.owned.contains(id)) return '${h.name}  [comprado]';
        return '${h.name}  — ${h.price} moedas';
      },
      detail: () => '${h.description} Nv ${state.data.progress[id]!.level}. Poder K: ${activePower(id, PowerKey.K).name}.',
      action: () {
        if (state.data.owned.contains(id)) {
          if (state.data.current != id) _say('Escolha o ${h.name} na tela de personagens, no próximo login.');
          return;
        }
        if (state.data.gold < h.price) return _say('Moedas insuficientes.', _bad);
        state.buyHelmet(id);
        state.message('Novo capacete: ${h.name}! Escolha essa classe na tela de personagens no próximo login.', 0xffcf5a);
        _say('Comprado: ${h.name}. Use no próximo login.');
      },
    );
  }

  _Entry _gear(GearDef g) => _Entry(
        icon: 'item_${g.id}',
        label: () => '${g.name}  — ${g.price} moedas${state.ownsGear(g.id) ? '  (já tem)' : ''}',
        detail: () => '${slotLabel[g.slot]} · Nv ${g.level}${state.level < g.level ? '  ·  você é Nv ${state.level}' : ''} · ${describeStats(g.stats)}',
        action: () {
          if (state.data.gold < g.price) return _say('Moedas insuficientes.', _bad);
          if (state.roomFor(g.id) <= 0) return _say('Inventário cheio.', _bad);
          state.addItem(g.id, 1);
          state.addGold(-g.price);
          _say(state.level >= g.level ? 'Comprou ${g.name}! Vista no Equipamento.' : 'Comprou ${g.name}. Dá para vestir no nível ${g.level}.');
        },
      );

  _Entry _sellGear() {
    List<GearDef> inBag() => [for (final s in state.data.inventory) if (s != null && isGearId(s.id)) gear[s.id]!];
    int total() => inBag().fold(0, (sum, g) => sum + g.sell);
    return _Entry(
      icon: 'item_eq_guerreiro_1_peitoral',
      label: () => 'Vender equipamentos da mochila  — ● ${total()}',
      detail: () {
        final list = inBag();
        if (list.isEmpty) return 'Nenhuma peça na mochila. As que você veste nunca são vendidas.';
        return '${list.length} peça(s): ${list.map((g) => g.name).join(', ')}';
      },
      action: () {
        final value = total();
        if (value == 0) return _say('Nenhuma peça na mochila para vender.', _bad);
        if (DateTime.now().isAfter(_sellGearArmed)) {
          _sellGearArmed = DateTime.now().add(const Duration(seconds: 3));
          return _say('Tem certeza? Toque de novo em 3 segundos para vender.', Palette.gold);
        }
        _sellGearArmed = DateTime(0);
        for (var i = 0; i < state.data.inventory.length; i++) {
          final s = state.data.inventory[i];
          if (s != null && isGearId(s.id)) state.data.inventory[i] = null;
        }
        state.addGold(value);
        _say('Vendeu as peças por $value moedas.');
      },
    );
  }

  _Entry _buy(String id) {
    final item = items[id]!;
    final price = item.price ?? 0;
    return _Entry(
      icon: 'item_$id',
      label: () => '${item.name}  — $price moedas  (tem ${state.countItem(id)})',
      detail: () => item.description,
      action: () {
        if (state.data.gold < price) return _say('Moedas insuficientes.', _bad);
        if (state.roomFor(id) <= 0) return _say('Inventário cheio.', _bad);
        state.addItem(id, 1);
        state.addGold(-price);
        _say('Comprou ${item.name}.');
      },
    );
  }

  _Entry _sell() {
    final materials = [for (final id in itemIds) if (items[id]!.kind == ItemKind.material) id];
    int total() => materials.fold(0, (sum, id) => sum + state.countItem(id) * items[id]!.sell);
    return _Entry(
      icon: 'item_gel_gosma',
      label: () => 'Vender materiais  — ● ${total()}',
      detail: () {
        final have = materials.where((id) => state.countItem(id) > 0);
        return have.isNotEmpty ? have.map((id) => '${state.countItem(id)}× ${items[id]!.name}').join(', ') : 'Nenhum material na mochila.';
      },
      action: () {
        final value = total();
        if (value == 0) return _say('Você não tem materiais para vender.', _bad);
        for (final id in materials) {
          final n = state.countItem(id);
          if (n > 0) state.removeItem(id, n);
        }
        state.addGold(value);
        _say('Vendeu tudo por $value moedas.');
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final acougue = widget.vendor == ShopVendor.acougue;
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) => _Frame(
        maxWidth: 640,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            TexImage(acougue ? 'acougueiro_0' : 'mercador_0', scale: 1.1),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(acougue ? 'Seu Joaquim, o açougueiro' : 'Mercador Bento',
                    style: const TextStyle(fontSize: 18, color: Palette.gold, fontWeight: FontWeight.bold)),
                Hint(acougue ? '"Barriga cheia, espada firme!"' : '"Um bom capacete muda tudo, aventureiro!"', color: const Color(0xffe8d8c0)),
              ]),
            ),
            Text('● ${state.data.gold}', style: const TextStyle(fontSize: 16, color: Palette.gold, fontWeight: FontWeight.bold)),
            const SizedBox(width: 10),
            CloseBtn(onClose: widget.onClose),
          ]),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.separated(
              itemCount: _entries.length,
              separatorBuilder: (_, _) => const SizedBox(height: 4),
              itemBuilder: (context, i) {
                final e = _entries[i];
                return Material(
                  color: Palette.wood2,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      e.action();
                      setState(() {});
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      child: Row(children: [
                        SizedBox(width: 44, height: 40, child: Center(child: e.icon.startsWith('icone') ? TexImage(e.icon, scale: 0.9) : ItemIcon(e.icon.substring(5), size: 36))),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(e.label(), style: const TextStyle(fontSize: 14, color: Colors.white)),
                            Hint(e.detail(), size: 11),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          _Toast(_feedback, color: _color),
          const Hint('Toque para comprar ou vender.', size: 11, align: TextAlign.center, color: Color(0xff8f8270)),
        ]),
      ),
    );
  }
}

// ======================================================================
// Banco
// ======================================================================

class BankPanel extends StatefulWidget {
  final VoidCallback onClose;
  const BankPanel({super.key, required this.onClose});
  @override
  State<BankPanel> createState() => _BankPanelState();
}

class _BankPanelState extends State<BankPanel> {
  final _amount = TextEditingController();
  String _toast = '';

  void _move(bool deposit, [bool all = false]) {
    final want = all ? (deposit ? state.data.gold : state.data.bankGold) : (int.tryParse(_amount.text.trim()) ?? 0);
    if (want <= 0) return setState(() => _toast = 'Digite uma quantia maior que zero.');
    final done = deposit ? state.deposit(want) : state.withdraw(want);
    setState(() => _toast = done == 0
        ? (deposit ? 'Você não tem moedas na mochila.' : 'O cofre está vazio.')
        : (deposit ? 'Depositou ● $done.' : 'Sacou ● $done.'));
  }

  Widget _grid(List<Slot?> slots, bool toBank, int cols) => GridView.count(
        crossAxisCount: cols,
        mainAxisSpacing: 3,
        crossAxisSpacing: 3,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (var i = 0; i < slots.length; i++)
            GestureDetector(
              onTap: () {
                final s = slots[i];
                if (s == null) return;
                final name = items[s.id]!.name;
                final moved = state.transferSlot(i, toBank);
                setState(() => _toast = moved == 0
                    ? (toBank ? 'O cofre está cheio.' : 'A mochila está cheia.')
                    : '${toBank ? 'Guardou' : 'Pegou'} $moved× $name.');
              },
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0x55000000),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: Palette.wood3, width: 1.5),
                ),
                child: Stack(children: [
                  if (slots[i] != null) Center(child: ItemIcon(slots[i]!.id, size: 26)),
                  if (slots[i] != null && slots[i]!.qty > 1)
                    Positioned(right: 2, bottom: 0, child: Text('${slots[i]!.qty}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold))),
                ]),
              ),
            ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final usedBank = state.data.bankItems.where((s) => s != null).length;
        final usedBag = state.data.inventory.where((s) => s != null).length;
        return _Frame(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PanelTop(title: const Text('Banco do Elmo · Dona Aurélia'), onClose: widget.onClose),
            const Hint('"Aqui suas moedas e itens ficam seguros, mesmo se você desmaiar lá fora."'),
            const SizedBox(height: 6),
            Expanded(
              child: ListView(children: [
                Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  _box(child: Text('Na mochila  ● ${state.data.gold}', style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold))),
                  _box(child: Text('No cofre  ● ${state.data.bankGold}', style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold))),
                  SizedBox(
                    width: 110,
                    child: TextField(
                      controller: _amount,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(hintText: 'Quantia'),
                      onSubmitted: (_) => _move(true),
                    ),
                  ),
                  WoodButton('Depositar', kind: BtnKind.primary, fontSize: 12, onPressed: () => _move(true)),
                  WoodButton('Sacar', fontSize: 12, onPressed: () => _move(false)),
                  WoodButton('Depositar tudo', kind: BtnKind.link, fontSize: 12, onPressed: () => _move(true, true)),
                  WoodButton('Sacar tudo', kind: BtnKind.link, fontSize: 12, onPressed: () => _move(false, true)),
                ]),
                const SizedBox(height: 8),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    flex: 2,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Mochila ($usedBag/${state.data.inventory.length})', style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      _grid(state.data.inventory, true, 6),
                    ]),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    flex: 3,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Cofre ($usedBank/$bankSize)', style: const TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 4),
                      _grid(state.data.bankItems, false, 9),
                    ]),
                  ),
                ]),
                const SizedBox(height: 6),
                const Hint('Toque num item para passar a pilha para o outro lado.'),
              ]),
            ),
            _Toast(_toast),
          ]),
        );
      },
    );
  }
}

// ======================================================================
// Portal das fases
// ======================================================================

class PortalPanel extends StatelessWidget {
  final VoidCallback onClose;
  final void Function(String zone) onPick;
  const PortalPanel({super.key, required this.onClose, required this.onPick});

  @override
  Widget build(BuildContext context) {
    return _Frame(
      maxWidth: 720,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelTop(title: const Text('Portal das Fases'), onClose: onClose),
        const Hint('Cada fase tem 6 áreas: atravesse a área e use o portal do fim para seguir. Aqui você volta para a área mais avançada de cada fase.'),
        const SizedBox(height: 8),
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            final cols = c.maxWidth > 560 ? 2 : 1;
            final w = (c.maxWidth - (cols - 1) * 6) / cols;
            return SingleChildScrollView(
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (var phase = 1; phase <= phaseCount; phase++)
                  () {
                    final reached = [for (var k = 0; k < areasPerPhase; k++) if (state.isPortalKnown(phase, k)) k];
                    final open = phase == 1 || reached.isNotEmpty;
                    final area = reached.isNotEmpty ? reached.reduce(math.max) + 1 : 1;
                    final r = levelRange(phase);
                    return SizedBox(
                      width: w,
                      child: Opacity(
                        opacity: open ? 1 : 0.45,
                        child: Material(
                          color: Palette.wood2,
                          borderRadius: BorderRadius.circular(8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: open ? () => onPick(areaId(phase, area)) : null,
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text.rich(TextSpan(children: [
                                  TextSpan(text: 'Fase $phase', style: const TextStyle(fontWeight: FontWeight.bold, color: Palette.gold)),
                                  TextSpan(text: open ? ' · ${phaseName(phase)}' : ' · ???'),
                                  if (bossPhases.contains(phase)) const TextSpan(text: '  ☠', style: TextStyle(color: Palette.danger)),
                                ])),
                                Hint(open ? 'Nv ${r[0]}–${r[1]} · Área $area/$areasPerPhase' : 'ainda não alcançada', size: 11),
                              ]),
                            ),
                          ),
                        ),
                      ),
                    );
                  }(),
              ]),
            );
          }),
        ),
      ]),
    );
  }
}

// ======================================================================
// Pausa e chat
// ======================================================================

class PausePanel extends StatefulWidget {
  final VoidCallback onResume;
  final Future<void> Function() onLogout;
  const PausePanel({super.key, required this.onResume, required this.onLogout});
  @override
  State<PausePanel> createState() => _PausePanelState();
}

class _PausePanelState extends State<PausePanel> {
  bool _busy = false;
  String _error = '';
  @override
  Widget build(BuildContext context) {
    return Center(
      child: WoodPanel(
        width: 380,
        child: Material(
          color: Colors.transparent,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Pausado', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Palette.gold)),
            const SizedBox(height: 12),
            WoodButton('Continuar', kind: BtnKind.primary, expand: true, onPressed: widget.onResume),
            const SizedBox(height: 8),
            WoodButton(_busy ? 'Salvando...' : 'Sair e voltar ao menu',
                kind: BtnKind.danger,
                expand: true,
                onPressed: _busy
                    ? null
                    : () async {
                        setState(() => _busy = true);
                        try {
                          await widget.onLogout();
                        } catch (e) {
                          if (mounted) {
                            setState(() {
                              _busy = false;
                              _error = 'Não foi possível sair agora. Tente de novo.';
                            });
                          }
                        }
                      }),
            const SizedBox(height: 10),
            const Hint(
              'Personagem e classe ficam fixos nesta sessão. Para jogar com outro, saia e entre de novo: você volta ao ponto onde parou.',
              align: TextAlign.center,
            ),
            if (_error.isNotEmpty) Hint(_error, color: Palette.danger, align: TextAlign.center),
          ]),
        ),
      ),
    );
  }
}

class ChatInput extends StatefulWidget {
  final VoidCallback onClose;
  final void Function(String text) onSend;
  const ChatInput({super.key, required this.onClose, required this.onSend});
  @override
  State<ChatInput> createState() => _ChatInputState();
}

class _ChatInputState extends State<ChatInput> {
  final _ctrl = TextEditingController();
  void _submit() {
    final t = _ctrl.text.trim();
    widget.onClose();
    if (t.isNotEmpty) widget.onSend(t);
  }

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: 60),
        child: SizedBox(
          width: math.min(560, MediaQuery.sizeOf(context).width - 40),
          child: Material(
            color: Colors.transparent,
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  autofocus: true,
                  maxLength: 160,
                  textInputAction: TextInputAction.send,
                  decoration: const InputDecoration(hintText: 'Mensagem para quem está nesta fase', counterText: ''),
                  onSubmitted: (_) => _submit(),
                ),
              ),
              const SizedBox(width: 6),
              WoodButton('Enviar', kind: BtnKind.primary, onPressed: _submit),
              const SizedBox(width: 6),
              WoodButton('×', onPressed: widget.onClose),
            ]),
          ),
        ),
      ),
    );
  }
}
