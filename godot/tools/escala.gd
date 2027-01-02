extends Node
## O mago (quem pula menos) vai sozinho da entrada ao portal de cada área, com a física do jogo.
## Uso: godot --headless res://tools/escala.tscn -- parte de total
var w: World
var P: Array
func _off(q: Dictionary) -> float:
	return (1 - cos(fmod(w.clock_test, q.move.ms) / q.move.ms * TAU)) / 2 * q.move.dx if q.has("move") else 0.0
func _dx(q: Dictionary) -> float:
	return q.move.dx if q.has("move") else 0.0
func _gap(a: Dictionary, oa: float, b: Dictionary, ob: float) -> float:
	return maxf(0, maxf(a.x + oa, b.x + ob) - minf(a.x + a.w + oa, b.x + b.w + ob))
func _air(a: Dictionary, b: Dictionary) -> float:
	var v := 760.0 if a.has("spring") else 500.0
	var h: float = (a.y - b.y) * 32
	if h > (250 if a.has("spring") else 99): return -1.0
	return (v + sqrt(v * v - 2200 * h)) / 1100
func _reach(a: Dictionary, b: Dictionary) -> bool:
	var t := _air(a, b)
	if t < 0: return false
	var best := INF
	for ma in [0.0, _dx(a)]: for mb in [0.0, _dx(b)]: best = minf(best, _gap(a, ma, b, mb))
	return best * 32 <= State.move_speed * t * 0.76
func _path(from: int, to: int) -> Array:
	var prev := {from: -1}
	var q := [from]
	var i := 0
	while i < q.size() and not prev.has(to):
		for k in P.size():
			if not prev.has(k) and _reach(P[q[i]], P[k]):
				prev[k] = q[i]
				q.append(k)
		i += 1
	if not prev.has(to): return []
	var o := []
	var k := to
	while k != -1:
		o.push_front(k)
		k = prev[k]
	return o
func _solid(x: float, y: float) -> int:
	for i in P.size(): if not P[i].get("oneWay", false) and x >= P[i].x and x < P[i].x + P[i].w and is_equal_approx(P[i].y, y): return i
	return -1
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	Engine.max_fps = 0
	var bad := 0
	var n := 0
	var springs := 0
	var all := range(0, 288).filter(func(i): return i % int(a[1]) == int(a[0]))
	for i in all:
		var id := "fase_%d_%d" % [i / 6 + 1, i % 6 + 1]
		State.data = State.fresh("mago")
		State.character = {"id": "", "name": "Elmo", "helmet": "mago", "appearance": State.default_look()}
		State.full_restore()
		w = World.new()
		w.manual = true
		add_child(w)
		w.setup(id, {})
		for e in w.enemies: e.b.x = -5000
		P = w.zone.platforms
		w.clock_test = 1000.0 * i
		var E: Dictionary = w.zone.portals[-1]
		var end := _solid(E.x, E.get("y", 15))
		var cur := _solid(4, 15)
		var target := -1
		var ok := false
		var jt := -1000
		var f := 0
		while f < 9000:
			f += 1
			w.clock_test += 1000 / 60.0
			var x: float = w.player.px / 32
			var y: float = w.player.py / 32
			w.input.left = false; w.input.right = false; w.input.jump = false; w.input.down = false
			if absf(x - E.x - 0.5) < 1 and absf(y - E.get("y", 15)) < 0.3:
				ok = true
				break
			if w.player.b.vy < -700 and target >= 0 and P[target].has("spring"):
				springs += 1
				cur = target
				var path := _path(cur, end)
				target = path[1] if path.size() > 1 else cur
			if w.player.b.down:
				var hit := func(q): return absf(q.y - y) < 0.15 and x > q.x + _off(q) - 0.4 and x < q.x + _off(q) + q.w + 0.4
				var k := -1
				if target >= 0 and hit.call(P[target]): k = target
				else: for j in P.size(): if hit.call(P[j]): k = j; break
				if k >= 0 and (k != cur or target < 0):
					cur = k
					var path := _path(k, end)
					target = path[1] if path.size() > 1 else k
			if target >= 0:
				var A: Dictionary = P[cur]
				var B: Dictionary = P[target]
				var ob := _off(B)
				var goal := clampf(x, B.x + ob + 0.5, B.x + ob + B.w - 0.5)
				if cur == end: goal = E.x + 0.5
				if w.player.b.down and cur != target:
					var al: float = A.x + _off(A)
					var ar: float = al + A.w
					var dir := signf(goal - x)
					var edge := minf(goal, ar - 0.15) if dir > 0 else maxf(goal, al + 0.15)
					var gap := _gap(A, _off(A), B, ob)
					var can: bool = gap * 32 <= State.move_speed * _air(A, B) * 0.8
					if A.y == B.y and gap == 0 and not A.has("move") and not B.has("move"):
						w.input.right = B.x + B.w / 2.0 > x
						w.input.left = not w.input.right
					elif not B.get("oneWay", false) and B.y < A.y and x > B.x - 1.05 and x < B.x + B.w / 2.0:
						w.input.left = x > B.x - 0.8 and al < B.x - 0.9
						w.input.jump = not w.input.left and can
					elif absf(edge - x) > 0.25:
						w.input.left = edge < x
						w.input.right = edge > x
					elif A.get("oneWay", false) and B.y > A.y and gap == 0:
						w.input.down = true
						w.input.jump = f - jt > 20
					elif can:
						w.input.jump = true
						w.input.left = dir < 0
						w.input.right = dir > 0
					if w.input.jump:
						if f - jt < 8: w.input.jump = false
						else: jt = f
				elif absf(goal - x) > 0.12:
					w.input.left = goal < x
					w.input.right = goal > x
				if not w.player.b.down: w.input.jump = w.player.b.vy < 0
			w._physics_process(1 / 60.0)
			if OS.has_environment("DBG") and f > 800 and f < 860 and f % 4 == 0: print(f, " ", x, " ", y, " ", w.player.b.vx, " ", w.player.b.vy, " ", w.player.b.down, " ", w.input, " ", w.player.locked_until > w.now)
			State.hp = State.max_hp
		n += 1
		if not ok:
			bad += 1
			print("ERRO %s parou em %.1f,%.1f de %s para %s" % [id, w.player.px / 32, w.player.py / 32, P[cur], P[target] if target >= 0 else "-"])
		w.queue_free()
		await get_tree().process_frame
	print("fim %d areas, %d sem chegar, trampolins %d" % [n, bad, springs])
	get_tree().quit()
