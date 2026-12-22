extends "res://tools/tela.gd"
## Telas do herói, das missões e do mapa, com toques e arrastos de verdade. Uso: -- prefixo provas
func check(what: String, ok: bool) -> void:
	print("ok " if ok else "ERRO: ", what)
func drag(a: Vector2, b: Vector2) -> void:
	press(a, true)
	await wait(2)
	for i in 8:
		var e := InputEventScreenDrag.new()
		e.position = get_viewport().get_screen_transform() * a.lerp(b, (i + 1) / 8.0)
		e.relative = get_viewport().get_screen_transform().basis_xform((b - a) / 8)
		Input.parse_input_event(e)
		await wait(1)
	press(b, false)
	await wait(30)
func provas() -> void:
	await start()
	var g: Game = m._game
	# herói
	await touch(g.hud._card.get_global_rect().get_center())
	await wait(10)
	check("quadro abre o heroi", g._modal is CharacterPanel and g._modal.tab == "heroi")
	await shot("heroi")
	var a := State.attack * State.damage_mult
	await tap("Melhorar tudo")
	check("melhorar tudo: pontos, poderes e pecas", State.attr_points == 0 and not State.can_learn() and State.best_gear().is_empty() and State.equipped.size() == 3 and State.attack * State.damage_mult > a)
	await shot("melhor")
	check("depois fica em dia", find("Tudo em dia!") != null and find("Tudo em dia!").disabled)
	for x in ["Mochila", "Equipamento", "Atributos", "Poderes", "Bestiário"]:
		await tap(x)
		await wait(4)
		var t: String = g._modal.tab
		await tap("←")
		check("%s abre (%s) e volta" % [x, t], CharacterPanel.PAGES.get(t) == x and g._modal.tab == "heroi")
	await tap("Poderes")
	await wait(4)
	g.back()
	await wait(4)
	check("botao voltar do Android volta uma tela", g.busy() and g._modal.tab == "heroi")
	g.back()
	await wait(4)
	check("e depois fecha", not g.busy() and not g.world.ui_open)
	# vender sobras
	var inv := []
	inv.resize(Db.BAG_SIZE)
	State.data.inventory = inv
	var me: String = State.data.current
	var other: String = Db.helmets.keys().filter(func(k): return k != me)[0]
	State.data.equipment[me] = {"arma": "eq_%s_2_arma" % me}
	State.data.equipment[other] = {}
	var cq := Db.quest("g1_coleta_7")
	State.data.quests.active = {cq.id: 0}
	State.add_item("eq_%s_1_arma" % me)
	State.add_item("eq_%s_2_arma" % me)
	State.add_item("eq_%s_9_arma" % me)
	State.add_item("eq_%s_1_bota" % me)
	State.add_item("eq_%s_1_arma" % other)
	State.add_item(cq.item, int(cq.goal) + 5)
	State.add_item("pocao_vida", 4)
	var left := State.leftovers()
	check("sobras certas %s" % left, left == {"eq_%s_1_arma" % me: 1, "eq_%s_2_arma" % me: 1, cq.item: 5})
	g.open("inventario")
	await wait(6)
	await shot("mochila")
	var g0: int = State.data.gold
	var sell: Button = g._modal.find_children("*", "Button", true, false).filter(func(b): return b.text.begins_with("Vender sobras"))[0]
	sell.pressed.emit()
	await wait(6)
	await shot("vender")
	await tap("Vender")
	await wait(4)
	check("vende uma vez pelo preco certo", State.data.gold == g0 + State.worth(left) and State.leftovers().is_empty() and State.count_item(cq.item) == int(cq.goal) and State.count_item("pocao_vida") == 4 and State.count_item("eq_%s_9_arma" % me) == 1)
	check("lista antiga nao vende de novo", State.sell_leftovers(left) == 0)
	g.close()
	# missões
	var q := Db.quest("g1_caca_12")
	State.data.quests.active = {"g1_coleta_7": 0, "g5_chefe_3": 0, q.id: q.goal}
	State.data.quests.offers = ["g2_dupla_9", "g7_limpeza_2", "g17_intacto_5", "g10_ouro_4", "g13_jornada_8"]
	State.touch()
	await wait(8)
	for x in g.hud._toasts.get_children(): g.hud.dismiss(x)
	g.open("missoes")
	await wait(10)
	await shot("missoes")
	var p: QuestPanel = g._modal
	var sc: ScrollContainer = p.find_children("*", "ScrollContainer", true, false)[0]
	await drag(Vector2(900, 200), Vector2(300, 200))
	check("arrasta os cartoes (%d)" % sc.scroll_horizontal, sc.scroll_horizontal > 300)
	await shot("missoes2")
	var x0 := sc.scroll_horizontal
	State.touch()
	State.data.gold += 1
	State.touch()
	await wait(8)
	sc = p.find_children("*", "ScrollContainer", true, false)[0]
	check("continua no mesmo cartao", absi(sc.scroll_horizontal - x0) < 3)
	sc.scroll_horizontal = 0
	await wait(3)
	var gold: int = State.data.gold
	await tap("Receber recompensa")
	check("recebe", State.data.gold == gold + int(q.reward.gold) and State.data.quests.active.size() == 2)
	await wait(6)
	var n: int = State.data.quests.offers.size()
	var b := find("Aceitar")
	b.pressed.emit()
	b.pressed.emit()
	await wait(6)
	check("aceita uma", State.data.quests.active.size() == 3 and State.data.quests.offers.size() == n - 1)
	var ab := find("Abandonar")
	ab.pressed.emit()
	await wait(6)
	check("abandonar pergunta", m._ask.get_child_count() == 1)
	await shot("pergunta")
	await tap("Cancelar")
	check("cancelar mantem", State.data.quests.active.size() == 3)
	sc = p.find_children("*", "ScrollContainer", true, false)[0]
	sc.scroll_horizontal = 0
	await wait(3)
	await tap("Ver no mapa")
	await wait(10)
	check("missao leva ao mapa", g._modal is MapPanel)
	g.close()
	State.data.quests.active = {}
	State.data.quests.offers = []
	g.open("missoes")
	await shot("vazio")
	g.close()
	# mapa
	State.data.quests.active = {"g5_chefe_3": 0, "g1_coleta_7": 0}
	State.data.portals = []
	for f in range(1, 7): for i in 6: if f < 6 or i < 3: State.data.portals.append("%d:%d" % [f, i])
	g._perks = []
	g.open("mapa")
	await wait(10)
	await shot("mapa")
	var mp: MapPanel = g._modal
	sc = mp.find_children("*", "ScrollContainer", true, false)[0]
	await drag(Vector2(900, 150), Vector2(200, 150))
	check("arrasta o mapa (%d) sem escolher" % sc.scroll_horizontal, sc.scroll_horizontal > 400 and mp.pick == 1)
	sc.scroll_horizontal = 300
	await wait(3)
	await touch(mp._trail.global_position + MapPanel.spot(5))
	await wait(25)
	check("toca num lugar", mp.pick == 5 and find("Viajar") == null)
	await shot("mapa5")
	await touch(mp._trail.global_position + MapPanel.spot(7))
	await wait(25)
	check("lugar desconhecido sem viagem", mp.pick == 7 and find("Viajar") == null)
	await shot("mapa7")
	for f in [10, 14, 17, 21]:
		mp.choose(f)
		await wait(25)
		if f in [10, 17]: await shot("mapa%d" % f)
	g.close()
	g._perks = ["teleporte"]
	g._map(5)
	await wait(10)
	await tap("Viajar")
	await wait(70)
	check("viaja: " + g.world.zone.id, g.world.zone.id == "fase_5_1" and not g.busy())
	await touch(find("mapa").get_global_rect().get_center())
	await wait(10)
	check("botao do topo abre o mapa no lugar certo", g._modal is MapPanel and g._modal.here == 5)
	g.close()
	State.data.marketFrom = "fase_5_1"
	State.data.zone = "mercadao"
	check("no Mercadao mostra de onde veio", MapPanel.new().here == 5)
