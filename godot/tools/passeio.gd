extends Node
## Fotografa fases já com o herói num ponto. Uso: -- prefixo zona:coluna:linha ...   (linha opcional)
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	for i in range(1, a.size()):
		var q := a[i].split(":")
		var lv := clampi(int(Db.zones[q[0]].phase) * 5, 1, 100) if int(Db.zones[q[0]].phase) < 22 else 300
		State.data = State.fresh("mago")
		State.data.progress["mago"].level = lv
		State.character = {"id": "", "name": "Elmo", "helmet": "mago", "appearance": State.default_look()}
		State.full_restore()
		var w := World.new()
		add_child(w)
		w.setup(q[0], {"spot": {"x": float(q[1]) * 32, "y": float(q[2]) * 32}} if q.size() > 2 else {"col": float(q[1])})
		w.manual = true
		for f in 50:
			State.hp = State.max_hp
			await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%s.png" % [a[0], q[0]])
		print("ok ", q[0], " nos ", Performance.get_monitor(Performance.OBJECT_NODE_COUNT), " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		w.queue_free()
		await get_tree().process_frame
	get_tree().quit()
