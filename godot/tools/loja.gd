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
	await tap("Continuar")
	type(fields(m._screen)[0], me)
	await tap("Criar e jogar")
	await until("mundo", func(): return m._load == null and m._game and is_instance_valid(m._game.world) and Net.online)
	var g: Game = m._game
	if OS.get_cmdline_user_args()[1] == "e": # só a essência, num processo à parte
		g.travel("fase_1_1", {"col": 12.0})
		await get_tree().create_timer(1.5).timeout
		await essencia(g, g.world)
		return
	if OS.get_cmdline_user_args()[1] == "g":
		await until("loja aparece", func(): return g.hud._btns.loja.visible)
		await oito(g)
		return
	if OS.get_cmdline_user_args()[1] == "p":
		await until("loja aparece", func(): return g.hud._btns.loja.visible)
		check_("sem pets nao ha botao", not g.hud._btns.pets.visible and not g.hud._pet.visible)
		await central(g)
		return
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
	await until("pergunta o nome", func(): return m._ask.get_child_count() == 1)
	await shot("nome")
	type(m._ask.get_child(0).field, "a@b")
	await touch_ok("Salvar")
	check_("nome invalido avisa e nao fecha", m._ask.get_child_count() == 1 and m._ask.get_child(0)._err.text != "")
	type(m._ask.get_child(0).field, " Rex  2 ")
	await touch_ok("Salvar")
	check_("gravou o nome", State.pet_name("ossudo") == "Rex 2" and m._ask.get_child_count() == 0)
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
	check_("mascote do outro aparece", do_outro(w, 9999) != null)
	await shot("outro")
	Net.pet_changed.emit(9999, {"pet": "assombrinho", "pl": 1, "pg": false})
	check_("outro trocou", do_outro(w, 9999).id == "assombrinho")
	Net.pet_changed.emit(9999, {"pet": "bicho_do_futuro"})
	check_("mascote desconhecido nao quebra", do_outro(w, 9999) == null)
	Net.pet_changed.emit(9999, {"pet": "mordebau", "pl": 50, "pg": true})
	check_("essencia do outro", do_outro(w, 9999) is Pet.Orb and do_outro(w, 9999)._size > 1.5)
	await wait(5)
	await shot("outro2")
	Net.pet_changed.emit(9999, {"pet": "mordebau", "pl": 2, "pg": true})
	check_("nivel novo do outro", do_outro(w, 9999)._size < 0.6)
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
	await luta(g)
	g.travel("fase_1_1", {"col": 12.0})
	await get_tree().create_timer(1.5).timeout
	check_("mascote muda de zona junto", g.world.zone.id == "fase_1_1" and g.world.pet != null)

	# o botão do lado do quadro do herói guarda e chama
	await touch(g.hud._pet.get_global_rect().get_center())
	await until("botao guarda", func(): return State.character.petAway and g.world.pet == null and orbe(g.world) != null)
	r = await State.load_character(State.character.id)
	check_("nivel e modo voltam do servidor", r.ok and State.character.petAway and State.pet_of("ossudo").level == 7)

## A essência do mascote da vez.
func orbe(w: World) -> Pet.Orb: return w.crew.orbs.get(State.character.pet)
## O mascote do outro jogador, ou a primeira essência dele.
func do_outro(w: World, id: int) -> Node2D:
	if not w._pets.has(id): return null
	var c: Pet.Crew = w._pets[id]
	return c.pet if c.pet else c.orbs.values()[0] if c.orbs.size() else null

## Botão da pergunta que está na frente de tudo.
func touch_ok(text: String) -> void:
	var b: Button = m._ask.get_child(0).find_children("*", "Button", true, false).filter(func(x): return x.text == text)[0]
	await touch(b.get_global_rect().get_center())
	await wait(5)

## Botão do cartão deste mascote.
func no_cartao(g: Game, name_: String, text: String) -> void:
	var l: Control = g._modal.find_children("*", "Label", true, false).filter(func(x): return x.text == name_)[0]
	var card: Node = l
	while not card is PanelContainer: card = card.get_parent()
	g._modal._sc.ensure_control_visible(card)
	await wait(5)
	await touch(card.find_children("*", "Button", true, false).filter(func(x): return x.text == text)[0].get_global_rect().get_center())
	await wait(5)

## Meus pets: a central, os nomes e o ataque sozinho.
func central(g: Game) -> void:
	g.open("pets")
	await until("central abre vazia", func(): return g._modal is PetsPanel and g._modal._owned != null and find("Ver pets na Loja") != null)
	await shot("pets0")
	await tap("Ver pets na Loja")
	await until("vai para a loja", func(): return g._modal is ElmoneyPanel and not g._modal._i.is_empty())
	await tap("Meus pets")
	await until("volta para a central", func(): return g._modal is PetsPanel and g._modal._owned != null)
	for i in 2: await Api.request(Api.POST, "/shop/checkout", {"pack": "p50", "accepted": true})
	var h := HTTPRequest.new()
	add_child(h)
	h.request(OS.get_cmdline_user_args()[5])
	await h.request_completed
	await get_tree().create_timer(0.5).timeout
	await Api.request(Api.GET, "/shop") # é aqui que o servidor confere o pagamento
	for id in ["uivinho", "gosmito", "pedrusco"]: check_("compra " + id, (await Api.request(Api.POST, "/shop/perk", {"perk": "pet_" + id})).ok)
	g.close()
	State.data.pets = {"uivinho": {"level": 23, "xp": 40, "name": "Rex 2"}, "pedrusco": {"level": 12, "xp": 50, "hp": 0}}
	State.add_item("pocao_pet", 1)
	await wait(5)
	g.open("pets")
	await until("so os meus", func(): return find("Acompanhar") != null and g._modal.find_children("*", "Button", true, false).filter(func(b): return b.text == "Acompanhar").size() == 2)
	await no_cartao(g, "Rex 2", "Acompanhar")
	await until("acompanha", func(): return State.character.pet == "uivinho" and g.world.pet != null)
	await wait(5)
	await shot("pets")
	await no_cartao(g, "Rex 2", "Guardar")
	await until("guarda", func(): return State.character.petAway and orbe(g.world) != null)
	await wait(5)
	await no_cartao(g, "Pedrusco", "Reanimar")
	check_("reanima quem ficou em casa, sem trocar", State.pet_of("pedrusco").hp > 0 and State.character.pet == "uivinho" and State.count_item("pocao_pet") == 0)
	await wait(5)
	await no_cartao(g, "Rex 2", "Mudar nome")
	check_("mostra o nome atual", m._ask.get_child(0).field.text == "Rex 2")
	type(m._ask.get_child(0).field, "Pão-de-Mel")
	await touch_ok("Salvar")
	await wait(5)
	await no_cartao(g, "Pão-de-Mel", "Mudar nome")
	type(m._ask.get_child(0).field, "Outro")
	await touch_ok("Voltar")
	check_("mudou, e voltar nao muda", State.pet_name("uivinho") == "Pão-de-Mel")
	await no_cartao(g, "Pão-de-Mel", "Acompanhar")
	await until("acompanha de novo", func(): return g.world.pet != null)
	g.close()
	await State.flush()
	var r := await State.load_character(State.character.id)
	check_("nome volta do servidor", r.ok and State.pet_name("uivinho") == "Pão-de-Mel")
	State.rename_pet("uivinho", "")
	check_("vazio volta a especie", State.pet_name("uivinho") == "Uivinho")
	# ataque automático desligado e herói parado: o mascote ataca assim mesmo
	Settings.auto_attack = false
	State.data.progress[State.data.current].level = 30
	g.travel("fase_1_2", {"col": 8.0})
	await get_tree().create_timer(1.5).timeout
	var w: World = g.world
	w._shared = false
	leva("uivinho", 50)
	var e: Enemy = w.enemies.filter(func(x): return x.alive)[0]
	for x in w.enemies: if x != e: x.alive = false
	e.networked = false
	w.player.put(e.position + Vector2(-90, -4))
	e.hp = 1e6
	w._pet_prey.clear()
	for i in 180:
		w.player.inv_until = w.now + 1000
		await wait(1)
	check_("ataca sozinho com o automatico desligado %d" % (1e6 - e.hp), e.hp < 1e6 and w._pet_bitten.has(e))
	check_("e o heroi nao atacou", w._pet_prey.is_empty())
	Settings.auto_attack = true

func leva(id: String, lv: int, away := false) -> void:
	State.data.pets[id] = {"level": lv, "xp": 0}
	State.set_pet(id, away)

## Deixa o mascote bater sozinho por um tempo e devolve o dano.
func bate(w: World, e: Enemy, ms: float) -> float:
	for x in 60: # quem acabou de chegar espera antes de morder: todos largam iguais
		w._pet_bite_at = w.now + 400
		w.player.inv_until = w.now + 1000
		await wait(1)
	e.hp = 1e6
	var end := w.now + ms
	while w.now < end:
		w._pet_prey[e] = w.now
		w.player.inv_until = w.now + 1000
		await wait(1)
	return 1e6 - e.hp

func luta(g: Game) -> void:
	g.travel("fase_1_2", {"col": 8.0})
	await get_tree().create_timer(1.5).timeout
	var w: World = g.world
	var shared := w._shared
	Settings.auto_attack = false
	w._shared = false
	State.data.progress.guerreiro.level = 30
	State.full_restore()
	var e: Enemy = w.enemies[0]
	for x in w.enemies: x.networked = false
	w.player.put(e.position + Vector2(-60, -4))
	leva("uivinho", 1)
	State.gain_xp(20)
	check_("xp cheio", State.pet_of("uivinho").xp == 20)
	leva("uivinho", 1, true)
	for i in 10: State.gain_xp(3)
	check_("20% guardado", State.pet_of("uivinho").xp == 6)
	State.gain_xp(9000000)
	check_("para no 50", State.pet_of("uivinho").level == 50 and State.pet_of("uivinho").xp == 0)
	State.data.progress.guerreiro.level = 100
	for x in w.enemies: if x != e: x.alive = false # ele agora ataca quem estiver por perto: aqui, só este conta
	leva("gosmito", 1)
	State.gain_xp(10)
	check_("heroi no 100 ainda treina", State.pet_of("gosmito").xp == 10)
	State.data.progress.guerreiro.level = 30
	leva("uivinho", 50, true)
	await wait(6)
	await shot("orbe50")
	leva("uivinho", 1, true)
	await wait(6)
	await shot("orbe1")
	leva("gosmito", 1)
	var fraco := await bate(w, e, 2600)
	leva("gosmito", 50)
	var forte := await bate(w, e, 2600)
	check_("morde sozinho e o nivel pesa %d %d" % [fraco, forte], fraco > 0 and forte > fraco * 2)
	check_("deixa lento", e._slow_until > w.now)
	await shot("luta")
	leva("gosmito", 50, true)
	check_("guardado nao morde", await bate(w, e, 1500) == 0)
	leva("oitopatas", 50)
	var veneno := await bate(w, e, 2600)
	check_("veneno soma %d %d" % [forte, veneno], veneno > forte * 1.1)
	leva("morceguim", 50)
	State.damage(State.max_hp * 0.5)
	var h := State.hp
	await bate(w, e, 1500)
	check_("mordida vampira", State.hp > h)
	State.set_pet(null)
	var hp0 := State.max_hp
	var cr := State.crit_chance
	var tk := State.damage_taken_mult
	var b0 := State.pet_bonus.duplicate()
	var vida := func() -> float: return (State.pet_bonus.get("vida", 0) - b0.get("vida", 0)) * 12.0
	leva("pedrusco", 50)
	check_("pele de pedra", absf(State.max_hp / ((hp0 + vida.call()) * 1.4) - 1) < 0.005)
	w._pet_bites = 3
	await bate(w, e, 1500)
	check_("terremoto", w._pet_bites >= 4)
	e.hp = 1e6
	State.full_restore()
	w._hurt(40, 1, e)
	check_("devolve", e.hp < 1e6)
	leva("pedrusco", 50, true)
	check_("guardado nao da vida", absf(State.max_hp - hp0 - vida.call()) < 2)
	leva("morceguim", 50)
	check_("sonar", absf(State.crit_chance - cr - 0.14 - (State.pet_bonus.get("agilidade", 0) - b0.get("agilidade", 0)) * 0.005) < 0.0001 and State.pet_bonus.agilidade >= 20)
	leva("besourico", 50)
	check_("casco", absf(State.damage_taken_mult / tk - 0.82 * Db.defense_mult(State.attr_total("defesa")) / Db.defense_mult(State.attr("defesa") + b0.get("defesa", 0))) < 0.0001 and State.pet_bonus.defesa >= 20)
	check_("perfil de outro nao usa o meu", absf(State.stats_of({"helmet": "guerreiro", "level": 30, "attributes": {}, "powers": {}, "equipment": {}}).taken - 1) < 0.0001)
	leva("assombrinho", 50)
	w._pet_save_at = 0
	State.full_restore()
	for i in 60:
		if State.hp <= 1: break
		w._hurt(1e6, 1, e)
	check_("segura o golpe fatal", State.hp == 1 and w._pet_save_at > w.now + 80000)
	State.full_restore()
	State.mp = 0
	w._pet_kill(e)
	check_("almas", State.mp > 0)
	leva("ossudo", 50)
	w._pet_kills = 0
	var n := w._picks.size()
	for i in 6: w._pet_kill(e)
	check_("cova", w._picks.size() == n + 5)
	leva("mordebau", 50)
	n = w._picks.size()
	for i in 300: w._pet_kill(e)
	check_("bau surpresa %d" % (w._picks.size() - n), w._picks.size() - n in range(6, 60))
	for p in w._picks.duplicate(): w._drop_pick(p)
	leva("cogumirim", 50)
	State.damage(State.max_hp * 0.5)
	w._hurt_at = w.now
	w._pet_heal_at = 0
	h = State.hp
	await wait(4)
	check_("esporos", State.hp - h >= State.max_hp * 0.029)
	await vida(g, w, e)
	w._shared = shared
	Settings.auto_attack = true
	# volta ao que o servidor conhece
	State.data.pets.ossudo = {"level": 7, "xp": 100}
	State.set_pet("ossudo")
	State.save()
	await State.flush()
	g.open("loja")
	await get_tree().create_timer(0.8).timeout
	g._modal._sc.scroll_vertical = 330
	await wait(10)
	await shot("cartoes")
	g._modal._sc.scroll_vertical = 1000
	await wait(10)
	await shot("cartoes2")
	g.close()

## Vida, desmaio e Poção Pet.
func vida(g: Game, w: World, e: Enemy) -> void:
	var def: Dictionary = e.def
	leva("uivinho", 1)
	check_("vida no nivel 1", State.pet_of("uivinho").hp == 81)
	leva("pedrusco", 50)
	check_("vida da pedra no 50", State.pet_of("pedrusco").hp == 3119)
	e.def = def.duplicate()
	e.def.damage = 1
	leva("uivinho", 10)
	e.def.level = 20
	var igual := await bate(w, e, 3700)
	e.def.level = 60
	var acima := await bate(w, e, 3700)
	check_("forte demais: mordida fraca %d %d" % [igual, acima], acima < igual * 0.6)
	e.def.damage = 20
	leva("uivinho", 10)
	for i in 12:
		if State.pet_of("uivinho").hp < 310: break
		await bate(w, e, 1300)
	check_("o monstro revida", State.pet_of("uivinho").hp < 310)
	await shot("ferido")
	State.data.pets.uivinho = {"level": 10, "xp": 0, "hp": 40}
	w._pet_hurt_at = w.now
	await wait(3)
	check_("quase sem vida recua", await bate(w, e, 1500) == 0)
	w._pet_hurt_at = -1e9
	w._pet_safe = INF # nenhum outro monstro atrapalha
	State.data.pets.uivinho.hp = 40
	await get_tree().create_timer(2.2).timeout
	check_("recupera sozinho %d" % State.pet_of("uivinho").hp, State.pet_of("uivinho").hp >= 60)
	w._pet_safe = 0
	leva("pedrusco", 50)
	State.full_restore()
	e.def.damage = 1e6
	w._pet_hurt(e)
	e.def = def
	check_("desmaiou", State.pet_down and w.pet == null and State.pet_stat("hp") == 0 and State.hp <= State.max_hp)
	await get_tree().create_timer(0.35).timeout
	await shot("desmaio")
	State.gain_xp(10)
	check_("desmaiado nao aprende", State.pet_of("pedrusco").xp == 0)
	Net.joined.emit({"id": 9998, "name": "Bia", "look": {}, "h": "mago", "x": w.player.px + 90, "y": w.player.py, "f": -1, "fr": "idle", "arm": -40, "g": "00000", "pet": "pedrusco", "pl": 3})
	Net.pet_changed.emit(9998, {"pet": "pedrusco", "pl": 3, "pd": true})
	check_("desmaiado do outro some", do_outro(w, 9998) == null)
	Net.pet_changed.emit(9998, {"pet": "pedrusco", "pl": 3, "pd": false})
	check_("e volta", do_outro(w, 9998) != null)
	Net.left.emit(9998)
	await touch(g.hud._pet.get_global_rect().get_center())
	check_("sem pocao nao volta", State.pet_down)
	State.data.gold = 6500
	g._show(ShopPanel.new("bento", 21), "shopOpen")
	await wait(10)
	g._modal.tab = "pocoes"
	g._modal.refresh()
	await wait(10)
	await shot("bento")
	check_("pocao pet acompanha a fase", Db.shop_price("pocao_pet", 1) == 1000 and Db.shop_price("pocao_pet", 21) == 6000)
	await want(Db.t("{name} (tem {n})", {"name": "Poção Pet", "n": 0}))
	check_("comprou por 6000", State.data.gold == 500 and State.count_item("pocao_pet") == 1)
	g.close()
	await wait(10)
	await touch(g.hud._pet.get_global_rect().get_center())
	check_("reanimou cheio", not State.pet_down and w.pet != null and State.pet_of("pedrusco").hp == 3119 and State.count_item("pocao_pet") == 0)
	State.add_item("pocao_pet", 1)
	check_("nao gasta a toa", not State.use_item("pocao_pet").ok and State.count_item("pocao_pet") == 1)

## Fração dos quadros desenhados em que a essência ficou parada com o herói andando.
func parada(w: World) -> float:
	var still := 0
	var last := INF
	for i in 40:
		await get_tree().process_frame
		var x := w.crew._was.lerp(w.crew._at, Engine.get_physics_interpolation_fraction()).x
		if absf(x - last) < 0.01: still += 1
		last = x
	return still / 40.0

func filme(g: Game, nome: String, away: bool) -> void:
	Engine.time_scale = 0.12
	State.set_pet("uivinho", away)
	for i in 8:
		await get_tree().create_timer(0.14, true, false, false).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_f%s%d.png" % [OS.get_cmdline_user_args()[0], nome, i])
	Engine.time_scale = 1

## Essência lisa e animação de guardar e chamar.
func essencia(g: Game, w: World) -> void:
	leva("uivinho", 50, true)
	for x in w.enemies: x.alive = false
	await get_tree().create_timer(1.2).timeout
	check_("essencia em orbita", orbe(w).fly >= 1 and w.pet == null)
	# física em 15 por segundo e tela bem mais rápida: o caso das telas de 90 e 120 Hz, exagerado
	Engine.physics_ticks_per_second = 15
	w.set_physics_process(false)
	var andar := func(): w.player.position.x += 9
	get_tree().physics_frame.connect(andar)
	await wait(3)
	var p := await parada(w)
	check_("anda lisa entre os passos da fisica (%d%% parada)" % roundi(p * 100), p < 0.05)
	get_tree().physics_frame.disconnect(andar)
	Engine.physics_ticks_per_second = 60
	w.set_physics_process(true)
	w.player.position = Vector2(w.player.px, w.player.py)
	await wait(20)
	await filme(g, "chama", false)
	await get_tree().create_timer(1.2).timeout
	check_("chamou", w.pet != null and w.pet.grow >= 1 and w.pet.visible and orbe(w) == null and w.pet.material == null)
	await filme(g, "guarda", true)
	await get_tree().create_timer(1.2).timeout
	check_("guardou", w.pet == null and orbe(w).fly >= 1 and orbe(w).visible)
	var n := w.get_child_count() + w.crew.get_child_count()
	for i in 7:
		State.set_pet("uivinho", i % 2 == 0)
		await get_tree().create_timer(0.12).timeout
	State.set_pet("uivinho", true)
	await get_tree().create_timer(2).timeout
	check_("alternar depressa nao deixa restos %d %d" % [n, w.get_child_count() + w.crew.get_child_count()], w.get_child_count() + w.crew.get_child_count() <= n and orbe(w) and not w.pet)
	Net.joined.emit({"id": 9997, "name": "Lia", "look": {}, "h": "mago", "x": w.player.px + 90, "y": w.player.py, "f": -1, "fr": "idle", "arm": -40, "g": "00000", "pet": "pedrusco", "pl": 3})
	check_("quem chega ja vem com ele", do_outro(w, 9997).grow == 1)
	Net.pet_changed.emit(9997, {"pet": "pedrusco", "pl": 3, "pg": true})
	check_("a troca do outro tambem anima", do_outro(w, 9997).fly == 0)
	await get_tree().create_timer(1.3).timeout
	check_("e termina", do_outro(w, 9997).fly == 1)
	Net.pet_changed.emit(9997, {"pet": "pedrusco", "pl": 3, "pg": false})
	Net.left.emit(9997)
	await get_tree().create_timer(0.8).timeout
	State.set_pet("gosmito")
	await get_tree().create_timer(0.8).timeout
	check_("trocou de mascote", w.pet.id == "gosmito" and w.crew.orbs.is_empty())

## Maior deslocamento de uma essência em volta do herói entre dois quadros, em px por ms: salto apareceria aqui.
func salto(w: World, secs: float) -> float:
	var top := 0.0
	var last := {}
	var end := Time.get_ticks_msec() + secs * 1000
	while Time.get_ticks_msec() < end:
		await get_tree().process_frame
		var h := w.crew._was.lerp(w.crew._at, Engine.get_physics_interpolation_fraction())
		var ms := get_process_delta_time() * 1000
		for id in w.crew.orbs:
			var o: Pet.Orb = w.crew.orbs[id]
			if o._waiting or o.fly < 1:
				last.erase(id)
				continue
			var at := o.core_at() - h
			if last.has(id): top = maxf(top, at.distance_to(last[id]) / maxf(ms, 8))
			last[id] = at
	return top

## Oito pets: o limite, as essências, a troca, os atributos e a central.
func oito(g: Game) -> void:
	var w: World = g.world
	for i in 4: await Api.request(Api.POST, "/shop/checkout", {"pack": "p50", "accepted": true})
	var h := HTTPRequest.new()
	add_child(h)
	h.request(OS.get_cmdline_user_args()[5])
	await h.request_completed
	await get_tree().create_timer(0.5).timeout
	await Api.request(Api.GET, "/shop")
	var ids := ["uivinho", "gosmito", "cogumirim", "besourico", "morceguim", "oitopatas", "ossudo", "pedrusco"]
	var fine := true
	for id in ids: fine = (await Api.request(Api.POST, "/shop/perk", {"perk": "pet_" + id})).ok and fine
	check_("comprou 8", fine)
	var no := await Api.request(Api.POST, "/shop/perk", {"perk": "pet_mordebau"})
	check_("o nono e recusado: %s" % no.error, not no.ok and "8 pets" in str(no.error))
	var lv := [50, 3, 20, 35, 12, 28, 8, 44]
	for i in 8: State.data.pets[ids[i]] = {"level": lv[i], "xp": 0}
	State.set_perks((await Api.request(Api.GET, "/shop")).data.owned)
	await get_tree().create_timer(1.0).timeout
	check_("8 essencias", w.crew.orbs.size() == 8 and w.pet == null)
	check_("quadro e botao aparecem", g.hud._pet.visible and g.hud._btns.pets.visible)
	await shot("oito")
	w.player.position = Vector2(w.player.px, w.player.py)
	var s0 := await salto(w, 1.2)
	State.set_pet("uivinho")
	var s1 := await salto(w, 1.5)
	check_("chamou: 7 e ele", w.crew.orbs.size() == 7 and w.pet.id == "uivinho" and w.crew.leaving.is_empty())
	await shot("sete")
	State.set_pet("pedrusco")
	var s2 := await salto(w, 1.6)
	check_("trocou: so um acompanha", w.crew.orbs.size() == 7 and w.pet.id == "pedrusco" and w.crew.orbs.has("uivinho"))
	State.set_pet("pedrusco", true)
	var s3 := await salto(w, 1.6)
	check_("nenhuma essencia salta: %.3f %.3f %.3f %.3f" % [s0, s1, s2, s3], maxf(maxf(s0, s1), maxf(s2, s3)) < 0.3)
	check_("guardou: 8", w.crew.orbs.size() == 8 and w.pet == null)
	var n := w.get_child_count() + w.crew.get_child_count()
	for i in 10:
		State.set_pet(ids[i % 8])
		await get_tree().create_timer(0.09).timeout
	State.set_pet("uivinho", true)
	await get_tree().create_timer(2).timeout
	check_("trocar depressa nao deixa restos %d %d" % [n, w.get_child_count() + w.crew.get_child_count()], w.get_child_count() + w.crew.get_child_count() <= n and w.crew.orbs.size() == 8 and w.crew.leaving.is_empty())
	# atributos, com os mesmos totais da web
	var soma := func(): return State.pet_bonus.values().reduce(func(a, b): return a + b, 0)
	for id in ids: State.data.pets[id].level = 50
	State.set_pet("gosmito")
	check_("8 no nivel 50: 124 pontos", soma.call() == 124)
	var hp50 := State.max_hp
	var free := State.attr_points
	State.set_pet("gosmito", true)
	check_("todos guardados: 96", soma.call() == 96 and State.max_hp < hp50 and State.attr_points == free)
	for id in ids: State.data.pets[id].level = 1
	State.set_pet("gosmito", true)
	check_("no nivel 1, guardados: 8", soma.call() == 8)
	check_("perfil dos outros nao conta os meus", State.stats_of({"helmet": "guerreiro", "level": 1, "equipment": {}, "attributes": {}, "powers": {}}).hp == 120)
	for i in 8: State.data.pets[ids[i]] = {"level": lv[i], "xp": 0}
	State.set_pet("gosmito")
	State._pet_crumbs.clear()
	State._pet_xp(10)
	check_("todos aprendem: 100% e 20%", State.pet_of("gosmito").xp == 10 and State.pet_of("besourico").xp == 2 and State.pet_of("ossudo").xp == 2 and State.pet_of("uivinho").xp == 0)
	State.data.pets.besourico.hp = 10
	State.data.pets.ossudo.hp = 0
	State.pet_changed.emit()
	w._pet_rest_at = 0
	await get_tree().create_timer(1.3).timeout
	check_("guardado se recupera; desmaiado nao gira", State.pet_of("besourico").hp > 10 and State.pet_of("ossudo").hp == 0 and w.crew.orbs.size() == 6)
	# os outros jogadores
	Net.joined.emit({"id": 9996, "name": "Lia", "look": {}, "h": "mago", "x": w.player.px + 110, "y": w.player.py, "f": -1, "fr": "idle", "arm": -40, "g": "00000", "pet": "pedrusco", "pl": 3, "pg": true, "po": [["pedrusco", 3], ["gosmito", 50], ["bicho_do_futuro", 9]]})
	check_("essencias do outro", w._pets[9996].orbs.size() == 2)
	Net.pet_changed.emit(9996, {"pet": "pedrusco", "pl": 3, "pg": false, "pd": false, "po": [["gosmito", 50]]})
	await get_tree().create_timer(1.0).timeout
	check_("e a troca dele", w._pets[9996].pet.id == "pedrusco" and w._pets[9996].orbs.size() == 1)
	await shot("outro8")
	Net.left.emit(9996)
	await touch(g.hud._btns.pets.get_global_rect().get_center())
	await until("central pelo botao ao lado do status", func(): return g._modal is PetsPanel and g._modal._owned != null)
	await wait(10)
	await shot("central")
	var conta := func(x: String): return g._modal.find_children("*", "Button", true, false).filter(func(b): return b.text == x).size()
	check_("um Guardar, seis Acompanhar, um Reanimar", conta.call("Guardar") == 1 and conta.call("Acompanhar") == 6 and conta.call("Reanimar") == 1)
	await no_cartao(g, "Oitopatas", "Acompanhar")
	await until("troca pela central", func(): return State.pet_out == "oitopatas" and w.crew.orbs.has("gosmito"))
	g.close()
	await wait(20)
	g.open("loja")
	await until("loja", func(): return g._modal is ElmoneyPanel and not g._modal._i.is_empty())
	check_("no limite nao vende mais", g._modal.find_children("*", "Label", true, false).filter(func(l): return l.text == "Limite de 8 pets").size() == 2)
	g._modal._sc.scroll_vertical = 330
	await wait(20)
	await shot("limite")
	g.close()
	await wait(10)
	g.open("atributos")
	await wait(20)
	await shot("atributos")
	check_("tela mostra o bonus", g._modal.find_children("*", "Label", true, false).filter(func(l): return l.text.begins_with("pets +")).size() >= 4)
	g.close()
	await State.flush()
	g.travel("fase_1_1", {"col": 12.0})
	await get_tree().create_timer(1.5).timeout
	check_("mudam de zona junto", g.world.pet.id == "oitopatas" and g.world.crew.orbs.size() == 6)
	var r := await State.load_character(State.character.id)
	check_("voltam do servidor", r.ok and State.pets.size() == 8 and State.pet_out == "oitopatas")
