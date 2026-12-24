extends "res://tools/online.gd"
## Seleção, criação e carregamento com três heróis de regiões, classes e mascotes diferentes. Uso: -- prefixo a idioma servidor sufixo
func check_(what: String, ok: bool) -> void:
	print("ok " if ok else "ERRO: ", what)

func run(_first: bool) -> void:
	await wait(5)
	await shot("titulo")
	await tap("Criar conta")
	var f := fields(m._screen)
	for i in 3: type(f[i], [me, "senha123", "senha123"][i])
	var bs: Array = m._screen.find_children("*", "Button", true, false).filter(func(b): return b.text == "Criar conta")
	await touch(bs[-1].get_global_transform_with_canvas().origin + bs[-1].size / 2)
	await until("conta", func(): return m._screen is SelectScreen and m._screen._list != null)
	await shot("vazia")
	await tap("+ Criar personagem")
	await tap("Guerreiro")
	await shot("criar")
	await tap("Continuar")
	type(fields(m._screen)[0], me)
	await tap("Criar e jogar")
	await until("mundo novo", func(): return m._load == null and m._game and is_instance_valid(m._game.world) and Net.online)
	await m._game.leave()
	await until("personagem", func(): return m._screen is SelectScreen and m._screen._list and m._screen._list.size() == 1)
	await shot("um")
	var s: SelectScreen = m._screen
	var real: Dictionary = s._list[0]
	var l := []
	for x in [["guerreiro", "fase_21_3", "99999", "pedrusco", 87], ["mago", "fase_9_3", "77777", "assombrinho", 54], ["arqueiro", "fase_15_3", "55555", "uivinho", 31]]:
		var c := real.duplicate(true)
		c.merge({"current": x[0], "zone": x[1], "gear": {"guerreiro": x[2], "arqueiro": x[2], "mago": x[2]}, "pet": x[3], "petAway": false, "level": x[4], "gold": 1234567, "owned": ["guerreiro", "arqueiro", "mago"]}, true)
		if l.size(): c.id = "x%d" % l.size()
		l.append(c)
	s._list = l
	s._sel = 0
	s._render()
	await wait(40)
	await shot("tres")
	# carregamento de cada região, sem entrar no mundo
	for c in l:
		var ld := LoadingScreen.new(c, c.current)
		ld.theme = Ui.theme()
		m._load_layer.add_child(ld)
		await wait(25)
		await shot("carga_" + c.current)
		ld.queue_free()
		await wait(3)
	var at := func(i: int): return Vector2(s._x(i), 330)
	await touch(at.call(1))
	await wait(50)
	check_("toque escolhe o herói", s._sel == 1)
	check_("cenário da região dele", s._bg.th == Db.zones["fase_9_3"].theme)
	await shot("mago")
	await touch(at.call(2))
	await wait(50)
	await shot("arqueiro")
	s._wear(s._list[2], "mago")
	await wait(40)
	check_("troca de classe", s._cls(s._list[2]) == "mago" and s._spots[2].hero.helmet == "mago")
	await shot("troca")
	# herói que o servidor não conhece: volta para a seleção com o aviso
	await tap("Jogar")
	check_("carregamento aparece no toque", is_instance_valid(m._load))
	await until("erro volta para a seleção", func(): return m._load == null and m._screen is SelectScreen and m._screen._bad and m._screen._list != null)
	await shot("erro")
	s = m._screen
	s._list[0].merge({"gear": {"guerreiro": "99999"}, "pet": "pedrusco", "zone": "fase_21_3"}, true)
	await tap("Jogar")
	await wait(1)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "_viagem.png")
	var worst := 0.0
	var last := Time.get_ticks_msec()
	while m._load != null and is_inside_tree():
		await get_tree().process_frame
		worst = maxf(worst, Time.get_ticks_msec() - last)
		last = Time.get_ticks_msec()
	print("maior parada no carregamento: ", worst, " ms")
	await until("mundo", func(): return m._load == null and m._game and is_instance_valid(m._game.world) and Net.online)
	await wait(20)
	check_("tela de carregamento some", m._load_layer.get_child_count() == 0)
	await shot("mundo")
