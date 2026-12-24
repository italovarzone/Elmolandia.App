extends "res://tools/online.gd"
## O começo de quem nunca jogou, só com toques: conta, classe, visual, tutorial inteiro e chegada. Uso: -- prefixo classe idioma servidor sufixo [pular]
var g: Game
func check_(what: String, ok: bool) -> void:
	print("ok " if ok else "ERRO: ", what)
func on() -> Array:
	return g.hud.touch._btns.filter(func(b): return b.visible and b.id != "interact").map(func(b): return b.id)
func pad(id: String, frames := 6) -> void:
	await touch(g.hud.touch.spot(id), frames, 2)
var _held := false
func walk(on_: bool) -> void:
	if on_ == _held: return
	_held = on_
	press(Vector2(120, 440), on_, 0)
	if on_:
		var e := InputEventScreenDrag.new()
		e.index = 0
		e.position = get_viewport().get_screen_transform() * Vector2(185, 440)
		Input.parse_input_event(e)
func col() -> float: return g.world.player.px / 32
## Anda para a direita até a coluna, pulando degraus e o buraco como uma pessoa faria.
func go_to(c: float) -> void:
	var end := Time.get_ticks_msec() + 30000
	var last := -1.0
	while col() < c and Time.get_ticks_msec() < end:
		walk(true)
		await wait(3)
		if g.world.player.b.down and (absf(col() - last) < 0.02 or (col() > 34.0 and col() < 35)): await pad("jump", 14)
		last = col()
	walk(false)
	await wait(6)
func run(_f: bool) -> void:
	Coach.enabled = true
	Settings.auto_seen = false
	var cls := OS.get_cmdline_user_args()[1]
	me = "Novo" + OS.get_cmdline_user_args()[4]
	await wait(20)
	check_("abre em criar conta", m._screen._new)
	await shot("conta")
	var f := fields(m._screen)
	type(f[0], "ab")
	type(f[1], "123")
	var submit := func():
		var bs: Array = m._screen.find_children("*", "Button", true, false).filter(func(b): return b.text == Db.t("Criar conta"))
		await touch(bs[-1].get_global_transform_with_canvas().origin + bs[-1].size / 2)
	await submit.call()
	check_("regra explicada antes do servidor", m._screen._err.text.begins_with(Db.t("Usuário")))
	await shot("conta_erro")
	for i in 3: type(f[i], [me, "senha123", "senha123"][i])
	await tap("Mostrar senha")
	check_("mostra a senha", not f[1].secret and not f[2].secret)
	await shot("conta_ok")
	await submit.call()
	await until("conta", func(): return m._screen is SelectScreen and m._screen._list != null)
	await tap("+ Criar personagem")
	await wait(30)
	await shot("classe")
	await tap({"guerreiro": "Guerreiro", "arqueiro": "Arqueiro", "mago": "Mago"}[cls])
	await shot("classe2")
	await tap("Continuar")
	await shot("visual")
	check_("passo 2 cabe na tela", m._screen._body.get_global_rect().end.y <= get_viewport().get_visible_rect().size.y)
	await tap("Roupa")
	await shot("visual2")
	await tap("Voltar")
	check_("voltar vai para a classe", m._screen is CreateScreen and m._screen._step == 0 and m._screen._helmet == cls)
	await tap("Continuar")
	await tap("Criar e jogar")
	await until("nome vazio explica", func(): return m._screen is CreateScreen and not m._screen._busy)
	type(fields(m._screen)[0], me)
	await tap("Criar e jogar")
	await until("entra direto no jogo", func(): return m._load == null and m._game and is_instance_valid(m._game.world) and Net.online, 20)
	g = m._game
	await wait(20)
	check_("classe certa", State.data.current == cls)
	check_("sem botoes de acao no inicio", on().is_empty())
	check_("topo so com opcoes", g.hud._menu.get_children().filter(func(b): return b.visible).size() == 1)
	check_("sem avisos", g.hud._toasts.get_child_count() == 0)
	await shot("t1")
	if OS.get_cmdline_user_args().size() > 5:
		await tap("Pular tutorial")
		await shot("pular")
		await tap("Pular")
		await until("pula para o acampamento", func(): return g.world and g.world.zone.id == "fase_1_1" and not g._going)
		await wait(20)
		check_("tudo volta", on().size() == 8 and not g.hud.learning)
		return
	var c := g.hud.coach
	await go_to(8.5)
	await until("aprendeu a andar", func(): return c.step == 1 and c._cheer <= 0)
	await wait(30)
	check_("botao de pular apareceu", on() == ["jump"])
	await shot("t2")
	await pad("jump")
	await until("aprendeu a pular", func(): return c.step == 2)
	await go_to(27)
	await shot("t3")
	await go_to(40)
	await until("passou o buraco", func(): return c.step == 3)
	await go_to(50)
	check_("esquiva ainda escondida", not "dash" in on())
	await shot("t_livre")
	await go_to(65)
	await wait(25)
	await shot("t4")
	await pad("dash")
	await until("aprendeu a esquiva", func(): return c.step == 4)
	await go_to(80)
	await wait(25)
	check_("arma apareceu", "attack" in on())
	check_("sem ataque automatico", g.world.manual)
	await shot("t5")
	var hits := 0
	while c.step == 4 and c._cheer <= 0 and hits < 80:
		var e := c._foe()
		if e and e.px - g.world.player.px > (56 if cls == "guerreiro" else 260): walk(true)
		elif e and e.px < g.world.player.px - 20: walk(false)
		else: walk(false)
		await pad("attack", 3)
		await wait(6)
		if hits == 3: await shot("t5b")
		hits += 1
	walk(false)
	await until("venceu a gosma", func(): return c.step > 4)
	check_("vida nao acaba na luta", State.hp > State.max_hp * 0.3)
	# machucado de propósito: a lição do frasco
	c.step = 5
	c._shown = -2
	State.hp = State.max_hp * 0.4
	c._potions = State.count_item("pocao_vida")
	State.changed.emit()
	await wait(25)
	await shot("t6")
	await pad("q0")
	await until("aprendeu o frasco", func(): return c.step == 6, 6)
	await go_to(112.6)
	await until("portal ao alcance", func(): return g.hud.touch.hinting(), 6)
	await wait(20)
	await shot("t7")
	await pad("interact")
	await until("chegou ao acampamento", func(): return is_instance_valid(g.world) and g.world.zone.id == "fase_1_1" and not g._going)
	await wait(40)
	check_("todos os botoes", on().size() == 8 and g.hud._btns.mapa.visible)
	check_("um aviso so", g.hud._toasts.get_child_count() == 1)
	await shot("fim")
	await tap("Entendi")
	await until("premio vem depois", func(): return is_instance_valid(g._gift_toast) or not g.daily.on)
	await shot("premio")
