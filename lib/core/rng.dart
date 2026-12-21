import 'dart:math' as math;

/// Converte para inteiro sem sinal de 32 bits, como o `>>> 0` do JavaScript.
double _toUint32(double x) {
  if (x.isNaN || x.isInfinite) return 0;
  final t = x.truncateToDouble();
  final m = t % 4294967296.0;
  return m < 0 ? m + 4294967296.0 : m;
}

/// Gerador com semente idêntico ao `RandomDataGenerator` do Phaser.
///
/// Os mapas das fases são gerados com ele, então o celular desenha exatamente
/// as mesmas fases que a versão web (importante no multijogador).
class SeededRandom {
  double _c = 1;
  double _s0 = 0;
  double _s1 = 0;
  double _s2 = 0;
  double _n = 0;

  SeededRandom(List<String> seeds) {
    _sow(seeds);
  }

  double _rnd() {
    final t = 2091639 * _s0 + _c * 2.3283064365386963e-10;
    _c = t.truncateToDouble();
    _s0 = _s1;
    _s1 = _s2;
    _s2 = t - _c;
    return _s2;
  }

  double _hash(String data) {
    var n = _n;
    for (var i = 0; i < data.length; i++) {
      n += data.codeUnitAt(i);
      var h = 0.02519603282416938 * n;
      n = _toUint32(h);
      h -= n;
      h *= n;
      n = _toUint32(h);
      h -= n;
      n += h * 4294967296.0;
    }
    _n = n;
    return _toUint32(n) * 2.3283064365386963e-10;
  }

  void _sow(List<String> seeds) {
    _n = 0xefc8249d.toDouble();
    _s0 = _hash(' ');
    _s1 = _hash(' ');
    _s2 = _hash(' ');
    _c = 1;
    for (final seed in seeds) {
      _s0 -= _hash(seed);
      if (_s0 < 0) _s0 += 1;
      _s1 -= _hash(seed);
      if (_s1 < 0) _s1 += 1;
      _s2 -= _hash(seed);
      if (_s2 < 0) _s2 += 1;
    }
  }

  /// Número entre 0 e 1.
  double frac() => _rnd() + (_rnd() * 0x200000).truncate() * 1.1102230246251565e-16;

  double realInRange(double min, double max) => frac() * (max - min) + min;

  /// Inteiro entre [min] e [max], inclusive.
  int between(int min, int max) => (realInRange(0, (max - min + 1).toDouble()) + min).floor();
}

/// Gerador simples (mulberry-like) usado no cenário: mesma sequência da versão web.
double Function() sceneryRng(String seed) {
  // multiplicação de 32 bits em partes de 16, para dar o mesmo resultado também na web
  int imul(int a, int b) {
    a &= 0xffffffff;
    b &= 0xffffffff;
    final lo = (a & 0xffff) * b;
    final hi = (((a >> 16) & 0xffff) * b) & 0xffff;
    return (lo + (hi << 16)) & 0xffffffff;
  }

  var h = (1779033703 ^ seed.length) & 0xffffffff;
  for (var i = 0; i < seed.length; i++) {
    h = imul(h ^ seed.codeUnitAt(i), 3432918353);
  }
  return () {
    h = imul(h ^ (h >> 16), 2246822507);
    h = imul(h ^ (h >> 13), 3266489909);
    h = (h ^ (h >> 16)) & 0xffffffff;
    return h / 4294967296.0;
  };
}

final math.Random random = math.Random();

double randFloat(double min, double max) => min + random.nextDouble() * (max - min);
int randInt(int min, int max) => min + random.nextInt(max - min + 1);

/// HSV (0..1) para RGB, igual ao `Phaser.Display.Color.HSVToRGB`.
int hsvToRgb(double h, double s, double v) {
  int conv(double n) {
    final k = (n + h * 6) % 6;
    final mn = math.min(math.min(k, 4 - k), 1.0);
    return (255 * (v - v * s * math.max(0.0, mn))).round();
  }

  return (conv(5) << 16) | (conv(3) << 8) | conv(1);
}
