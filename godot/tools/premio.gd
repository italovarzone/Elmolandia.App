extends "res://tools/online.gd"
## Prêmio diário, missões rápidas, baú, moedas e festa de nível num servidor de verdade.
## Uso: -- prefixo a idioma servidor sufixo [velho]   (velho = servidor que ainda não tem o prêmio diário)
func check(what: String, ok: bool) -> void:
	print("ok " if ok else "ERRO: ", what)
func run(_first: bool) -> void:
	await wait(5)
	await tap("Criar conta")
	var f := fields(m._screen)
	for i in 3: type(f[i], [me, "senha123", "senha123"][i])
	var bs: Array = m._screen.find_children("*", "Button", true, false).filter(func(b): return b.text == "Criar conta")
	await touch(bs[-1].get_global_transform_with_canvas().origin + bs[-1].size / 2)
	await until("conta e lista", func(): return m._screen is SelectScreen and m._screen._list != null)
	await tap("+ Criar personagem")
	await tap("Guerreiro")
	type(fields(m._screen)[0], me)
	await tap("Criar herói")
	await until("personagem", func(): return m._screen is SelectScreen and m._screen._list and m._screen._list.size() == 1)
	await tap("Jogar")
	await until("mundo", func(): return m._load == null and m._game and is_instance_valid(m._game.world) and Net.online)
	var g: Game = m._game
	Settings.auto_seen = true
	if OS.get_cmdline_user_args().size() > 5:
		await get_tree().create_timer(2).timeout
		check("servidor antigo: sem botao e sem aviso", not g.daily.on and not g.hud._btns.diario.visible and g._gift_toast == null)
		return
	await until("premio carregado", func(): return g.daily.on)
	await wait(5)
	check("botao com aviso", g.hud._btns.diario.visible and g.daily.ready_count() == 1 and is_instance_valid(g._gift_toast))
	await shot("aviso")
	g.open("diario")
	await wait(8)
	await shot("painel")
	var gold: int = State.data.gold
	var b := find("Abrir o baú", g._modal)
	b.pressed.emit()
	b.pressed.emit()
	await until("recebe o premio", func(): return g.daily.info.claimed)
	await get_tree().create_timer(1.35).timeout
	await shot("bau")
	check("credita uma vez (%d -> %d)" % [gold, State.data.gold], State.data.gold == gold + int(g.daily.info.gifts[0].gold))
	check("aviso some", not is_instance_valid(g._gift_toast) or g._gift_toast.is_queued_for_deletion())
	await get_tree().create_timer(2.2).timeout
	check("festa acaba e para de gastar", not g.party.is_processing())
	await shot("recebido")
	g.close()
	# missão rápida: abates
	var goal: int = g.daily.info.quick[0].goal
	for i in goal - 1: State.record_kill("gosma_1")
	State.touch()
	await wait(2)
	check("quase: %d de %d" % [g.daily.count("abates"), goal], g.daily.count("abates") == goal - 1 and not g.daily.done(0))
	var early := await g.daily.claim(0)
	check("servidor recusa antes da hora: " + early, early != "")
	await until("volta ao normal", func(): return not g.daily._busy)
	State.record_kill("gosma_1")
	State.touch()
	await wait(3)
	check("cumprida: aviso", g.daily.done(0) and g._quick.has(0) and g.daily.ready_count() == 1)
	await shot("rapida")
	gold = State.data.gold
	g._quick[0].find_children("*", "Button", true, false)[0].pressed.emit()
	await until("recebe a rapida", func(): return g.daily.info.quick[0].got)
	check("credita a rapida", State.data.gold == gold + int(g.daily.info.quick[0].gold))
	check("de novo nao", await g.daily.claim(0) != "" and State.data.gold == gold + int(g.daily.info.quick[0].gold))
	# dois aparelhos: o servidor paga uma vez só mesmo pedindo direto
	var r := await Api.request(Api.POST, "/characters/%s/daily/gift" % State.character.id, {})
	check("pedido repetido recusado (%d)" % r.status, r.status == 400)
	await State.flush()
	r = await Api.request(Api.GET, "/characters/%s/transfers" % State.character.id)
	check("nenhuma entrega sobrando", r.ok and r.data.is_empty())
	r = await Api.get_character(State.character.id)
	check("moedas gravadas no servidor", int(r.data.save.gold) == State.data.gold)
	# missão comum e nível
	await get_tree().create_timer(3).timeout
	var q := Db.quest("g5_limpeza_2")
	State.data.quests.active = {q.id: int(q.goal)}
	State.touch()
	await wait(3)
	var lv := State.level
	g._claim(q)
	await get_tree().create_timer(1.3).timeout
	await shot("missao")
	check("missao sobe de nivel e solta as duas festas", State.level > lv)
	await until("festa de nivel", func(): return g.party._now.get("kind") == "nivel", 4)
	await get_tree().create_timer(0.7).timeout
	await shot("nivel")
	g.world.coin.emit(Vector2(600, 300))
	check("moeda voa", g.party._coins.size() >= 1)
	g.open("diario")
	await wait(8)
	await shot("painel2")
	g.close()
	await get_tree().create_timer(3).timeout
	check("festa termina", not g.party.is_processing())
