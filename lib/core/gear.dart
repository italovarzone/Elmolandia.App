import 'dart:math' as math;

import '../i18n/i18n.dart';
import 'config.dart';

// Equipamentos: cada classe tem 10 kits (Nv 10, 20 ... 100) com 5 peças.
// Cada peça é vendida no mercadinho do acampamento de uma fase.

enum GearSlot { arma, elmo, peitoral, shorts, bota }

const List<GearSlot> gearSlots = GearSlot.values;
const int gearTiers = 10;

const Map<GearSlot, String> _slotLabel = {
  GearSlot.arma: 'Arma',
  GearSlot.elmo: 'Elmo',
  GearSlot.peitoral: 'Peitoral',
  GearSlot.shorts: 'Shorts',
  GearSlot.bota: 'Botas',
};

String slotLabel(GearSlot s) => t(_slotLabel[s]!);

class Kit {
  final String _name;
  final String _lore;
  final List<String> _parts;
  String get name => t(_name);
  String get lore => t(_lore);
  List<String> get parts => _parts.map(t).toList();

  /// Cores do ícone: principal, brilho e detalhe.
  final List<int> colors;
  const Kit(this._name, this._lore, this._parts, this.colors);
}

const Map<HelmetId, List<Kit>> kits = {
  HelmetId.guerreiro: [
    Kit(
      'Kit do Recruta',
      'Sobras do quartel da vila. Feio, mas aguenta o tranco.',
      ['Espada de Treino Lascada', 'Elmo de Panela Amassada', 'Gibão de Couro Cru', 'Shorts de Lona do Quartel', 'Botas de Marcha Gastas'],
      [0x8a6a4a, 0xb89a78, 0x5a4030],
    ),
    Kit(
      'Kit da Guarda da Vila',
      'O uniforme de quem vigia a muralha a noite inteira.',
      ['Espada Curta da Guarda', 'Elmo da Ronda Noturna', 'Cota de Anéis da Guarda', 'Shorts Acolchoados da Muralha', 'Botas de Sentinela'],
      [0x9aa4b0, 0xd8dee6, 0x3f5fa0],
    ),
    Kit(
      'Kit do Javali de Bronze',
      'Forjado com o bronze dos sinos de uma vila esquecida.',
      ['Espada Presa de Javali', 'Elmo Focinho de Bronze', 'Peitoral de Bronze Batido', 'Shorts de Couro de Javali', 'Botas Casco-Duro'],
      [0xc8873a, 0xf0c080, 0x7a4a20],
    ),
    Kit(
      'Kit do Cavaleiro do Brejo',
      'Coberto de musgo, nunca afunda e nunca enferruja de vez.',
      ['Montante Musgoso', 'Elmo de Viseira Enferrujada', 'Couraça do Pântano', 'Shorts de Escamas de Sapo', 'Grevas Atola-Nada'],
      [0x5f8a4a, 0x9cc87a, 0x3a4a2a],
    ),
    Kit(
      'Kit da Lâmina do Crepúsculo',
      'Brilha em vermelho quando o sol se põe sobre o campo de batalha.',
      ['Espada do Sol Poente', 'Elmo Coroa Rubra', 'Couraça Crepuscular', 'Shorts de Seda Carmesim', 'Botas do Último Raio'],
      [0xb8303a, 0xf07878, 0xe6b422],
    ),
    Kit(
      'Kit da Rocha Viva',
      'Talhado direto da montanha. Pesado como uma promessa.',
      ['Lâmina de Granito', 'Elmo Pedra-Lua', 'Peitoral de Basalto', 'Shorts de Placas de Ardósia', 'Botas Raiz-de-Montanha'],
      [0x6a6e7a, 0xa8acb8, 0x3a3e48],
    ),
    Kit(
      'Kit do Guardião Glacial',
      'Frio ao toque, e ainda mais frio para quem leva o golpe.',
      ['Espada Presa de Gelo', 'Elmo da Nevasca', 'Couraça do Inverno Eterno', 'Shorts Forrados de Urso Branco', 'Botas Pisa-Geada'],
      [0x8ad8ff, 0xe8f8ff, 0x3a78c8],
    ),
    Kit(
      'Kit da Brasa de Dragão',
      'Feito com as escamas que um dragão deixou para trás. Ainda está quente.',
      [
        'Lâmina Fôlego de Dragão',
        'Elmo Chifre de Wyrm',
        'Peitoral de Escamas Ígneas',
        'Shorts de Couro Chamuscado',
        'Botas Rastro de Brasa',
      ],
      [0xe0601a, 0xffc040, 0x6a1a10],
    ),
    Kit(
      'Kit do Titã Ancestral',
      'Usado por um gigante que segurava o céu. Ajustado para heróis normais.',
      ['Espadão do Titã', 'Elmo dos Mil Combates', 'Couraça Ancestral', 'Shorts de Malha Rúnica', 'Botas Terremoto'],
      [0x6a4ab8, 0xb8a0ff, 0xe6c84a],
    ),
    Kit(
      'Kit da Lenda do Elmo',
      'O equipamento do primeiro herói. Dizem que ele escolhe quem o veste.',
      [
        'Excalibrasa, a Lâmina Lendária',
        'Elmo Lendário do Primeiro Herói',
        'Peitoral da Lenda Viva',
        'Shorts Heroicos Inabaláveis',
        'Botas do Caminho Eterno',
      ],
      [0xf0c020, 0xfff4b0, 0x8a40e0],
    ),
  ],
  HelmetId.arqueiro: [
    Kit(
      'Kit do Caçador Aprendiz',
      'Tudo o que um aprendiz precisa para não errar o primeiro coelho.',
      ['Arco de Galho Verde', 'Capuz de Feltro', 'Colete de Caça Remendado', 'Shorts de Brim do Bosque', 'Botinas de Trilha'],
      [0x7a8a3a, 0xb8c878, 0x5a4030],
    ),
    Kit(
      'Kit do Patrulheiro',
      'Folhas costuradas à mão: some no meio do mato.',
      ['Arco Curvo de Teixo', 'Capuz do Patrulheiro', 'Gibão de Folhas Costuradas', 'Shorts Camuflados', 'Botas Pés-de-Pluma'],
      [0x4f9d4a, 0x9cd88a, 0x3a5a2a],
    ),
    Kit(
      'Kit da Raposa Ruiva',
      'Esperto e silencioso, como a raposa que o inspirou.',
      ['Arco Cauda de Raposa', 'Capuz Orelhas Atentas', 'Colete de Pele Ruiva', 'Shorts Ágeis de Camurça', 'Botas Passo Silencioso'],
      [0xd86a2a, 0xf8b070, 0xf0e8d8],
    ),
    Kit(
      'Kit do Vento Norte',
      'As flechas viajam com o vento, nunca contra ele.',
      ['Arco Sopro do Norte', 'Capuz Redemoinho', 'Jaqueta Corta-Vento', 'Shorts de Seda Leve', 'Botas Rajada'],
      [0x9ad0d8, 0xe8f8f8, 0x4a7a8a],
    ),
    Kit(
      'Kit da Coruja Noturna',
      'Enxerga no escuro. Os monstros não enxergam você.',
      ['Arco Lua Crescente', 'Capuz Olhos de Coruja', 'Colete de Penas Negras', 'Shorts Sombra Macia', 'Botas Voo Noturno'],
      [0x3a3a5a, 0x8a8ab8, 0xe6c84a],
    ),
    Kit(
      'Kit do Espinho Selvagem',
      'A floresta cresceu em volta do caçador e decidiu protegê-lo.',
      ['Arco de Roseira Brava', 'Capuz de Espinhos', 'Peitoral de Casca Viva', 'Shorts de Cipó Trançado', 'Botas Raiz Veloz'],
      [0x3a7a3a, 0x7ac86a, 0xc83a5a],
    ),
    Kit(
      'Kit do Falcão de Prata',
      'Mergulha do céu e acerta antes de ser visto.',
      ['Arco Asa de Prata', 'Elmo Bico de Falcão', 'Couraça de Penas Prateadas', 'Shorts do Céu Aberto', 'Botas Mergulho'],
      [0xb8c4d6, 0xffffff, 0x5a6a8a],
    ),
    Kit(
      'Kit da Tempestade',
      'Cada flecha estala como um trovão.',
      ['Arco Trovão Curvo', 'Capuz Nuvem Carregada', 'Colete de Relâmpago', 'Shorts Estática', 'Botas Corisco'],
      [0x4a5ab8, 0x9ab8ff, 0xffe040],
    ),
    Kit(
      'Kit do Caçador de Estrelas',
      'Mira tão longe que já derrubou uma estrela cadente.',
      ['Arco Constelação', 'Capuz da Via Láctea', 'Gibão Poeira Estelar', 'Shorts Cometa', 'Botas Órbita'],
      [0x2a2a6a, 0x8a8aff, 0xfff4b0],
    ),
    Kit(
      'Kit da Lenda do Arco',
      'Nenhuma flecha disparada com ele jamais caiu no chão.',
      [
        'Arco Lendário Fim-do-Horizonte',
        'Capuz do Olho Que Tudo Vê',
        'Peitoral do Vento Eterno',
        'Shorts Lendários do Rastreador',
        'Botas Que Nunca Tocam o Chão',
      ],
      [0x40c080, 0xc0ffd8, 0xf0c020],
    ),
  ],
  HelmetId.mago: [
    Kit(
      'Kit do Aprendiz de Torre',
      'Ainda cheira a livro velho e a sobrancelha chamuscada.',
      ['Varinha de Salgueiro', 'Chapéu de Pano Furado', 'Túnica de Aprendiz', 'Shorts de Linho Estrelado', 'Sandálias de Biblioteca'],
      [0x6a5ab8, 0xb0a8e8, 0x8a6a4a],
    ),
    Kit(
      'Kit do Alquimista',
      'Resistente a ácido, fogo e pelo menos três tipos de gosma.',
      ['Cajado de Vidro Borbulhante', 'Chapéu de Fumaça Verde', 'Avental de Alquimia', 'Shorts Manchados de Poção', 'Botas Antiácido'],
      [0x3aa86a, 0xa8f0b8, 0x6a4a8a],
    ),
    Kit(
      'Kit da Vela Eterna',
      'A chama no cajado não se apaga nem debaixo d’água.',
      ['Cajado Pavio Eterno', 'Chapéu Lamparina', 'Túnica de Cera Mágica', 'Shorts de Fio Luminoso', 'Botas Chama-Fria'],
      [0xe8d8a8, 0xfff8e0, 0xf08a2a],
    ),
    Kit(
      'Kit das Brumas',
      'Quem o veste parece estar em dois lugares ao mesmo tempo.',
      ['Cajado da Névoa', 'Chapéu Nebuloso', 'Túnica de Brumas', 'Shorts Vapor', 'Botas Pisa-Nuvem'],
      [0x9aa8c0, 0xe0e8f8, 0x6a7a9a],
    ),
    Kit(
      'Kit do Eclipse',
      'Metade luz, metade sombra, poder inteiro.',
      ['Cetro do Eclipse', 'Chapéu Sol Negro', 'Túnica Meia-Luz', 'Shorts do Crepúsculo', 'Botas Penumbra'],
      [0x2a1a3a, 0x8a6ab8, 0xf0a020],
    ),
    Kit(
      'Kit do Cristal Arcano',
      'Cada faceta guarda um feitiço diferente.',
      ['Cajado de Ametista', 'Chapéu de Geodo', 'Peitoral Facetado', 'Shorts de Quartzo Tecido', 'Botas Prisma'],
      [0xa04ad8, 0xe8b8ff, 0x5ad8e8],
    ),
    Kit(
      'Kit do Gelo Arcano',
      'Tecido com a luz da aurora boreal.',
      ['Cajado Floco Eterno', 'Chapéu Pingente de Gelo', 'Túnica Aurora Boreal', 'Shorts de Neve Encantada', 'Botas Patins Rúnicos'],
      [0x6ac8f0, 0xe0f8ff, 0x6a4ad8],
    ),
    Kit(
      'Kit da Fênix',
      'Renasce das cinzas, e o mago também.',
      ['Cajado Pena de Fênix', 'Chapéu Crista Flamejante', 'Túnica das Cinzas Renascidas', 'Shorts de Brasa Viva', 'Botas Labareda'],
      [0xe8401a, 0xffd040, 0xa01a3a],
    ),
    Kit(
      'Kit Astral',
      'Costurado com fios de nebulosa. Pesa menos que um suspiro.',
      ['Cajado do Cosmos', 'Chapéu Nebulosa', 'Manto Astral', 'Shorts Gravidade Zero', 'Botas Buraco de Minhoca'],
      [0x1a2a5a, 0x6a8aff, 0xff7ad8],
    ),
    Kit(
      'Kit da Lenda Arcana',
      'O primeiro feitiço do mundo foi lançado com este cajado.',
      [
        'Cajado Lendário do Primeiro Feitiço',
        'Chapéu do Arquimago Eterno',
        'Túnica do Tempo Dobrado',
        'Shorts Lendários do Infinito',
        'Botas do Passo Entre Mundos',
      ],
      [0xf0c020, 0xfff4b0, 0x3a8aff],
    ),
  ],
};

class GearStats {
  double atk, hp, mp, def, speed, crit;
  GearStats({this.atk = 0, this.hp = 0, this.mp = 0, this.def = 0, this.speed = 0, this.crit = 0});

  void add(GearStats o) {
    atk += o.atk;
    hp += o.hp;
    mp += o.mp;
    def += o.def;
    speed += o.speed;
    crit += o.crit;
  }
}

class GearDef {
  final String id;
  final HelmetId helmet;
  final int tier;
  final GearSlot slot;
  final int level;
  final int phase;
  final int price;
  final int sell;
  final GearStats stats;
  String get name => kits[helmet]![tier - 1].parts[slot.index];
  String get kit => kits[helmet]![tier - 1].name;
  const GearDef({
    required this.id,
    required this.helmet,
    required this.tier,
    required this.slot,
    required this.level,
    required this.phase,
    required this.price,
    required this.sell,
    required this.stats,
  });
}

const Map<HelmetId, List<double>> _classMult = {
  HelmetId.guerreiro: [1.2, 1],
  HelmetId.arqueiro: [1, 0.95],
  HelmetId.mago: [0.85, 1.1],
};

GearStats _stats(HelmetId helmet, int t, GearSlot slot) {
  final mHp = _classMult[helmet]![0];
  final mAtk = _classMult[helmet]![1];
  final s = GearStats();
  double hp(double base, double growth) => jsRound(t * (base + growth * t) * mHp).toDouble();
  switch (slot) {
    case GearSlot.arma:
      s.atk = jsRound(t * (4 + 0.35 * t) * mAtk).toDouble();
      if (helmet == HelmetId.arqueiro) s.crit = 0.006 * t;
      if (helmet == HelmetId.mago) s.mp = 6.0 * t;
    case GearSlot.elmo:
      s.hp = hp(6, 0.9);
      s.def = 0.004 * t;
      if (helmet == HelmetId.mago) s.mp = 4.0 * t;
    case GearSlot.peitoral:
      s.hp = hp(10, 1.4);
      s.def = 0.012 * t;
    case GearSlot.shorts:
      s.hp = hp(5, 0.7);
      s.def = 0.005 * t;
      s.speed = 0.004 * t;
    case GearSlot.bota:
      s.hp = hp(3, 0.4);
      s.speed = 0.01 * t;
  }
  return s;
}

const Map<GearSlot, double> _priceMult = {
  GearSlot.arma: 1.4,
  GearSlot.elmo: 1,
  GearSlot.peitoral: 1.2,
  GearSlot.shorts: 0.9,
  GearSlot.bota: 0.9,
};

/// Fase onde a peça é vendida: as 5 peças de um kit ficam em 5 fases seguidas (até a última).
int gearPhase(int tier, GearSlot slot) => math.min(21, 2 * tier - 1 + slot.index);

String gearId(HelmetId helmet, int tier, GearSlot slot) => 'eq_${helmet.name}_${tier}_${slot.name}';

final Map<String, GearDef> gear = _buildGear();

Map<String, GearDef> _buildGear() {
  final out = <String, GearDef>{};
  for (final helmet in helmetOrder) {
    final list = kits[helmet]!;
    for (var i = 0; i < list.length; i++) {
      final tier = i + 1;
      for (final slot in gearSlots) {
        final id = gearId(helmet, tier, slot);
        // caro de propósito: cada kit pede bastante farm
        final price = jsRound(45 * math.pow(tier, 2.2) * _priceMult[slot]!) * 10;
        out[id] = GearDef(
          id: id,
          helmet: helmet,
          tier: tier,
          slot: slot,
          level: tier * 10,
          phase: gearPhase(tier, slot),
          price: price,
          sell: jsRound(price * 0.3),
          stats: _stats(helmet, tier, slot),
        );
      }
    }
  }
  return out;
}

bool isGearId(String id) => gear.containsKey(id);

/// Bônus de vestir as 5 peças do mesmo kit.
const double setBonusDamage = 0.1;
const double setBonusHp = 0.1;

String _pct(double v) => '${(jsRound(v * 1000) / 10).toString().replaceAll('.0', '').replaceAll('.', ',')}%';

/// Texto curto com o que a peça dá.
String describeStats(GearStats s) {
  final out = <String>[];
  if (s.atk != 0) out.add(t('+{n} ataque', {'n': s.atk.round()}));
  if (s.hp != 0) out.add(t('+{n} vida', {'n': s.hp.round()}));
  if (s.mp != 0) out.add(t('+{n} mana', {'n': s.mp.round()}));
  if (s.def != 0) out.add(t('-{n} dano recebido', {'n': _pct(s.def)}));
  if (s.speed != 0) out.add(t('+{n} velocidade', {'n': _pct(s.speed)}));
  if (s.crit != 0) out.add(t('+{n} crítico', {'n': _pct(s.crit)}));
  return out.join(' · ');
}

/// Chave do equipamento vestido: um caractere por parte (arma, elmo, peitoral, shorts, botas),
/// com o nível do kit em base 36 ('0' = nada, 'a' = 10). Igual à versão web (multijogador).
const String noGear = '00000';

bool gearKeyValid(String key) => RegExp(r'^[0-9a]{5}$').hasMatch(key);

List<int> gearTiersOf(String key) => (gearKeyValid(key) ? key : noGear).split('').map((c) => int.parse(c, radix: 36)).toList();
