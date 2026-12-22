import 'dart:async';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config.dart';

/// Tempo mínimo entre dois toques do mesmo efeito, em milissegundos (evita estourar
/// com dezenas de golpes juntos). Os outros usam 20.
const Map<String, int> _gaps = {'click': 30, 'tick': 25, 'step': 60, 'coin': 45, 'spin': 60, 'boom': 50, 'iceHit': 40, 'enemyHit': 40};

/// Voz de cada tipo de monstro (gemido ao apanhar, grito ao cair): arquivos e velocidade.
const Map<Archetype, (List<String>, double)> _voices = {
  Archetype.gosma: (['gosma1', 'gosma2', 'gosma3', 'gosma4', 'gosma5'], 1),
  Archetype.cogumelo: (['gosma1', 'gosma2', 'gosma3', 'gosma4', 'gosma5'], 0.75),
  Archetype.besouro: (['mordida1', 'mordida2', 'mordida3'], 0.85),
  Archetype.aranha: (['mordida1', 'mordida2', 'mordida3'], 1.15),
  Archetype.morcego: (['sombra1', 'sombra2', 'sombra3', 'sombra4', 'sombra5'], 1.5),
  Archetype.espirito: (['sombra1', 'sombra2', 'sombra3', 'sombra4', 'sombra5'], 1),
  Archetype.lobo: (['lobisomem', 'fera1', 'fera2'], 1.15),
  Archetype.esqueleto: (['fera3', 'fera4', 'fera5', 'fera6'], 1.3),
  Archetype.golem: (['gigante1', 'gigante2', 'gigante3', 'gigante4', 'gigante5'], 1),
};

/// Ambiente de cada região: volume de cada base em loop e os sons soltos
/// (intervalo em segundos e volume). Os arquivos já vêm com filtro, velocidade e eco.
const Map<ThemeId, (List<double>, List<(double, double, double)>)> _ambience = {
  ThemeId.campos: ([0.35, 0.28], [(18, 34, 0.18)]),
  ThemeId.floresta: ([0.32, 0.12], [(5, 11, 1), (14, 28, 0.14)]),
  ThemeId.pantano: ([0.45], [(4, 9, 0.25)]),
  ThemeId.gruta: ([0.4, 0.32], [(9, 20, 0.22), (16, 34, 0.18)]),
  ThemeId.deserto: ([0.4], [(6, 13, 1)]),
  ThemeId.neve: ([0.38], [(4, 9, 1)]),
  ThemeId.vulcao: ([0.32, 0.4], [(2, 5, 0.3), (18, 36, 0.15)]),
};

/// Os efeitos que existem (cada um com três variações gravadas).
const List<String> soundIds = [
  'click', 'tick', 'open', 'close', 'bankOpen', 'bankClose', 'shopOpen', 'questOpen', 'error', 'coins', 'equip', //
  'unequip', 'learn', 'attr', 'questAccept', 'questDone', 'chat', 'step', 'jump', 'land', 'run', 'dash', 'hurt',
  'faint', 'levelUp', 'noMana', 'coin', 'pickup', 'drink', 'eat', 'pit', 'portal', 'sealed', 'swing0', 'swing1',
  'thrust', 'swordHit', 'charge', 'spin', 'warCry', 'bow', 'bowHeavy', 'volley', 'fire', 'boom', 'ice', 'iceHit',
  'novaCharge', 'nova', 'meteorFall', 'meteor', 'enemyHit', 'crit', 'enemyDie', 'bossDie', 'golemJump', 'slam',
];

/// Uma faixa em loop (base do ambiente ou música) com volume que sobe e desce devagar.
class _Loop {
  _Loop(this.file, this.level);
  final String file;
  final double level;
  final AudioPlayer player = AudioPlayer();
  double fade = 0;
  double target = 1;
  bool dead = false;

  Future<void> start() async {
    try {
      await player.setReleaseMode(ReleaseMode.loop);
      await player.play(AssetSource('sons/$file.ogg'), volume: 0);
    } catch (_) {
      dead = true;
    }
  }

  void apply(double gain) {
    if (dead) return;
    player.setVolume((level * fade * gain).clamp(0, 1).toDouble()).catchError((_) {});
  }

  void dispose() {
    dead = true;
    player.stop().catchError((_) {});
    player.dispose().catchError((_) {});
  }
}

/// Efeitos sonoros, ambiente e música, com os volumes guardados no aparelho.
///
/// Os sons e as músicas são os da versão web: as gravações (CC0) e os instrumentos
/// sintetizados foram gravados em arquivos, então aqui é só tocar.
class Sfx {
  static const _key = 'elmos-sons';
  double volume = 0.8;
  double ambienceVolume = 0.5;
  double musicVolume = 0.45;
  bool musicOn = true;
  bool muted = false;

  /// X do herói no mundo: os sons com posição ficam mais baixos conforme a distância.
  double? listenerX;

  SharedPreferences? _prefs;
  final _rng = math.Random();
  final Map<String, int> _last = {};
  final List<AudioPlayer> _pool = [];
  int _next = 0;
  bool _ready = false;

  ThemeId? _ambTheme;
  Object? _wantAmb;
  final List<_Loop> _beds = [];
  final List<Timer> _ambTimers = [];

  String? _songId;
  String? _wantSong;
  final List<_Loop> _songs = [];
  Timer? _fader;

  Future<void> load() async {
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      volume = p.getDouble('$_key.fx') ?? volume;
      ambienceVolume = p.getDouble('$_key.amb') ?? ambienceVolume;
      musicVolume = p.getDouble('$_key.music') ?? musicVolume;
      musicOn = p.getBool('$_key.musicOn') ?? musicOn;
      muted = p.getBool('$_key.muted') ?? muted;
    } catch (_) {}
    unawaited(_init());
  }

  Future<void> _init() async {
    try {
      await AudioPlayer.global.setAudioContext(
        AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers, respectSilence: true).build(),
      );
    } catch (_) {}
    for (var i = 0; i < 12; i++) {
      final p = AudioPlayer();
      try {
        await p.setReleaseMode(ReleaseMode.stop);
        if (!kIsWeb) await p.setPlayerMode(PlayerMode.lowLatency);
      } catch (_) {}
      _pool.add(p);
    }
    _ready = true;
    // no celular, o AudioCache copia os arquivos do pacote para o disco na primeira vez
    if (!kIsWeb) {
      try {
        await AudioCache.instance.loadAll([
          for (final id in soundIds)
            for (var v = 0; v < 3; v++) 'sons/fx_${id}_$v.ogg',
        ]);
      } catch (_) {}
    }
  }

  void save() {
    final p = _prefs;
    applyVolumes();
    if (p == null) return;
    p.setDouble('$_key.fx', volume);
    p.setDouble('$_key.amb', ambienceVolume);
    p.setDouble('$_key.music', musicVolume);
    p.setBool('$_key.musicOn', musicOn);
    p.setBool('$_key.muted', muted);
  }

  double get _fxGain => muted ? 0 : math.min(1, volume * volume * 1.4);
  double get _ambGain => muted ? 0 : math.min(1, ambienceVolume * ambienceVolume * 1.4);
  double get _musicGain => muted || !musicOn ? 0 : math.min(1, musicVolume * musicVolume * 1.4);

  void applyVolumes() {
    for (final b in _beds) {
      b.apply(_ambGain);
    }
    for (final s in _songs) {
      s.apply(_musicGain);
    }
    // música desligada: para de vez; religada: volta a tocar
    if (!musicOn || muted) {
      if (_songId != null) _playSong(null);
    } else if (_songId == null && _wantSong != null) {
      _playSong(_wantSong);
    }
  }

  /// Toca um efeito. `x` (no mundo) deixa o som mais baixo conforme a distância do herói;
  /// `rate` muda a velocidade (monstros grandes soam mais graves); `voice` soma a voz de
  /// um tipo de monstro.
  void play(String name, {double volume = 1, double rate = 1, double? x, Archetype? voice}) {
    if (!_ready || muted || this.volume <= 0) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - (_last[name] ?? 0) < (_gaps[name] ?? 20)) return;
    _last[name] = now;
    var vol = volume;
    final lx = listenerX;
    if (x != null && lx != null) vol *= math.max(0, 1 - (x - lx).abs() / 1000);
    if (vol < 0.03) return;
    _fire('fx_${name}_${_rng.nextInt(3)}', vol * _fxGain, rate);
    final v = voice == null ? null : _voices[voice];
    if (v != null) _fire('voz_${v.$1[_rng.nextInt(v.$1.length)]}', vol * 0.75 * _fxGain, rate * v.$2);
  }

  void _fire(String file, double vol, double rate) {
    if (_pool.isEmpty) return;
    final p = _pool[_next];
    _next = (_next + 1) % _pool.length;
    final v = vol.clamp(0, 1).toDouble();
    final r = rate.clamp(0.5, 2).toDouble();
    () async {
      try {
        await p.stop();
        await p.setPlaybackRate(r);
        await p.play(AssetSource('sons/$file.ogg'), volume: v);
      } catch (_) {}
    }();
  }

  /// Troca o som de fundo para o da região (`null` desliga). A mesma região continua
  /// tocando sem emendas quando o herói só muda de área dentro dela.
  void setAmbience(Object? theme) {
    _wantAmb = theme;
    final t = theme is ThemeId ? theme : null;
    if (t == _ambTheme) return;
    _ambTheme = t;
    for (final b in _beds) {
      b.target = 0;
    }
    for (final timer in _ambTimers) {
      timer.cancel();
    }
    _ambTimers.clear();
    if (t != null) {
      final def = _ambience[t]!;
      for (var i = 0; i < def.$1.length; i++) {
        final loop = _Loop('amb_${t.name}_$i', def.$1[i]);
        _beds.add(loop);
        unawaited(loop.start());
      }
      for (var i = 0; i < def.$2.length; i++) {
        final ev = def.$2[i];
        void schedule() {
          final secs = ev.$1 + _rng.nextDouble() * (ev.$2 - ev.$1);
          _ambTimers.add(
            Timer(Duration(milliseconds: (secs * 1000).round()), () {
              if (_ambTheme != t) return;
              if (!muted) _fire('ev_${t.name}_${i}_${_rng.nextInt(3)}', ev.$3 * _ambGain, 1);
              schedule();
            }),
          );
        }

        schedule();
      }
    }
    _runFader();
  }

  /// Toca a música da região (ou `'titulo'` na tela de entrada; `null` para).
  void music(Object? theme) {
    final id = theme is ThemeId ? theme.name : theme as String?;
    _wantSong = id;
    if (!musicOn || muted) return;
    _playSong(id);
  }

  void _playSong(String? id) {
    if (id == _songId) return;
    _songId = id;
    for (final s in _songs) {
      s.target = 0;
    }
    if (id != null) {
      final loop = _Loop('musica_$id', 1);
      _songs.add(loop);
      unawaited(loop.start());
    }
    _runFader();
  }

  /// Sobe e desce os volumes devagar (a música troca em uns 3 segundos, o ambiente em 2).
  void _runFader() {
    if (_fader?.isActive ?? false) return;
    _fader = Timer.periodic(const Duration(milliseconds: 100), (timer) {
      var busy = false;
      void step(List<_Loop> list, double gain, double up, double down) {
        for (final l in list.toList()) {
          if (l.fade < l.target) {
            l.fade = math.min(l.target, l.fade + up);
          } else if (l.fade > l.target) {
            l.fade = math.max(l.target, l.fade - down);
          }
          l.apply(gain);
          if (l.target == 0 && l.fade <= 0) {
            l.dispose();
            list.remove(l);
          } else if (l.fade != l.target) {
            busy = true;
          }
        }
      }

      step(_beds, _ambGain, 0.05, 0.07);
      step(_songs, _musicGain, 0.034, 0.05);
      if (!busy) timer.cancel();
    });
  }

  /// O navegador só libera o som depois de um toque: tenta de novo o que não começou.
  void unlock() {
    if (_beds.any((b) => b.dead && b.target > 0) || _songs.any((s) => s.dead && s.target > 0)) {
      final amb = _wantAmb;
      final song = _wantSong;
      _clearLoops();
      setAmbience(amb);
      music(song);
    }
  }

  void _clearLoops() {
    for (final l in [..._beds, ..._songs]) {
      l.dispose();
    }
    _beds.clear();
    _songs.clear();
    _ambTheme = null;
    _songId = null;
  }

  /// O app saiu da tela: cala tudo (volta com setAmbience/music).
  void stopAll() {
    for (final timer in _ambTimers) {
      timer.cancel();
    }
    _ambTimers.clear();
    _clearLoops();
    for (final p in _pool) {
      p.stop().catchError((_) {});
    }
  }
}

final Sfx sfx = Sfx();
