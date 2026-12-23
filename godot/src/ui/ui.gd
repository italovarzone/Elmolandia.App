class_name Ui
## Peças da interface: tema de madeira e ouro, textos, botões, slots e confirmações.

const WOOD := Color("#2a1d14")
const WOOD2 := Color("#3a2a1d")
const WOOD3 := Color("#5a4330")
const BORDER := Color("#c9873a")
const GOLD := Color("#ffd34d")
const TEXT := Color("#f4ead8")
const MUTED := Color("#bfae96")
const DANGER := Color("#ff8a7a")
const OK := Color("#9be59a")
const FOCUS := Color("#ffe9a3")
const SKY := Color("#9fe0ff")

static var layer: CanvasLayer ## onde nascem as confirmações
static var _theme: Theme
static var _bold: Font

static func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)

static func bold() -> Font:
	if _bold == null: _bold = load("res://fonts/titulo.woff2")
	return _bold

static func box(bg: Color, border := Color.TRANSPARENT, w := 0, r := 10, pad := 8.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(w)
	s.set_corner_radius_all(r)
	s.set_content_margin_all(pad)
	s.anti_aliasing_size = 0.8
	return s

static func _btn_box(bg: Color, down := false) -> StyleBoxFlat:
	var s := box(bg, bg.darkened(0.45), 2, 10, 0)
	s.border_width_bottom = 2 if down else 5
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 9 if down else 6
	s.content_margin_bottom = 6 if down else 9
	if down: s.expand_margin_top = -3
	return s

const KINDS := {
	"madeira": Color("#6b4a2e"), "verde": Color("#3f8f45"), "azul": Color("#3a6fc4"), "roxo": Color("#7a4bb5"),
	"vermelho": Color("#a83c34"), "ouro": Color("#c98a1e"),
}

static func theme() -> Theme:
	if _theme: return _theme
	var th := Theme.new()
	th.default_font = load("res://fonts/texto.woff2")
	th.default_font_size = 16
	th.set_color("font_color", "Label", TEXT)
	for k in KINDS:
		var n: String = "B_" + k
		var c: Color = KINDS[k]
		th.set_type_variation(n, "Button")
		th.set_stylebox("normal", n, _btn_box(c))
		th.set_stylebox("hover", n, _btn_box(c))
		th.set_stylebox("pressed", n, _btn_box(c.darkened(0.15), true))
		th.set_stylebox("hover_pressed", n, _btn_box(c.darkened(0.15), true))
		th.set_stylebox("disabled", n, _btn_box(c.lerp(Color("#3a332c"), 0.75)))
		th.set_stylebox("focus", n, StyleBoxEmpty.new())
		th.set_font("font", n, bold())
		for f in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			th.set_color(f, n, Color.WHITE)
		th.set_color("font_disabled_color", n, Color(1, 1, 1, 0.45))
		th.set_color("font_outline_color", n, c.darkened(0.6))
		th.set_constant("outline_size", n, 4)
	th.set_type_variation("B_link", "Button")
	for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		var e := StyleBoxEmpty.new()
		e.set_content_margin_all(8)
		th.set_stylebox(st, "B_link", e)
	for f in ["font_color", "font_hover_color", "font_focus_color"]: th.set_color(f, "B_link", FOCUS)
	th.set_color("font_pressed_color", "B_link", GOLD)
	var field := box(Color("#1c130d"), WOOD3, 2, 8, 10)
	th.set_stylebox("normal", "LineEdit", field)
	var fo := field.duplicate()
	fo.border_color = FOCUS
	th.set_stylebox("focus", "LineEdit", fo)
	th.set_color("font_color", "LineEdit", TEXT)
	th.set_color("font_placeholder_color", "LineEdit", Color("#8f8270"))
	var none := StyleBoxEmpty.new()
	for sb in ["VScrollBar", "HScrollBar"]:
		th.set_stylebox("scroll", sb, box(Color(0, 0, 0, 0.25), Color.TRANSPARENT, 0, 4, 3))
		for g in ["grabber", "grabber_highlight", "grabber_pressed"]:
			th.set_stylebox(g, sb, box(BORDER, Color.TRANSPARENT, 0, 4, 3))
	th.set_stylebox("panel", "ScrollContainer", none)
	th.set_stylebox("background", "ProgressBar", box(Color("#1c130d"), Color.TRANSPARENT, 0, 5, 0))
	th.set_stylebox("fill", "ProgressBar", box(GOLD, Color.TRANSPARENT, 0, 5, 0))
	th.set_stylebox("slider", "HSlider", box(Color("#1c130d"), WOOD3, 1, 6, 6))
	th.set_stylebox("grabber_area", "HSlider", box(BORDER, Color.TRANSPARENT, 0, 6, 6))
	th.set_stylebox("grabber_area_highlight", "HSlider", box(GOLD, Color.TRANSPARENT, 0, 6, 6))
	var knob := _disc(30, GOLD, BORDER.darkened(0.3))
	for i in ["grabber", "grabber_highlight", "grabber_disabled"]: th.set_icon(i, "HSlider", knob)
	th.set_stylebox("panel", "TooltipPanel", box(WOOD, BORDER, 2, 8, 8))
	_theme = th
	return th

static func _disc(d: int, c: Color, b: Color) -> Texture2D:
	var im := Image.create(d, d, false, Image.FORMAT_RGBA8)
	var r := d / 2.0
	for y in d:
		for x in d:
			var q := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			var col := b if q > r - 4 else c
			col.a = clampf(r - q, 0, 1)
			im.set_pixel(x, y, col)
	return ImageTexture.create_from_image(im)

# ---------- peças ----------

static func label(text: String, size := 16, color := TEXT, wrap := false, heavy := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if heavy: l.add_theme_font_override("font", bold())
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func hint(text: String, size := 14, color := MUTED) -> Label:
	return label(text, size, color, true)

static func title(text: String, size := 18) -> Label:
	return label(text, size, GOLD, false, true)

## Contorno escuro, para textos sobre o mundo.
static func stroke(l: Label, w := 5) -> Label:
	l.add_theme_constant_override("outline_size", w)
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.04, 0.9))
	return l

static func btn(text: String, kind := "madeira", cb := Callable(), size := 16) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = "B_" + kind
	b.add_theme_font_size_override("font_size", size)
	b.custom_minimum_size.y = 44 if size >= 15 else 38
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	b.pressed.connect(func():
		Settings.buzz(12)
		if kind != "link": Sfx.play("tick", {"vol": 0.5})
		if cb.is_valid(): cb.call())
	return b

static func image(tex: Texture2D, size: float, tint := Color.WHITE) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.custom_minimum_size = Vector2(size, size)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.modulate = tint
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return r

static func monster(id: String, size: float, known := true) -> TextureRect:
	return image(Art.tex(id + "_0"), size, Color.WHITE if known else Color(0, 0, 0, 0.75))

static func coin(size := 18.0) -> TextureRect:
	return image(Art.tex("moeda"), size)

static func price(n: Variant, size := 16) -> HBoxContainer:
	return row([coin(size + 3), label(n if n is String else Db.num(n), size, GOLD, false, true)], 4)

static func _add(c: Container, kids: Array) -> void:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in kids:
		if k: c.add_child(k)

static func row(kids: Array, sep := 8, expand := false) -> HBoxContainer:
	var c := HBoxContainer.new()
	c.add_theme_constant_override("separation", sep)
	if expand: c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add(c, kids)
	return c

static func col(kids: Array, sep := 6, expand := true) -> VBoxContainer:
	var c := VBoxContainer.new()
	c.add_theme_constant_override("separation", sep)
	if expand: c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add(c, kids)
	return c

static func flow(kids: Array, sep := 6) -> HFlowContainer:
	var c := HFlowContainer.new()
	c.add_theme_constant_override("h_separation", sep)
	c.add_theme_constant_override("v_separation", sep)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add(c, kids)
	return c

static func grid(cols: int, kids: Array, sep := 6) -> GridContainer:
	var c := GridContainer.new()
	c.columns = cols
	c.add_theme_constant_override("h_separation", sep)
	c.add_theme_constant_override("v_separation", sep)
	_add(c, kids)
	return c

static func gap(w := 0.0, h := 0.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, h)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c

static func spacer() -> Control:
	var c := gap()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

static func spacer_y() -> Control:
	var c := gap()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c

static func grow(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

## Cartão: caixa de madeira clara com conteúdo.
static func card(kid: Control, border := WOOD3, bg := WOOD2, pad := 10.0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(bg, border, 2, 10, pad))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_PASS
	p.add_child(kid)
	return p

static func scroll(kid: Control) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.scroll_deadzone = 14
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_right", 12)
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.mouse_filter = Control.MOUSE_FILTER_PASS
	m.add_child(kid)
	s.add_child(m)
	return s

static func bar(value: float, color: Color, h := 10.0) -> ProgressBar:
	var b := ProgressBar.new()
	b.max_value = 1
	b.step = 0
	b.value = clampf(value, 0, 1)
	b.show_percentage = false
	b.custom_minimum_size.y = h
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_theme_stylebox_override("fill", box(color, Color.TRANSPARENT, 0, 5, 0))
	return b

static func field(ph: String, text := "", max_len := 0, secret := false) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = ph
	e.text = text
	e.max_length = max_len
	e.secret = secret
	e.custom_minimum_size.y = 46
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e.context_menu_enabled = false
	return e

static func num_field(text: String, w := 90.0) -> LineEdit:
	var e := field("", text, 9)
	e.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER
	e.custom_minimum_size.x = w
	e.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	e.focus_entered.connect(func(): e.select_all.call_deferred())
	return e

static func int_of(e: LineEdit) -> int:
	return maxi(0, int(e.text.strip_edges()))

## Slot quadrado de item (null = vazio).
static func slot(s: Variant, cb: Callable, size := 56.0, selected := false, dim := false, ghost: Texture2D = null) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(size, size)
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_filter = Control.MOUSE_FILTER_PASS
	var tier := rarity(s.id) if s else WOOD3
	var bg := Color("#1f150e") if not s else Color("#1f150e").lerp(tier, 0.22)
	var n := box(bg, GOLD if selected else tier, 3 if selected else 2, 9, 4)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", n)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("disabled", n)
	b.add_theme_stylebox_override("pressed", box(bg.lightened(0.15), GOLD, 3, 9, 4))
	var tex: Texture2D = Art.item_icon(s.id) if s else ghost
	if tex:
		var im := image(tex, 10, Color.WHITE if s else Color(1, 1, 1, 0.22))
		im.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
		if dim: im.modulate.a = 0.35
		b.add_child(im)
	if s and int(s.get("qty", 1)) > 1:
		var l := stroke(label(str(int(s.qty)), 14, Color.WHITE, false, true), 5)
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 3)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		b.add_child(l)
	b.pressed.connect(func():
		Settings.buzz(10)
		cb.call())
	return b

## Cor da borda pela raridade: peças melhores brilham mais.
static func rarity(id: String) -> Color:
	var g = Db.gear.get(id)
	if g == null: return WOOD3
	return [Color("#8a8f98"), Color("#5fae57"), Color("#4a8fe0"), Color("#a060e0"), Color("#f0a030")][clampi((int(g.tier) - 1) / 2, 0, 4)]

static func style(c: Control, name_: String, sb: StyleBox) -> Control:
	c.add_theme_stylebox_override(name_, sb)
	return c

static func gear_stats(s: Dictionary) -> String:
	var out := []
	var pct := func(v): return "%s%%" % str(snappedf(v * 100, 0.1)).trim_suffix(".0")
	if s.get("atk", 0): out.append(t("+{n} ataque", {"n": Db.num(s.atk)}))
	if s.get("hp", 0): out.append(t("+{n} vida", {"n": Db.num(s.hp)}))
	if s.get("mp", 0): out.append(t("+{n} mana", {"n": Db.num(s.mp)}))
	if s.get("def", 0): out.append(t("-{n} dano recebido", {"n": pct.call(s.def)}))
	if s.get("speed", 0): out.append(t("+{n} velocidade", {"n": pct.call(s.speed)}))
	if s.get("crit", 0): out.append(t("+{n} crítico", {"n": pct.call(s.crit)}))
	return " · ".join(out)

static func pct(v: float) -> String:
	return "%d%%" % roundi(v * 100)

## Margens do recorte da câmera e cantos, já na escala do jogo.
static func safe(c: Node) -> Vector2:
	if not OS.has_feature("mobile"): return Vector2(10, 10)
	var r := DisplayServer.get_display_safe_area()
	var w := DisplayServer.window_get_size()
	var k: float = c.get_viewport().get_visible_rect().size.y / maxf(1, w.y)
	return Vector2(maxf(10, r.position.x * k + 4), maxf(10, (w.x - r.end.x) * k + 4))

## Pergunta sim/não. Uso: if await Ui.ask("Excluir?", "Excluir"): ...
static func ask(text: String, yes := "OK", kind := "vermelho") -> bool:
	var a := Ask.new(text, yes, kind)
	layer.add_child(a)
	return await a.done

## Pede um texto curto. Devolve o texto, ou null se a pessoa desistir. `check` devolve o erro, ou vazio.
static func ask_text(text: String, value: String, ph: String, max_len: int, yes: String, no: String, check: Callable) -> Variant:
	var a := Ask.new(text, yes, "verde", field(ph, value, max_len), no, check)
	layer.add_child(a)
	a.field.grab_focus()
	a.field.select_all()
	return a.value if await a.done else null

class Ask extends Control:
	signal done(v: bool)
	var field: LineEdit
	var value := ""
	var _check: Callable
	var _err: Label
	func _init(text: String, yes: String, kind: String, f: LineEdit = null, no_text := "", check := Callable()) -> void:
		field = f
		_check = check
		theme = Ui.theme()
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		var bg := ColorRect.new()
		bg.color = Color(0, 0, 0, 0.6)
		bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		add_child(bg)
		var c := CenterContainer.new()
		c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		add_child(c)
		var l := Ui.label(text, 17, Ui.TEXT, true)
		l.custom_minimum_size.x = 420
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if field:
			_err = Ui.label("", 14, Ui.DANGER, true)
			_err.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			field.text_submitted.connect(func(_v): _end(true))
		var no := Ui.grow(Ui.btn(no_text if no_text else Ui.t("Cancelar"), "madeira", _end.bind(false)))
		var ok := Ui.grow(Ui.btn(yes, kind, _end.bind(true)))
		c.add_child(Ui.card(Ui.col([l, field, _err, Ui.gap(0, 6), Ui.row([no, ok], 12)], 8), Ui.BORDER, Ui.WOOD, 20))
	func _end(v: bool) -> void:
		if v and field:
			value = " ".join(field.text.split(" ", false))
			_err.text = _check.call(value)
			if _err.text: return
		done.emit(v)
		queue_free()
	func _unhandled_key_input(e: InputEvent) -> void:
		if e.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			_end(false)
