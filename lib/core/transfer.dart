/// Uma troca já fechada no servidor (com outro jogador ou com o Mercadão): moedas e itens que
/// entram (qty > 0) ou saem (qty < 0) do save. Vale uma vez só.
class TransferItem {
  final String id;
  final int qty;
  const TransferItem(this.id, this.qty);
  Map<String, Object> toJson() => {'id': id, 'qty': qty};
}

class Transfer {
  final String id;
  final int gold;
  final List<TransferItem> items;

  /// Aviso do servidor (venda no Mercadão, devolução...), no formato de server text.
  final Object? note;

  /// Com quem foi a troca (trocas diretas).
  final String partner;
  const Transfer(this.id, this.gold, this.items, [this.note, this.partner = '']);

  static Transfer? fromJson(Object? v) {
    if (v is! Map || v['id'] is! String) return null;
    final its = <TransferItem>[];
    if (v['items'] is List) {
      for (final it in v['items'] as List) {
        if (it is Map && it['id'] is String && it['qty'] is num) its.add(TransferItem(it['id'] as String, (it['qty'] as num).toInt()));
      }
    }
    return Transfer(v['id'] as String, (v['gold'] is num ? (v['gold'] as num).toInt() : 0), its, v['note'], v['partner']?.toString() ?? '');
  }
}
