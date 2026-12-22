class_name Dialogue extends Control
## Primeira conversa com um morador: retrato e texto aparecendo aos poucos.

signal finished(ok: bool)

var npc := ""
var _s: Dictionary
var _page := 0
var _shown := 0.0
var _beat := 0
var _text: Label
var _count: Label
var _next: Button

func _init(id: String) -> void:
	npc = id
	_s = Db.stories[id]

func _ready() -> void:
	theme = Ui.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var s := Ui.safe(self)
	var im := Ui.image(Art.tex(Db.npcs[npc].texture + "_0"), 120)
	_text = Ui.label("", 18, Ui.TEXT, true)
	_text.custom_minimum_size.y = 84
	_count = Ui.label("", 14, Ui.MUTED)
	_next = Ui.btn("", "verde", _advance)
	var skip := Ui.btn(Ui.t("Pular"), "link", _end.bind(true), 14)
	var box := Ui.card(Ui.row([im, Ui.col([Ui.row([Ui.label(Db.npcs[npc].name, 20, Ui.GOLD, false, true), Ui.label(_s.role, 14, Ui.MUTED)], 10), _text, Ui.row([_count, Ui.spacer(), skip, _next], 10)], 4)], 16), Ui.BORDER, Ui.WOOD, 14)
	box.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(box)
	box.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
	box.offset_left = maxf(s.x, 90)
	box.offset_right = -maxf(s.y, 90)
	box.offset_bottom = -14
	box.grow_vertical = GROW_DIRECTION_BEGIN
	_start()

func _start() -> void:
	_shown = 0
	_beat = 0
	_text.text = _s.lines[_page]
	_text.visible_characters = 0
	_count.text = "%d/%d" % [_page + 1, _s.lines.size()]
	_next.text = _s.action if _page == _s.lines.size() - 1 else Ui.t("Continuar ▸")

func _process(d: float) -> void:
	var n := _text.text.length()
	if _text.visible_characters >= n: return
	_shown += d * 55
	_text.visible_characters = mini(n, int(_shown))
	if int(_shown / 6) != _beat:
		_beat = int(_shown / 6)
		Sfx.play("tick", {"vol": 0.35, "pitch": _s.pitch})

func _advance() -> void:
	if _text.visible_characters < _text.text.length():
		_shown = 99999
		_text.visible_characters = _text.text.length()
	elif _page < _s.lines.size() - 1:
		_page += 1
		_start()
	else: _end(true)

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed: _advance()

func _end(ok: bool) -> void:
	finished.emit(ok)
	queue_free()
