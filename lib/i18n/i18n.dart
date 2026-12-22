import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'en.dart';
import 'es.dart';

// Idiomas do jogo. O próprio texto em português é a chave: t('Entrar') vira 'Sign in' em inglês.
// Os textos dos dados (classes, itens, monstros...) ficam em português e são traduzidos na hora
// de mostrar, então trocar de idioma vale na mesma hora, sem reiniciar o app.

enum Lang { pt, en, es }

const Map<Lang, String> langName = {Lang.pt: 'Português', Lang.en: 'English', Lang.es: 'Español'};

Lang _lang = Lang.pt;
Lang get lang => _lang;

Map<String, String>? _dict;

void setLang(Lang l) {
  _lang = l;
  _dict = switch (l) {
    Lang.pt => null,
    Lang.en => enDict,
    Lang.es => esDict,
  };
}

/// Idioma do aparelho, quando ainda não há escolha salva.
Lang systemLang() {
  final code = ui.PlatformDispatcher.instance.locale.languageCode;
  return Lang.values.firstWhere((l) => l.name == code, orElse: () => Lang.pt);
}

Lang? langFromName(String? s) {
  for (final l in Lang.values) {
    if (l.name == s) return l;
  }
  return null;
}

/// Nome do jogo: com acento em português; nos outros idiomas, sem.
String get gameName => _lang == Lang.pt ? 'Elmolândia' : 'Elmolandia';

final RegExp _field = RegExp(r'\{(\w+)\}');

/// Texto no idioma do jogador, com os {campos} preenchidos. Sem tradução, fica em português.
String t(String text, [Map<String, Object?>? vars]) {
  final out = _dict?[text] ?? text;
  if (vars == null) return out;
  return out.replaceAllMapped(_field, (m) => vars.containsKey(m[1]) ? '${vars[m[1]]}' : m[0]!);
}

/// Número com separador de milhar do idioma (1.000 ou 1,000).
String fmtInt(num n) {
  final s = n.round().abs().toString();
  final sep = _lang == Lang.en ? ',' : '.';
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(sep);
    b.write(s[i]);
  }
  return b.toString();
}

const String _langKey = 'elmos-idioma';

/// Muda quando o jogador troca de idioma (a tela inicial se refaz com os textos novos).
final langChanged = _LangNotifier();

class _LangNotifier extends ChangeNotifier {
  void fire() => notifyListeners();
}

/// Lê o idioma salvo (ou segue o do aparelho na primeira vez).
Future<void> loadLang() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    setLang(langFromName(prefs.getString(_langKey)) ?? systemLang());
  } catch (_) {
    setLang(systemLang());
  }
}

/// Troca e guarda o idioma.
Future<void> changeLang(Lang l) async {
  setLang(l);
  langChanged.fire();
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_langKey, l.name);
  } catch (_) {}
}
