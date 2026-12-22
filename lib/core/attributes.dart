import '../i18n/i18n.dart';

enum AttrId { vida, mana, recuperacao, velocidade, agilidade, forca, defesa }

class AttrDef {
  final AttrId id;
  final String _name;
  final String _effect;
  const AttrDef(this.id, this._name, this._effect);
  String get name => t(_name);

  /// O que cada ponto faz.
  String get effect => t(_effect);
}

const List<AttrDef> attributes = [
  AttrDef(AttrId.vida, 'Vida', '+12 de vida máxima por ponto'),
  AttrDef(AttrId.mana, 'Mana', '+8 de mana máxima por ponto'),
  AttrDef(AttrId.recuperacao, 'Recuperação de Mana', 'A mana volta mais rápido: +0,15% da mana máxima por segundo'),
  AttrDef(AttrId.velocidade, 'Velocidade', '+2% de velocidade (andando e correndo) e pulo um pouco mais alto'),
  AttrDef(AttrId.agilidade, 'Agilidade', 'Ataques 3% mais rápidos, +0,5% de crítico e esquiva recarrega mais rápido'),
  AttrDef(AttrId.forca, 'Força', '+4% de dano em todos os ataques e poderes'),
  AttrDef(
    AttrId.defesa,
    'Defesa',
    'Reduz o dano recebido, e cada ponto rende um pouco menos que o anterior: 10 pontos, -14%; 30 pontos, -33%; 60 pontos, -50%',
  ),
];

/// Pontos ganhos por nível de capacete, para atributos e para poderes.
const int pointsPerLevel = 3;

/// Custo em moedas para redistribuir os pontos.
int respecCost(int totalLevels) => 40 + totalLevels * 10;

/// Quanto do dano passa pela Defesa: nunca chega a zero, por mais pontos que se tenha.
double defenseMult(num points) => 60 / (60 + points);
