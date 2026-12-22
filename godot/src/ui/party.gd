class_name Party extends Control
## Festas por cima de tudo: o baú que abre, as moedas que voam para a bolsa e a subida de nível.
## Só desenho: nunca segura o toque nem para o jogo.

const CHEST := 2.9
const LEVEL := 2.6
const COLORS := [Color("#ffd34d"), Color("#ff7a6a"), Color("#7fd0ff"), Color("#9be59a"), Color("#d8a0ff")]

static var _box: Texture2D = load("res://art/bau.png")

var purse := Vector2(84, 90) ## onde as moedas chegam
var windowed := Callable() ## há janela aberta? então a festa vai para o centro, maior
var _queue := []
var _now := {}
var _coins := []
var _bits := []

func _init() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	set_process(false)

func chest(gold: int, xp: int, items: Array) -> void:
	var prizes := []
	if gold > 0: prizes.append([Art.tex("moeda"), "+" + Db.num(gold), Ui.GOLD])
	if xp > 0: prizes.append([null, "+%s XP" % Db.num(xp), Ui.SKY])
	for it in items: prizes.append([Art.item_icon(it.id), "×%d" % int(it.qty), Color.WHITE])
	_add({"kind": "bau", "len": CHEST, "gold": gold, "prizes": prizes})

func level(n: int) -> void:
	_add({"kind": "nivel", "len": LEVEL, "n": n})

func coins(from: Vector2, n: int) -> void:
	for i in n:
		if _coins.size() > 24: break
		_coins.append({"from": from, "t": -0.05 * i, "bend": Vector2(randf_range(-70, 70), randf_range(-90, -20)), "len": randf_range(0.55, 0.75)})
	set_process(true)

func _add(o: Dictionary) -> void:
	o.t = 0.0
	# uma festa na fila apressa a que está na tela
	if not _now.is_empty(): _now.t = maxf(_now.t, _now.len - 0.35)
	_queue.append(o)
	if _queue.size() > 3: _queue.pop_front()
	set_process(true)

func _process(d: float) -> void:
	d = minf(d, 0.05)
	if _now.is_empty() and _queue.size():
		_now = _queue.pop_front()
		_now.big = windowed.is_valid() and windowed.call()
		if _now.kind == "nivel": _confetti(70)
	if not _now.is_empty():
		var was: float = _now.t
		_now.t += d
		if _now.kind == "bau":
			if was < 0.3 and _now.t >= 0.3: Sfx.play("land")
			if was < 0.75 and _now.t >= 0.75:
				Sfx.play("coins" if _now.gold else "pickup")
				Settings.buzz(40)
				_confetti(24)
				if _now.gold: coins(_spot() + Vector2(0, -20), 12)
		if _now.t >= _now.len: _now = {}
	for c in _coins: c.t += d
	_coins = _coins.filter(func(c): return c.t < c.len)
	for b in _bits:
		b.v.y += 260 * d
		b.v *= 1 - 1.1 * d
		b.p += b.v * d
		b.r += b.w * d
		b.t -= d
	_bits = _bits.filter(func(b): return b.t > 0)
	queue_redraw()
	if _now.is_empty() and _queue.is_empty() and _coins.is_empty() and _bits.is_empty(): set_process(false)

func _spot() -> Vector2:
	return Vector2(size.x / 2, size.y * (0.56 if _now.big else 0.36))

func _confetti(n: int) -> void:
	for i in Settings.count(n):
		var a := randf_range(-PI, 0)
		_bits.append({"p": _spot() + Vector2(0, -10), "v": Vector2(cos(a) * 1.5, sin(a)) * randf_range(120, 430), "r": randf() * TAU, "w": randf_range(-9, 9), "t": randf_range(1.1, 2.0), "c": COLORS.pick_random()})

func _draw() -> void:
	# com janela aberta, escurece o que está atrás para a festa aparecer
	if not _now.is_empty() and _now.big:
		Sheet.rect(self, Rect2(Vector2.ZERO, size), Color(0.03, 0.02, 0.05, 0.72 * minf(1, _now.t * 5) * clampf((_now.len - _now.t) / 0.35, 0, 1)))
	for b in _bits:
		draw_set_transform(b.p, b.r, Vector2(1, 0.35 + 0.65 * absf(sin(b.r * 1.7))))
		Sheet.rect(self, Rect2(-5, -3.5, 10, 7), Color(b.c, minf(1, b.t * 2)))
	draw_set_transform(Vector2.ZERO)
	if not _now.is_empty():
		if _now.kind == "bau": _chest()
		else: _level()
	var tx := Art.tex("moeda")
	for c in _coins:
		if c.t < 0: continue
		var k: float = c.t / c.len
		k = k * k * (3 - 2 * k)
		var mid: Vector2 = c.from + c.bend
		var p: Vector2 = c.from.lerp(mid, k).lerp(mid.lerp(purse, k), k)
		var w := 24.0 * (1 - 0.35 * k)
		draw_texture_rect(tx, Rect2(p - Vector2(w, w) / 2, Vector2(w, w)), false)

func _rays(at: Vector2, r: float, a: float) -> void:
	for i in 10:
		var g: float = _now.t * 0.7 + i * TAU / 10
		draw_polygon([at, at + Vector2.from_angle(g - 0.13) * r, at + Vector2.from_angle(g + 0.13) * r], [Color(1, 0.88, 0.45, 0.55 * a), Color(1, 0.88, 0.45, 0), Color(1, 0.88, 0.45, 0)])

func _words(s: String, at: Vector2, z: int, c: Color, a: float) -> void:
	var f := Ui.bold()
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, z).x
	at.x -= w / 2
	draw_string_outline(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, z, maxi(6, z / 4), Color(0.1, 0.05, 0.02, a))
	draw_string(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, z, Color(c, a))

func _chest() -> void:
	var t: float = _now.t
	var at := _spot()
	var wide := 170.0 if _now.big else 112.0
	var fade := clampf((_now.len - t) / 0.35, 0, 1)
	var lift := 0.0
	var sq := Vector2.ONE
	var turn := 0.0
	if t < 0.3: lift = -(1 - pow(t / 0.3, 2)) * (at.y + wide)
	elif t < 0.45: sq = Vector2(1.12, 0.86).lerp(Vector2.ONE, (t - 0.3) / 0.15)
	elif t < 0.75: turn = sin(t * 60) * 0.07
	elif t < 0.95: sq = Vector2(0.9, 1.14).lerp(Vector2.ONE, (t - 0.75) / 0.2)
	var opened := t >= 0.75
	if opened: _rays(at, wide * 1.5, fade * minf(1, (t - 0.75) * 4))
	var h := wide * 30 / 32
	draw_set_transform(at + Vector2(0, lift + h / 2), turn, sq)
	draw_texture_rect_region(_box, Rect2(-wide / 2, -h, wide, h), Rect2(192 if opened else 0, 0, 192, 180), Color(1, 1, 1, fade))
	draw_set_transform(Vector2.ZERO)
	if not opened: return
	var up := 1 - pow(1 - minf(1, (t - 0.75) / 0.35), 3)
	var z := 30 if _now.big else 24
	var f := Ui.bold()
	var total := 0.0
	var ws := []
	for p in _now.prizes:
		var w: float = f.get_string_size(p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, z).x + (z * 1.4 if p[0] else 0.0)
		ws.append(w)
		total += w + 22
	var x := at.x - (total - 22) / 2
	var y := at.y - (h * 0.5 + 26) * up
	for i in _now.prizes.size():
		var p: Array = _now.prizes[i]
		var off := 0.0
		if p[0]:
			var s: Vector2 = p[0].get_size()
			s *= z * 1.25 / maxf(s.x, s.y)
			draw_texture_rect(p[0], Rect2(Vector2(x + z * 0.6, y - z * 0.35) - s / 2, s), false, Color(1, 1, 1, fade))
			off = z * 1.4
		_words(p[1], Vector2(x + off + (ws[i] - off) / 2, y), z, p[2], fade)
		x += ws[i] + 22

func _level() -> void:
	var t: float = _now.t
	var at := _spot() + Vector2(0, -20)
	var a := minf(1, t * 6) * clampf((_now.len - t) / 0.4, 0, 1)
	var k := 1 + 0.9 * pow(maxf(0, 1 - t / 0.25), 2) + 0.03 * sin(t * 7)
	_rays(at, 210, a)
	draw_set_transform(at, 0, Vector2.ONE * k)
	Sheet.put(self, Sheet.DISC, Vector2(0, 4), 50, Color(0.12, 0.06, 0.02, a * 0.8))
	Sheet.put(self, Sheet.DISC, Vector2.ZERO, 49, Color("#fff3c4", a))
	Sheet.put(self, Sheet.DISC, Vector2.ZERO, 44, Color("#d99a26", a))
	Sheet.put(self, Sheet.DISC, Vector2(0, -3), 37, Color("#8a5310", a))
	_words(str(_now.n), Vector2(0, 14), 40, Color.WHITE, a)
	_words(Db.t("Subiu de nível!"), Vector2(0, 88), 30, Color("#ffe07a"), a)
	draw_set_transform(Vector2.ZERO)
