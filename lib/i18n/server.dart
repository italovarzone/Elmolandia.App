import 'i18n.dart';

// O servidor fala português; aqui o cliente reconhece cada frase e mostra no idioma do jogador.

const List<String> _known = [
  'Usuário deve ter de 3 a 20 caracteres: letras, números ou _.',
  'O nome deve ter de 3 a 14 letras ou números, sem espaços.',
  'Classe inválida.',
  'Aparência inválida.',
  'Espere a operação anterior terminar.',
  'Seu anúncio venceu: {n} unidade(s) voltaram para você.',
  'Anúncio inválido.',
  'Limite de {n} anúncios por personagem.',
  'Personagem não encontrado.',
  'Você não tem esse item na mochila.',
  'Esse anúncio não está mais no ar.',
  'Quantidade inválida.',
  'Esse anúncio é seu.',
  'Moedas insuficientes.',
  'Não há mais essa quantidade à venda.',
  '{name} comprou {n} unidade(s) sua(s) no Mercadão por {total} moedas.',
  'Chão cheio aqui: pegue alguns itens antes de largar mais.',
  'Esse jogador não está online.',
  'Termine a troca atual antes.',
  '{name} já está trocando com alguém.',
  'Para trocar, você e {name} precisam estar no mesmo lugar.',
  'Convite de troca enviado para {name}.',
  'Um de vocês já está trocando.',
  '{name} não está mais no mesmo lugar que você.',
  'Vocês não estão mais no mesmo lugar.',
  'Erro no servidor: a troca foi cancelada.',
  '{name} cancelou a troca.',
  '{name} saiu do jogo.',
  'Calma! Espere um pouco para mandar outra mensagem.',
  'Nome de personagem inválido.',
  'Nenhum personagem com esse nome.',
  'Você não pode adicionar a si mesmo.',
  '{name} já é seu amigo.',
  'Pedido para {name} já enviado.',
  'Limite de {n} amigos.',
  '{name} não tem mais tudo o que ofereceu.',
  'Requisição grande demais.',
  'JSON inválido.',
  'Faça login para continuar.',
  'Sessão expirada. Entre novamente.',
  'Conta não encontrada.',
  'Atualize o jogo para continuar.',
  'Muitas operações seguidas. Espere um pouco.',
  'Personagem inválido.',
  'Muitas contas criadas. Tente mais tarde.',
  'Esse nome de usuário já existe.',
  'Muitas tentativas. Espere alguns minutos.',
  'Usuário ou senha incorretos.',
  'Limite de {n} personagens por conta.',
  'Já existe um personagem com esse nome.',
  'Salvamentos demais seguidos. Tente de novo em instantes.',
  'Save inválido.',
  'Nome inválido.',
  'Jogador não encontrado.',
  'Muitos pedidos seguidos. Espere um pouco.',
  'Pedido inválido.',
  'Pedido não encontrado.',
  'Transferência inválida.',
  'Método não permitido.',
  'Rota não encontrada.',
  'Erro no servidor.',
  'Doações indisponíveis agora.',
  'Valor inválido.',
  'Pacote inválido.',
  'Aceite as condições para comprar.',
  'Vantagem inválida.',
  'Elmoneys insuficientes.',
];

List<(RegExp, List<String>, String)>? _compiled;

List<(RegExp, List<String>, String)> _build() => _known.map((pt) {
      final fields = RegExp(r'\{(\w+)\}').allMatches(pt).map((m) => m.group(1)!).toList();
      final pattern = RegExp.escape(pt).replaceAll(RegExp(r'\\\{\w+\\\}|\{\w+\}'), '(.+)');
      return (RegExp('^$pattern\$'), fields, pt);
    }).toList();

/// Traduz uma mensagem do servidor; frase desconhecida fica como veio. Aceita texto ou um
/// objeto {text} vindo do servidor.
String serverText(Object? raw) {
  final text = raw is Map ? (raw['text'] ?? '').toString() : (raw ?? '').toString();
  for (final (re, fields, pt) in _compiled ??= _build()) {
    final m = re.firstMatch(text);
    if (m == null) continue;
    var out = t(pt);
    for (var i = 0; i < fields.length; i++) {
      out = out.replaceAll('{${fields[i]}}', m.group(i + 1)!);
    }
    return out;
  }
  return text;
}
