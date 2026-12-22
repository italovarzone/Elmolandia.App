extends "res://tools/tela.gd"
## Mira, ataque e poção automáticos, "Melhorar tudo", "Equipar melhor" e o cartão da missão. Uso: -- prefixo provas
func check(what: String, ok: bool) -> void:
	print("ok " if ok else "ERRO: ", what)
func steps(n: int) -> void:
	for i in n: await get_tree().physics_frame
var w: World
var foe: Enemy
## Deixa um monstro só, parado a dx do herói, com muita vida.
func only(dx: float) -> void:
	for e in w.enemies: e.alive = e == w.enemies[0]
	foe = w.enemies[0]
	foe.hp = 1e9
	hold(dx)
func hold(dx: float) -> void:
	foe.b.x = w.player.px + dx - foe.b.w / 2
	foe.b.y = w.player.py - foe.b.h
	foe.b.vel(0, 0)
func fight(n: int, dx: float) -> float:
	var h := foe.hp
	for i in n:
		hold(dx)
		w.player.inv_until = w.now + 500
		await get_tree().physics_frame
	return h - foe.hp
func ready_world(cls: String) -> void:
	await start(cls, 30, "fase_1_2")
	w = m._game.world
	w.zone = w.zone.duplicate()
	w.zone.safe = false
	w.zone.erase("safeUntil")
	State.data.quests.active = {}
	w._shared = false
func provas() -> void:
	for cls in ["guerreiro", "arqueiro", "mago"]:
		await ready_world(cls)
		var near := 40.0 if cls == "guerreiro" else 200.0
		await steps(30)
		# mira: monstro atrás, sem analógico
		Settings.auto_attack = false
		only(-near)
		w.player.facing = 1
		check("%s: desligado nao ataca" % cls, await fight(60, -near) == 0)
		w.player.facing = 1
		w.input.attack = true
		var hurt := await fight(50, -near)
		w.input.attack = false
		check("%s: vira e acerta quem esta atras" % cls, w.player.facing == -1 and hurt > 0)
		# o analógico manda
		w.player.facing = 1
		w.input.right = true
		w.input.attack = true
		await fight(8, -near)
		check("%s: analogico manda no lado" % cls, w.player.facing == 1)
		w.input.right = false
		w.input.attack = false
		await steps(70)
		# automático
		Settings.auto_attack = true
		w._touched = w.now
		check("%s: ataca sozinho" % cls, await fight(60, near) > 0)
		if cls == "mago":
			State.mp = State.max_mp * 0.2 - 1
			w._next_attack = 0
			await steps(70)
			check("mago guarda mana", await fight(40, near) == 0)
			State.full_restore()
		w._touched = w.now - World.AUTO_REST - 1
		await steps(70)
		check("%s: para sem ninguem jogando" % cls, await fight(60, near) == 0)
		w.input.jump = true
		await steps(2)
		w.input.jump = false
		await steps(40)
		check("%s: volta ao tocar" % cls, await fight(60, near) > 0)
		if cls == "guerreiro": await hole()
		m._game.queue_free()
		await wait(4)
	await ready_world("guerreiro")
	await potion()
	await points()
	await gear()
	await quest()
	var f := FileAccess.open(out + "_save.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(State.data))
## Na beira do buraco, o golpe que avança não joga o herói lá dentro.
func hole() -> void:
	var edge := 0.0
	for p in w.zone.platforms:
		var x: float = (p.x + p.w) * 32
		if p.kind == "ground" and w.phys.ground_below(x + 40, 470, INF) == INF and w.phys.ground_below(x + 85, 470, INF) == INF: edge = x
	if edge == 0:
		print("ok (zona sem buraco largo)")
		return
	w.player.put(Vector2(edge - 30, 480))
	w.player.facing = 1
	w._combo_until = 0
	await steps(20)
	var low := 0.0
	var h := foe.hp
	for i in 240:
		w._touched = w.now
		foe.b.x = edge + 14
		foe.b.y = 480 - foe.b.h
		foe.b.vel(0, 0)
		w.player.inv_until = w.now + 500
		await get_tree().physics_frame
		low = maxf(low, w.player.py)
	check("beira do buraco: bateu %d e nao caiu (y %d)" % [h - foe.hp, low], h > foe.hp and low < 500)
func potion() -> void:
	for e in w.enemies: e.alive = false
	Settings.auto_potion = false
	State.set_quick(0, "pocao_vida")
	State.set_quick(1, "pocao_mana")
	var n := State.count_item("pocao_vida")
	State.hp = State.max_hp * 0.3
	await steps(20)
	check("pocao desligada nao gasta", State.count_item("pocao_vida") == n)
	Settings.auto_potion = true
	State.hp = State.max_hp * 0.5
	await steps(20)
	check("vida ok nao gasta", State.count_item("pocao_vida") == n)
	State.hp = State.max_hp * 0.3
	await steps(3)
	check("vida baixa usa uma", State.count_item("pocao_vida") == n - 1 and State.hp > State.max_hp * 0.3)
	State.hp = 5
	await steps(60)
	check("espera entre pocoes", State.count_item("pocao_vida") == n - 1)
	await steps(120)
	check("usa outra depois", State.count_item("pocao_vida") == n - 2)
	State.remove_item("pocao_vida", n - 2)
	var said := []
	var on := func(s, _c): said.append(s)
	State.message.connect(on)
	State.hp = 5
	await steps(200)
	State.message.disconnect(on)
	check("sem pocao avisa uma vez", said.filter(func(s): return "sem poção" in s).size() == 1)
	State.full_restore()
func points() -> void:
	State.data.progress.guerreiro.level = 30
	for a in State.data.attributes: State.data.attributes[a] = 0
	State.data.powers = {}
	var a0 := State.attack * State.damage_mult
	m._game.open("atributos")
	await wait(6)
	await shot("antes")
	await tap("Melhorar tudo")
	check("gastou os 87 pontos %s" % State.data.attributes, State.attr_points == 0 and State.data.attributes.values().reduce(func(x, y): return x + y) == 87 and State.attack * State.damage_mult > a0)
	await shot("atributos")
	m._game.open("poderes")
	await wait(6)
	await tap("Melhorar tudo")
	check("poderes %s, sobra %d" % [State.data.powers, State.power_points], State.power_points >= 0 and not State.can_learn())
	await shot("poderes")
	m._game.close()
	# subir de nível: um toque resolve
	State.data.progress.guerreiro.level = 32
	m._game.world.celebrate()
	m._game.world.celebrate()
	await wait(14)
	await shot("nivel")
	await tap("Melhorar tudo")
	check("nivel: um aviso so, pontos gastos", State.attr_points == 0 and find("Melhorar tudo") == null)
	State.data.progress.guerreiro.level = 30
	State.data.attributes = {"vida": 0, "mana": 0, "recuperacao": 0, "velocidade": 0, "agilidade": 0, "forca": 0, "defesa": 0}
	State.spread_points()
	State.data.powers = {}
	State.learn_all()
func bag(ids: Array, worn := {}) -> void:
	State.data.inventory = State._bag(Db.BAG_SIZE)
	for id in ids: State.add_item(id, 1)
	State.data.equipment.guerreiro = worn
	State.touch()
func gear() -> void:
	bag(["eq_guerreiro_1_arma", "eq_guerreiro_2_arma", "eq_guerreiro_9_bota", "eq_mago_3_elmo", "eq_guerreiro_3_elmo", "pocao_vida"])
	m._game.open("inventario")
	await wait(6)
	await shot("mochila")
	await tap("Equipar melhor")
	check("vestiu so o que pode: %s" % State.equipped, State.equipped == {"arma": "eq_guerreiro_2_arma", "elmo": "eq_guerreiro_3_elmo"})
	check("nada mais a melhorar", State.best_gear().is_empty() and State.count_item("eq_guerreiro_9_bota") == 1)
	await shot("vestido")
	# mochila lotada: troca no lugar, sem perder a peça antiga
	var full := []
	for i in 23: full.append("eq_mago_4_arma")
	bag(["eq_guerreiro_3_arma"] + full, {"arma": "eq_guerreiro_1_arma"})
	State.wear_best()
	check("mochila cheia troca", State.equipped.arma == "eq_guerreiro_3_arma" and State.count_item("eq_guerreiro_1_arma") == 1)
	# kit completo contra peça solta um nível acima
	var kit := {}
	for s in Db.GEAR_SLOTS: kit[s] = "eq_guerreiro_2_" + s
	bag(["eq_guerreiro_3_bota"], kit)
	var s0 := State._score(State.equipped)
	State.wear_best()
	check("nunca piora (kit %d)" % State.full_kit, State._score(State.equipped) >= s0 and State.full_kit == 2)
	bag(["eq_guerreiro_3_arma", "eq_guerreiro_3_bota", "eq_guerreiro_3_elmo", "eq_guerreiro_3_shorts", "eq_guerreiro_3_peitoral"], kit)
	State.wear_best()
	check("troca o kit inteiro", State.full_kit == 3 and Db.GEAR_SLOTS.all(func(s): return State.count_item("eq_guerreiro_2_" + s) == 1))
	m._game.open("equipamento")
	await shot("equipamento")
	m._game.close()
func quest() -> void:
	var g: Game = m._game
	var c := g.hud._quest
	for x in [["g1_caca_12", 3], ["g5_limpeza_7", 0], ["g1_jornada_4", 0], ["g2_ouro_9", 5], ["g5_chefe_3", 0], ["g1_coleta_7", 0]]:
		State.data.quests.active = {x[0]: x[1]}
		var r := Guide.current(w)
		print("ok guia %s: aqui %s lado %d %s" % [x[0], r.here, r.dir, r.zone])
		if x[0][1] != "1" and not x[0].contains("ouro"): check("vai para a direita", r.dir == 1 and r.zone != "")
	State.data.quests.active = {"g1_caca_12": 3, "g5_limpeza_7": 0}
	await wait(20)
	await shot("missao")
	check("mostra a daqui ou a mais perto", c.visible and c.g.q.id == "g1_caca_12")
	State.data.quests.active = {"g5_limpeza_7": 0}
	await wait(20)
	await shot("longe")
	await touch(c.get_global_rect().get_center())
	await wait(6)
	check("toque abre as missoes", g._modal is QuestPanel)
	g.close()
	await wait(4)
	var q := Db.quest("g1_caca_12")
	State.data.quests.active = {q.id: q.goal}
	State.touch()
	await wait(20)
	await shot("pronta")
	var gold: int = State.data.gold
	await touch(c.get_global_rect().get_center())
	await touch(c.get_global_rect().get_center())
	await wait(8)
	check("toque recebe uma vez", State.data.gold == gold + int(q.reward.gold) and State.data.quests.active.is_empty())
	check("sem missao o cartao some", not c.visible)
	g.close()
