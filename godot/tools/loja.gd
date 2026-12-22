extends "res://tools/online.gd"
## Loja de elmoneys de ponta a ponta. Uso: -- prefixo a idioma servidor sufixo url-que-paga
func buy() -> void:
	await until("caixa de aceite", func(): return find("R$ 15") != null)
	check_("sem aceite nao compra", find("R$ 15").disabled)
	await tap("Comprar elmoneys")
	await wait(40)
	await tap("  ")
	await tap("R$ 15")
	await until("link de pagamento", func(): return m._game._modal.note != "")
## Toca no botão de preço do cartão com esse nome, rolando a lista até ele.
func want(name_: String) -> void:
	var g: Game = m._game
	var l: Control = g._modal.find_children("*", "Label", true, false).filter(func(x): return x.text == name_)[0]
	var card: Node = l
	while not card is PanelContainer: card = card.get_parent()
	g._modal._sc.ensure_control_visible(card)
	await wait(5)
	await touch(card.find_children("*", "Button", true, false)[0].get_global_rect().get_center())
	await wait(5)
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
	await want("Teleporte permanente")
	await tap("Comprar")
	await until("teleporte comprado", func(): return "teleporte" in g._perks and g.hud._card.elmoney == 0)
	await shot("comprado")
	# mais 500 elmoneys para a mochila e o mascote
	var c := await Api.request(Api.POST, "/shop/checkout", {"pack": "p50", "accepted": true})
	check_("cobranca", c.ok)
	h.request(OS.get_cmdline_user_args()[5])
	await h.request_completed
	g._modal.load_all()
	await until("saldo 500", func(): return g.hud._card.elmoney == 500)
	await want("Mochila maior")
	await tap("Cancelar")
	check_("cancelar nao compra", g.hud._card.elmoney == 500 and State.data.inventory.size() == 24)
	await want("Mochila maior")
	await tap("Comprar")
	await until("mochila com 36", func(): return State.data.inventory.size() == 36 and g.hud._card.elmoney == 400)
	var sc: ScrollContainer = g._modal._sc
	sc.scroll_vertical = 330
	await wait(20)
	await shot("mascotes")
	await want("Ossudo")
	await tap("Comprar")
	await until("mascote comprado e junto", func(): return State.character.pet == "ossudo" and g.world.pet != null and g.hud._card.elmoney == 200)
	await wait(20)
	await shot("comvoce")
	g.close()
	await wait(30)
	var w: World = g.world
	State.data.inventory[35] = {"id": "gel_gosma", "qty": 4}
	var gold: int = State.data.gold
	var x := w.player.px
	w._pickup(w.player.position + Vector2(170, -60), "moeda", 7)
	w._pickup(w.player.position + Vector2(-110, -60), "asa_morcego", 1)
	await get_tree().create_timer(1.1).timeout
	await shot("buscando")
	await until("buscou moeda e item", func(): return State.data.gold == gold + 7 and State.count_item("asa_morcego") == 1, 8)
	check_("sem o heroi andar", absf(w.player.px - x) < 2)
	await get_tree().create_timer(1.2).timeout
	check_("voltou para perto", w.pet.position.distance_to(w.player.position) < 60)
	Net.joined.emit({"id": 9999, "name": "Beto", "look": {}, "h": "mago", "x": w.player.px + 110, "y": w.player.py, "f": -1, "fr": "idle", "arm": -40, "g": "00000", "pet": "pedrusco"})
	await get_tree().create_timer(1.0).timeout
	check_("mascote do outro aparece", w._pets.has(9999))
	await shot("outro")
	Net.pet_changed.emit(9999, "assombrinho")
	check_("outro trocou", w._pets[9999].id == "assombrinho")
	Net.pet_changed.emit(9999, "bicho_do_futuro")
	check_("mascote desconhecido nao quebra", not w._pets.has(9999))
	Net.pet_changed.emit(9999, "mordebau")
	Net.left.emit(9999)
	check_("saiu com o mascote", not w._pets.has(9999) and not w.remotes.has(9999))
	await wait(10)
	await State.flush()
	var r := await State.load_character(State.character.id)
	check_("recarregou com 36 e mascote", r.ok and State.data.inventory.size() == 36 and State.data.inventory[35] != null and State.character.pet == "ossudo")
	g.open("inventario")
	await wait(20)
	await shot("mochila36")
	g.close()
	g.travel("fase_1_1", {"col": 12.0})
	await get_tree().create_timer(1.5).timeout
	check_("mascote muda de zona junto", g.world.zone.id == "fase_1_1" and g.world.pet != null)
