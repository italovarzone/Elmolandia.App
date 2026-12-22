import 'package:material_ui/material_ui.dart';

import '../audio/sfx.dart';
import '../core/changelog.dart';
import '../core/graphics.dart';
import '../i18n/i18n.dart';
import 'theme.dart';

enum _OptTab { geral, sons, graficos }

/// Opções em abas: Geral (continuar, idioma, ajuda e sair), Sons e ambiente, Gráficos.
class OptionsPanel extends StatefulWidget {
  final VoidCallback onResume;
  final Future<void> Function() onLogout;
  final VoidCallback onHelp;
  final VoidCallback onChangelog;
  final void Function(Lang lang) onLanguage;
  const OptionsPanel({
    super.key,
    required this.onResume,
    required this.onLogout,
    required this.onHelp,
    required this.onChangelog,
    required this.onLanguage,
  });
  @override
  State<OptionsPanel> createState() => _OptionsPanelState();
}

class _OptionsPanelState extends State<OptionsPanel> {
  _OptTab _tab = _OptTab.geral;
  bool _busy = false;
  String _error = '';

  Widget _general() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      WoodButton(t('Continuar'), kind: BtnKind.primary, expand: true, onPressed: widget.onResume),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(child: WoodButton(t('Ajuda'), expand: true, onPressed: widget.onHelp)),
          const SizedBox(width: 8),
          Expanded(child: WoodButton(t('Log de Atualização'), expand: true, onPressed: widget.onChangelog)),
        ],
      ),
      const SizedBox(height: 8),
      Text(t('Idioma'), style: const TextStyle(fontWeight: FontWeight.bold)),
      const SizedBox(height: 4),
      Wrap(
        spacing: 6,
        children: [
          for (final l in Lang.values)
            WoodButton(langName[l]!, selected: l == lang, fontSize: 12, onPressed: l == lang ? null : () => widget.onLanguage(l)),
        ],
      ),
      const SizedBox(height: 12),
      WoodButton(
        _busy ? t('Salvando...') : t('Sair e voltar ao login'),
        kind: BtnKind.danger,
        expand: true,
        onPressed: _busy
            ? null
            : () async {
                setState(() => _busy = true);
                try {
                  await widget.onLogout();
                } catch (_) {
                  if (mounted) {
                    setState(() {
                      _busy = false;
                      _error = t('Não foi possível sair agora. Tente de novo.');
                    });
                  }
                }
              },
      ),
      const SizedBox(height: 8),
      Hint(
        t('Personagem e classe ficam fixos nesta sessão. Para jogar com outro, saia e entre de novo: você volta ao ponto onde parou.'),
        align: TextAlign.center,
      ),
      if (_error.isNotEmpty) Hint(_error, color: Palette.danger, align: TextAlign.center),
    ],
  );

  Widget _slider(String label, double value, void Function(double v) set, {bool off = false, String? preview}) {
    return Row(
      children: [
        SizedBox(width: 110, child: Text(label)),
        Expanded(
          child: Slider(
            value: value,
            divisions: 20,
            activeColor: Palette.gold,
            onChanged: off
                ? null
                : (v) {
                    setState(() => set(v));
                    sfx.save();
                  },
            onChangeEnd: preview == null ? null : (_) => sfx.play(preview),
          ),
        ),
        SizedBox(width: 48, child: Text(off ? t('mudo') : '${(value * 100).round()}%', textAlign: TextAlign.right)),
      ],
    );
  }

  Widget _sounds() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _slider(t('Efeitos'), sfx.volume, (v) => sfx.volume = v, off: sfx.muted, preview: 'coin'),
      _slider(t('Ambiente'), sfx.ambienceVolume, (v) => sfx.ambienceVolume = v, off: sfx.muted),
      _slider(t('Música'), sfx.musicVolume, (v) => sfx.musicVolume = v, off: sfx.muted || !sfx.musicOn),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          WoodButton(
            sfx.musicOn ? t('🎵 Desligar a música') : t('🎵 Ligar a música'),
            onPressed: () {
              setState(() => sfx.musicOn = !sfx.musicOn);
              sfx.save();
            },
          ),
          WoodButton(
            sfx.muted ? t('🔇 Ligar os sons') : t('🔇 Silenciar tudo'),
            kind: sfx.muted ? BtnKind.primary : BtnKind.normal,
            onPressed: () {
              setState(() => sfx.muted = !sfx.muted);
              sfx.save();
            },
          ),
        ],
      ),
    ],
  );

  Widget _graphics() {
    final notes = {
      Quality.baixo: t(
        'Sem clima (neve, folhas, pólen) e sem rastros; poucas faíscas; fundo mais simples (sem névoa, sombra das cavernas e montanhas distantes).',
      ),
      Quality.medio: t('Metade do clima e das faíscas, com rastros.'),
      Quality.alto: t('Todos os efeitos.'),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t('Efeitos de partículas'), style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          children: [
            for (final q in Quality.values)
              WoodButton(qualityLabel(q), selected: graphics.quality == q, onPressed: () => setState(() => graphics.setQuality(q))),
          ],
        ),
        const SizedBox(height: 4),
        Hint(notes[graphics.quality]!),
        const SizedBox(height: 12),
        Text(t('Desempenho'), style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        WoodButton(
          graphics.showFps ? t('📈 Esconder FPS') : t('📈 Mostrar FPS'),
          selected: graphics.showFps,
          onPressed: () => setState(() => graphics.setShowFps(!graphics.showFps)),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget tab(_OptTab id, String label) => Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: WoodButton(label, fontSize: 12, expand: true, selected: _tab == id, onPressed: () => setState(() => _tab = id)),
      ),
    );
    return GameFrame(
      maxWidth: 520,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelTop(title: Text(t('Opções')), onClose: widget.onResume),
          const SizedBox(height: 6),
          Row(children: [tab(_OptTab.geral, t('Geral')), tab(_OptTab.sons, t('Sons e ambiente')), tab(_OptTab.graficos, t('Gráficos'))]),
          const SizedBox(height: 10),
          Expanded(
            child: SingleChildScrollView(
              child: switch (_tab) {
                _OptTab.geral => _general(),
                _OptTab.sons => _sounds(),
                _OptTab.graficos => _graphics(),
              },
            ),
          ),
        ],
      ),
    );
  }
}

List<String> helpLines(bool touch) => touch
    ? [
        t('Joystick (esquerda): andar · para cima: pular'),
        t('empurre duas vezes rápido para correr (gasta mana)'),
        t('Joystick para baixo: descer da tábua'),
        t('⚔  atacar (segure; mira no monstro mais perto)'),
        t('»  esquiva'),
        t('Botões coloridos: poderes · pequenos: atalhos 1 e 2'),
        t('Botão de baixo, no meio: falar, usar portal'),
        t('As outras telas abrem pelos botões do canto'),
      ]
    : [
        t('← → / A D  mover   toque duplo: correr (gasta mana)'),
        t('Espaço / W  pular   ↓+Espaço  descer'),
        t('E  interagir (portal, mercado, banco, missões)'),
        t('J / Z  atacar (mira automática)'),
        t('C  R  F  poderes   Shift / L  esquiva'),
        t('1 / 2  atalhos rápidos'),
        t('I  inventário (e as outras abas do personagem)'),
        t('Enter  chat   Esc  menu'),
        t('As outras telas abrem pelos botões do canto'),
      ];

/// Janela de ajuda com os controles.
class HelpPanel extends StatelessWidget {
  final VoidCallback onClose;
  const HelpPanel({super.key, required this.onClose});
  @override
  Widget build(BuildContext context) {
    return GameFrame(
      maxWidth: 560,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelTop(title: Text(t('Ajuda')), onClose: onClose),
          const SizedBox(height: 6),
          Text(t('Como jogar:')),
          const SizedBox(height: 6),
          Expanded(
            child: ListView(
              children: [
                Text(
                  t('Na tela'),
                  style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold),
                ),
                for (final l in helpLines(true)) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('• $l')),
                const SizedBox(height: 8),
                Text(
                  t('Teclado'),
                  style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold),
                ),
                for (final l in helpLines(false)) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('• $l')),
              ],
            ),
          ),
          WoodButton(t('Entendi'), kind: BtnKind.primary, onPressed: onClose),
        ],
      ),
    );
  }
}

/// Log de Atualização.
class ChangelogPanel extends StatelessWidget {
  final VoidCallback onClose;
  const ChangelogPanel({super.key, required this.onClose});
  @override
  Widget build(BuildContext context) {
    String date(String iso) => iso.split('-').reversed.join('/');
    Widget group(String label, List<String> lines) => lines.isEmpty
        ? const SizedBox.shrink()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, color: Palette.sky),
              ),
              for (final l in lines)
                Padding(
                  padding: const EdgeInsets.only(left: 6, bottom: 3),
                  child: Text('• ${t(l)}', style: const TextStyle(fontSize: 12)),
                ),
            ],
          );
    return GameFrame(
      maxWidth: 640,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelTop(
            onClose: onClose,
            title: Text.rich(
              TextSpan(
                text: t('Log de Atualização'),
                children: [
                  TextSpan(
                    text: '  ${t('Versão atual: v{version}', {'version': currentVersion})}',
                    style: const TextStyle(fontSize: 12, color: Palette.muted, fontWeight: FontWeight.normal),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: ListView(
              children: [
                for (var i = 0; i < changelog.length; i++)
                  Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      initiallyExpanded: i < 3,
                      tilePadding: EdgeInsets.zero,
                      title: Text.rich(
                        TextSpan(
                          text: 'v${changelog[i].version}',
                          style: const TextStyle(color: Palette.gold, fontWeight: FontWeight.bold),
                          children: [
                            TextSpan(
                              text: '  ${date(changelog[i].date)}',
                              style: const TextStyle(color: Palette.muted, fontSize: 12, fontWeight: FontWeight.normal),
                            ),
                          ],
                        ),
                      ),
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        group(t('Novidades'), changelog[i].novidades),
                        group(t('Ajustes'), changelog[i].ajustes),
                        group(t('Correções'), changelog[i].correcoes),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          WoodButton(t('Continuar'), kind: BtnKind.primary, onPressed: onClose),
        ],
      ),
    );
  }
}
