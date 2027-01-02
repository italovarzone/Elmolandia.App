extends "res://tools/tela.gd"
## O que os monstros soltam: chances, luz do item raro e as telas. Uso: -- prefixo provas
func check(what: String, ok: bool) -> void:
	print("ok " if ok else "ERRO: ", what)
func provas() -> void:
	await start()
	var g: Game = m._game
	var bad := []
	for d in Db.monsters.values():
		var sold: Array = Db.gear.values().filter(func(x): return int(x.phase) == int(d.phase)).map(func(x): return x.id)
		var old: Array = d.drops.filter(func(x): return x.item.begins_with("eq_")).map(func(x): return Db.gear[x.item])
		if old.any(func(g): return g.phase == d.phase) or old.is_empty() != (d.phase < 5): bad.append(d.id)
		if d.drops[0].chance != (1 if d.boss else 0.6) or Db.items[d.drops[0].item].kind != "material": bad.append(d.id)
	check("nenhum monstro solta peça à venda na fase dele %s" % [bad.slice(0, 3)], bad.is_empty())
	check("chance por extenso", [0.15, 0.07, 0.015, 0.0025, 0.00021, 1.0].map(Db.chance) == ["15%", "7%", "1,5%", "0,25%", "0,021%", "100%"])
	var w: World = g.world
	var e: Enemy = w.enemies[0]
	var def: Dictionary = e.def
	var gold0: int = State.data.gold
	var n := {}
	for i in 6000:
		w._reward(e)
		for p in w._picks.duplicate():
			n[p.id] = n.get(p.id, 0) + 1
			w._drop_pick(p)
		if i % 500 == 0: await wait(1)
	var off: Array = def.drops.filter(func(x): return not x.item.begins_with("eq_") and absf(n.get(x.item, 0) / 6000.0 - x.chance) > 4.5 * sqrt(x.chance * (1 - x.chance) / 6000.0) + 1e-9)
	check("6 mil abates batem com a tabela %s" % [off], off.is_empty())
	await wait(60)
	g.close()
	var p0 := w.player.position
	w._pickup(p0 + Vector2(100, -30), "eq_guerreiro_3_arma", 1)
	w._pickup(p0 + Vector2(-100, -30), "pocao_pet", 1)
	w._pickup(p0 + Vector2(180, -30), "pocao_vida", 1)
	for p in w._picks: p.b.vel(0, -100)
	check("peca e pocao pet brilham, a comum nao", w._picks.map(func(p): return p.n.get_children().filter(func(c): return c.show_behind_parent).size()) == [2, 2, 0])
	check("raro espera um minuto", w._picks[0].dies - w.now > 55000 and w._picks[2].dies - w.now < 21000)
	var have := State.count_item("pocao_pet")
	for p in w._picks.duplicate(): w._collect(p)
	check("pega e apaga", State.count_item("pocao_pet") == have + 1 and w._picks.is_empty())
	g._show(ShopPanel.new("bento", 5), "shopOpen")
	await wait(8)
	await shot("bento")
	g.close()
	for d in Db.monsters.values(): State.data.kills[d.id] = 7
	g.open("heroi")
	await wait(8)
	g._modal.tab = "bestiario"
	g._modal._phase = 5
	g._modal.refresh()
	await wait(8)
	await shot("bestiario")
	g.close()
	m.queue_free()
	await wait(3)
	w = World.new()
	add_child(w)
	w.setup("fase_5_1", {"col": 14.0})
	await wait(20)
	for x in [[100, "eq_guerreiro_3_arma"], [-100, "pocao_pet"], [180, "pocao_vida"]]:
		w._pickup(w.player.position + Vector2(x[0], -30), x[1], 1)
		w._picks[-1].b.vel(0, -100)
	await wait(50)
	await shot("luz")
