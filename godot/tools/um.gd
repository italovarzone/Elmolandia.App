extends "res://tools/online.gd"
## Um aparelho por vez: o app joga e um segundo aparelho entra na mesma conta. Uso igual ao online.tscn (papel a).
func other_phone(method: int, path: String, body: Variant = null, tk := "") -> Dictionary:
	var h := HTTPRequest.new()
	add_child(h)
	var heads := ["Content-Type: application/json", "X-Client-Version: " + Api.VERSION, "X-Device: outro-aparelho"]
	if tk != "": heads.append("Authorization: Bearer " + tk)
	h.request(Api.base() + "/api" + path, heads, method, JSON.stringify(body) if body != null else "")
	var r: Array = await h.request_completed
	h.queue_free()
	var x = JSON.parse_string(r[3].get_string_from_utf8()) if r[3].size() else null
	return x if x is Dictionary else {"status": r[1]}
func signin() -> void:
	await wait(25)
	var f := fields(m._screen)
	type(f[0], me)
	type(f[1], "senha123")
	var bs: Array = m._screen.find_children("*", "Button", true, false).filter(func(b): return b.text == Db.t("Entrar"))
	await touch(bs[-1].get_global_transform_with_canvas().origin + bs[-1].size / 2)
	await until("entrou na conta", func(): return is_instance_valid(m._screen) and m._screen is SelectScreen and m._screen._list != null)
func play(id: String) -> void:
	m._play({"id": id, "name": me, "helmet": "guerreiro", "appearance": State.default_look(), "level": 1, "current": "guerreiro", "zone": "fase_1_1", "owned": ["guerreiro"]}, "guerreiro")
	await until("no jogo e conectado", func(): return is_instance_valid(m._game) and Net.online and m._load == null, 20)
func run(_first: bool) -> void:
	await wait(5)
	var r := await Api.sign(true, me, "senha123")
	var c := await Api.create_character(me.left(14), "guerreiro", State.default_look())
	var id := str(c.data.id)
	Settings.user = me
	m._title()
	await wait(20)
	await signin()
	await play(id)
	State.data.gold = 111
	State.save()
	await State.flush()
	# o outro aparelho entra
	var login := {"username": me, "password": "senha123"}
	var b := await other_phone(Api.POST, "/auth/login", login)
	await until("este aparelho caiu", func(): return is_instance_valid(m._game._lost) and Api.token == "", 4)
	await wait(10)
	await shot("caiu")
	var g := await other_phone(Api.GET, "/characters/" + id, null, b.token)
	await until("o outro vê o progresso", func(): return int(g.save.gold) == 111 and g.ownCopy == false, 1)
	g.save.gold = 222
	g.save.updatedAt = int(Time.get_unix_time_from_system() * 1000) + 5
	await other_phone(Api.PUT, "/characters/%s/save" % id, g.save, b.token)
	# daqui nada mais é gravado
	State.data.gold = 7
	m._game.leave()
	await until("voltou ao login", func(): return m._screen is TitleScreen and m._game == null)
	await until("sem cópia velha no aparelho", func(): return not FileAccess.file_exists(State._local_path(id)), 1)
	await until("login guardado foi apagado", func(): return Settings.token == "", 1)
	# uma cópia velha de relógio adiantado, como as versões antigas deixavam
	var bad: Dictionary = State.data.duplicate(true)
	bad.updatedAt = int(Time.get_unix_time_from_system() * 1000) + 9000000
	var f := FileAccess.open(State._local_path(id), FileAccess.WRITE)
	f.store_string(JSON.stringify(bad))
	f.close()
	await signin()
	await play(id)
	await until("vale o progresso do outro", func(): return State.data.gold == 222, 1)
	State.data.gold = 333
	State.save()
	await State.flush()
	var n := await Api.get_character(id)
	await until("volta a salvar", func(): return n.ok and int(n.data.save.gold) == 333, 1)
	# sem rede: a cópia daqui continua valendo no mesmo aparelho
	bad.gold = 444
	f = FileAccess.open(State._local_path(id), FileAccess.WRITE)
	f.store_string(JSON.stringify(bad))
	f.close()
	await State.load_character(id)
	await until("cópia do próprio aparelho vale", func(): return State.data.gold == 444, 1)
	m._game.leave()
	await until("lista de personagens", func(): return is_instance_valid(m._screen) and m._screen is SelectScreen and m._screen._list != null)
	# derrubado fora da partida: volta ao login explicando
	await other_phone(Api.POST, "/auth/login", login)
	Api.list_characters()
	await until("fora da partida: login com aviso", func(): return m._screen is TitleScreen and m._screen._err.text != "")
	await wait(10)
	await shot("aviso")
