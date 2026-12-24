class_name CreateScreen extends Control
## Criação do herói em dois passos: primeiro a classe, com cada um mostrando o golpe; depois nome e aparência.

signal back
signal created(c: Dictionary)

## [classe, o que ela é, nível de dificuldade, alcance de 0 a 1]
const ABOUT := {
	"guerreiro": ["Luta de perto e aguenta mais pancada.", "Boa para começar", 0.35],
	"arqueiro": ["Ataca de longe e é a mais veloz.", "Dificuldade média", 1.0],
	"mago": ["Magia forte de longe, mas gasta mana.", "Para quem já tem prática", 0.88],
}
const GROUPS := [
	["Rosto", ["skin", "eyes", "eyeColor", "brows", "beard", "glasses"]],
	["Cabelo", ["hair", "hairColor"]],
	["Roupa", ["outfit", "tunic", "pants", "boots", "cape"]],
]

var _helmet := "guerreiro"
var _look := {}
var _name := ""
var _err: Label
var _busy := false
var _hero: HeroPreview
var _fields: VBoxContainer
var _tabs: HBoxContainer
var _group := 0
var _step := 0
var _body: Control
var _cards := {}

## Um herói que ataca sem parar, com a flecha ou a bola de fogo saindo.
class Fighter extends HeroPreview:
	var cls := ""
	var _t := 0.0
	var _n := 0
	func _init(h: String, look: Dictionary) -> void:
		cls = h
		_t = {"guerreiro": 0.0, "arqueiro": 0.5, "mago": 1.0}[h]
		super(h, look, "00000", 2.7, 158)
	func _process(d: float) -> void:
		super(d)
		hero.position.x -= 34
		var was := _t
		_t += d
		if int(_t / 1.1) != int(was / 1.1):
			_n += 1
			match cls:
				"guerreiro":
					if _n % 2: hero.swing(-175.0, -15, 170, 220)
					else: hero.swing(-10.0, -170, 170, 220)
					hero.squash(1.12, 0.92)
				"arqueiro": hero.swing(-60.0, -90, 80, 420)
				_: hero.swing(-150.0, -95, 130, 380)
		queue_redraw()
	func _draw() -> void:
		draw_set_transform(Vector2(size.x / 2 - 34, size.y - 9), 0, Vector2(1, 0.25))
		draw_circle(Vector2.ZERO, 17 * zoom, Color(0, 0, 0, 0.35))
		var f := fposmod(_t, 1.1) - 0.1
		var from := Vector2(size.x / 2, size.y - 62)
		if cls == "guerreiro":
			if f < 0 or f > 0.22: return
			draw_set_transform(from + Vector2(-26, 0))
			draw_arc(Vector2.ZERO, 74, -1.2 + f * 2, 0.5 + f * 2, 20, Color(1, 1, 1, 0.8 * (1 - f / 0.22)), 7, true)
		elif f > 0 and f < 0.55:
			var tx := Art.tex("flecha" if cls == "arqueiro" else "bola_fogo")
			var s := tx.get_size() * (1.0 if cls == "arqueiro" else 0.8)
			draw_set_transform(from + Vector2(20 + f * 260, 0))
			draw_texture_rect(tx, Rect2(-s / 2, s), false, Color(1, 1, 1, clampf((0.55 - f) * 8, 0, 1)))

func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)

func _ready() -> void:
	_look = State.random_look()
	add_child(Backdrop.new())
	_render()

func _render() -> void:
	if is_instance_valid(_body): _body.queue_free()
	_body = _classes() if _step == 0 else _looks()
	var s := Ui.safe(self)
	_body.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_body.offset_left = s.x + 6
	_body.offset_right = -s.y - 6
	_body.offset_top = 10
	_body.offset_bottom = -10
	add_child(_body)

func go_back() -> void:
	if _busy: return
	if _step == 0: back.emit()
	else:
		_step = 0
		_render()

func _head(text: String, right: Control = null) -> Control:
	var n := Ui.stroke(Ui.label(t("Passo {n} de 2", {"n": _step + 1}), 15, Ui.TEXT, false, true), 6)
	var h := Ui.stroke(Ui.label(text, 30, Ui.GOLD, false, true), 11)
	return Ui.row([Ui.btn(t("Voltar"), "madeira", go_back), Ui.gap(4), h, n, Ui.spacer(), right], 12)

# ---------- passo 1: a classe ----------

func _classes() -> Control:
	_cards.clear()
	var l := []
	for h in Db.HELMET_ORDER:
		var top := HeroRow.new()
		top.add_child(Fighter.new(h, _look))
		top.get_child(0).set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		var d: Dictionary = Db.helmets[h]
		var name_ := Ui.label(t({"guerreiro": "Guerreiro", "arqueiro": "Arqueiro", "mago": "Mago"}[h]), 24, Ui.TEXT, false, true)
		var level := Ui.label(t(ABOUT[h][1]), 14, Ui.OK if h == "guerreiro" else Ui.FOCUS, false, true)
		var text := Ui.hint(t(ABOUT[h][0]), 15, Ui.TEXT)
		text.custom_minimum_size.y = 44
		for x in [name_, level, text]: x.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var c := Ui.card(Ui.col([top, name_, level, text,
			_meter(t("Vida"), d.baseHp / 120.0, Color("#e0483e")), _meter(t("Dano"), d.baseAtk / 17.0, Color("#f0a030")),
			_meter(t("Alcance"), ABOUT[h][2], Color("#4a90e0")), _meter(t("Velocidade"), (d.speed - 150) / 95.0, Color("#4fb05a"))], 3), Ui.WOOD3, Color(Ui.WOOD, 0.94), 12)
		var b := Button.new()
		b.flat = true
		b.focus_mode = FOCUS_NONE
		b.tooltip_text = name_.text
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]: b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		b.pressed.connect(_pick.bind(h))
		var box := MarginContainer.new()
		for k in ["left", "right", "top", "bottom"]: box.add_theme_constant_override("margin_" + k, 0)
		box.add_child(c)
		box.add_child(b)
		box.size_flags_horizontal = SIZE_EXPAND_FILL
		_cards[h] = c
		l.append(box)
	var cards := Ui.row(l, 14)
	cards.size_flags_vertical = SIZE_EXPAND_FILL
	_mark()
	var go := Ui.btn(t("Continuar"), "verde", _next, 22)
	go.custom_minimum_size = Vector2(190, 50)
	return Ui.col([_head(t("Escolha sua classe"), go), cards], 10)

class HeroRow extends Control:
	func _init() -> void:
		custom_minimum_size.y = 158
		clip_contents = true
		mouse_filter = MOUSE_FILTER_IGNORE

func _meter(text: String, v: float, c: Color) -> Control:
	var l := Ui.label(text, 14, Ui.TEXT)
	l.custom_minimum_size.x = 86
	var b := Ui.bar(v, c, 11)
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	return Ui.row([l, b], 6)

func _pick(h: String) -> void:
	Settings.buzz(12)
	Sfx.play("tick", {"vol": 0.5})
	_helmet = h
	_mark()

func _mark() -> void:
	for h in _cards:
		var on: bool = h == _helmet
		_cards[h].add_theme_stylebox_override("panel", Ui.box(Color("#5a3d1c", 0.97) if on else Color(Ui.WOOD, 0.9), Ui.GOLD if on else Ui.WOOD3, 5 if on else 2, 14, 12))

func _next() -> void:
	_step = 1
	_render()

# ---------- passo 2: nome e aparência ----------

func _looks() -> Control:
	_hero = HeroPreview.new(_helmet, _look, "00000", 2.9, 172)
	_hero.moving = true
	_hero.clip_contents = true
	var f := Ui.field(t("Nome do herói"), _name, 14)
	f.text_changed.connect(func(v): _name = v)
	_err = Ui.hint(t("3 a 14 letras ou números, sem espaços. Precisa ser único."), 13)
	_err.custom_minimum_size.y = 34
	var left := Ui.card(Ui.col([_hero, Ui.btn(t("Aleatório"), "roxo", func():
		_look = State.random_look()
		_paint(), 15), Ui.label(t("Nome do herói"), 15, Ui.FOCUS), f, _err, Ui.btn(t("Criar e jogar"), "verde", _go, 21)], 7), Ui.BORDER, Color(Ui.WOOD, 0.94), 14)
	left.custom_minimum_size.x = 370
	_tabs = Ui.row([], 8)
	_fields = Ui.col([], 9)
	var right := Ui.card(Ui.col([_tabs, Ui.gap(0, 2), Ui.scroll(_fields)], 8), Ui.BORDER, Color(Ui.WOOD, 0.94), 14)
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	var r := Ui.row([left, right], 14)
	r.size_flags_vertical = SIZE_EXPAND_FILL
	_paint()
	return Ui.col([_head(t("Dê um nome e um visual")), r], 10)

func _paint() -> void:
	_hero.hero.dress(_helmet, _look, "00000")
	for k in _tabs.get_children() + _fields.get_children(): k.queue_free()
	for i in GROUPS.size():
		_tabs.add_child(Ui.grow(Ui.btn(t(GROUPS[i][0]), "ouro" if i == _group else "madeira", func():
			_group = i
			_paint(), 16)))
	for f in Db.looks: if f.key in GROUPS[_group][1]: _fields.add_child(_field(f))

func _field(f: Dictionary) -> Control:
	var name_ := Ui.label(f.label, 15, Ui.FOCUS)
	name_.custom_minimum_size.x = 130
	var set_ := func(i):
		_look[f.key] = i
		_hero.hero.dress(_helmet, _look, "00000")
	if f.has("colors"):
		var row := Ui.flow([], 6)
		for i in f.colors.size():
			var b := Button.new()
			b.custom_minimum_size = Vector2(46, 42)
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
	if not is_inside_tree(): return
	if r.ok:
		created.emit(r.data) # segue ocupada: a tela já vai dar lugar ao jogo
		return
	_busy = false
	_err.text = r.error
	_err.add_theme_color_override("font_color", Ui.DANGER)
	Sfx.play("error")
