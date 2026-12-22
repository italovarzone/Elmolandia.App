class_name CreateScreen extends Control
## Criação do herói: classe, nome e aparência, com o boneco ao vivo.

signal back
signal created(name: String)

var _helmet := "guerreiro"
var _look := {}
var _name := ""
var _err: Label
var _busy := false
var _hero: HeroPreview
var _classes: HBoxContainer
var _fields: VBoxContainer
var _about: Label

func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)

func _ready() -> void:
	_look = State.random_look()
	add_child(Backdrop.new())
	_hero = HeroPreview.new(_helmet, _look, "00000", 2.9, 190)
	_hero.moving = true
	_classes = Ui.row([], 6)
	_about = Ui.hint("", 14, Ui.TEXT)
	_about.custom_minimum_size.y = 62
	var f := Ui.field(t("Nome do herói"), "", 14)
	f.text_changed.connect(func(v): _name = v)
	_err = Ui.hint(t("3 a 14 letras ou números, sem espaços. Precisa ser único."), 13)
	var left := Ui.card(Ui.col([_hero, _classes, _about, f, _err, Ui.row([Ui.btn(t("Voltar"), "madeira", back.emit), Ui.grow(Ui.btn(t("Criar herói"), "verde", _go, 19))])], 7), Ui.BORDER, Color(Ui.WOOD, 0.94), 14)
	left.size_flags_horizontal = SIZE_FILL
	left.custom_minimum_size.x = 400
	_fields = Ui.col([], 8)
	var right := Ui.card(Ui.col([Ui.row([Ui.title(t("Aparência"), 20), Ui.spacer(), Ui.btn(t("Aleatório"), "roxo", func():
		_look = State.random_look()
		_paint(true), 15)]), Ui.scroll(_fields)], 8), Ui.BORDER, Color(Ui.WOOD, 0.94), 14)
	var s := Ui.safe(self)
	var r := Ui.row([left, right], 14)
	r.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	r.offset_left = s.x + 6
	r.offset_right = -s.y - 6
	r.offset_top = 10
	r.offset_bottom = -10
	add_child(r)
	_paint(true)

func _paint(all := false) -> void:
	_hero.hero.dress(_helmet, _look, "00000")
	if not all: return
	for k in _classes.get_children() + _fields.get_children(): k.queue_free()
	for h in Db.HELMET_ORDER:
		var b := Ui.grow(Ui.btn(t({"guerreiro": "Guerreiro", "arqueiro": "Arqueiro", "mago": "Mago"}[h]), "ouro" if h == _helmet else "madeira", func():
			_helmet = h
			_paint(true), 15))
		b.icon = Art.item_icon("eq_%s_1_elmo" % h)
		b.add_theme_constant_override("icon_max_width", 26)
		_classes.add_child(b)
	_about.text = "%s: %s" % [Db.helmets[_helmet].name, Db.helmets[_helmet].description]
	for f in Db.looks: _fields.add_child(_field(f))

func _field(f: Dictionary) -> Control:
	var name_ := Ui.label(f.label, 15, Ui.FOCUS)
	name_.custom_minimum_size.x = 130
	var set_ := func(i):
		_look[f.key] = i
		_paint()
	if f.has("colors"):
		var row := Ui.flow([], 6)
		for i in f.colors.size():
			var b := Button.new()
			b.custom_minimum_size = Vector2(42, 38)
			b.focus_mode = FOCUS_NONE
			b.mouse_filter = MOUSE_FILTER_PASS
			var paint := func():
				var on: bool = _look[f.key] == i
				for st in ["normal", "hover", "pressed"]: b.add_theme_stylebox_override(st, Ui.box(Art.rgb(int(f.colors[i])), Ui.GOLD if on else Ui.WOOD3, 4 if on else 2, 9, 0))
			paint.call()
			b.set_meta("paint", paint)
			b.pressed.connect(func():
				Settings.buzz(8)
				set_.call(i)
				for k in row.get_children(): k.get_meta("paint").call())
			row.add_child(b)
		return Ui.row([name_, row], 10)
	var n: int = f.options.size()
	var val := Ui.label(f.options[_look[f.key]], 16)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val.custom_minimum_size.x = 190
	var step := func(d):
		set_.call((_look[f.key] + d + n) % n)
		val.text = f.options[_look[f.key]]
	return Ui.row([name_, Ui.btn("◀", "madeira", step.bind(-1)), val, Ui.btn("▶", "madeira", step.bind(1))], 10)

func _go() -> void:
	if _busy: return
	_busy = true
	var r := await Api.create_character(_name.strip_edges(), _helmet, _look)
	_busy = false
	if not is_inside_tree(): return
	if r.ok: created.emit(r.data.name)
	else:
		_err.text = r.error
		_err.add_theme_color_override("font_color", Ui.DANGER)
		Sfx.play("error")
