class_name TouchPad extends Control
## Controles de toque: analógico solto na metade esquerda e botões de ação à direita.
## Trata cada dedo direto pelo índice, sem passar pelos botões comuns: dá para andar, pular e bater juntos.

const R := 58.0

var world: World
var ui: Control ## botões do topo etc.: toques neles não valem aqui
var _stick := -1
var _origin := Vector2.ZERO
var _knob := Vector2.ZERO
var _held := {} ## dedo -> botão
var _btns: Array[Btn] = []
var _tap_dir := 0
var _tap_at := 0
var _was_dir := 0
var _hint: Btn
var _home := Vector2.ZERO

class Btn extends Control:
	var id := ""
	var r := 40.0
	var color := Color.WHITE
	var icon: Texture2D
	var glyph := ""
	var text := ""
	var down := false
	var left := 0.0 ## fração da recarga que falta
	var secs := ""
	var locked := false
	var count := -1
	var level_dim := false
	var flash := 0.0
	func _init(i: String, radius: float, c: Color) -> void:
		id = i
		r = radius
		color = c
		mouse_filter = MOUSE_FILTER_IGNORE
	func hit(p: Vector2) -> bool:
		if not visible: return false
		if text != "": return Rect2(position - Vector2(size.x + 14, r + 12), Vector2(size.x + 28, r * 2 + 24)).has_point(p)
		return p.distance_to(position) <= r + 9
	func _draw() -> void:
		var a := 0.45 if locked else 0.88
		var c := color.darkened(0.2) if down else color
		var f := Ui.bold()
		if text != "":
			var w := size.x
			var rc := Rect2(-w, -r, w, r * 2)
			draw_style_box(Ui.box(Color(c, 0.95), Color.WHITE, 2, int(r), 0), rc)
			draw_string_outline(f, Vector2(-w, 7), text, HORIZONTAL_ALIGNMENT_CENTER, w, 19, 6, Color(0, 0, 0, 0.6))
			draw_string(f, Vector2(-w, 7), text, HORIZONTAL_ALIGNMENT_CENTER, w, 19)
			return
		var o := Vector2(0, 2) if down else Vector2.ZERO
		draw_circle(Vector2(0, 4), r + 1, Color(0, 0, 0, 0.35), true, -1, true)
		draw_circle(o, r, Color(c.darkened(0.55), a), true, -1, true)
		draw_circle(o, r - 3, Color(c, a), true, -1, true)
		draw_circle(o - Vector2(0, r * 0.14), r * 0.8, Color(c.lightened(0.18), a * 0.55), true, -1, true)
		draw_arc(o, r - 1.5, 0, TAU, 40, Color(1, 1, 1, 0.5 if down else 0.28), 2, true)
		var ink := Color(1, 1, 1, 0.5 if locked or left > 0 or count == 0 else 1.0)
		if icon:
			var s := r * 1.15
			draw_texture_rect(icon, Rect2(o - Vector2(s, s) / 2, Vector2(s, s)), false, ink)
		elif glyph == "pulo": _chev(o, Vector2(0, -1), ink)
		elif glyph == "esquiva": _chev(o, Vector2(1, 0), ink)
		if left > 0:
			var pts := PackedVector2Array([o])
			var n := maxi(2, int(36 * left))
			for i in n + 1: pts.append(o + Vector2.from_angle(-PI / 2 - TAU * left * i / n) * (r - 2))
			if left > 0.01: draw_colored_polygon(pts, Color(0.04, 0.02, 0.08, 0.62))
			_mid(f, secs, o + Vector2(0, 7), 20)
		if flash > 0: draw_arc(o, r + 3 + (1 - flash) * 9, 0, TAU, 40, Color(1, 1, 0.8, flash), 4, true)
		if count >= 0: _mid(f, str(count), Vector2(r * 0.6, r * 0.8), 16)
		if locked:
			var at := o + Vector2(r * 0.62, r * 0.62)
			draw_circle(at, 12, Color(0.1, 0.08, 0.12, 0.95), true, -1, true)
			draw_arc(at - Vector2(0, 2), 4, PI, TAU, 12, Ui.GOLD, 2, true)
			draw_rect(Rect2(at + Vector2(-5.5, -1.5), Vector2(11, 8)), Ui.GOLD)
	func _mid(f: Font, s: String, at: Vector2, fs: int) -> void:
		draw_string_outline(f, at - Vector2(50, 0), s, HORIZONTAL_ALIGNMENT_CENTER, 100, fs, 6, Color(0, 0, 0, 0.8))
		draw_string(f, at - Vector2(50, 0), s, HORIZONTAL_ALIGNMENT_CENTER, 100, fs)
	func _chev(o: Vector2, d: Vector2, c: Color) -> void:
		var n := d.orthogonal()
		var k := r * 0.34
		for i in 2:
			var tip := o + d * (k * (1.05 - i * 0.95))
			draw_polyline(PackedVector2Array([tip - d * k * 0.8 + n * k, tip, tip - d * k * 0.8 - n * k]), c, r * 0.13, true)

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func _ready() -> void:
	for d in [["attack", 56, "#c0463a"], ["jump", 44, "#3f7fe0"], ["dash", 36, "#6b7080"], ["K", 36, "#888888"], ["R", 36, "#888888"], ["F", 36, "#888888"], ["q0", 30, "#6b4a2e"], ["q1", 30, "#6b4a2e"]]:
		var b := Btn.new(d[0], d[1], Color(d[2]))
		_btns.append(b)
		add_child(b)
	_btns[1].glyph = "pulo"
	_btns[2].glyph = "esquiva"
	_hint = Btn.new("interact", 24, Color("#c9873a"))
	_hint.text = " "
	_hint.visible = false
	add_child(_hint)
	_btns.append(_hint)
	resized.connect(_place)
	State.changed.connect(_look)
	State.gear_changed.connect(_look)
	_place()
	_look()

func _place() -> void:
	var s := Ui.safe(self)
	var br := Vector2(size.x - s.y - 6, size.y - 12)
	var at := {"attack": Vector2(-128, -62), "jump": Vector2(-46, -104), "dash": Vector2(-40, -196), "K": Vector2(-228, -42), "R": Vector2(-206, -126), "F": Vector2(-126, -172), "interact": Vector2(-4, -262)}
	for b in _btns:
		if at.has(b.id): b.position = br + at[b.id]
	_btns[6].position = Vector2(size.x / 2 - 38, size.y - 40)
	_btns[7].position = Vector2(size.x / 2 + 38, size.y - 40)
	_home = Vector2(s.x + 100, size.y - 100)
	queue_redraw()

func _look() -> void:
	_btns[0].icon = Art.item_icon(State.equipped.get("arma", "eq_%s_1_arma" % State.data.current))
	for i in 3:
		var b := _btns[3 + i]
		var p := Db.active_power(State.data.current, b.id)
		if p.is_empty(): continue
		b.set_meta("p", p.id)
		b.icon = Art.icon(p.id)
		b.locked = State.power_level(p.id) <= 0
		b.color = Art.rgb(int(p.color)).darkened(0.12) if not b.locked else Color("#555560")
		b.queue_redraw()
	for q in 2:
		var b := _btns[6 + q]
		var id = State.data.quick[q]
		b.icon = Art.item_icon(id) if id else null
		b.count = State.count_item(id) if id else -1
		b.queue_redraw()
	_btns[0].queue_redraw()

func set_hint(s: String) -> void:
	_hint.visible = s != ""
	if s == "": return
	# "E  Falar com o mercador" -> "Falar com o mercador"
	var parts := s.split("  ", true, 1)
	_hint.text = parts[1] if parts.size() == 2 else s
	_hint.size.x = Ui.bold().get_string_size(_hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 40
	_hint.queue_redraw()

func _process(d: float) -> void:
	if not is_instance_valid(world) or world.player == null: return
	for i in range(2, 8):
		var b := _btns[i]
		var until := 0.0
		var total := 1.0
		if i == 2:
			until = world.player.next_dash
			total = 1400 * State.dash_cooldown_mult
		elif i < 6:
			until = world.cd_until.get(b.id, 0.0)
			total = world.cd_total.get(b.id, 1.0)
		else:
			until = world.next_item
			total = 800
		var ms := maxf(0, until - world.now)
		var was := b.left
		b.left = clampf(ms / maxf(1, total), 0, 1)
		b.secs = "%.1f" % (ms / 1000) if ms < 10000 else str(roundi(ms / 1000))
		if was > 0 and b.left == 0 and i > 2 and i < 6: b.flash = 1
		if b.flash > 0: b.flash = maxf(0, b.flash - d * 2.5)
		if was > 0 or b.left > 0 or b.flash > 0: b.queue_redraw()

func release() -> void:
	_stick = -1
	_knob = Vector2.ZERO
	for i in _held.keys(): _up(i)
	if is_instance_valid(world):
		for k in world.input: world.input[k] = false
	_was_dir = 0
	queue_redraw()

func _over_ui(p: Vector2) -> bool:
	return is_instance_valid(ui) and ui.has_method("covers") and ui.covers(p)

func _input(e: InputEvent) -> void:
	if not visible or not is_instance_valid(world): return
	if e is InputEventScreenTouch:
		if e.pressed:
			if world.ui_open or _over_ui(e.position): return
			for b in _btns:
				if b.hit(e.position):
					_down(e.index, b)
					return
			if e.position.x < size.x * 0.46 and _stick < 0 and e.position.y > 130:
				_stick = e.index
				_origin = e.position
				_origin.x = maxf(_origin.x, R + 6)
				_origin.y = clampf(_origin.y, R, size.y - R * 0.6)
				_move(e.position)
			else:
				world.tap_at(e.position)
		else:
			_up(e.index)
			if e.index == _stick:
				_stick = -1
				_knob = Vector2.ZERO
				_steer()
				queue_redraw()
	elif e is InputEventScreenDrag:
		if e.index == _stick: _move(e.position)
		elif _held.has(e.index):
			# escorregar o dedo de um botão para o outro também vale
			var cur: Btn = _held[e.index]
			if cur.hit(e.position): return
			for b in _btns:
				if b != cur and b.id in ["attack", "jump", "dash", "K", "R", "F"] and b.hit(e.position):
					_up(e.index)
					_down(e.index, b)
					return

func _down(i: int, b: Btn) -> void:
	_held[i] = b
	b.down = true
	b.queue_redraw()
	Settings.buzz(14)
	match b.id:
		"attack", "jump": world.input[b.id] = true
		_: world.taps[b.id] = true

func _up(i: int) -> void:
	var b: Btn = _held.get(i)
	if b == null: return
	_held.erase(i)
	b.down = false
	b.queue_redraw()
	if b.id == "jump": world.input.jump = _knob.y < -0.55
	elif b.id == "attack": world.input.attack = false

func _move(p: Vector2) -> void:
	var v := (p - _origin) / R
	# dedo passou da borda: a base acompanha, para virar de lado na hora
	if v.length() > 1.25:
		_origin = p - v.normalized() * R * 1.25
		v = v.normalized() * 1.25
	_knob = v.limit_length(1)
	_steer()
	queue_redraw()

func _steer() -> void:
	var inp := world.input
	var dir := 0 if absf(_knob.x) < 0.3 else int(signf(_knob.x))
	inp.left = dir < 0
	inp.right = dir > 0
	var down := _knob.y > 0.6 and absf(_knob.x) < 0.75
	var jump_held := _held.values().any(func(b): return b.id == "jump")
	inp.down = down
	inp.jump = jump_held or down or _knob.y < -0.55
	if dir != 0 and dir != _was_dir:
		var now := Time.get_ticks_msec()
		if dir == _tap_dir and now - _tap_at < 320: world.taps["run"] = true
		_tap_dir = dir
		_tap_at = now
	_was_dir = dir

func _draw() -> void:
	var at := _origin if _stick >= 0 else _home
	var a := 1.0 if _stick >= 0 else 0.55
	draw_circle(at, R + 8, Color(0.05, 0.03, 0.1, 0.3 * a), true, -1, true)
	draw_arc(at, R + 8, 0, TAU, 48, Color(1, 1, 1, 0.35 * a), 2.5, true)
	for k in 4:
		var d := Vector2.from_angle(k * PI / 2)
		draw_polyline(PackedVector2Array([at + d * (R - 6) + d.orthogonal() * 6, at + d * R, at + d * (R - 6) - d.orthogonal() * 6]), Color(1, 1, 1, 0.4 * a), 2.5, true)
	var kn := at + _knob * R * 0.8
	draw_circle(kn + Vector2(0, 3), 27, Color(0, 0, 0, 0.3 * a), true, -1, true)
	draw_circle(kn, 27, Color(Ui.BORDER.darkened(0.35), 0.9 * a), true, -1, true)
	draw_circle(kn, 24, Color(Ui.BORDER, 0.9 * a), true, -1, true)
	draw_circle(kn - Vector2(0, 4), 18, Color(Ui.FOCUS, 0.35 * a), true, -1, true)
