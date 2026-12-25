extends Node
## Fotografa os monstros em ação. Uso: godot --path . res://tools/bichos.tscn -- pasta zona:x zona:chefe zona:carrega ...
var w: World
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	State.data = State.fresh("guerreiro")
	State.data.progress.guerreiro.level = 90
	State.character = {"id": "", "name": "Elmo", "helmet": "guerreiro", "appearance": State.default_look()}
	State.full_restore()
	for arg in a.slice(1):
		var z: String = arg.get_slice(":", 0)
		var at: String = arg.get_slice(":", 1)
		if at == "carrega":
			var l := LoadingScreen.new({"zone": z, "appearance": State.default_look()}, "guerreiro")
			add_child(l)
			for f in 50: await get_tree().process_frame
			await _shot("%s/%s_carrega.png" % [a[0], z])
			l.queue_free()
			continue
		var boss := at == "chefe"
		var c := 5.0
		for s in Db.zones[z].spawns:
			if boss and Db.monsters[s.monster].boss: c = s.x - 5
		if not boss: c = Db.zones[z].spawns[int(at)].x - 3
		w = World.new()
		add_child(w)
		w.setup(z, {"col": c})
		var acts := {}
		for i in 8:
			for f in 16 if boss else 12:
				await get_tree().physics_frame
				State.hp = State.max_hp
				w.input.attack = i == 6
				for e in w.enemies: if e.alive and absf(e.px - w.player.px) < 700: acts[e.def.id + " " + e.act] = true
			if i % (1 if boss else 2) == 0 or i == 7: await _shot("%s/%s_%d.png" % [a[0], z, i])
		var e: Enemy = w._target(500, 300)
		if e:
			e.kill()
			for f in 14: await get_tree().physics_frame
			await _shot("%s/%s_morte.png" % [a[0], z])
		print(z, " ", acts.keys(), " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		w.queue_free()
		await get_tree().process_frame
	print("fim")
	get_tree().quit()
func _shot(p: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(p)
