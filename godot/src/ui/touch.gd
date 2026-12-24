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
var _seen := []
var _discs := Layer.new(_draw_discs)
var _icons := Layer.new(_draw_icons)
var _over := Layer.new(_draw_over)
var _words := Layer.new(_draw_words)

## Dados de um botão. O desenho é feito em camadas pelo TouchPad.
class Btn:
	var id := ""
	var r := 40.0
	var color := Color.WHITE
	var icon: Texture2D
	var glyph := ""
	var text := ""
	var position := Vector2.ZERO
	var size := Vector2.ZERO
	var visible := true
	var down := false
	var left := 0.0 ## fração da recarga que falta
	var secs := ""
	var locked := false
	var count := -1
	var flash := 0.0
	func _init(i: String, radius: float, c: Color) -> void:
		id = i
		r = radius
		color = c
	func hit(p: Vector2) -> bool:
		if not visible: return false
		if text != "": return Rect2(position - Vector2(size.x + 14, r + 12), Vector2(size.x + 28, r * 2 + 24)).has_point(p)
		return p.distance_to(position) <= r + 9
	func at() -> Vector2:
		return position + (Vector2(0, 2) if down else Vector2.ZERO)

## Uma camada de desenho: tudo que usa a mesma textura sai numa chamada só da placa de vídeo.
class Layer extends Control:
	var fn: Callable
	func _init(f: Callable) -> void:
		fn = f
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	func _draw() -> void:
		fn.call(self)

func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func _ready() -> void:
	for d in [["attack", 56, "#c0463a"], ["jump", 44, "#3f7fe0"], ["dash", 36, "#6b7080"], ["K", 36, "#888888"], ["R", 36, "#888888"], ["F", 36, "#888888"], ["q0", 30, "#6b4a2e"], ["q1", 30, "#6b4a2e"]]:
		var b := Btn.new(d[0], d[1], Color(d[2]))
		_btns.append(b)
	_btns[1].glyph = "pulo"
	_btns[2].glyph = "esquiva"
	_hint = Btn.new("interact", 24, Color("#c9873a"))
	_hint.text = " "
	_hint.visible = false
	for l in [_discs, _icons, _over, _words]: add_child(l)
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
	_redraw()

func _redraw() -> void:
	for l in [_discs, _icons, _over, _words]: l.queue_redraw()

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
	for q in 2:
		var b := _btns[6 + q]
		var id = State.data.quick[q]
		b.icon = Art.item_icon(id) if id else null
		b.count = State.count_item(id) if id else -1
	# o estado muda a cada golpe: só redesenha se algo daqui mudou
	var now := _btns.map(func(b): return [b.icon, b.locked, b.count, b.color])
	if now != _seen:
		_seen = now
		_redraw()

## Tutorial: só estes botões ficam na tela; vazio volta a mostrar todos. Quem aparece agora cresce até o tamanho certo.
func only(ids: Array, pop := true) -> void:
	for b in _btns:
		if b == _hint: continue
		var was := b.visible
		b.visible = ids.is_empty() or b.id in ids
		if b.visible and not was and pop:
			var r: float = b.r
			create_tween().tween_method(func(k):
				b.r = r * k
				_redraw(), 0.2, 1.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_redraw()

## Centro de um botão, para o tutorial apontar.
func spot(id: String) -> Vector2:
	for b in _btns:
		if b.id == id: return b.position - Vector2(b.size.x / 2, 0) if b == _hint else b.position
	return Vector2.ZERO

func home() -> Vector2:
	return _home

func hinting() -> bool:
	return _hint.visible

func set_hint(s: String) -> void:
	_hint.visible = s != ""
	if s != "":
		# "E  Falar com o mercador" -> "Falar com o mercador"
		var parts := s.split("  ", true, 1)
		_hint.text = parts[1] if parts.size() == 2 else s
		_hint.size.x = Ui.bold().get_string_size(_hint.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x + 40
	_over.queue_redraw()
	_words.queue_redraw()

func _process(d: float) -> void:
	if not is_instance_valid(world) or world.player == null: return
	var dirty := false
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
		if was > 0 or b.left > 0 or b.flash > 0: dirty = true
		if (was > 0) != (b.left > 0): _icons.queue_redraw()
	if dirty:
		_over.queue_redraw()
		_words.queue_redraw()

func release() -> void:
	_stick = -1
	_knob = Vector2.ZERO
	for i in _held.keys(): _up(i)
	if is_instance_valid(world):
		for k in world.input: world.input[k] = false
	_was_dir = 0
	_discs.queue_redraw()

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
				_discs.queue_redraw()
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
	_redraw()
	Settings.buzz(14)
	match b.id:
		"attack", "jump": world.input[b.id] = true
		_: world.taps[b.id] = true

func _up(i: int) -> void:
	var b: Btn = _held.get(i)
	if b == null: return
	_held.erase(i)
	b.down = false
	_redraw()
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
	_discs.queue_redraw()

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

func _draw_discs(l: Control) -> void:
	var at := _origin if _stick >= 0 else _home
	var a := 1.0 if _stick >= 0 else 0.55
	Sheet.put(l, Sheet.BASE, at, R + 8, Color(1, 1, 1, a))
	Sheet.put(l, Sheet.KNOB, at + _knob * R * 0.8, 27, Color(1, 1, 1, a))
	for b in _btns:
		if b == _hint or not b.visible: continue
		Sheet.put(l, Sheet.BUTTON, b.at(), b.r, Color(b.color.darkened(0.2) if b.down else b.color.lightened(0.12), 0.45 if b.locked else 0.9))
	for b in _btns:
		if b.glyph == "" or not b.visible: continue
		Sheet.put(l, Sheet.UP if b.glyph == "pulo" else Sheet.SIDE, b.at(), b.r * 0.55, Color(1, 1, 1, 0.5 if b.left > 0 else 1.0))

func _draw_icons(l: Control) -> void:
	for b in _btns:
		if b.icon == null or not b.visible: continue
		var s := b.r * 1.15
		l.draw_texture_rect(b.icon, Rect2(b.at() - Vector2(s, s) / 2, Vector2(s, s)), false, Color(1, 1, 1, 0.5 if b.locked or b.left > 0 or b.count == 0 else 1.0))

func _draw_over(l: Control) -> void:
	for b in _btns:
		if b == _hint or not b.visible: continue
		if b.locked: Sheet.put(l, Sheet.LOCK, b.at() + Vector2(b.r, b.r) * 0.62, 12)
		if b.flash > 0: Sheet.put(l, Sheet.HALO, b.at(), b.r + 3 + (1 - b.flash) * 9, Color(1, 1, 0.8, b.flash))
	for b in _btns:
		if b.left <= 0.01 or not b.visible: continue
		var pts := PackedVector2Array([b.at()])
		var n := maxi(2, int(30 * b.left))
		for i in n + 1: pts.append(b.at() + Vector2.from_angle(-PI / 2 - TAU * b.left * i / n) * (b.r - 2))
		l.draw_colored_polygon(pts, Color(0.04, 0.02, 0.08, 0.62))
	if _hint.visible:
		var c := _hint.color.darkened(0.2) if _hint.down else _hint.color
		l.draw_style_box(Ui.box(Color(c, 0.95), Color.WHITE, 2, int(_hint.r), 0), Rect2(_hint.position - Vector2(_hint.size.x, _hint.r), Vector2(_hint.size.x, _hint.r * 2)))

func _draw_words(l: Control) -> void:
	var f := Ui.bold()
	var list := []
	for b in _btns:
		if b == _hint or not b.visible: continue
		if b.left > 0: list.append([b.secs, b.at() + Vector2(0, 7)])
		if b.count >= 0: list.append([str(b.count), b.position + Vector2(b.r * 0.6, b.r * 0.8)])
	if _hint.visible: list.append([_hint.text, _hint.position + Vector2(-_hint.size.x / 2, 7)])
	for x in list: l.draw_string_outline(f, x[1] - Vector2(200, 0), x[0], HORIZONTAL_ALIGNMENT_CENTER, 400, 18, 6, Color(0, 0, 0, 0.75))
	for x in list: l.draw_string(f, x[1] - Vector2(200, 0), x[0], HORIZONTAL_ALIGNMENT_CENTER, 400, 18)
