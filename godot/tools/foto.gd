extends Node
## Abre uma zona, simula alguns comandos e salva capturas. Uso: godot --path . res://tools/foto.tscn -- zona classe nivel x saída
var w: World
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	State.data = State.fresh(a[1])
	State.data.progress[a[1]].level = int(a[2])
	State.character = {"id": "", "name": "Elmo", "helmet": a[1], "appearance": State.default_look()}
	State.character.appearance.cape = 1
	for p in Db.powers: State.data.powers[p] = 20
	if int(a[2]) > 20:
		for s in Db.GEAR_SLOTS:
			for g in Db.gear.values():
				if g.helmet == a[1] and g.slot == s and int(g.tier) == (6 if int(a[2]) <= 100 else 10 + ceili((int(a[2]) - 100) / 100.0)): State.data.equipment[a[1]][s] = g.id
	State.full_restore()
	w = World.new()
	add_child(w)
	var c := 5.0
	if a[3] == "chefe":
		for x in Db.zones[a[0]].spawns: if Db.monsters[x.monster].boss: c = x.x - 6
	else: c = float(a[3])
	w.setup(a[0], {"col": c})
	w.travel.connect(func(z, o): print("viagem ", z, o))
	var t0 := Time.get_ticks_usec()
	for i in 45: await get_tree().physics_frame
	await _shot(a[4] + "_1.png")
	w.input.attack = true
	w.input.right = true
	for i in 40: await get_tree().physics_frame
	await _shot(a[4] + "_2.png")
	w.input.right = false
	for k in ["K", "R", "F"]:
		w.taps[k] = true
		for i in 26: await get_tree().physics_frame
		await _shot(a[4] + "_" + k + ".png")
		for i in 40: await get_tree().physics_frame
	print("hp ", State.hp, "/", State.max_hp, " ouro ", State.data.gold, " xp ", State.progress, " fis ms ", Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000, " nos ", Performance.get_monitor(Performance.OBJECT_NODE_COUNT), " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	get_tree().quit()
func _shot(p: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(p)
