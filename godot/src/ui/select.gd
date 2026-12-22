class_name SelectScreen extends Control
## Escolha do personagem.

signal create
signal leave
signal play

const LIMIT := 6
var _msg := ""
var _bad := false
var _list: Variant = null
var _busy := false
var _root: Control
var _class := {}

func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)

func _init(msg := "") -> void:
	_msg = msg

func _ready() -> void:
	add_child(Backdrop.new("floresta"))
	_render()
	_load()

func _load() -> void:
	var r := await Api.list_characters()
	if not is_inside_tree(): return
	if r.ok: _list = r.data
	else: _say(r.error, true)
	_render()

func _say(s: String, bad := false) -> void:
	_msg = s
	_bad = bad

func _card(c: Dictionary) -> Control:
	var cls: String = _class.get(c.id, c.current)
	var gear: Dictionary = c.get("gear", {})
	var k := [HeroPreview.new(cls, State.clamp_look(c.appearance), gear.get(cls, "00000") if gear.get(cls) else "00000", 2.2, 160), Ui.label(c.name, 20, Ui.GOLD, false, true),
		Ui.label("%s · %s" % [Db.helmets[cls].name, t("Nv {n}", {"n": int(c.level)})], 15), Ui.label(Db.zone_name(Db.normalize_zone(c.zone)), 13, Ui.MUTED), Ui.price(c.gold, 15)]
	for x in k:
		if x is Label: x.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		x.size_flags_horizontal = SIZE_SHRINK_CENTER if not x is Label else SIZE_FILL
	if c.owned.size() > 1:
		k.append(Ui.row(c.owned.map(func(h): return Ui.slot({"id": "eq_%s_1_elmo" % h}, func():
			_class[c.id] = h
			_render(), 40, h == cls)), 4))
	var go := Ui.btn(t("Jogar"), "verde", func():
		if _busy: return
		_busy = true
		var r := await State.load_character(str(c.id), cls)
		_busy = false
		if not is_inside_tree(): return
		if r.ok:
			Settings.last_char = str(c.id)
			Settings.save()
			play.emit()
		else:
			_say(r.error, true)
			_render(), 20)
	k.append(go)
	k.append(Ui.btn(t("Excluir"), "link", func():
		if _busy or not await Ui.ask(t("Excluir {name} para sempre? Todo o progresso dele será perdido.", {"name": c.name}), t("Excluir")): return
		_busy = true
		var r := await Api.delete_character(str(c.id))
		_busy = false
		if not is_inside_tree(): return
		_say(t("{name} foi excluído.", {"name": c.name}) if r.ok else r.error, not r.ok)
		_load(), 13))
	var p := Ui.card(Ui.col(k, 3), Ui.BORDER if str(c.id) == Settings.last_char else Ui.WOOD3, Color(Ui.WOOD, 0.93), 12)
	p.custom_minimum_size.x = 230
	p.size_flags_horizontal = SIZE_SHRINK_CENTER
	return p

func _render() -> void:
	if is_instance_valid(_root): _root.queue_free()
	var top := Ui.row([Ui.stroke(Ui.label(t("Olá, {username}!", {"username": Api.username}), 26, Ui.GOLD, false, true), 8), Ui.stroke(Ui.label(t("Escolha um herói ou crie um novo."), 16), 5), Ui.spacer(), Ui.btn(t("Sair da conta"), "madeira", leave.emit)], 14)
	var cards := []
	if _list == null:
		cards.append(Ui.stroke(Ui.label("" if _bad else t("Carregando personagens..."), 18)))
		if _bad:
			var again := Ui.btn(t("Tentar de novo"), "azul", func():
				_say("")
				_render()
				_load())
			again.size_flags_vertical = SIZE_SHRINK_CENTER
			cards.append(again)
	else:
		var l: Array = _list.duplicate()
		l.sort_custom(func(a, b): return str(a.id) == Settings.last_char and str(b.id) != Settings.last_char)
		for c in l: cards.append(_card(c))
		if l.size() < LIMIT:
			var b := Ui.btn(t("+ Criar personagem"), "azul", create.emit, 18)
			b.custom_minimum_size = Vector2(230, 120)
			b.size_flags_vertical = SIZE_SHRINK_CENTER
			cards.append(b)
	var line := Ui.row(cards, 14)
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.size_flags_horizontal = SIZE_EXPAND_FILL
	line.size_flags_vertical = SIZE_EXPAND_FILL
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.scroll_deadzone = 14
	sc.size_flags_vertical = SIZE_EXPAND_FILL
	line.mouse_filter = MOUSE_FILTER_PASS
	sc.add_child(line)
	var m := Ui.stroke(Ui.label(_msg, 16, Ui.DANGER if _bad else Ui.OK))
	m.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root = Ui.col([top, sc, m], 8)
	var s := Ui.safe(self)
	_root.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_root.offset_left = s.x + 8
	_root.offset_right = -s.y - 8
	_root.offset_top = 10
	_root.offset_bottom = -8
	add_child(_root)
