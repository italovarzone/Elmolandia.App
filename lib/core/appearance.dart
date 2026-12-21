class Appearance {
  final int skin;
  final int tunic;
  const Appearance(this.skin, this.tunic);

  static Appearance clamp(Object? raw) {
    int pick(Object? v, int max) => v is int ? v.clamp(0, max) : (v is num && v == v.roundToDouble() ? v.toInt().clamp(0, max) : 0);
    if (raw is Map) return Appearance(pick(raw['skin'], skinTones.length - 1), pick(raw['tunic'], tunicColors.length - 1));
    return const Appearance(0, 0);
  }

  Map<String, int> toJson() => {'skin': skin, 'tunic': tunic};

  @override
  bool operator ==(Object other) => other is Appearance && other.skin == skin && other.tunic == tunic;
  @override
  int get hashCode => skin * 31 + tunic;
}

class Tone {
  final String name;
  final int base;
  final int shade;
  const Tone(this.name, this.base, this.shade);
}

const List<Tone> skinTones = [
  Tone('Clara', 0xf2c9a0, 0xc98b6b),
  Tone('Morena clara', 0xd9a273, 0xa8754a),
  Tone('Morena', 0xa8754a, 0x7a5232),
  Tone('Escura', 0x6e4a2e, 0x4a301c),
];

const List<Tone> tunicColors = [
  Tone('Azul', 0x3b6fb6, 0x2a4f86),
  Tone('Verde', 0x6f8f3a, 0x4e6a26),
  Tone('Roxo', 0x7a3fb0, 0x552b7e),
  Tone('Vermelho', 0xb8433a, 0x86302a),
  Tone('Laranja', 0xd9822b, 0xa15d1b),
  Tone('Cinza', 0x6b7080, 0x4a4e5a),
];

const Appearance defaultAppearance = Appearance(0, 0);
