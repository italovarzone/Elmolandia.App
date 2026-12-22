import 'package:elmolandia/i18n/i18n.dart';
import 'package:elmolandia/i18n/server.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('mensagens do servidor são traduzidas', () {
    setLang(Lang.en);
    expect(serverText('Limite de 5 anúncios por personagem.'), isNot(contains('anúncios')));
    expect(serverText('Joao comprou 3 unidade(s) sua(s) no Mercadão por 40 moedas.'), contains('Joao'));
    expect(serverText('xyz'), 'xyz');
    setLang(Lang.pt);
  });
}
