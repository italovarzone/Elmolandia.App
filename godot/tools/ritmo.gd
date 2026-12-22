extends Node
## Mede o ritmo: herói andando, batendo e usando poderes numa zona cheia. Uso: -- zona classe [quadros]
var g: Game
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Engine.max_fps = 0
	OS.low_processor_usage_mode_sleep_usec = 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Settings.quality = "alto"
	Settings.auto_quality = false
	OS.set_environment("ELMO_SERVIDOR", "http://127.0.0.1:9")
	State.data = State.fresh(a[1])
	State.data.progress[a[1]].level = 60
	for p in Db.powers: State.data.powers[p] = 12
	State.data.zone = a[0]
	State.character = {"id": "", "name": "Elmo", "helmet": a[1], "appearance": State.random_look()}
	State.full_restore()
	g = Game.new()
	add_child(g)
	for i in 30: await get_tree().process_frame
	var n := int(a[2]) if a.size() > 2 else 150
	var w := g.world
	var proc := 0.0
	var fis := 0.0
	var t0 := Time.get_ticks_usec()
	for i in n:
		w.input.right = i % 60 < 40
		w.input.left = not w.input.right
		w.input.attack = i % 30 < 20
		if i % 60 == 0 or i % 60 == 5: w.taps["run"] = true
		if i % 45 == 5: w.taps[["K", "R", "F"][i / 45 % 3]] = true
		State.hp = State.max_hp
		State.mp = maxf(State.mp, 50)
		await get_tree().process_frame
		proc += Performance.get_monitor(Performance.TIME_PROCESS)
		fis += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / n
	print("%s: quadro %.1f ms · fps %.0f · desenhos %d · nos %d" % [a[0], ms, 1000 / ms, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
	if a.size() > 3: await partes()
	get_tree().quit()
func calls() -> int:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
## Quantos desenhos cada parte custa: esconde uma de cada vez.
func partes() -> void:
	get_tree().paused = true
	var all := await calls()
	var list := {"hud": g.hud, "botoes": g.hud.touch, "cartao": g.hud._card, "menu": g.hud._menu, "fundo": g.world._bg, "fx": g.world.fx, "clima": g.world._amb, "jogador": g.world.player, "luz": g.world._lamp}
	for k in list:
		if list[k] == null: continue
		list[k].visible = false
		print("  %s: %d" % [k, all - await calls()])
		list[k].visible = true
	var kinds := {}
	for c in g.world.get_children() + g.world.fx.get_children():
		if not c is CanvasItem or not c.visible: continue
		c.visible = false
		var n := all - await calls()
		c.visible = true
		var k: String = c.get_script().get_global_name() if c.get_script() else c.get_class()
		var v: Array = kinds.get(k, [0, 0])
		kinds[k] = [v[0] + 1, v[1] + n]
	print("  por tipo [nos, desenhos] ", kinds)
