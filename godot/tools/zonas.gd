extends Node
## Abre as zonas uma a uma com um herói que anda, pula, bate e usa poderes sozinho; acusa erro de script e tempo de física. Uso: -- parte de total
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Engine.max_fps = 0
	var ids := Db.zones.keys()
	var worst := 0.0
	var n := 0
	for i in range(int(a[0]), ids.size(), int(a[1])):
		var cls: String = Db.HELMET_ORDER[n % 3]
		State.data = State.fresh(cls)
		State.data.progress[cls].level = 60 if i < 128 else 60 + (i - 128) * 5
		for p in Db.powers: State.data.powers[p] = 12
		State.character = {"id": "", "name": "Elmo", "helmet": cls, "appearance": State.random_look()}
		State.full_restore()
		var w := World.new()
		add_child(w)
		w.setup(ids[i], {})
		w.travel.connect(func(_z, _o): pass)
		var t0 := Time.get_ticks_usec()
		for f in 150:
			w.input.right = true
			w.input.attack = true
			w.input.jump = f % 40 < 12
			if f % 30 == 5: w.taps[["K", "R", "F"][f / 30 % 3]] = true
			if f % 50 == 0: w.taps["dash"] = true
			w._physics_process(1 / 60.0)
			w._process(1 / 60.0)
			State.hp = State.max_hp
		var ms := (Time.get_ticks_usec() - t0) / 150000.0
		if ms > worst: worst = ms
		if ms > 4: print("lenta ", ids[i], " %.2f ms" % ms)
		w.queue_free()
		await get_tree().process_frame
		n += 1
	print("fim ", n, " zonas; pior %.2f ms por passo" % worst)
	get_tree().quit()
