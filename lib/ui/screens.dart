import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../art/textures.dart';
import '../core/appearance.dart';
import '../core/config.dart';
import '../core/phases.dart';
import '../core/state.dart';
import '../i18n/i18n.dart';
import '../net/api.dart';
import 'theme.dart';

String errorText(Object err) => err is ApiError ? err.message : t('Algo deu errado. Tente de novo.');

List<String> get _bootPhrases => [
  t('Forjando capacetes...'),
  t('Afiando espadas...'),
  t('Plantando as árvores da vila...'),
  t('Acordando os monstros...'),
  t('Acendendo os portais...'),
];

// ---------- carregamento ----------

/// Gera todas as texturas do jogo (pixel art feita em código) mostrando o progresso.
class BootScreen extends StatefulWidget {
  final VoidCallback onDone;
  const BootScreen({super.key, required this.onDone});
  @override
  State<BootScreen> createState() => _BootScreenState();
}

class _BootScreenState extends State<BootScreen> {
  double _progress = 0;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final it = Tex.generateAll().iterator;
    var last = DateTime.now();
    while (it.moveNext()) {
      if (DateTime.now().difference(last).inMilliseconds > 24) {
        if (mounted) setState(() => _progress = it.current);
        await Future<void>.delayed(Duration.zero);
        last = DateTime.now();
      }
    }
    if (mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final phrase = _bootPhrases[(_progress * (_bootPhrases.length - 1)).floor().clamp(0, _bootPhrases.length - 1)];
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Logo(),
            const SizedBox(height: 24),
            SizedBox(
              width: 320,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: _progress, minHeight: 12, color: Palette.gold, backgroundColor: Palette.wood2),
              ),
            ),
            const SizedBox(height: 10),
            Hint(phrase, size: 13),
          ],
        ),
      ),
    );
  }
}

class Logo extends StatelessWidget {
  final double size;
  const Logo({super.key, this.size = 40});
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Elmolandia',
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w900,
            color: Palette.gold,
            letterSpacing: 1.5,
            shadows: const [
              Shadow(color: Color(0xff7a4a1a), offset: Offset(3, 3)),
              Shadow(color: Colors.black, blurRadius: 8),
            ],
          ),
        ),
        Text(
          t('Elmos Lendários'),
          style: TextStyle(fontSize: size * 0.38, color: Palette.border, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }
}

/// Fundo das telas de menu: céu da vila com as colinas.
class MenuBackdrop extends StatelessWidget {
  final Widget child;
  const MenuBackdrop({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(painter: _BackdropPainter()),
        SafeArea(child: child),
      ],
    );
  }
}

class _BackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final sky = Tex.maybe('ceu_campos');
    final paint = Paint()..filterQuality = FilterQuality.none;
    if (sky != null) {
      canvas.drawImageRect(sky, Rect.fromLTWH(0, 0, sky.width.toDouble(), sky.height.toDouble()), Offset.zero & size, paint);
    } else {
      canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xff10131c));
    }
    final scale = size.height / gameHeight;
    for (final key in ['longe_campos', 'meio_campos', 'perto_campos']) {
      final img = Tex.maybe(key);
      if (img == null) continue;
      final w = img.width * scale;
      final h = img.height * scale;
      for (var x = 0.0; x < size.width; x += w) {
        canvas.drawImageRect(
          img,
          Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
          Rect.fromLTWH(x, size.height - h, w, h),
          paint,
        );
      }
    }
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0x66000000));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ---------- login ----------

class AuthScreen extends StatefulWidget {
  final String notice;
  final void Function(Backend backend) onReady;
  const AuthScreen({super.key, this.notice = '', required this.onReady});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _login = true;
  bool _busy = false;
  late String _error = widget.notice;
  final _server = TextEditingController();
  final _user = TextEditingController();
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  String _online = '…';
  String _onlineLabel = t('verificando quem está online');
  Timer? _timer;
  SharedPreferences? _prefs;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      _prefs = p;
      _server.text = p.getString('server') ?? '';
      _user.text = p.getString('user') ?? '';
      if (mounted) setState(() {});
      _checkOnline();
    });
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _checkOnline());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _checkOnline() async {
    if (_server.text.trim().isEmpty) {
      if (mounted) {
        setState(() {
          _online = '–';
          _onlineLabel = t('informe o endereço do servidor para jogar online');
        });
      }
      return;
    }
    final (ok, n) = await RemoteBackend(_server.text).health();
    if (!mounted) return;
    setState(() {
      _online = ok ? '$n' : '–';
      _onlineLabel = !ok
          ? t('servidor indisponível no momento')
          : n == 0
          ? t('jogadores online. Seja o primeiro!')
          : n == 1
          ? t('jogador online agora')
          : t('jogadores online agora');
    });
  }

  Future<void> _submit() async {
    if (!_login && _pass.text != _pass2.text) {
      setState(() => _error = t('As senhas não conferem.'));
      return;
    }
    if (_server.text.trim().isEmpty) {
      setState(() => _error = t('Informe o endereço do servidor (ou jogue offline).'));
      return;
    }
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final api = RemoteBackend(_server.text);
      if (_login) {
        await api.login(_user.text.trim(), _pass.text);
      } else {
        await api.register(_user.text.trim(), _pass.text);
      }
      await _prefs?.setString('server', _server.text.trim());
      await _prefs?.setString('user', _user.text.trim());
      widget.onReady(api);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final side = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const Logo(size: 34),
        const SizedBox(height: 6),
        Hint(t('Cada capacete, um herói diferente.'), size: 14, color: Palette.text),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(color: const Color(0x55000000), borderRadius: BorderRadius.circular(8)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: _online == '–' ? Palette.muted : Palette.ok, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text(
                _online,
                style: const TextStyle(fontWeight: FontWeight.bold, color: Palette.gold, fontSize: 16),
              ),
              const SizedBox(width: 6),
              Flexible(child: Hint(_onlineLabel)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Hint(
          t('• 21 fases e 5 chefes\n• 3 classes e 15 poderes\n• Multijogador com chat\n• Modo offline salvo no aparelho'),
          size: 13,
          color: Palette.text,
        ),
      ],
    );

    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: WoodButton(t('Entrar'), selected: _login, onPressed: () => setState(() => _login = true)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: WoodButton(t('Criar conta'), selected: !_login, onPressed: () => setState(() => _login = false)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _server,
          decoration: InputDecoration(labelText: t('Servidor'), hintText: t('meusite.com ou 192.168.0.10:3001')),
          keyboardType: TextInputType.url,
          autocorrect: false,
          onSubmitted: (_) => _checkOnline(),
          onEditingComplete: _checkOnline,
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _user,
          decoration: InputDecoration(labelText: t('Usuário'), counterText: ''),
          maxLength: 20,
          autocorrect: false,
        ),
        if (!_login) Hint(t('3 a 20 caracteres: letras, números ou _')),
        TextField(
          controller: _pass,
          decoration: InputDecoration(labelText: t('Senha'), counterText: ''),
          obscureText: true,
          maxLength: 72,
        ),
        if (!_login) ...[
          TextField(
            controller: _pass2,
            decoration: InputDecoration(labelText: t('Confirmar senha'), counterText: ''),
            obscureText: true,
            maxLength: 72,
          ),
          Hint(t('Mínimo de 6 caracteres.')),
        ],
        if (_error.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Hint(_error, color: Palette.danger, size: 13),
          ),
        const SizedBox(height: 6),
        WoodButton(_login ? t('Entrar') : t('Criar conta'), kind: BtnKind.primary, expand: true, onPressed: _busy ? null : _submit),
        const SizedBox(height: 10),
        WoodButton(t('Jogar offline (salva no aparelho)'), expand: true, onPressed: _busy ? null : () => widget.onReady(LocalBackend())),
      ],
    );

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: MenuBackdrop(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: WoodPanel(
              width: 760,
              child: LayoutBuilder(
                builder: (context, c) {
                  final wide = c.maxWidth > 560;
                  return wide
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(child: side),
                            const SizedBox(width: 20),
                            Expanded(child: form),
                          ],
                        )
                      : Column(children: [side, const SizedBox(height: 16), form]);
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------- seleção de personagem ----------

class SelectScreen extends StatefulWidget {
  final Backend backend;
  final String message;
  final Future<void> Function(String id, HelmetId helmet) onPlay;
  final VoidCallback onCreate;
  final VoidCallback onLogout;
  const SelectScreen({
    super.key,
    required this.backend,
    this.message = '',
    required this.onPlay,
    required this.onCreate,
    required this.onLogout,
  });
  @override
  State<SelectScreen> createState() => _SelectScreenState();
}

class _SelectScreenState extends State<SelectScreen> {
  List<CharacterSummary>? _list;
  late String _message = widget.message;
  String _error = '';
  bool _busy = false;
  final Map<String, HelmetId> _chosen = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await widget.backend.listCharacters();
      if (mounted) setState(() => _list = list);
    } catch (e) {
      if (e is ApiError && e.status == 401) {
        widget.onLogout();
        return;
      }
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  Future<void> _run(Future<void> Function() task) async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      await task();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _card(CharacterSummary c) {
    final chosen = _chosen[c.id] ?? c.current;
    final owned = helmetOrder.where(c.owned.contains).toList();
    return _SlotBox(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          HeroPreview(helmet: chosen, look: c.appearance, gearKey: c.gear[chosen] ?? '00000', scale: 2.4),
          const SizedBox(height: 4),
          Text(
            c.name,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Palette.gold),
          ),
          Hint('${classLabel(c.helmet)} · ${helmets[c.current]!.name} Nv ${c.level}', align: TextAlign.center),
          Hint('${zoneName(c.zone)} · ● ${c.gold}', align: TextAlign.center),
          if (owned.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                alignment: WrapAlignment.center,
                children: [
                  for (final id in owned)
                    WoodButton(
                      helmets[id]!.name,
                      fontSize: 11,
                      selected: id == chosen,
                      onPressed: () => setState(() => _chosen[c.id] = id),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              WoodButton(t('Jogar'), kind: BtnKind.primary, onPressed: _busy ? null : () => _run(() => widget.onPlay(c.id, chosen))),
              const SizedBox(width: 8),
              WoodButton(
                t('Excluir'),
                kind: BtnKind.danger,
                onPressed: _busy
                    ? null
                    : () async {
                        if (!await confirmDialog(
                          context,
                          t('Excluir {name} para sempre? Todo o progresso dele será perdido.', {'name': c.name}),
                          ok: t('Excluir'),
                        )) {
                          return;
                        }
                        await _run(() async {
                          await widget.backend.deleteCharacter(c.id);
                          await state.forgetLocal(c.id);
                          _message = t('{name} foi excluído.', {'name': c.name});
                          await _load();
                        });
                      },
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    final cards = <Widget>[
      if (list != null) ...list.map(_card),
      if (list != null)
        for (var i = list.length; i < 3; i++)
          _SlotBox(
            empty: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Hint(t('Espaço livre'), size: 14),
                const SizedBox(height: 10),
                WoodButton(t('+ Criar personagem'), onPressed: widget.onCreate),
              ],
            ),
          ),
    ];
    return Scaffold(
      body: MenuBackdrop(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: WoodPanel(
              width: 820,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          widget.backend.isLocal ? t('Modo offline') : t('Olá, {username}!', {'username': widget.backend.username}),
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Palette.gold),
                        ),
                      ),
                      WoodButton(widget.backend.isLocal ? t('Voltar') : t('Sair da conta'), kind: BtnKind.link, onPressed: widget.onLogout),
                    ],
                  ),
                  Hint(
                    widget.backend.isLocal ? t('Seus heróis ficam salvos neste aparelho.') : t('Escolha um herói ou crie um novo.'),
                    size: 13,
                  ),
                  const SizedBox(height: 12),
                  if (list == null && _error.isEmpty)
                    Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: Hint(t('Carregando personagens...'))),
                    ),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final c in cards)
                        Expanded(
                          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: c),
                        ),
                    ],
                  ),
                  if (_error.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Hint(_error, color: Palette.danger, size: 13),
                    ),
                  if (_message.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Hint(_message, color: Palette.ok, size: 13),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SlotBox extends StatelessWidget {
  final Widget child;
  final bool empty;
  const _SlotBox({required this.child, this.empty = false});
  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 230),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: empty ? const Color(0x33000000) : Palette.wood2,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Palette.wood3, width: 2),
      ),
      child: Center(child: child),
    );
  }
}

// ---------- criação ----------

class CreateScreen extends StatefulWidget {
  final Backend backend;
  final void Function(String message) onCreated;
  final VoidCallback onBack;
  const CreateScreen({super.key, required this.backend, required this.onCreated, required this.onBack});
  @override
  State<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends State<CreateScreen> {
  HelmetId _helmet = HelmetId.guerreiro;
  List<int> _look = randomAppearance().values;
  final _name = TextEditingController();
  String _error = '';
  bool _busy = false;

  Appearance get _appearance => Appearance.fromValues(_look);

  Future<void> _create() async {
    setState(() {
      _busy = true;
      _error = '';
    });
    try {
      final c = await widget.backend.createCharacter(_name.text.trim(), _helmet, _appearance);
      widget.onCreated(t('{name} está pronto para a aventura!', {'name': c.name}));
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Um campo da aparência: amostras de cor ou setas para os estilos.
  Widget _field(int i) {
    final f = appearanceFields[i];
    final colors = f.colors;
    final title = Text(f.label, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12));
    if (colors != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          title,
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var k = 0; k < colors.length; k++)
                Tooltip(
                  message: f.options[k],
                  child: GestureDetector(
                    onTap: () => setState(() => _look[i] = k),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: hexColor(colors[k]),
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(color: k == _look[i] ? Palette.gold : Palette.wood3, width: k == _look[i] ? 3 : 2),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
    }
    void step(int d) => setState(() => _look[i] = (_look[i] + d + f.count) % f.count);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        title,
        const SizedBox(height: 4),
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left, color: Palette.gold),
              onPressed: () => step(-1),
            ),
            Expanded(
              child: Text(f.options[_look[i]], textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right, color: Palette.gold),
              onPressed: () => step(1),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 700;
    final classes = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final id in helmetOrder)
          GestureDetector(
            onTap: () => setState(() => _helmet = id),
            child: Container(
              width: wide ? 250 : 210,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: id == _helmet ? Palette.wood3 : Palette.wood2,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: id == _helmet ? Palette.gold : Palette.wood3, width: 2),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    classLabel(id),
                    style: const TextStyle(fontWeight: FontWeight.bold, color: Palette.gold),
                  ),
                  Text('${helmets[id]!.name}. ${helmets[id]!.description}', style: const TextStyle(fontSize: 11)),
                  const SizedBox(height: 4),
                  Hint(t('Habilidade: {name}', {'name': helmets[id]!.skillName}), size: 11),
                ],
              ),
            ),
          ),
      ],
    );
    final preview = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0x55000000), borderRadius: BorderRadius.circular(10)),
      child: Column(
        children: [
          HeroPreview(helmet: _helmet, look: _appearance, scale: wide ? 4 : 3),
          const SizedBox(height: 8),
          WoodButton(
            t('Aleatório'),
            leading: const Icon(Icons.casino_outlined, size: 16),
            onPressed: () => setState(() => _look = randomAppearance().values),
          ),
        ],
      ),
    );
    final fields = LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth > 520 ? 2 : 1;
        final w = (c.maxWidth - (cols - 1) * 12) / cols;
        return Wrap(
          spacing: 12,
          runSpacing: 10,
          children: [for (var i = 0; i < appearanceFields.length; i++) SizedBox(width: w, child: _field(i))],
        );
      },
    );
    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _name,
          maxLength: 14,
          decoration: InputDecoration(labelText: t('Nome do herói'), counterText: ''),
          autocorrect: false,
        ),
        Hint(t('3 a 14 letras ou números, sem espaços. Precisa ser único.')),
        const SizedBox(height: 8),
        Text(t('Classe inicial'), style: const TextStyle(fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        classes,
        Hint(t('Os outros capacetes podem ser comprados na vila depois.')),
        const SizedBox(height: 10),
        Text(
          t('Aparência'),
          style: const TextStyle(fontWeight: FontWeight.bold, color: Palette.gold),
        ),
        const SizedBox(height: 6),
        fields,
      ],
    );

    return Scaffold(
      body: MenuBackdrop(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: WoodPanel(
                width: 900,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      t('Novo herói'),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Palette.gold),
                    ),
                    const SizedBox(height: 10),
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          preview,
                          const SizedBox(width: 16),
                          Expanded(child: form),
                        ],
                      )
                    else ...[
                      Center(child: preview),
                      const SizedBox(height: 10),
                      form,
                    ],
                    if (_error.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Hint(_error, color: Palette.danger, size: 13),
                      ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        WoodButton(t('Voltar'), onPressed: widget.onBack),
                        const SizedBox(width: 10),
                        WoodButton(t('Criar herói'), kind: BtnKind.primary, onPressed: _busy ? null : _create),
                      ],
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
