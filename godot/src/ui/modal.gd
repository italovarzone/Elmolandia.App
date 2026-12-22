class_name Modal extends Control
## Janela do jogo: fundo escuro, moldura, título, abas e conteúdo com rolagem.
## As telas filhas escrevem `build()`; a janela se refaz quando o save muda, sem perder a rolagem.

signal closed

var heading := ""
var icon: Texture2D
var tabs := [] ## [{id, text, badge}]
var tab := ""
var home := "" ## tela principal da janela: as outras ganham um botão de voltar para ela
var max_size := Vector2(980, 510)
var note := ""
var note_bad := false
var watch := true ## refazer quando o estado do jogador muda
var _box := PanelContainer.new()
var _scroll_at := {}
var _sc: ScrollContainer
var _sig := 0
var _note_l: Label
var _dirty := false
var _was_home := false

func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)

func build() -> Control:
	return Control.new()

## O que vai à direita do título (saldo etc.).
func extras() -> Array:
	return []

func _ready() -> void:
	theme = Ui.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.05, 0.62)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(bg)
	var fr := Ui.box(Ui.WOOD, Ui.BORDER, 3, 16, 14)
	fr.shadow_color = Color(0, 0, 0, 0.5)
	fr.shadow_size = 14
	_box.add_theme_stylebox_override("panel", fr)
	add_child(_box)
	resized.connect(_fit)
	_box.minimum_size_changed.connect(func(): _fit.call_deferred())
	_fit()
	_sig = signature()
	if watch: State.changed.connect(_changed)
	render()
	modulate.a = 0
	_box.pivot_offset = _box.size / 2
	_box.scale = Vector2(0.94, 0.94)
	var tw := create_tween().set_parallel()
	tw.tween_property(self, "modulate:a", 1.0, 0.12)
	tw.tween_property(_box, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _fit() -> void:
	var s := Ui.safe(self)
	var room := Vector2(size.x - s.x - s.y, size.y - 16)
	var w := Vector2(minf(max_size.x, room.x), minf(max_size.y, room.y))
	_box.position = Vector2(s.x + (room.x - w.x) / 2, (size.y - w.y) / 2)
	_box.size = w

func signature() -> int:
	var d := State.data
	return [d.gold, d.inventory, d.bank, d.attributes, d.powers, d.equipment, d.quests, d.progress, d.quick].hash()

func _changed() -> void:
	var s := signature()
	if s != _sig:
		_sig = s
		refresh()

func refresh() -> void:
	if not _dirty:
		_dirty = true
		_soon.call_deferred()

## Refaz a janela, mas nunca com o dedo na tela: trocar o botão entre encostar e soltar perderia o toque
## (e cortaria um arrasto no meio). O limite é para o caso de o sistema não avisar que o dedo saiu.
func _soon() -> void:
	var end := Time.get_ticks_msec() + 4000
	while is_inside_tree() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	if _dirty: render()

func say(text: String, bad := false) -> void:
	note = text
	note_bad = bad
	if bad: Sfx.play("error")
	if is_instance_valid(_note_l): _paint_note()
	refresh()

func _paint_note() -> void:
	_note_l.text = note
	_note_l.visible = note != ""
	_note_l.add_theme_color_override("font_color", Ui.DANGER if note_bad else Ui.OK)

func render() -> void:
	_dirty = false
	if not is_inside_tree(): return
	_sig = signature()
	if is_instance_valid(_sc): _scroll_at[_sc.get_meta("tab")] = _sc.scroll_vertical
	for k in _box.get_children():
		_box.remove_child(k)
		k.queue_free()
	var close := Ui.btn("✕", "vermelho", close_it, 18)
	close.custom_minimum_size = Vector2(48, 44)
	if tab == home: _was_home = true
	var back: Button = null
	if home and tab != home:
		back = Ui.btn("←", "madeira", _go.bind(home), 20)
		back.custom_minimum_size = Vector2(56, 44)
	var top := Ui.row([back, Ui.image(icon, 34) if icon else null, Ui.label(heading, 22, Ui.GOLD, false, true), Ui.spacer()] + extras() + [close], 10)
	var all := [top]
	if tabs.size():
		var bs := []
		for x in tabs:
			var b := Ui.grow(Ui.btn(x.text, "ouro" if x.id == tab else "madeira", _go.bind(x.id), 15))
			if x.get("icon"):
				b.icon = Art.icon(x.icon)
				b.add_theme_constant_override("icon_max_width", 20)
			if x.get("badge", 0): b.add_child(badge(x.badge))
			bs.append(b)
		all.append(Ui.row(bs, 6))
	var body := build()
	if body is ScrollContainer or body.has_meta("fixo"):
		body.size_flags_vertical = SIZE_EXPAND_FILL
		all.append(body)
		_sc = body as ScrollContainer
	else:
		_sc = Ui.scroll(body)
		all.append(_sc)
	_note_l = Ui.label("", 15, Ui.OK, true)
	_note_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_paint_note()
	all.append(_note_l)
	_box.add_child(Ui.col(all, 8))
	_fit()
	if _sc:
		_sc.set_meta("tab", tab)
		var at: int = _scroll_at.get(tab, 0)
		if at:
			var sc := _sc
			await get_tree().process_frame
			if is_instance_valid(sc): sc.scroll_vertical = at

static func badge(n: int) -> Control:
	var l := Ui.label(str(n), 13, Color.WHITE, false, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_stylebox_override("normal", Ui.box(Color("#d23c3c"), Color.WHITE, 1, 10, 2))
	l.custom_minimum_size = Vector2(22, 20)
	l.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT)
	l.position = Vector2(-18, -6)
	return l

## Volta uma tela, se a pessoa veio da principal. Devolve se voltou.
func step_back() -> bool:
	if home == "" or tab == home or not _was_home: return false
	_go(home)
	return true

func _go(id: String) -> void:
	if id == tab: return
	tab = id
	note = ""
	refresh()

func close_it() -> void:
	closed.emit()
	queue_free()
