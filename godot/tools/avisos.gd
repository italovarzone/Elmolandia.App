extends "res://tools/tela.gd"
## Avisos de missão com toques de verdade, perda de conexão e o ajuste de resolução. Uso: -- prefixo provas
func check(what: String, ok: bool) -> void:
	print("ok " if ok else "ERRO: ", what)
func toasts() -> int:
	return m._game.hud._toasts.get_children().filter(func(c): return not c.is_queued_for_deletion()).size()
func provas() -> void:
	await start()
	var g: Game = m._game
	Net.online = true # sem servidor neste teste: finge a conexão
	var said := []
	State.message.connect(func(s, _c): said.append(s))
	State.data.quests = {"active": {}, "offers": [], "count": 0}
	# aceitar: vários toques seguidos contam uma vez e o aviso fecha
	var q := Db.quest("g1_caca_12")
	State.data.quests.offers = [q.id]
	g._offer(q)
	await wait(20)
	await shot("oferta")
	var b := find("Aceitar")
	var at := b.get_global_transform_with_canvas().origin + b.size / 2
	for i in 5: b.pressed.emit()
	await touch(at)
	await touch(at)
	await wait(3)
	check("aceita uma vez so", said.filter(func(s): return "aceita" in s).size() == 1 and State.data.quests.active.size() == 1)
	check("aviso fechou", toasts() == 0)
	# aceitar pela janela fecha o aviso
	var q2 := Db.quest("g1_coleta_7")
	State.data.quests.offers = [q2.id]
	g._offer(q2)
	await wait(4)
	State.accept_quest(q2)
	await wait(4)
	check("aviso some se aceita pela janela", toasts() == 0)
	# limite de missões: recusa, mantém o aviso aberto
	var keep: Dictionary = State.data.quests.active
	State.data.quests.active = {}
	for x in ["g1_caca_12", "g1_coleta_7"]: State.data.quests.active[x] = 0
	var n := 0
	while State.data.quests.active.size() < Db.MAX_ACTIVE_QUESTS and n < 300:
		n += 1
		State.data.quests.active[Db.roll_quest(5 + n % 9, 1, []).id] = 0
	var q3 := {}
	while q3.is_empty() or State.data.quests.active.has(q3.id): q3 = Db.roll_quest(1 + randi() % 4, 1, [])
	State.data.quests.offers = [q3.id]
	g._offer(q3)
	await wait(4)
	find("Aceitar").pressed.emit()
	await wait(3)
	check("recusada continua aberta", toasts() >= 1 and not State.data.quests.active.has(q3.id))
	State.drop_quest(q3)
	State.data.quests.active = {}
	State.touch()
	await wait(4)
	check("limpou", toasts() == 0)
	# recompensa: paga uma vez
	State.data.quests.active = {q.id: q.goal}
	State.touch()
	await wait(4)
	check("aviso de completa", toasts() == 1)
	var gold: int = State.data.gold
	b = find("Receber recompensa")
	for i in 4: b.pressed.emit()
	await wait(3)
	check("recompensa uma vez: +%d" % (State.data.gold - gold), State.data.gold - gold == int(q.reward.gold) and State.data.quests.count == 1 and toasts() == 0)
	for i in 6: g.hud.toast("x%d" % i, "", [["OK", "verde", Callable()]])
	check("no maximo 3 avisos", toasts() == 3)
	# largar item: recusado volta para a mochila; rápido demais nem sai
	var gel := State.count_item("gel_gosma")
	var slot: int = range(24).filter(func(i): return State.data.inventory[i] and State.data.inventory[i].id == "gel_gosma")[0]
	g.world.drop_slot(slot)
	check("largou", State.count_item("gel_gosma") == 0)
	var full := State.count_item("pocao_vida")
	g.world.drop_slot(0)
	check("segundo rapido demais nao sai", State.count_item("pocao_vida") == full)
	Net._on({"t": "error", "error": "Chão cheio aqui: pegue alguns itens antes de largar mais."})
	Net._on({"t": "error", "error": "Chão cheio aqui: pegue alguns itens antes de largar mais."})
	check("recusado volta uma vez", State.count_item("gel_gosma") == gel)
	# conexão
	Net.online = false
	g._down = Game.GRACE
	await wait(3)
	check("sem servidor o jogo para", is_instance_valid(g._lost) and g.world.process_mode == PROCESS_MODE_DISABLED)
	await shot("semconexao")
	Net.online = true
	await wait(4)
	check("voltou", not is_instance_valid(g._lost) and g.world.process_mode == PROCESS_MODE_INHERIT and not g.world.ui_open)
	# resolução automática
	var p := g.pace
	p.set_process(false)
	Settings.res_step = 1
	p.judge(50, 90, 1080)
	check("desce um degrau", Settings.res_step == 2)
	p.judge(70, 90, 1080)
	p.judge(88, 90, 1080)
	check("para quando chega", Settings.res_step == 3)
	Settings.res_step = 1
	Settings.quality = "alto"
	for i in 3: p.judge(50, 90, 1080)
	check("sem ganho, alivia efeitos (%d, %s)" % [Settings.res_step, Settings.quality], Settings.quality != "alto" and Settings.res_step == 1)
	Settings.quality = "alto"
	for i in 6: p.judge(60, 90, 1080)
	check("app preso em 60: nao reduz (%d, %s)" % [Settings.res_step, Settings.quality], Settings.quality == "alto" and Settings.res_step == 1)
