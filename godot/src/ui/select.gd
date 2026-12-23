class_name SelectScreen extends Control
## Escolha do personagem: os heróis da conta de pé no cenário da região onde pararam.

signal create
signal leave
signal play(c: Dictionary, helmet: String)

const LIMIT := 3 ## personagens por conta (o servidor também confere)
const GAP := 150.0 ## altura do chão
const APART := 300.0
const BIG := 3.3
const SMALL := 2.3
const HOP := 0.42
const SHADE := Color("#8f97b4")
const CLASSES := {"guerreiro": "Guerreiro", "arqueiro": "Arqueiro", "mago": "Mago"}

var _msg := ""
var _bad := false
var _list: Variant = null
var _busy := false
var _class := {}
var _sel := 0
var _bg := Backdrop.new("campos", GAP, 0)
var _floor := Control.new() ## luz, anel e sombras
var _cast := Node2D.new()
var _sparks := CPUParticles2D.new()
var _spots := [] ## {hero, c, pet, row, fly, tag, scale, hop}
var _ui: Control
var _bar: PanelContainer
var _note: Label
var _light := -1.0
var _now := 0.0

func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)

func _init(msg := "", bad := false) -> void:
	_msg = msg
	_bad = bad

func _ready() -> void:
	add_child(_bg)
	add_child(_floor)
	_floor.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_floor.mouse_filter = MOUSE_FILTER_IGNORE
	_floor.draw.connect(_draw_floor)
	add_child(_cast)
	_sparks.amount = 18
	_sparks.lifetime = 1.7
	_sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_sparks.emission_rect_extents = Vector2(85, 4)
	_sparks.direction = Vector2.UP
	_sparks.spread = 6
	_sparks.gravity = Vector2.ZERO
	_sparks.initial_velocity_min = 50
	_sparks.initial_velocity_max = 110
	_sparks.scale_amount_min = 2
	_sparks.scale_amount_max = 4
	_sparks.material = Art.add_mat
	var fade := Gradient.new()
	fade.set_color(0, Color("#ffe58ae6"))
	fade.set_color(1, Color("#ffe58a00"))
	_sparks.color_ramp = fade
	_sparks.visible = false
	add_child(_sparks)
	_render()
	_load()

func _load() -> void:
	var r := await Api.list_characters()
	if not is_inside_tree(): return
	if r.ok:
		_list = r.data
		_sel = maxi(0, _list.find_custom(func(c): return str(c.id) == Settings.last_char))
	else: _say(r.error, true)
	_render()

func _say(s: String, bad := false) -> void:
	_msg = s
	_bad = bad
	if is_instance_valid(_note):
		_note.text = s
		_note.add_theme_color_override("font_color", Ui.DANGER if bad else Ui.OK)

func _cls(c: Dictionary) -> String:
	return _class.get(c.id, c.current)

func _gear(c: Dictionary) -> String:
	var g: Variant = c.get("gear", {}).get(_cls(c))
	return g if g else "00000"

func _x(i: int) -> float:
	return size.x / 2 + (i - (_spots.size() - 1) / 2.0) * minf(APART, size.x / maxi(1, _spots.size()))

func _render() -> void:
	for s in _spots:
		s.hero.queue_free()
		if s.pet: s.pet.queue_free()
	_spots.clear()
	if is_instance_valid(_ui): _ui.queue_free()
	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_ui.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_ui)
	for y in [0, 1]:
		var g := Gradient.new()
		g.set_color(0, Color(0.04, 0.05, 0.1, 0.75))
		g.set_color(1, Color(0.04, 0.05, 0.1, 0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.width = 4
		gt.height = 64
		gt.fill_from = Vector2(0, y)
		gt.fill_to = Vector2(0, 1 - y)
		var r := TextureRect.new()
		r.texture = gt
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.set_anchors_and_offsets_preset(PRESET_TOP_WIDE if y == 0 else PRESET_BOTTOM_WIDE)
		r.offset_top = 0 if y == 0 else -190
		r.offset_bottom = 140 if y == 0 else 0
		r.mouse_filter = MOUSE_FILTER_IGNORE
		_ui.add_child(r)
	var head := Ui.col([Ui.stroke(Ui.label(t("Escolha seu herói"), 38, Ui.GOLD, false, true), 13), Ui.stroke(Ui.label(t("Olá, {username}!", {"username": Api.username}), 16, Ui.TEXT, false, true), 6)], -2)
	for l in head.get_children(): l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	head.offset_top = 10
	head.mouse_filter = MOUSE_FILTER_IGNORE
	_ui.add_child(head)
	var safe := Ui.safe(self)
	var out := Ui.btn(t("Sair da conta"), "madeira", leave.emit, 15)
	out.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	out.grow_horizontal = GROW_DIRECTION_BEGIN
	out.offset_right = -safe.y - 4
	out.offset_left = out.offset_right
	out.offset_top = 10
	_ui.add_child(out)
	if _list != null: _cast_heroes()
	_bar = Ui.card(Control.new(), Color("#c9873a"), Color(0.27, 0.18, 0.1, 0.96), 10)
	_note = Ui.stroke(Ui.label(_msg, 16, Ui.DANGER if _bad else Ui.OK, false, true), 7)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var foot := Ui.col([_note, _bar], 4)
	_bar.size_flags_horizontal = SIZE_SHRINK_CENTER
	foot.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	foot.grow_vertical = GROW_DIRECTION_BEGIN
	foot.offset_bottom = -12
	foot.offset_top = -12
	foot.mouse_filter = MOUSE_FILTER_IGNORE
	_ui.add_child(foot)
	_paint_bar()

func _cast_heroes() -> void:
	for i in maxi(LIMIT, _list.size()):
		var c: Variant = _list[i] if i < _list.size() else null
		var h := Hero.new()
		h.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
		if c: h.dress(_cls(c), State.clamp_look(c.appearance), _gear(c))
		else:
			h.dress("guerreiro", State.default_look(), "00000")
			h.fill(Color("#101828"), true)
			h.modulate.a = 0.45
		_cast.add_child(h)
		var s := {"hero": h, "c": c, "pet": null, "row": -1, "fly": false, "tag": null, "scale": SMALL, "hop": -1.0}
		if c and c.get("petAway") != true: s.row = Pet.row_of(c.get("pet"))
		if s.row >= 0:
			s.pet = LoadingScreen.pet_sprite(s.row, 1)
			s.fly = c.pet in Pet.FLIES
			_cast.add_child(s.pet)
		_spots.append(s)
		# a coluna inteira é o botão
		var b := Button.new()
		b.flat = true
		b.focus_mode = FOCUS_NONE
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]: b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		b.tooltip_text = "" if c else t("+ Criar personagem")
		b.pressed.connect(func():
			Settings.buzz(12)
			Sfx.play("tick", {"vol": 0.5})
			if c == null: create.emit()
			elif i != _sel: pick(i))
		_ui.add_child(b)
		s.btn = b
		var name_ := Ui.label(c.name if c else t("Criar personagem"), 18, Ui.TEXT, false, true)
		var k := [name_]
		if c: k.append(Ui.label(_sub(c), 13, Color("#f2dcb4"), false, true))
		for l in k: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var tag := Ui.card(Ui.col(k, -3), Color("#3a2410"), Color("#7a4f28"), 7)
		tag.mouse_filter = MOUSE_FILTER_IGNORE
		_ui.add_child(tag)
		s.tag = tag
		if c == null:
			var plus := Ui.stroke(Ui.label("+", 44, Color.WHITE, false, true), 8)
			plus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			plus.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			plus.add_theme_stylebox_override("normal", Ui.box(Color("#2f7fc0"), Color("#12304a"), 4, 34, 0))
			plus.custom_minimum_size = Vector2(64, 64)
			_ui.add_child(plus)
			s.plus = plus
	if _list.size(): pick(_sel, true)
	_place(0) # já no lugar no primeiro quadro

func _sub(c: Dictionary) -> String:
	return "%s · %s" % [t(CLASSES[_cls(c)]), t("Nv {n}", {"n": int(c.level)})]

func pick(i: int, first := false) -> void:
	_sel = i
	for k in _spots.size():
		var s: Dictionary = _spots[k]
		if s.c == null: continue
		var on := k == i
		s.hero.modulate = Color.WHITE if on else SHADE
		if s.pet: s.pet.modulate = s.hero.modulate
		s.tag.add_theme_stylebox_override("panel", Ui.box(Color("#ffd34d") if on else Color("#7a4f28"), Color("#3a2410"), 3, 10, 7))
		var l: Array = s.tag.get_child(0).get_children()
		l[0].add_theme_color_override("font_color", Color("#3a2410") if on else Ui.TEXT)
		l[0].add_theme_font_size_override("font_size", 23 if on else 18)
		l[1].add_theme_color_override("font_color", Color("#5a3a16") if on else Color("#f2dcb4"))
		l[1].add_theme_font_size_override("font_size", 16 if on else 13)
		s.tag.reset_size()
	_bg.to(Db.zones[Db.normalize_zone(_list[i].zone)].theme)
	if first: _spots[i].scale = BIG
	_cheer(i)
	if not first:
		_say("")
		_paint_bar()

## O escolhido pula e mostra o golpe da classe.
func _cheer(i: int) -> void:
	var s: Dictionary = _spots[i]
	s.hop = _now
	match _cls(s.c):
		"guerreiro": s.hero.swing(-175.0, -15, 260, 200)
		"arqueiro": s.hero.swing(-50.0, -90, 180, 500)
		_: s.hero.swing(-165.0, -95, 220, 500)

func _paint_bar() -> void:
	for k in _bar.get_children(): k.queue_free()
	var k := []
	if _list == null:
		k.append(Ui.label(t("Carregando personagens...") if not _bad else t("Sem conexão com o servidor."), 17, Ui.TEXT, false, true))
		if _bad: k.append(Ui.btn(t("Tentar de novo"), "azul", func():
			_say("")
			_render()
			_load()))
	elif _list.is_empty():
		k = [Ui.label(t("Crie seu primeiro herói e comece a aventura."), 17, Ui.TEXT, false, true), Ui.btn(t("Criar personagem"), "verde", create.emit, 20)]
	else:
		var c: Dictionary = _list[_sel]
		var del := Ui.btn("", "vermelho", _delete)
		del.icon = Art.icon("lixeira")
		del.tooltip_text = t("Excluir")
		del.expand_icon = true
		del.add_theme_constant_override("icon_max_width", 26)
		del.custom_minimum_size = Vector2(52, 50)
		k.append(del)
		var zone := Db.normalize_zone(c.zone)
		var map := TextureRect.new()
		map.texture = load("res://art/mapa_%s.webp" % Db.zones[zone].theme)
		map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		map.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		map.custom_minimum_size = Vector2(80, 50)
		map.mouse_filter = MOUSE_FILTER_IGNORE
		var pic := Ui.card(map, Color("#c9873a"), Color.BLACK, 2)
		pic.size_flags_vertical = SIZE_SHRINK_CENTER
		k.append(pic)
		k.append(_chip(t("Região"), Db.zone_name(zone)))
		k.append(Ui.coin(28))
		k.append(_chip(t("Moedas"), Db.big(c.gold)))
		if c.owned.size() > 1:
			var hs := []
			for h in Db.HELMET_ORDER:
				if h in c.owned: hs.append(Ui.slot({"id": "eq_%s_1_elmo" % h}, _wear.bind(c, h), 48, h == _cls(c)))
			k.append(Ui.row(hs, 5))
		var go := Ui.btn(t("Jogar"), "verde", _go, 27)
		go.custom_minimum_size = Vector2(160, 56)
		k.append(go)
	for b in k:
		if b is Control: b.size_flags_vertical = SIZE_SHRINK_CENTER
	_bar.add_child(Ui.row(k, 12))

func _chip(a: String, b: String) -> Control:
	return Ui.col([Ui.label(a, 12, Color("#d8bf98")), Ui.label(b, 17, Ui.TEXT, false, true)], -3, false)

func _wear(c: Dictionary, h: String) -> void:
	if h == _cls(c): return
	_class[c.id] = h
	var s: Dictionary = _spots[_sel]
	s.hero.dress(h, State.clamp_look(c.appearance), _gear(c))
	s.tag.get_child(0).get_child(1).text = _sub(c)
	_cheer(_sel)
	_paint_bar()

func _go() -> void:
	if _busy or not _list: return
	_busy = true
	play.emit(_list[_sel], _cls(_list[_sel]))

func _delete() -> void:
	var c: Dictionary = _list[_sel]
	if _busy or not await Ui.ask(t("Excluir {name} para sempre? Todo o progresso dele será perdido.", {"name": c.name}), t("Excluir")): return
	_busy = true
	var r := await Api.delete_character(str(c.id))
	_busy = false
	if not is_inside_tree(): return
	_say(t("{name} foi excluído.", {"name": c.name}) if r.ok else r.error, not r.ok)
	_load()

func _process(d: float) -> void:
	_now += d
	_place(d)

func _place(d: float) -> void:
	var g := _bg.ground()
	var k := 1 - exp(-d / 0.09)
	for i in _spots.size():
		var s: Dictionary = _spots[i]
		var on: bool = i == _sel and s.c != null
		s.scale = lerpf(s.scale, BIG if on else SMALL, k)
		var near: float = (s.scale - SMALL) / (BIG - SMALL)
		var since: float = _now - s.hop
		var hop := sin(since / HOP * PI) if s.hop >= 0 and since < HOP else 0.0
		var x := _x(i)
		var y := g + 4 + near * 12
		s.hero.position = Vector2(x, y - hop * 34)
		s.hero.scale = Vector2.ONE * s.scale
		if s.c:
			s.hero.idle(d * 1000)
			s.hero.tick_cape(d * 1000, 0, 0, true, false)
		if s.pet:
			var tt := _now + i * 0.9
			var fr := 7 if hop > 0 else 2 if fmod(tt, 3.4) < 0.14 else int(tt / (0.17 if s.fly else 0.46)) % 2
			s.pet.region_rect = Pet.cell(s.row, fr)
			s.pet.scale = Vector2.ONE * s.scale * 0.5
			s.pet.position = Vector2(x - 30 * s.scale, y + 4 - (26 * s.scale + sin(tt * 2.4) * 5 if s.fly else 0.0) - hop * 16)
		var w := minf(APART, size.x / _spots.size())
		s.btn.position = Vector2(x - w / 2, 96)
		s.btn.size = Vector2(w, g - 80)
		s.tag.position = Vector2(x, g - lerpf(150 if s.c else 134, 208, near)) - Vector2(s.tag.size.x / 2, s.tag.size.y)
		if s.has("plus"): s.plus.position = Vector2(x - 32, g - 108)
	if _spots.size() and _list:
		var to := _x(_sel)
		_light = to if _light < 0 else lerpf(_light, to, k)
		_sparks.position = Vector2(_light, g + 12)
		_sparks.visible = true
	else:
		_light = -1
		_sparks.visible = false
	_floor.queue_redraw()

func _draw_floor() -> void:
	var g := _bg.ground()
	if _light >= 0:
		var a := 0.34 + sin(_now * 1.4) * 0.05
		var lit := Color(1, 0.9, 0.6, a)
		var off := Color(1, 0.9, 0.6, 0)
		var y := g + 22
		# facho: claro no meio, some nas bordas e no alto
		for e in [-1, 1]:
			_floor.draw_polygon(PackedVector2Array([Vector2(_light, 40), Vector2(_light + e * 60, 40), Vector2(_light + e * 120, y), Vector2(_light, y)]), PackedColorArray([off, off, off, lit]))
		_floor.draw_set_transform(Vector2(_light, g + 16), 0, Vector2(1, 0.16))
		_floor.draw_circle(Vector2.ZERO, 95, Color(1, 0.83, 0.3, 0.28))
		_floor.draw_arc(Vector2.ZERO, 95, 0, TAU, 48, Color(1, 0.9, 0.54, 0.9), 6, true)
	for i in _spots.size():
		var s: Dictionary = _spots[i]
		_floor.draw_set_transform(Vector2(_x(i), g + 4 + (s.scale - SMALL) / (BIG - SMALL) * 12), 0, Vector2(1, 0.2))
		_floor.draw_circle(Vector2.ZERO, 15 * s.scale, Color(0, 0, 0, 0.35))
	_floor.draw_set_transform(Vector2.ZERO)
