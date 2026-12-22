// Aparência do herói, escolhida na criação. Cada campo é o índice de uma opção.
// Os limites são espelhados no servidor (APPEARANCE_LIMITS).
import 'dart:math' as math;

import '../i18n/i18n.dart';

class Tone {
  final String _name;
  final int base;
  final int shade;
  const Tone(this._name, this.base, this.shade);
  String get name => t(_name);
}

const List<Tone> skinTones = [
  Tone('Clara', 0xf2c9a0, 0xc98b6b),
  Tone('Rosada', 0xf0b8a0, 0xc88070),
  Tone('Morena clara', 0xd9a273, 0xa8754a),
  Tone('Morena', 0xa8754a, 0x7a5232),
  Tone('Escura', 0x6e4a2e, 0x4a301c),
  Tone('Retinta', 0x4a301c, 0x2e1d10),
];

const List<Tone> tunicColors = [
  Tone('Azul', 0x3b6fb6, 0x2a4f86),
  Tone('Verde', 0x6f8f3a, 0x4e6a26),
  Tone('Roxo', 0x7a3fb0, 0x552b7e),
  Tone('Vermelho', 0xb8433a, 0x86302a),
  Tone('Laranja', 0xd9822b, 0xa15d1b),
  Tone('Cinza', 0x6b7080, 0x4a4e5a),
  Tone('Rosa', 0xd8689a, 0xa8487a),
  Tone('Preto', 0x34343e, 0x22222a),
];

const List<Tone> hairColors = [
  Tone('Preto', 0x2a2228, 0x18141a),
  Tone('Castanho', 0x6b4423, 0x4a2f18),
  Tone('Loiro', 0xe8c860, 0xb8963a),
  Tone('Ruivo', 0xc8582a, 0x8a3a1a),
  Tone('Branco', 0xe8e8ee, 0xb0b0bc),
  Tone('Azul', 0x4a8ae8, 0x2a5ab0),
  Tone('Rosa', 0xe878b8, 0xb0508a),
  Tone('Verde', 0x5ab85a, 0x3a7a3a),
];

const List<Tone> eyeColors = [
  Tone('Pretos', 0x1e1a24, 0x1e1a24),
  Tone('Castanhos', 0x6b4423, 0x6b4423),
  Tone('Azuis', 0x3a7ae8, 0x3a7ae8),
  Tone('Verdes', 0x3aa84a, 0x3aa84a),
  Tone('Violeta', 0x9a4ae8, 0x9a4ae8),
];

const List<Tone> pantsColors = [
  Tone('Cinza escuro', 0x3a3a4a, 0x2a2a36),
  Tone('Marrom', 0x5a3a22, 0x40281a),
  Tone('Jeans', 0x3a5a8a, 0x2a4066),
  Tone('Verde-oliva', 0x55603a, 0x3e4628),
  Tone('Bege', 0xb8a078, 0x8a7656),
  Tone('Vinho', 0x6a2a3a, 0x4a1c28),
];

const List<Tone> bootColors = [
  Tone('Couro', 0x5a3a22, 0x3a2414),
  Tone('Preto', 0x22222a, 0x141418),
  Tone('Caramelo', 0x9a6a3a, 0x6a4422),
  Tone('Cinza', 0x6a6e7a, 0x4a4e58),
  Tone('Vermelho', 0x8a2a22, 0x5e1c16),
];

const List<Tone> capeColors = [
  Tone('Sem capa', 0, 0),
  Tone('Vermelha', 0xb8303a, 0x86222a),
  Tone('Azul', 0x2a5ab0, 0x1c3e7a),
  Tone('Verde', 0x3a7a3a, 0x285428),
  Tone('Roxa', 0x6a3aa0, 0x4a2870),
  Tone('Dourada', 0xd8a830, 0xa07a20),
];

const List<String> hairStyles = ['Curto', 'Costeletas', 'Longo', 'Rabo de cavalo', 'Trança', 'Franja'];
const List<String> eyeStyles = ['Normais', 'Grandes', 'Brilhantes'];
const List<String> browStyles = ['Nenhuma', 'Finas', 'Grossas', 'Unidas'];
const List<String> beardStyles = ['Sem barba', 'Bigode', 'Cavanhaque', 'Barba cheia', 'Barba e bigode'];
const List<String> glassesStyles = ['Sem óculos', 'Redondos', 'Escuros', 'Monóculo'];
const List<String> outfitStyles = ['Lisa', 'Listrada', 'Bandoleira', 'Colete'];

class AppearanceField {
  final String key;
  final String _label;
  final List<String> _options;
  final List<Tone>? tones;
  const AppearanceField(this.key, this._label, this._options, [this.tones]);
  String get label => t(_label);
  List<String> get options => tones != null ? tones!.map((c) => c.name).toList() : _options.map(t).toList();
  int get count => tones?.length ?? _options.length;
  List<int>? get colors => tones?.map((c) => c.base).toList();
}

/// As opções de cada campo, na ordem em que aparecem na criação.
const List<AppearanceField> appearanceFields = [
  AppearanceField('skin', 'Pele', [], skinTones),
  AppearanceField('hair', 'Cabelo', hairStyles),
  AppearanceField('hairColor', 'Cor do cabelo', [], hairColors),
  AppearanceField('eyes', 'Olhos', eyeStyles),
  AppearanceField('eyeColor', 'Cor dos olhos', [], eyeColors),
  AppearanceField('brows', 'Sobrancelha', browStyles),
  AppearanceField('beard', 'Barba', beardStyles),
  AppearanceField('glasses', 'Óculos', glassesStyles),
  AppearanceField('outfit', 'Roupa', outfitStyles),
  AppearanceField('tunic', 'Cor da roupa', [], tunicColors),
  AppearanceField('pants', 'Calça', [], pantsColors),
  AppearanceField('boots', 'Botas', [], bootColors),
  AppearanceField('cape', 'Capa', [], capeColors),
];

class Appearance {
  final int skin, hair, hairColor, eyes, eyeColor, brows, beard, glasses, outfit, tunic, pants, boots, cape;
  const Appearance({
    this.skin = 0,
    this.hair = 0,
    this.hairColor = 1,
    this.eyes = 0,
    this.eyeColor = 0,
    this.brows = 1,
    this.beard = 0,
    this.glasses = 0,
    this.outfit = 0,
    this.tunic = 0,
    this.pants = 0,
    this.boots = 0,
    this.cape = 0,
  });

  List<int> get values => [skin, hair, hairColor, eyes, eyeColor, brows, beard, glasses, outfit, tunic, pants, boots, cape];

  static Appearance fromValues(List<int> v) => Appearance(
        skin: v[0],
        hair: v[1],
        hairColor: v[2],
        eyes: v[3],
        eyeColor: v[4],
        brows: v[5],
        beard: v[6],
        glasses: v[7],
        outfit: v[8],
        tunic: v[9],
        pants: v[10],
        boots: v[11],
        cape: v[12],
      );

  int operator [](String key) => values[appearanceFields.indexWhere((f) => f.key == key)];

  Appearance withField(String key, int value) {
    final v = values;
    v[appearanceFields.indexWhere((f) => f.key == key)] = value;
    return fromValues(v);
  }

  /// Garante cada campo dentro das opções; personagens antigos (só pele e roupa) ganham o padrão no resto.
  static Appearance clamp(Object? raw) {
    final v = defaultAppearance.values;
    if (raw is Map) {
      for (var i = 0; i < appearanceFields.length; i++) {
        final f = appearanceFields[i];
        final x = raw[f.key];
        if (x is num && x == x.roundToDouble() && x >= 0 && x < f.count) v[i] = x.toInt();
      }
    }
    return fromValues(v);
  }

  Map<String, int> toJson() => {for (var i = 0; i < appearanceFields.length; i++) appearanceFields[i].key: values[i]};

  /// Chave curta da aparência, para nomear as texturas geradas.
  String get key => values.map((x) => x.toRadixString(36)).join();

  @override
  bool operator ==(Object other) => other is Appearance && other.key == key;
  @override
  int get hashCode => key.hashCode;
}

const Appearance defaultAppearance = Appearance();

/// Uma aparência sorteada (botão "aleatório" da criação e heróis do fundo do menu).
Appearance randomAppearance([double Function()? rand]) {
  final r = rand ?? math.Random().nextDouble;
  final v = [for (final f in appearanceFields) (r() * f.count).floor()];
  // óculos, barba e capa um pouco mais raros, para a multidão não ficar igual
  if (r() < 0.5) v[7] = 0;
  if (r() < 0.4) v[6] = 0;
  if (r() < 0.4) v[12] = 0;
  return Appearance.fromValues(v);
}
