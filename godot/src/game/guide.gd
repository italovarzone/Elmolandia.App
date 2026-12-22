class_name Guide
## Escolhe a missão que aparece na tela do jogo e diz para que lado ir.

static var _order := [] ## zonas na ordem do caminho
static var _homes := {} ## missão -> posições no caminho onde ela avança

static func _path() -> Array:
	if _order.is_empty():
		for p in range(1, Db.PHASES + 1): for a in range(1, Db.AREAS + 1): _order.append(Db.area_id(p, a))
	return _order

static func _wants(q: Dictionary, monster: String) -> bool:
	match q.kind:
		"coleta": return monster == q.source
		"ouro": return true
		"jornada": return false
	return Db.quest_counts(q, monster)

static func _places(q: Dictionary) -> Array:
	if _homes.has(q.id): return _homes[q.id]
	var l := []
	var path := _path()
	if q.kind == "jornada": l = [path.find(Db.area_id(q.phase, Db.AREAS))]
	else:
		for i in range((q.phase - 1) * Db.AREAS, q.phase * Db.AREAS):
			if Db.zones[path[i]].spawns.any(func(s): return _wants(q, s.monster)): l.append(i)
	_homes[q.id] = l
	return l

## {q, n, ready, here, dir, zone}: dir -1 esquerda, 1 direita, 0 já chegou ou não se aplica.
static func current(w: World) -> Dictionary:
	var best := {}
	var top := -INF
	var at := _path().find(w.zone.id)
	for id in State.data.quests.active:
		var q := Db.quest(id)
		var n := State.quest_progress(q)
		var ready: bool = n >= q.goal
		var places := _places(q)
		var here := at in places
		# primeiro a pronta, depois a que dá para fazer aqui, depois a mais perto de acabar
		var v: float = (100.0 if ready else 0.0) + (10.0 if here else 0.0) + (5.0 if q.phase == w.zone.phase else 0.0) + float(n) / q.goal
		if v <= top: continue
		top = v
		best = {"q": q, "n": n, "ready": ready, "here": here, "dir": 0, "zone": ""}
		if ready or places.is_empty(): continue
		if here:
			var e := _nearest(w, q)
			if e and absf(e.px - w.player.px) > 60: best.dir = 1 if e.px > w.player.px else -1
			continue
		var to: int = places[0]
		for p in places: if at >= 0 and absi(p - at) < absi(to - at): to = p
		best.zone = _path()[to]
		if at >= 0: best.dir = 1 if to > at else -1
		elif w.zone.id == "tutorial": best.dir = 1
	return best

static func _nearest(w: World, q: Dictionary) -> Enemy:
	var best: Enemy = null
	for e in w.enemies:
		if e.alive and _wants(q, e.def.id) and (best == null or absf(e.px - w.player.px) < absf(best.px - w.player.px)): best = e
	return best
