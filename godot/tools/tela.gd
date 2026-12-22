extends Node
## Passa pelas telas como um jogador (toques simulados) e salva capturas. Uso: res://tools/tela.tscn -- prefixo parte
var m: Node
var out := ""
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0]
	Settings.lang = a[2] if a.size() > 2 else "pt"
	Db.load_lang()
	Settings.token = ""
	Settings.server = ""
	Api.local = true
	m = load("res://main.tscn").instantiate()
	add_child(m)
	await call(a[1])
	print("fim ", a[1])
	get_tree().quit()
func wait(n: int) -> void:
	for i in n: await get_tree().process_frame
func shot(n: String) -> void:
	await wait(14)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s_%s.png" % [out, n])
## Procura um botão pelo texto e toca nele de verdade (evento de toque na posição).
func find(text: String, n: Node = null) -> Button:
	if n == null:
		# a pergunta aberta fica por cima de tudo
		if m._ask.get_child_count(): return find(text, m._ask)
		n = get_tree().root
	var c := n.get_children()
	c.reverse()
	for k in c:
		if k.is_queued_for_deletion(): continue
		var r := find(text, k)
		if r: return r
	if n is Button and n.is_visible_in_tree() and (n.text == text or n.tooltip_text == text): return n
	return null
func touch(p: Vector2, frames := 3, i := 0) -> void:
	press(p, true, i)
	await wait(frames)
	press(p, false, i)
	await wait(3)
func press(p: Vector2, on: bool, i := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = get_viewport().get_screen_transform() * p
	e.pressed = on
	Input.parse_input_event(e)
func tap(text: String) -> void:
	var b := find(text)
	if b == null:
		print("ERRO: botao ausente: ", text)
		return
	await touch(b.get_global_transform_with_canvas().origin + b.size / 2)
	await wait(4)
func reset() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://personagens.json"))
func menus() -> void:
	reset()
	await shot("titulo")
	await tap("Jogar online")
	await tap("Criar conta")
	await shot("online")
	await tap("Jogar offline (salva no aparelho)")
	await tap("+ Criar personagem")
	await tap("Mago")
	await shot("criar")
	for f in m._screen.find_children("*", "LineEdit", true, false): f.text = "Elmo"; f.text_changed.emit("Elmo")
	await tap("Criar herói")
	await wait(10)
	await shot("escolher")
	await tap("Jogar")
	await wait(50)
	await shot("jogo")
func start(cls := "guerreiro", lv := 30, zone := "fase_1_1", col := 8.0) -> void:
	State.data = State.fresh(cls)
	State.data.progress[cls].level = lv
	State.data.gold = 125430
	State.data.zone = zone
	State.data.met = ["bento", "aurelia", "joaquim", "iara", "zefa"]
	State.character = {"id": "", "name": "Elmo", "helmet": cls, "appearance": State.default_look()}
	for x in [["pocao_vida", 14], ["pocao_mana", 7], ["gel_gosma", 9], ["eq_guerreiro_1_arma", 1], ["eq_guerreiro_2_elmo", 1], ["eq_guerreiro_3_peitoral", 1], ["eq_mago_4_arma", 1], ["eq_guerreiro_9_bota", 1]]: State.add_item(x[0], x[1])
	State.data.kills = {"gosma_1": 42, "besouro_1": 7}
	State.data.quests.offers = [Db.roll_quest(1, 1, ["jornada"]).id, Db.roll_quest(5, 1, []).id]
	State.data.quests.active = {Db.quest("g1_caca_12").id: 3, Db.quest("g1_coleta_7").id: 0}
	State.set_quick(0, "pocao_vida")
	State.full_restore()
	m._play()
	await wait(40)
func paineis() -> void:
	await start()
	await shot("hud")
	var g: Game = m._game
	for x in ["atributos", "poderes", "equipamento", "inventario"]:
		g.open(x)
		await shot(x)
	await tap(Db.t("Bestiário"))
	await shot("bestiario")
	await tap("✕")
	print("ok" if not g.busy() and not g.world.ui_open else "ERROR: janela nao fechou")
	g.open("missoes")
	await shot("missoes")
	g.open("opcoes")
	await shot("opcoes")
	await tap(Db.t("Sons e ambiente"))
	await shot("sons")
	await tap(Db.t("Ajuda"))
	await shot("ajuda")
	await tap("✕")
func vila() -> void:
	await start()
	var g: Game = m._game
	State.data.met = []
	for n in ["bento", "aurelia", "joaquim"]:
		g._panel("npc", n)
		await wait(20)
		if n == "bento": await shot("dialogo")
		await tap("Pular")
		await wait(6)
		await shot(n)
		if n == "bento":
			await tap("Vender")
			await shot("vender")
			await tap(Db.t("Vender por {n}", {"n": Db.num(9 * int(Db.items.gel_gosma.sell))}))
			print("ok gel ", State.count_item("gel_gosma"), " ouro ", State.data.gold)
		g.close()
## Anda, pula e bate com três dedos ao mesmo tempo e depois troca de zona.
func toque() -> void:
	await start("guerreiro", 12, "fase_1_2")
	var g: Game = m._game
	var x0 := g.world.player.position.x
	var t: TouchPad = g.hud.touch
	press(Vector2(150, 400), true, 0)
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = get_viewport().get_screen_transform() * Vector2(215, 400)
	Input.parse_input_event(e)
	press(t._btns[0].position, true, 1)
	await wait(20)
	var y0 := g.world.player.position.y
	press(t._btns[1].position, true, 2)
	await wait(12)
	await shot("tres")
	print("ok andou %.0f pulou %.0f ataque %s" % [g.world.player.position.x - x0, y0 - g.world.player.position.y, g.world.input.attack])
	press(t._btns[1].position, false, 2)
	await touch(t._btns[3].position, 3, 2)
	await touch(t._btns[2].position, 3, 2)
	await shot("poder")
	press(t._btns[0].position, false, 1)
	press(Vector2(215, 400), false, 0)
	await wait(4)
	print("ok solto ", g.world.input)
	g._offer(Db.quest("g1_caca_12"))
	g.world.celebrate()
	await shot("aviso")
	g.travel("fase_2_1", {"col": 6})
	await wait(60)
	print("ok zona ", g.world.zone.id, " jogador ", g.world.player.position)
	await shot("zona")
