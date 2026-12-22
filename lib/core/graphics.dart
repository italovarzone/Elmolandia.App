import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

import '../i18n/i18n.dart';

enum Quality { baixo, medio, alto }

String qualityLabel(Quality q) => switch (q) {
  Quality.baixo => t('Baixo'),
  Quality.medio => t('Médio'),
  Quality.alto => t('Alto'),
};

class _Level {
  final double fx, ambient;
  final bool trails, scenery;
  const _Level(this.fx, this.ambient, this.trails, this.scenery);
}

/// Quanto de cada efeito aparece em cada qualidade.
const Map<Quality, _Level> _levels = {
  Quality.baixo: _Level(0.3, 0, false, false),
  Quality.medio: _Level(0.6, 0.5, true, true),
  Quality.alto: _Level(1, 1, true, true),
};

/// Qualidade dos gráficos e o contador de quadros, guardados no aparelho. No celular começa no médio.
class GraphicsSettings {
  static const _key = 'elmos-graficos';
  Quality quality = Quality.medio;
  bool showFps = false;
  final Set<void Function()> _listeners = {};
  SharedPreferences? _prefs;

  Future<void> load() async {
    try {
      _prefs = await SharedPreferences.getInstance();
      final q = _prefs!.getString('$_key.quality');
      for (final v in Quality.values) {
        if (v.name == q) quality = v;
      }
      showFps = _prefs!.getBool('$_key.fps') ?? false;
    } catch (_) {
      // sem armazenamento: fica o padrão
    }
  }

  /// Partículas de clima: 0 desliga, 1 é a quantidade cheia.
  double get ambient => _levels[quality]!.ambient;

  /// Rastros do herói na corrida e na esquiva, e os riscos de vento.
  bool get trails => _levels[quality]!.trails;

  /// Fundo completo: névoa, vinheta das cavernas e a camada de paralaxe mais distante.
  bool get scenery => _levels[quality]!.scenery;

  /// Quantas faíscas soltar num efeito que no alto solta `n` (sempre pelo menos 1).
  int count(int n) => math.max(1, (n * _levels[quality]!.fx).round());

  void setQuality(Quality q) {
    quality = q;
    _save();
  }

  void setShowFps(bool on) {
    showFps = on;
    _save();
  }

  void Function() onChange(void Function() fn) {
    _listeners.add(fn);
    return () => _listeners.remove(fn);
  }

  void _save() {
    _prefs?.setString('$_key.quality', quality.name);
    _prefs?.setBool('$_key.fps', showFps);
    for (final fn in _listeners.toList()) {
      fn();
    }
  }
}

final GraphicsSettings graphics = GraphicsSettings();
