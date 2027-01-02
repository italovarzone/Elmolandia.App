class_name Phys extends RefCounted
## Física simples de plataforma, igual à da versão web: caixas alinhadas, tábuas de mão única.

const TILE := 32.0

class Solid:
	var r: Rect2
	var one_way: bool
	func _init(r_: Rect2, o: bool) -> void:
		r = r_
		one_way = o

class Body:
	var x: float
	var y: float
	var w: float
	var h: float
	var vx := 0.0
	var vy := 0.0
	var prev_y := 0.0
	var gravity := true
	var gravity_y := 0.0
	var max_vy := 10000.0
	var enable := true
	var down := false
	var left := false
	var right := false
	var world := false ## preso às bordas do mapa
	var bounce := 0.0
	var drag := 0.0
	var through := false ## atravessa tábuas (projéteis)
	var drop_until := 0.0
	var hit_solid := false ## projétil: avisa em vez de parar
	var hit := false

	func _init(x_: float, y_: float, w_: float, h_: float) -> void:
		x = x_
		y = y_
		w = w_
		h = h_

	func rect() -> Rect2:
		return Rect2(x, y, w, h)
	func center() -> Vector2:
		return Vector2(x + w / 2, y + h / 2)
	func vel(a: float, b: float) -> void:
		vx = a
		vy = b
	func overlaps(o: Body) -> bool:
		return x < o.x + o.w and x + w > o.x and y < o.y + o.h and y + h > o.y

var solids: Array[Solid] = []
var world_w := 0.0
var now := 0.0
var _cols := {}

## `reach`: a faixa toda por onde uma plataforma móvel passa.
func add(r: Rect2, one_way: bool, reach := Rect2()) -> Solid:
	var s := Solid.new(r, one_way)
	solids.append(s)
	var span := r.merge(reach) if reach.size.x > 0 else r
	for c in range(floori(span.position.x / TILE), ceili(span.end.x / TILE)):
		if not _cols.has(c): _cols[c] = []
		_cols[c].append(s)
	return s

func step(b: Body, dt: float) -> void:
	b.prev_y = b.y
	b.down = false
	b.left = false
	b.right = false
	if b.gravity: b.vy += (1100.0 + b.gravity_y) * dt
	if b.vy > b.max_vy: b.vy = b.max_vy
	if b.drag > 0: b.vx = move_toward(b.vx, 0, b.drag * dt)
	var px := b.x
	b.x += b.vx * dt
	var c0 := floori(minf(px, b.x) / TILE)
	var c1 := floori((maxf(px, b.x) + b.w) / TILE)
	for c in range(c0, c1 + 1):
		for s in _cols.get(c, []):
			var r: Rect2 = s.r
			if s.one_way or b.x >= r.end.x or b.x + b.w <= r.position.x or b.y >= r.end.y or b.y + b.h <= r.position.y:
				continue
			if b.hit_solid:
				b.hit = true
				return
			if b.vx > 0 and px + b.w <= r.position.x + 0.5:
				b.x = r.position.x - b.w
				b.vx = 0
				b.right = true
			elif b.vx < 0 and px >= r.end.x - 0.5:
				b.x = r.end.x
				b.vx = 0
				b.left = true
	if b.world:
		if b.x < 0:
			b.x = 0
			b.vx = maxf(b.vx, 0)
		elif b.x + b.w > world_w:
			b.x = world_w - b.w
			b.vx = minf(b.vx, 0)
	b.y += b.vy * dt
	for c in range(floori(b.x / TILE), floori((b.x + b.w) / TILE) + 1):
		for s in _cols.get(c, []):
			var r: Rect2 = s.r
			if b.x >= r.end.x or b.x + b.w <= r.position.x or b.y >= r.end.y or b.y + b.h <= r.position.y:
				continue
			if s.one_way and (b.through or b.vy < 0 or b.prev_y + b.h > r.position.y + 6 or now < b.drop_until):
				continue
			if b.hit_solid:
				b.hit = true
				return
			if b.vy >= 0 and b.prev_y + b.h <= r.position.y + 8:
				b.y = r.position.y - b.h
				b.vy = -b.vy * b.bounce if b.bounce > 0 and b.vy > 60 else 0.0
				b.down = true
			elif b.vy < 0 and b.prev_y >= r.end.y - 8:
				b.y = r.end.y
				b.vy = 0
			elif not s.one_way:
				b.y = r.position.y - b.h
				b.vy = minf(0, b.vy)
				b.down = true
	# as torres sobem acima da primeira tela
	if b.world and b.y < -1000:
		b.y = -1000
		b.vy = maxf(b.vy, 0)

## Topo do chão abaixo de um ponto.
## Nada sólido no caminho entre dois pontos? (tábuas não contam: projéteis atravessam)
func clear_line(a: Vector2, b: Vector2) -> bool:
	for c in range(floori(minf(a.x, b.x) / TILE), floori(maxf(a.x, b.x) / TILE) + 1):
		for s in _cols.get(c, []):
			if s.one_way: continue
			if s.r.has_point(a) or s.r.has_point(b): continue
			var p: Vector2 = s.r.position
			var e: Vector2 = s.r.end
			if Geometry2D.segment_intersects_segment(a, b, p, e) != null or Geometry2D.segment_intersects_segment(a, b, Vector2(e.x, p.y), Vector2(p.x, e.y)) != null: return false
	return true

func ground_below(x: float, y: float, def := 480.0) -> float:
	var best := INF
	for s in _cols.get(floori(x / TILE), []):
		if x >= s.r.position.x and x <= s.r.end.x and s.r.position.y >= y - 20 and s.r.position.y < best:
			best = s.r.position.y
	return best if best < INF else def
