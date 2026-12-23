extends "res://tools/tela.gd"
## Dois jogadores de verdade no servidor. Uso: -- prefixo papel(a|b) idioma servidor sufixo
var me := ""
var other := ""
var chats := []
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0]
	me = "Ana" + a[4] if a[1] == "a" else "Beto" + a[4]
	other = "Beto" + a[4] if a[1] == "a" else "Ana" + a[4]
	Settings.lang = a[2]
	Settings.token = ""
	OS.set_environment("ELMO_SERVIDOR", a[3])
	Db.load_lang()
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await run(a[1] == "a")
	print("fim ", me)
	get_tree().quit()
func until(what: String, fn: Callable, secs := 12.0) -> bool:
	var end := Time.get_ticks_msec() + secs * 1000
	var flag := OS.get_cmdline_user_args()[0].get_base_dir() + "/falha" + OS.get_cmdline_user_args()[4]
	while Time.get_ticks_msec() < end and not FileAccess.file_exists(flag):
		if fn.call():
			print("ok ", what)
			return true
		await get_tree().process_frame
	print("ERRO: ", what)
	FileAccess.open(flag, FileAccess.WRITE).close()
	await shot("erro")
	get_tree().quit()
	await get_tree().create_timer(5).timeout
	return false
func fields(root: Node) -> Array:
	return root.find_children("*", "LineEdit", true, false).filter(func(f): return f.is_visible_in_tree())
func type(f: LineEdit, s: String) -> void:
	f.text = s
	f.text_changed.emit(s)
func run(first: bool) -> void:
	await wait(5)
	await tap("Criar conta")
	var f := fields(m._screen)
	for i in 3: type(f[i], [me, "senha123", "senha123"][i])
	var bs: Array = m._screen.find_children("*", "Button", true, false).filter(func(b): return b.text == "Criar conta")
	await touch(bs[-1].get_global_transform_with_canvas().origin + bs[-1].size / 2)
	await until("conta e lista", func(): return m._screen is SelectScreen and m._screen._list != null)
	await tap("+ Criar personagem")
	await tap("Guerreiro" if first else "Arqueiro")
	type(fields(m._screen)[0], me)
	await tap("Criar herói")
	await until("personagem", func(): return m._screen is SelectScreen and m._screen._list and m._screen._list.size() == 1)
	await tap("Jogar")
	await until("mundo", func(): return m._load == null and m._game and is_instance_valid(m._game.world) and Net.online)
	var g: Game = m._game
	Net.chatted.connect(func(_i, n, s): chats.append(n + ":" + s))
	State.data.met = ["bento", "aurelia", "joaquim", "iara", "zefa"]
	State.data.gold = 900
	State.add_item("gel_gosma", 10)
	await State.flush()
	g.travel("fase_1_1", {"col": 12.0 if first else 15.0})
	await until("se veem", func(): return is_instance_valid(g.world) and g.world.zone.id == "fase_1_1" and g.world.remotes.values().any(func(r): return r.nick == other), 20)
	await wait(20)
	Net.send({"t": "chat", "text": "oi de " + me})
	await until("chat", func(): return chats.any(func(c): return c == other + ":oi de " + other))
	if first:
		await shot("online_mundo")
		g._panel("perfil", other)
		await until("perfil", func(): return g._modal is ProfilePanel and g._modal._p.size() > 0)
		await shot("online_perfil")
		await tap("Adicionar amigo")
		await wait(30)
		g.close()
	else:
		await until("pedido de amizade", func(): return find("Ver") != null, 15)
		await tap("Ver")
		await until("lista de amigos", func(): return find("Aceitar") != null)
		await shot("online_amigos")
		await tap("Aceitar")
		await wait(30)
		g.close()
	if first:
		await until("amizade aceita", func(): return g.hud._toasts.get_children().any(func(c): return c.find_children("*", "Label", true, false).any(func(l): return "amigos!" in l.text)), 15)
		g._ask_trade(other)
	else:
		await until("convite de troca", func(): return find("Recusar") != null, 20)
		await tap("Aceitar")
	await until("troca aberta", func(): return g._trade != null, 15)
	var gold0: int = State.data.gold
	if first: g._trade._put("gel_gosma", 4)
	else:
		g._trade._gold = 100
		g._trade._changed_offer()
	await until("oferta do outro", func(): return g._trade and (g._trade._view.theirs.gold == 100 if first else g._trade._view.theirs.items.size() == 1))
	await wait(30)
	if first: await shot("online_troca")
	await tap("Confirmar troca")
	await until("troca feita", func(): return g._trade == null and State.data.gold == gold0 + (100 if first else -100) and State.count_item("gel_gosma") == (6 if first else 14), 15)
	# banca
	if first:
		await State.flush()
		g._npc("zefa")
		await wait(20)
		g._modal._act(Api.POST, "", {"item": "gel_gosma", "qty": 3, "price": 7}, "anunciado")
		await until("anuncio", func(): return g._modal._mine.size() == 1)
		var before: int = State.data.gold
		await until("vendeu", func(): return State.data.gold == before + 14, 20)
		g._modal.tab = "minhas"
		g._modal.refresh()
		await shot("online_banca")
		g.close()
	else:
		var q := {"n": 0}
		g._npc("zefa")
		await until("ve anuncio", func():
			q.n += 1
			if q.n % 60 == 0: g._modal.load_all()
			return g._modal._all.any(func(x): return x.seller == other), 20)
		await shot("online_comprar")
		var b := find("● 7 cada")
		type(g._modal.find_children("*", "LineEdit", true, false).filter(func(x): return x.placeholder_text == "")[0], "2")
		if b: await touch(b.get_global_transform_with_canvas().origin + b.size / 2)
		await wait(10)
		await tap("Comprar")
		await until("comprou", func(): return State.count_item("gel_gosma") == 16)
		g.close()
	# item no chão: Beto larga, Ana pega
	if not first:
		await wait(20)
		var slot := 0
		for i in 24: if State.data.inventory[i] and State.data.inventory[i].id == "gel_gosma": slot = i
		g.world.drop_slot(slot)
		await until("largou", func(): return State.count_item("gel_gosma") == 0)
		await wait(400)
	else:
		await until("item no chao", func(): return Net.ground.size() > 0, 20)
		if Net.ground.size():
			var it: Dictionary = Net.ground.values()[0]
			g.world.player.put(Vector2(it.x, 480))
			await until("pegou", func(): return State.count_item("gel_gosma") == 19)
	var gold: int = State.data.gold
	g.open("opcoes")
	await wait(10)
	await tap("Sair e voltar ao login")
	await until("saiu", func(): return m._game == null and m._screen is SelectScreen and m._screen._list)
	await tap("Jogar")
	await until("save voltou do servidor", func(): return m._load == null and m._game and is_instance_valid(m._game.world) and State.data.gold == gold and State.data.zone == "fase_1_1")
