extends "res://tools/online.gd"
## Loja de elmoneys de ponta a ponta. Uso: -- prefixo a idioma servidor sufixo url-que-paga
func buy() -> void:
	await until("caixa de aceite", func(): return find("R$ 15") != null)
	check_("sem aceite nao compra", find("R$ 15").disabled)
	await tap("  ")
	await tap("R$ 15")
	await until("link de pagamento", func(): return m._game._modal.note != "")
func check_(what: String, ok: bool) -> void:
	print("ok " if ok else "ERRO: ", what)
func run(_first: bool) -> void:
	await wait(5)
	await tap("Criar conta")
	var f := fields(m._screen)
	for i in 3: type(f[i], [me, "senha123", "senha123"][i])
	var bs: Array = m._screen.find_children("*", "Button", true, false).filter(func(b): return b.text == "Criar conta")
	await touch(bs[-1].get_global_transform_with_canvas().origin + bs[-1].size / 2)
	await until("conta", func(): return m._screen is SelectScreen and m._screen._list != null)
	await tap("+ Criar personagem")
	await tap("Guerreiro")
	type(fields(m._screen)[0], me)
	await tap("Criar herói")
	await until("personagem", func(): return m._screen is SelectScreen and m._screen._list and m._screen._list.size() == 1)
	await tap("Jogar")
	await until("mundo", func(): return m._game and is_instance_valid(m._game.world) and Net.online)
	var g: Game = m._game
	State.data.gold = 1254300
	await until("loja e saldo aparecem", func(): return g.hud._btns.loja.visible and g.hud._card.elmoney == 0)
	await shot("hud")
	await touch(g.hud._btns.loja.get_global_rect().get_center())
	await until("loja abre", func(): return g._modal is ElmoneyPanel and not g._modal._i.is_empty())
	await shot("loja")
	await buy()
	check_("nada creditado sem pagar", g.hud._card.elmoney == 0)
	# em segundo plano a conexão cai e a janela da Loja se fecha
	g._block("teste")
	await wait(5)
	check_("queda fecha a loja", not g._modal is ElmoneyPanel)
	g._notification(NOTIFICATION_APPLICATION_RESUMED)
	await get_tree().create_timer(5).timeout
	check_("voltou antes da confirmacao: ainda zero", g.hud._card.elmoney == 0)
	var h := HTTPRequest.new()
	add_child(h)
	h.request(OS.get_cmdline_user_args()[5])
	await h.request_completed
	await until("confirmou depois: saldo sobe sozinho", func(): return g.hud._card.elmoney == 150, 6)
	check_("para de conferir rapido", g._pay_at == 0 and g._pay_fast == 0)
	await shot("saldo")
	await touch(g.hud._btns.loja.get_global_rect().get_center())
	await until("loja com 150", func(): return g._modal is ElmoneyPanel and g._modal._i.get("elmoney", 0) == 150)
	await tap("150")
	await until("teleporte comprado", func(): return "teleporte" in g._perks and g.hud._card.elmoney == 0)
	await shot("comprado")
	g.close()
