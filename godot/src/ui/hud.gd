class_name Hud extends Control
## Barras do herói, botões do topo, mensagens e avisos.

signal open(what: String)
signal shown

var world: World
var touch := TouchPad.new()
var _card := HeroCard.new()
var _log: VBoxContainer
var _menu: HBoxContainer
var _zone: Label
var _net: Label
var _buff: Label
var _fps: Label
var _banner: Label
var _toasts: VBoxContainer
var _lines := []
var shop_on := false
var _btns := {}
var _tick := 0.0
var _buff_on := false

class HeroCard extends Control:
	var hp := 1.0
	var mp := 1.0
	var xp := 0.0
	var ghost := 1.0 ## vida perdida que escorre devagar
	var _last := []
	func _init() -> void:
		size = Vector2(300, 96)
		custom_minimum_size = size
		mouse_filter = MOUSE_FILTER_STOP
	func _process(d: float) -> void:
		var k := minf(1, d * 12)
		var h := clampf(State.hp / State.max_hp, 0, 1)
		var m := clampf(State.mp / State.max_mp, 0, 1)
		var x := 1.0 if State.level >= Db.MAX_LEVEL else clampf(float(State.progress.xp) / State.xp_needed, 0, 1)
		hp = lerpf(hp, h, k)
		mp = lerpf(mp, m, k)
		xp = lerpf(xp, x, k * 0.6)
		ghost = maxf(hp, ghost - d * 0.35)
		var now := [snappedf(hp, 0.002), snappedf(mp, 0.002), snappedf(xp, 0.002), snappedf(ghost, 0.004), ceili(State.hp), floori(State.mp), State.data.gold, State.level, State.gear_key, State.attr_points, State.power_points]
		if now != _last:
			_last = now
			queue_redraw()
	func _draw() -> void:
		var f := Ui.bold()
		draw_style_box(Ui.box(Color(0.09, 0.06, 0.05, 0.72), Color(Ui.BORDER, 0.8), 2, 14, 0), Rect2(26, 2, 272, 90))
		var c := Art.rgb(int(State.helmet.color))
		draw_circle(Vector2(34, 40), 35, Ui.BORDER.darkened(0.3), true, -1, true)
		draw_circle(Vector2(34, 40), 32, c.darkened(0.45), true, -1, true)
		draw_circle(Vector2(34, 34), 24, Color(c, 0.5), true, -1, true)
		var ic := Art.item_icon("eq_%s_%d_elmo" % [State.data.current, maxi(1, _tier())])
		var s := ic.get_size()
		s *= 46.0 / maxf(s.x, s.y)
		draw_texture_rect(ic, Rect2(Vector2(34, 38) - s / 2, s), false)
		draw_style_box(Ui.box(Color("#d99a26"), Color("#5a3a10"), 2, 9, 0), Rect2(13, 64, 42, 22))
		_txt(f, str(State.level), Vector2(13, 81), 42, 17)
		_txt(f, State.character.name, Vector2(78, 20), 150, 15, HORIZONTAL_ALIGNMENT_LEFT, Color("#fff7c2"))
		_bar(Vector2(76, 26), 214, 18, hp, Color("#e0414f"), "%d/%d" % [ceili(State.hp), roundi(State.max_hp)], ghost)
		_bar(Vector2(76, 47), 214, 14, mp, Color("#3f7fe0"), "%d/%d" % [floori(State.mp), roundi(State.max_mp)])
		_bar(Vector2(76, 64), 214, 7, xp, Color("#e6c34d"), "")
		draw_texture_rect(Art.tex("moeda"), Rect2(76, 74, 16, 16), false)
		_txt(f, Db.num(State.data.gold), Vector2(96, 88), 110, 15, HORIZONTAL_ALIGNMENT_LEFT, Ui.GOLD)
		var up := State.attr_points + State.power_points
		if up > 0: _txt(f, "★ +%d" % up, Vector2(200, 88), 88, 15, HORIZONTAL_ALIGNMENT_RIGHT, Ui.FOCUS)
	func _tier() -> int:
		var id = State.equipped.get("elmo")
		return int(Db.gear[id].tier) if id else 1
	func _txt(f: Font, s: String, at: Vector2, w: float, fs: int, al := HORIZONTAL_ALIGNMENT_CENTER, c := Color.WHITE) -> void:
		draw_string_outline(f, at, s, al, w, fs, 5, Color(0, 0, 0, 0.75))
		draw_string(f, at, s, al, w, fs, c)
	func _bar(at: Vector2, w: float, h: float, v: float, c: Color, s: String, g := 0.0) -> void:
		draw_style_box(Ui.box(Color(0.05, 0.03, 0.03, 0.95), Color(0, 0, 0, 0.7), 1, int(h / 2), 0), Rect2(at, Vector2(w, h)))
		var r := int(h / 2) - 1
		if g > v + 0.004: draw_style_box(Ui.box(Color("#ffd0a0"), Color.TRANSPARENT, 0, r, 0), Rect2(at + Vector2(1, 1), Vector2(maxf(h, (w - 2) * g), h - 2)))
		if v > 0.004:
			var wd := maxf(h - 2, (w - 2) * v)
			draw_style_box(Ui.box(c, Color.TRANSPARENT, 0, r, 0), Rect2(at + Vector2(1, 1), Vector2(wd, h - 2)))
			if h > 8: draw_style_box(Ui.box(Color(1, 1, 1, 0.22), Color.TRANSPARENT, 0, 3, 0), Rect2(at + Vector2(5, 3), Vector2(maxf(2, wd - 9), h * 0.24)))
		if s: _txt(Ui.bold(), s, at + Vector2(0, h / 2 + 5), w, 13)

func _init() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = Ui.theme()

func _ready() -> void:
	touch.ui = self
	add_child(touch)
	add_child(_card)
	_card.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: open.emit("atributos"))
	_log = Ui.col([], 1, false)
	add_child(_log)
	_menu = Ui.row([], 8)
	add_child(_menu)
	for m in [["chat", "chat"], ["loja", "elmoney"], ["amigos", "amigos"], ["missoes", "missoes"], ["poderes", "poderes"], ["inventario", "inventario"], ["opcoes", "opcoes"]]:
		_menu.add_child(_top_btn(m[0], m[1]))
	_zone = Ui.stroke(Ui.label("", 18, Ui.SKY, false, true))
	_net = Ui.stroke(Ui.label("", 13, Color("#c8c8d0")), 4)
	_buff = Ui.stroke(Ui.label("", 17, Color("#ff9f8a"), false, true))
	_fps = Ui.stroke(Ui.label("", 13, Ui.OK), 4)
	for l in [_zone, _net, _buff, _fps]: add_child(l)
	_banner = Ui.stroke(Ui.label("", 40, Color("#fff3c4"), false, true), 12)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.modulate.a = 0
	add_child(_banner)
	_toasts = Ui.col([], 8, false)
	add_child(_toasts)
	State.message.connect(say)
	State.synced.connect(func(s): say(s, Color("#aaaaaa")))
	State.changed.connect(badges)
	Net.status.connect(func(_o): badges())
	resized.connect(_place)
	_place()
	badges()

func _place() -> void:
	var s := Ui.safe(self)
	_card.position = Vector2(s.x, 8)
	_log.position = Vector2(s.x + 4, 112)
	_log.size.x = 440
	_menu.reset_size()
	_menu.position = Vector2(size.x - s.y - _menu.get_combined_minimum_size().x, 8)
	_toasts.position = Vector2(size.x - s.y - 330, 70)
	_toasts.size.x = 330
	_banner.position = Vector2(0, 120)
	_banner.size = Vector2(size.x, 60)

func _top_btn(id: String, ic: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(48, 48)
	b.focus_mode = FOCUS_NONE
	b.tooltip_text = id
	b.icon = Art.icon(ic)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", 28)
	var n := Ui.box(Color(0.16, 0.11, 0.08, 0.82), Ui.BORDER, 2, 13, 0)
	for st in ["normal", "hover", "focus"]: b.add_theme_stylebox_override(st, n)
	b.add_theme_stylebox_override("pressed", Ui.box(Ui.BORDER.darkened(0.2), Ui.GOLD, 2, 13, 0))
	b.pressed.connect(func():
		Settings.buzz(12)
		open.emit(id))
	_btns[id] = b
	return b

func badges() -> void:
	_btns.chat.visible = Net.online
	_btns.loja.visible = shop_on
	_btns.amigos.visible = not Api.local
	var ready := 0
	for id in State.data.quests.active: if State.quest_status(Db.quest(id)) == "pronta": ready += 1
	for x in [["missoes", ready if ready else State.data.quests.active.size()], ["poderes", State.power_points], ["inventario", State.attr_points]]:
		var b: Button = _btns[x[0]]
		if b.get_meta("n", -1) == x[1]: continue
		b.set_meta("n", x[1])
		for k in b.get_children(): k.queue_free()
		if x[1]: b.add_child(Modal.badge(x[1]))
	_place()

## Um toque aqui é da interface, não do jogo?
func covers(p: Vector2) -> bool:
	if _card.get_global_rect().has_point(p) or _menu.get_global_rect().grow(6).has_point(p): return true
	for x in _toasts.get_children(): if x.get_global_rect().has_point(p): return true
	return false

func say(text: String, color := Color.WHITE) -> void:
	for l in _lines:
		if l.text == text and is_instance_valid(l.node) and Time.get_ticks_msec() - l.at < 4500:
			l.n += 1
			l.at = Time.get_ticks_msec()
			l.node.text = "%s (×%d)" % [text, l.n]
			l.node.modulate.a = 1
			return
	var n := Ui.stroke(Ui.label(text, 15, color, true), 5)
	n.custom_minimum_size.x = 440
	_log.add_child(n)
	_lines.append({"text": text, "node": n, "n": 1, "at": Time.get_ticks_msec()})
	while _lines.size() > 6: _lines.pop_front().node.queue_free()

func banner(text: String) -> void:
	_banner.text = text
	_banner.position.y = 132
	var tw := create_tween()
	tw.tween_property(_banner, "modulate:a", 1.0, 0.25)
	tw.parallel().tween_property(_banner, "position:y", 120.0, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_interval(1.3)
	tw.tween_property(_banner, "modulate:a", 0.0, 0.5)

## Aviso com botões. actions: [[texto, tipo, função]]. Devolve o cartão.
func toast(text: String, head := "", actions := [], secs := 8.0, pic: Control = null) -> Control:
	var bs := []
	var c: PanelContainer
	for a in actions:
		bs.append(Ui.grow(Ui.btn(a[0], a[1], func():
			if a[2].is_valid(): a[2].call()
			if is_instance_valid(c): c.queue_free()
			, 14)))
	var body := [Ui.label(head, 15, Ui.GOLD, false, true) if head else null, Ui.hint(text, 14, Ui.TEXT)]
	if bs.size(): body.append(Ui.row(bs, 6))
	c = Ui.card(Ui.row([pic, Ui.col(body, 4)], 10), Ui.BORDER, Color(Ui.WOOD, 0.95), 10)
	c.mouse_filter = MOUSE_FILTER_STOP
	c.custom_minimum_size.x = 330
	_toasts.add_child(c)
	c.modulate.a = 0
	var tw := c.create_tween()
	tw.tween_property(c, "modulate:a", 1.0, 0.2)
	tw.tween_interval(secs)
	tw.tween_property(c, "modulate:a", 0.0, 0.4)
	tw.tween_callback(c.queue_free)
	c.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and actions.is_empty(): c.queue_free())
	while _toasts.get_child_count() > 3: _toasts.get_child(0).free()
	return c

func _process(d: float) -> void:
	_tick -= d
	if _tick > 0: return
	_tick = 0.1
	var now := Time.get_ticks_msec()
	for l in _lines.duplicate():
		var age: float = now - l.at
		if age > 5200:
			_lines.erase(l)
			l.node.queue_free()
		elif age > 4500: l.node.modulate.a = (5200 - age) / 700
	if not is_instance_valid(world) or world.zone.is_empty(): return
	_zone.text = Db.zone_name(world.zone.id)
	var n: int = Net.roster.size() + (0 if Net.roster.has(Net.my_id) else 1)
	_net.text = ("● " + (t("1 jogador aqui") if n == 1 else t("{n} jogadores aqui", {"n": n}))) if Net.online else t("Modo offline") if Api.local else t("○ Multijogador desconectado")
	_net.add_theme_color_override("font_color", Ui.SKY if Net.online else Color("#c8c8d0"))
	# entre o quadro do herói e os botões do topo
	var x0 := _card.position.x + 312
	for l in [_zone, _net]:
		l.reset_size()
		l.position.x = x0
	_zone.position.y = 8
	_net.position.y = 31
	var left := world.buff_until - world.now
	_buff.visible = left > 0
	if left > 0:
		_buff.text = "%s %.1fs" % [t("Grito de Guerra"), left / 1000]
		_buff.reset_size()
		_buff.position = Vector2((size.x - _buff.size.x) / 2, size.y - 104)
	_fps.visible = Settings.show_fps
	if Settings.show_fps:
		_fps.text = "%d FPS" % Engine.get_frames_per_second()
		_fps.position = Vector2(x0, 50)

func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)
