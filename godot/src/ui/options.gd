class_name OptionsPanel extends Modal
## Opções: geral, sons, gráficos, ajuda e novidades. `in_game` mostra o botão de sair.

signal leave
signal language

var in_game := true

func _init(game := true, t_ := "geral") -> void:
	in_game = game
	tab = t_
	watch = false
	heading = t("Opções")
	icon = Art.icon("opcoes")
	max_size = Vector2(820, 510)
	tabs = [{"id": "geral", "text": t("Geral")}, {"id": "sons", "text": t("Sons e ambiente")}, {"id": "graficos", "text": t("Gráficos")}, {"id": "ajuda", "text": t("Ajuda")}, {"id": "novo", "text": t("Novidades")}]

func _toggle(text: String, key: String, detail := "") -> Control:
	var on: bool = Settings.get(key)
	return Ui.card(Ui.row([Ui.col([Ui.label(text, 16), Ui.hint(detail, 13) if detail else null], 0), Ui.btn(t("Ligado") if on else t("Desligado"), "verde" if on else "madeira", func():
		Settings.set(key, not on)
		Settings.save()
		Sfx.apply()
		refresh())]))

func _slider(text: String, key: String, preview := false) -> Control:
	var l := Ui.label(Ui.pct(Settings.get(key)), 16, Ui.GOLD)
	l.custom_minimum_size.x = 60
	var s := HSlider.new()
	s.max_value = 1
	s.step = 0.05
	s.value = Settings.get(key)
	s.custom_minimum_size = Vector2(320, 44)
	s.value_changed.connect(func(v):
		Settings.set(key, v)
		l.text = Ui.pct(v)
		Sfx.apply())
	s.drag_ended.connect(func(_c):
		Settings.save()
		if preview: Sfx.play("coin"))
	var name_ := Ui.label(text, 16)
	name_.size_flags_horizontal = SIZE_EXPAND_FILL
	return Ui.card(Ui.row([name_, s, l], 14))

func build() -> Control:
	match tab:
		"sons": return Ui.col([_slider(t("Efeitos"), "fx", true), _slider(t("Ambiente"), "amb"), _slider(t("Música"), "music"), _toggle(t("Música"), "music_on"), _toggle(t("Silenciar tudo"), "muted")])
		"graficos":
			var qs := []
			for q in [["baixo", t("Baixo")], ["medio", t("Médio")], ["alto", t("Alto")]]:
				qs.append(Ui.grow(Ui.btn(q[1], "ouro" if Settings.quality == q[0] else "madeira", func():
					Settings.quality = q[0]
					Settings.auto_quality = false
					Settings.save()
					refresh())))
			var info: String = {"baixo": t("Sem clima e com poucas faíscas: o mais leve."), "medio": t("Metade do clima e das faíscas, com rastros."), "alto": t("Todos os efeitos.")}[Settings.quality]
			var rs := []
			for q in [["auto", t("Automática")], ["alta", t("Máxima")], ["leve", t("Leve")]]:
				rs.append(Ui.grow(Ui.btn(q[1], "ouro" if Settings.sharp == q[0] else "madeira", func():
					Settings.sharp = q[0]
					if q[0] == "auto": Settings.res_step = 1
					Settings.save()
					refresh())))
			return Ui.col([Ui.title(t("Efeitos de partículas")), Ui.row(qs), Ui.hint(info), Ui.title(t("Nitidez do cenário")), Ui.row(rs), Ui.hint(t("Automática: ajusta sozinha para o jogo ficar fluido neste aparelho.")), _toggle(t("Tremer a tela nos golpes"), "shake"), _toggle(t("Vibrar o aparelho"), "vibrate"), _toggle(t("Mostrar FPS"), "show_fps")])
		"ajuda":
			var l := [Ui.title(t("Como jogar:"))]
			for x in [t("Analógico (esquerda): andar · para cima: pular · para baixo: descer da tábua"), t("Empurre duas vezes rápido para o mesmo lado para correr (gasta mana)"), t("Botão vermelho: atacar (segure para continuar; mira no monstro mais perto)"), t("Ataque e poção automáticos: ligue ou desligue em Opções, na aba Geral"), t("Cartão da missão: mostra o progresso e o lado para onde ir. Pronta, toque nele para receber"), t("Botão azul: pular · botão cinza: esquiva"), t("Botões com cadeado: poderes ainda não aprendidos. Aprenda em Poderes."), t("Poções no meio: atalhos 1 e 2, escolhidos no Inventário"), t("Botão dourado que aparece perto de moradores e portais: falar, entrar, viajar"), t("Toque no quadro do herói para ver o personagem e melhorar tudo"), t("Toque em outro jogador para ver o perfil dele")]: l.append(Ui.hint("• " + x, 16, Ui.TEXT))
			l.append(Ui.title(t("Dicas")))
			for x in Db.tips.slice(3, 9) + Db.tips.slice(10): l.append(Ui.hint("• " + x, 15))
			return Ui.col(l, 8)
		"novo":
			var l := []
			for v in Db.changelog.slice(0, 25):
				var k := [Ui.title("v%s  ·  %s" % [v.version, "/".join(_date(v.date))], 16)]
				for g in [["novidades", t("Novidades")], ["ajustes", t("Ajustes")], ["correcoes", t("Correções")]]:
					if v.has(g[0]):
						k.append(Ui.label(g[1], 14, Ui.FOCUS))
						for x in v[g[0]]: k.append(Ui.hint("• " + t(x), 14, Ui.TEXT))
				l.append(Ui.card(Ui.col(k, 3)))
			return Ui.col(l, 8)
	var langs := []
	for x in [["pt", "Português"], ["en", "English"], ["es", "Español"]]:
		langs.append(Ui.grow(Ui.btn(x[1], "ouro" if Settings.lang == x[0] else "madeira", func():
			if Settings.lang == x[0]: return
			if in_game and not await Ui.ask(t("Para trocar o idioma, o jogo volta ao login. Seu progresso fica salvo."), t("Trocar"), "verde"): return
			Settings.lang = x[0]
			Settings.save()
			Db.load_lang()
			language.emit())))
	var l := [Ui.btn(t("Continuar"), "verde", close_it), Ui.title(t("Idioma"), 16), Ui.row(langs)]
	if in_game:
		l += [Ui.gap(0, 6), Ui.btn(t("Sair e voltar ao login"), "vermelho", func():
			say(t("Salvando..."))
			leave.emit()), Ui.hint(t("Personagem e classe ficam fixos nesta sessão. Para jogar com outro, saia e entre de novo: você volta ao ponto onde parou."))]
	l.insert(1, _toggle(t("Ataque automático"), "auto_attack", t("O herói ataca sozinho quem está ao alcance. Andar, pular e usar poderes é com você. O pet ataca sempre, ligado ou desligado.")))
	l.insert(2, _toggle(t("Poção automática"), "auto_potion", t("Usa a poção de vida dos atalhos quando a vida cai abaixo de 35%.")))
	l.append(Ui.hint(t("Versão atual: v{version}", {"version": ProjectSettings.get_setting("application/config/version")}), 13))
	return Ui.col(l, 10)

func _date(d: String) -> PackedStringArray:
	var p := d.split("-")
	p.reverse()
	return p
