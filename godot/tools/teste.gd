extends SceneTree
## Paridade com a versão web: as mesmas contas com os mesmos números. godot --headless -s tools/teste.gd
var bad := 0
func check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		if bad < 20: print("DIFERENTE: ", what)
func same(a, b) -> bool:
	if a is Dictionary and b is Dictionary:
		for k in b:
			if b[k] == null: continue
			if not a.has(k) or not same(a[k], b[k]): return false
		return true
	if a is Array and b is Array:
		if a.size() != b.size(): return false
		for i in a.size():
			if not same(a[i], b[i]): return false
		return true
	if (a is float or a is int) and (b is float or b is int): return absf(a - b) < 1e-6 * maxf(1, absf(b))
	return a == b
func _initialize() -> void:
	await process_frame
	var db = root.get_node("Db")
	root.get_node("Settings").lang = "pt"
	db.load_lang()
	var g = JSON.parse_string(FileAccess.get_file_as_string("res://../test/golden.json"))
	var r = db.Rng.new("elmos")
	var got := [r.frac(), r.frac(), r.between(0, 10), r.between(3, 7), r.frac()]
	check(same(got, g.rng), "sorteio %s %s" % [got, g.rng])
	for id in g.monsters: check(same(db.monsters[id], g.monsters[id]), "monstro " + id)
	for id in g.zones:
		var z = g.zones[id]
		check(same(db.zones[id].platforms, z.platforms) and same(db.zones[id].spawns, z.spawns) and same(db.zones[id].portals, z.portals), "zona " + id)
		check(db.names[id].name == z.name, "nome " + id)
	for id in g.powers:
		var i := 0
		for l in [1, 7, 50, 100]:
			check(same(db.power_stats(id, l), g.powers[id][i]), "poder " + id)
			i += 1
	for id in g.gear: check(same(db.gear[id].stats, g.gear[id].stats) and db.gear[id].price == g.gear[id].price, "peca " + id)
	for id in g.quests:
		var q = db.quest(id)
		var w = g.quests[id]
		check(q.title == w.title and q.text == w.text and q.goal == int(w.goal) and same(q.reward, w.reward), "missao %s %s %s" % [id, q.get("reward"), w.reward])
	print("%d missoes, %d zonas, %d monstros; %d diferencas" % [g.quests.size(), g.zones.size(), g.monsters.size(), bad])
	quit(1 if bad else 0)
