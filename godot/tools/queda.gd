extends "res://tools/online.gd"
## A rede cai e volta no meio da partida. Uso igual ao online.tscn; o servidor é o container elmos_api.
func run(_first: bool) -> void:
	await wait(5)
	await tap("Criar conta")
	var f := fields(m._screen)
	for i in 3: type(f[i], [me, "senha123", "senha123"][i])
	var bs: Array = m._screen.find_children("*", "Button", true, false).filter(func(b): return b.text == "Criar conta")
	await touch(bs[-1].get_global_transform_with_canvas().origin + bs[-1].size / 2)
	await until("lista", func(): return m._screen is SelectScreen and m._screen._list != null)
	await Api.create_character(me, "mago", State.default_look())
	m._select()
	await until("personagem", func(): return m._screen is SelectScreen and m._screen._list and m._screen._list.size() == 1)
	await tap("Jogar")
	await until("mundo", func(): return m._load == null and m._game and is_instance_valid(m._game.world) and Net.online)
	var g: Game = m._game
	OS.execute("docker", ["pause", "elmos_api"])
	State.add_gold(777)
	var gold: int = State.data.gold
	await until("percebeu a queda e parou", func(): return is_instance_valid(g._lost) and g.world.process_mode == PROCESS_MODE_DISABLED, 28)
	OS.execute("docker", ["unpause", "elmos_api"])
	await until("voltou sozinho", func(): return Net.online and not is_instance_valid(g._lost), 15)
	await until("save chegou depois da queda", func(): return State.online and not State._dirty and State._save_at < 0 and not State._pushing, 15)
	var r := await Api.get_character(State.character.id)
	print("ok ouro no servidor" if int(r.data.save.gold) == gold else "ERRO: ouro no servidor %s" % r)
	print("ok sem copia no aparelho" if not FileAccess.file_exists(State._local_path(State.character.id)) else "ERRO: sobrou copia")
