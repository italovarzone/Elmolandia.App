import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'audio/sfx.dart';
import 'core/config.dart';
import 'core/graphics.dart';
import 'core/state.dart';
import 'i18n/i18n.dart';
import 'net/api.dart';
import 'net/realtime.dart';
import 'ui/game_screen.dart';
import 'ui/screens.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    // jogo de ação: sempre deitado, em tela cheia e sem apagar a tela
    await SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }
  unawaited(WakelockPlus.enable().catchError((_) {}));
  await Future.wait([loadLang(), graphics.load(), sfx.load()]);
  runApp(const ElmolandiaApp());
}

class ElmolandiaApp extends StatelessWidget {
  const ElmolandiaApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(title: gameName, debugShowCheckedModeBanner: false, theme: buildTheme(), home: const AppRoot());
  }
}

enum _Screen { boot, auth, select, create, game }

/// Navegação principal: carregamento → login → personagens → jogo.
class AppRoot extends StatefulWidget {
  const AppRoot({super.key});
  @override
  State<AppRoot> createState() => _AppRootState();
}

class _AppRootState extends State<AppRoot> {
  _Screen _screen = _Screen.boot;
  Backend? _backend;
  String _message = '';
  bool _entering = false;

  void _go(_Screen s, [String message = '']) => setState(() {
    _screen = s;
    _message = message;
  });

  Future<void> _play(String id, HelmetId helmet) async {
    final api = _backend!;
    setState(() => _entering = true);
    try {
      await state.loadCharacter(api, id, helmet);
    } finally {
      if (mounted) setState(() => _entering = false);
    }
    // entra no multijogador; se o servidor de tempo real cair, o jogo segue sozinho
    if (!api.isLocal) net.connect(api, state.character.id, state.data.zone);
    state.fullRestore();
    _go(_Screen.game);
  }

  Future<void> _exitGame() async {
    final api = _backend;
    if (api != null && !api.isLocal) {
      try {
        await api.logout();
      } catch (_) {}
      _backend = null;
      _go(_Screen.auth);
    } else {
      _go(_Screen.select);
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = switch (_screen) {
      _Screen.boot => BootScreen(onDone: () => _go(_Screen.auth)),
      _Screen.auth => AuthScreen(
        notice: _message,
        onReady: (api) {
          _backend = api;
          _go(_Screen.select);
        },
      ),
      _Screen.select => SelectScreen(
        key: ValueKey('select$_message'),
        backend: _backend!,
        message: _message,
        onPlay: _play,
        onCreate: () => _go(_Screen.create),
        onLogout: () async {
          final api = _backend;
          _backend = null;
          _go(_Screen.auth);
          if (api != null && !api.isLocal) await api.logout();
        },
      ),
      _Screen.create => CreateScreen(backend: _backend!, onCreated: (msg) => _go(_Screen.select, msg), onBack: () => _go(_Screen.select)),
      _Screen.game => GameScreen(
        onExit: _exitGame,
        onLanguage: (l) async {
          await changeLang(l);
          await _exitGame();
        },
      ),
    };
    // a música da entrada toca em todas as telas fora do jogo
    if (_screen != _Screen.game) {
      sfx.music('titulo');
      sfx.setAmbience(null);
    }
    // o navegador só libera o som depois do primeiro toque
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => sfx.unlock(),
      child: Stack(
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: KeyedSubtree(key: ValueKey('$_screen${lang.name}'), child: child),
          ),
          // idioma e música nas telas de entrada
          if (_screen == _Screen.auth || _screen == _Screen.select)
            Positioned(
              top: 6,
              right: 8,
              child: SafeArea(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final l in Lang.values)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: WoodButton(
                          l.name.toUpperCase(),
                          selected: l == lang,
                          fontSize: 11,
                          onPressed: l == lang
                              ? null
                              : () async {
                                  await changeLang(l);
                                  if (mounted) setState(() {});
                                },
                        ),
                      ),
                    const SizedBox(width: 4),
                    WoodButton(
                      sfx.musicOn ? '🎵' : '🔇',
                      fontSize: 11,
                      onPressed: () {
                        setState(() => sfx.musicOn = !sfx.musicOn);
                        sfx.save();
                      },
                    ),
                  ],
                ),
              ),
            ),
          if (_entering)
            ColoredBox(
              color: const Color(0xcc000000),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: Palette.gold),
                    const SizedBox(height: 12),
                    Hint(t('Entrando no mundo...'), size: 14, color: Palette.text),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
