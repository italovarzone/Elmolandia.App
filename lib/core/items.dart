import 'dart:math' as math;

import '../i18n/i18n.dart';
import 'config.dart';
import 'gear.dart';

enum ItemKind { consumivel, material, equipamento }

class ItemDef {
  final String id;
  final String _name;
  final String _description;
  String get name => gear?.name ?? t(_name);
  String get description => gear != null
      ? t('{slot} do {kit}. {stats}.', {'slot': slotLabel(gear!.slot), 'kit': gear!.kit, 'stats': describeStats(gear!.stats)})
      : t(_description);
  final ItemKind kind;
  final int stack;
  final int? price;
  final int sell;
  final int heal;
  final double healPct;
  final int mana;
  final double manaPct;
  final bool food;
  final GearDef? gear;

  const ItemDef({
    required this.id,
    required String name,
    required String description,
    required this.kind,
    required this.stack,
    this.price,
    required this.sell,
    this.heal = 0,
    this.healPct = 0,
    this.mana = 0,
    this.manaPct = 0,
    this.food = false,
    this.gear,
  }) : _name = name,
       _description = description;
}

const List<ItemDef> _baseItems = [
  ItemDef(
    id: 'pocao_vida',
    name: 'Poção de Vida',
    description: 'Restaura 60 de vida.',
    kind: ItemKind.consumivel,
    stack: 20,
    price: 15,
    sell: 5,
    heal: 60,
  ),
  ItemDef(
    id: 'pocao_mana',
    name: 'Poção de Mana',
    description: 'Restaura 40 de mana.',
    kind: ItemKind.consumivel,
    stack: 20,
    price: 15,
    sell: 5,
    mana: 40,
  ),
  ItemDef(
    id: 'pocao_grande',
    name: 'Elixir Dourado',
    description: 'Restaura metade da vida e da mana máximas.',
    kind: ItemKind.consumivel,
    stack: 10,
    price: 45,
    sell: 15,
    healPct: 0.5,
    manaPct: 0.5,
  ),
  ItemDef(
    id: 'pao',
    name: 'Pão Caseiro',
    description: 'Quentinho, do forno da vila. Restaura 35 de vida.',
    kind: ItemKind.consumivel,
    stack: 20,
    price: 8,
    sell: 2,
    heal: 35,
    food: true,
  ),
  ItemDef(
    id: 'linguica',
    name: 'Linguiça Assada',
    description: 'Defumada na brasa. Restaura 80 de vida.',
    kind: ItemKind.consumivel,
    stack: 20,
    price: 20,
    sell: 6,
    heal: 80,
    food: true,
  ),
  ItemDef(
    id: 'pernil',
    name: 'Pernil Assado',
    description: 'Um pernil inteiro. Restaura metade da vida máxima.',
    kind: ItemKind.consumivel,
    stack: 10,
    price: 40,
    sell: 12,
    healPct: 0.5,
    food: true,
  ),
  ItemDef(
    id: 'ensopado',
    name: 'Ensopado do Joaquim',
    description: 'A receita secreta do açougueiro. Restaura toda a vida e um quarto da mana.',
    kind: ItemKind.consumivel,
    stack: 5,
    price: 75,
    sell: 20,
    healPct: 1,
    manaPct: 0.25,
    food: true,
  ),
  ItemDef(
    id: 'gel_gosma',
    name: 'Gel de Gosma',
    description: 'Material grudento. O mercador compra.',
    kind: ItemKind.material,
    stack: 50,
    sell: 8,
  ),
  ItemDef(
    id: 'casca_besouro',
    name: 'Casca de Besouro',
    description: 'Material resistente. O mercador compra.',
    kind: ItemKind.material,
    stack: 50,
    sell: 18,
  ),
  ItemDef(
    id: 'asa_morcego',
    name: 'Asa de Morcego',
    description: 'Material leve. O mercador compra.',
    kind: ItemKind.material,
    stack: 50,
    sell: 28,
  ),
  ItemDef(
    id: 'esporo_cogumelo',
    name: 'Esporo de Cogumelo',
    description: 'Pó brilhante de cogumelo. O mercador compra.',
    kind: ItemKind.material,
    stack: 50,
    sell: 13,
  ),
  ItemDef(
    id: 'pelo_lobo',
    name: 'Pelo de Lobo',
    description: 'Pelagem grossa e quente. O mercador compra.',
    kind: ItemKind.material,
    stack: 50,
    sell: 23,
  ),
  ItemDef(
    id: 'osso_antigo',
    name: 'Osso Antigo',
    description: 'Osso de um esqueleto inquieto. O mercador compra.',
    kind: ItemKind.material,
    stack: 50,
    sell: 33,
  ),
  ItemDef(
    id: 'essencia_espectral',
    name: 'Essência Espectral',
    description: 'Névoa presa num frasco. O mercador compra.',
    kind: ItemKind.material,
    stack: 50,
    sell: 43,
  ),
  ItemDef(
    id: 'seda_aranha',
    name: 'Seda de Aranha',
    description: 'Fio forte e brilhante. O mercador compra.',
    kind: ItemKind.material,
    stack: 50,
    sell: 25,
  ),
  ItemDef(
    id: 'nucleo_musgo',
    name: 'Núcleo de Musgo',
    description: 'O coração do Golem. Muito valioso.',
    kind: ItemKind.material,
    stack: 10,
    sell: 220,
  ),
];

ItemDef _gearItem(GearDef g) =>
    ItemDef(id: g.id, name: '', description: '', kind: ItemKind.equipamento, stack: 1, price: g.price, sell: g.sell, gear: g);

final Map<String, ItemDef> items = {for (final i in _baseItems) i.id: i, for (final g in gear.values) g.id: _gearItem(g)};

final List<String> itemIds = items.keys.toList();

/// Poções e comida custam mais longe do começo, onde cada monstro também paga mais.
int shopPrice(ItemDef item, int phase) => jsRound((item.price ?? 0) * (1 + math.max(0, phase - 1) * 0.25));

const int bagSize = 24;
const int quickSlots = 2;
const int bankSize = 36;
const int itemCooldown = 800;

class Slot {
  final String id;
  int qty;
  Slot(this.id, this.qty);

  Slot copy() => Slot(id, qty);
  Map<String, Object> toJson() => {'id': id, 'qty': qty};

  static Slot? fromJson(Object? v) {
    if (v is! Map) return null;
    final id = v['id'];
    final qty = v['qty'];
    if (id is! String || !items.containsKey(id)) return null;
    if (qty is! num || qty != qty.roundToDouble() || qty <= 0) return null;
    return Slot(id, qty.toInt());
  }
}
