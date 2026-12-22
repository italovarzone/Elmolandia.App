import 'package:shared_preferences/shared_preferences.dart';

/// Efeitos sonoros, ambiente e música, com os volumes guardados no aparelho.
class Sfx {
  static const _key = 'elmos-sons';
  double volume = 0.8;
  double ambienceVolume = 0.5;
  double musicVolume = 0.45;
  bool musicOn = true;
  bool muted = false;
  SharedPreferences? _prefs;

  Future<void> load() async {
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      volume = p.getDouble('$_key.fx') ?? volume;
      ambienceVolume = p.getDouble('$_key.amb') ?? ambienceVolume;
      musicVolume = p.getDouble('$_key.music') ?? musicVolume;
      musicOn = p.getBool('$_key.musicOn') ?? musicOn;
      muted = p.getBool('$_key.muted') ?? muted;
    } catch (_) {}
  }

  void save() {
    final p = _prefs;
    if (p == null) return;
    p.setDouble('$_key.fx', volume);
    p.setDouble('$_key.amb', ambienceVolume);
    p.setDouble('$_key.music', musicVolume);
    p.setBool('$_key.musicOn', musicOn);
    p.setBool('$_key.muted', muted);
    applyVolumes();
  }

  void applyVolumes() {}
  void play(String name, {double volume = 1, double rate = 1}) {}
  void setAmbience(Object? theme) {}
  void music(Object? theme) {}
  void stopAll() {}
}

final Sfx sfx = Sfx();
