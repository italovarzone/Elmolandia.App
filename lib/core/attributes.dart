enum AttrId { vida, mana, recuperacao, velocidade, agilidade, forca }

class AttrDef {
  final AttrId id;
  final String name;
  final String effect;
  const AttrDef(this.id, this.name, this.effect);
}

const List<AttrDef> attributes = [
  AttrDef(AttrId.vida, 'Vida', '+12 de vida máxima por ponto'),
  AttrDef(AttrId.mana, 'Mana', '+8 de mana máxima por ponto'),
  AttrDef(AttrId.recuperacao, 'Recuperação de Mana', 'A mana volta mais rápido: +0,15% da mana máxima por segundo'),
  AttrDef(AttrId.velocidade, 'Velocidade', '+2% de velocidade (andando e correndo) e pulo um pouco mais alto'),
  AttrDef(AttrId.agilidade, 'Agilidade', 'Ataques 3% mais rápidos, +0,5% de crítico e esquiva recarrega mais rápido'),
  AttrDef(AttrId.forca, 'Força', '+4% de dano em todos os ataques e poderes'),
];

/// Pontos ganhos por nível de capacete, para atributos e para poderes.
const int pointsPerLevel = 3;

/// Custo em moedas para redistribuir os pontos.
int respecCost(int totalLevels) => 40 + totalLevels * 10;
