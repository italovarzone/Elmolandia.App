class_name Hud extends Control
## Barras do herói, botões do topo, mensagens e avisos.

signal open(what: String)
signal shown
signal claim(q: Dictionary)

var world: World
var touch := TouchPad.new()
var _card := HeroCard.new()
var _pet := PetChip.new()
var _quest := QuestCard.new()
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
var learning := false ## no tutorial o topo só tem as opções
var coach: Coach
var daily: Daily
var _btns := {}
var _tick := 0.0
var _buff_on := false

class HeroCard extends Control:
	var hp := 1.0
	var mp := 1.0
	var xp := 0.0
	var ghost := 1.0 ## vida perdida que escorre devagar
	var gold := -1.0 ## o número corre até o valor certo
	var elmoney := -1 ## saldo da Loja (-1: loja desligada, não aparece)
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
		var g: int = State.data.gold
		gold = move_toward(gold, g, maxf(1, absf(g - gold) * 5) * d * 2) if gold >= 0 and gold < g else float(g)
		var now := [snappedf(hp, 0.002), snappedf(mp, 0.002), snappedf(xp, 0.002), snappedf(ghost, 0.004), ceili(State.hp), floori(State.mp), int(gold), elmoney, State.level, State.gear_key, State.attr_points, State.power_points]
		if now != _last:
			_last = now
			queue_redraw()
	# primeiro as formas (uma textura só), depois os ícones e por fim os textos: poucas chamadas de desenho
	func _draw() -> void:
		draw_style_box(FRAME, Rect2(26, 2, 272, 90))
		var c := Art.rgb(int(State.helmet.color))
		Sheet.put(self, Sheet.DISC, Vector2(34, 40), 35, Ui.BORDER.darkened(0.3))
		Sheet.put(self, Sheet.DISC, Vector2(34, 40), 32, c.darkened(0.45))
		Sheet.put(self, Sheet.DISC, Vector2(34, 34), 24, Color(c, 0.5))
		_bar(Vector2(76, 26), 214, 18, hp, Color("#e0414f"), ghost)
		_bar(Vector2(76, 47), 214, 14, mp, Color("#3f7fe0"))
		_bar(Vector2(76, 64), 214, 7, xp, Color("#e6c34d"))
		var ic := Art.item_icon("eq_%s_%d_elmo" % [State.data.current, maxi(1, _tier())])
		var s := ic.get_size()
		s *= 46.0 / maxf(s.x, s.y)
		draw_texture_rect(ic, Rect2(Vector2(34, 38) - s / 2, s), false)
		draw_texture_rect(Art.tex("moeda"), Rect2(76, 74, 16, 16), false)
		# o cristal fica logo depois das moedas
		var ex := 100 + Ui.bold().get_string_size(Db.num(int(gold)), HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		if elmoney >= 0: draw_texture_rect(Art.icon("elmoney"), Rect2(ex + 4, 74, 17, 17), false)
		Sheet.pill(self, Rect2(12, 63, 44, 24), Color("#5a3a10"))
		Sheet.pill(self, Rect2(14, 65, 40, 20), Color("#d99a26"))
		var L := HORIZONTAL_ALIGNMENT_LEFT
		var C := HORIZONTAL_ALIGNMENT_CENTER
		var words := [
			[str(State.level), Vector2(13, 81), 42, C, Color.WHITE], [State.character.name, Vector2(78, 20), 212, L, Color("#fff7c2")],
			["%d/%d" % [ceili(State.hp), roundi(State.max_hp)], Vector2(76, 40), 214, C, Color.WHITE], ["%d/%d" % [floori(State.mp), roundi(State.max_mp)], Vector2(76, 59), 214, C, Color.WHITE],
			[Db.num(int(gold)), Vector2(96, 88), 120, L, Ui.GOLD]]
		var up := State.attr_points + State.power_points
		if up > 0: words.append(["★ +%d" % up, Vector2(200, 88), 88, HORIZONTAL_ALIGNMENT_RIGHT, Ui.FOCUS])
		if elmoney >= 0: words.append([Db.num(elmoney), Vector2(ex + 24, 88), 80, L, Ui.SKY])
		var f := Ui.bold()
		for w in words: draw_string_outline(f, w[1], w[0], w[3], w[2], 15, 5, Color(0, 0, 0, 0.75))
		for w in words: draw_string(f, w[1], w[0], w[3], w[2], 15, w[4])
	static var FRAME := Ui.box(Color(0.09, 0.06, 0.05, 0.72), Color(Ui.BORDER, 0.8), 2, 14, 0)
	func _tier() -> int:
		var id = State.equipped.get("elmo")
		return int(Db.gear[id].tier) if id else 1
	func _bar(at: Vector2, w: float, h: float, v: float, c: Color, g := 0.0) -> void:
		Sheet.pill(self, Rect2(at, Vector2(w, h)), Color(0.05, 0.03, 0.03, 0.95))
		var full := Vector2(w - 2, h - 2)
		at += Vector2.ONE
		if g > v + 0.004: Sheet.pill(self, Rect2(at, Vector2(maxf(full.y, full.x * g), full.y)), Color("#ffd0a0"))
		if v <= 0.004: return
		var wd := maxf(full.y, full.x * v)
		Sheet.pill(self, Rect2(at, Vector2(wd, full.y)), c)
		if h > 8 and wd > 14: Sheet.pill(self, Rect2(at + Vector2(4, 2), Vector2(wd - 8, h * 0.24)), Color(1, 1, 1, 0.22))

## O mascote da vez: um toque alterna entre acompanhar e guardado.
class PetChip extends Control:
	var _last := []
	var _busy := false
	func _init() -> void:
		size = Vector2(176, 52)
		mouse_filter = MOUSE_FILTER_STOP
	signal choose ## ainda não escolheu nenhum neste personagem
	func _process(_d: float) -> void:
		var id = State.character.get("pet")
		visible = Pet.row_of(id) >= 0 or not State.pets.is_empty()
		var p := State.pet_of(id)
		var k := [id, State.character.get("petAway"), p.level, p.xp, p.hp, p.get("name")]
		if k != _last:
			_last = k
			queue_redraw()
	func _gui_input(e: InputEvent) -> void:
		if not e is InputEventMouseButton or not e.pressed or _busy: return
		Settings.buzz(12)
		if Pet.row_of(State.character.get("pet")) < 0:
			choose.emit()
			return
		if State.pet_down:
			var r := State.revive_pet()
			State.say(r.text, "#ff9fd0" if r.ok else "#ff9f8a")
			return
		_busy = true
		var err := await State.choose_pet(State.character.pet, not State.character.get("petAway"))
		_busy = false
		if err: State.say(err, "#ff9f8a")
	func _draw() -> void:
		var id = State.character.get("pet")
		var row := Pet.row_of(id)
		if row < 0:
			draw_style_box(HeroCard.FRAME, Rect2(Vector2.ZERO, size))
			draw_multiline_string(Ui.bold(), Vector2(12, 22), Db.t("Escolha um pet para acompanhar"), HORIZONTAL_ALIGNMENT_LEFT, 156, 14, 2, Ui.TEXT)
			return
		var down := State.pet_down
		var away: bool = State.character.get("petAway") == true or down
		draw_style_box(HeroCard.FRAME, Rect2(Vector2.ZERO, size))
		draw_texture_rect_region(Pet.sheet, Rect2(3, 6, 40, 40), Pet.cell(row, 2 if down else 0), Color(1, 1, 1, 0.45 if away else 1.0))
		var f := Ui.bold()
		var at := Vector2(47, 18)
		var text := Db.t("Desmaiado") if down else State.pet_name(id)
		draw_string_outline(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, 122, 14, 4, Color(0, 0, 0, 0.75))
		draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, 122, 14, Color("#ff9f8a") if down else Color("#c8c8d0") if away else Color("#a6f08a"))
		var p := State.pet_of(id)
		Pet.draw_life(self, Rect2(47, 23, 120, 8), State.pet_life_of(id))
		Pet.draw_level(self, Rect2(47, 31, 120, 18), p.level, p.xp)

## A missão da vez, com progresso e a direção. Pronta, um toque aqui recebe a recompensa.
class QuestCard extends Control:
	var g := {}
	var _last := []
	var _blink := 0.0
	func _init() -> void:
		size = Vector2(300, 46)
		mouse_filter = MOUSE_FILTER_STOP
		visible = false
	func update(w: World) -> void:
		g = Guide.current(w)
		visible = not g.is_empty()
		if not visible: return
		var now := [g.q.id, g.n, g.dir, g.zone, g.here]
		if now != _last:
			_last = now
			queue_redraw()
	func _process(d: float) -> void:
		# pronta: brilha para chamar o toque
		if not visible or g.is_empty() or not g.ready:
			modulate = Color.WHITE
			return
		_blink += d * 4
		modulate = Color.WHITE.lerp(Color(1.35, 1.25, 0.95), 0.5 + 0.5 * sin(_blink))
	func _draw() -> void:
		if g.is_empty(): return
		var q: Dictionary = g.q
		draw_style_box(DONE if g.ready else HeroCard.FRAME, Rect2(0, 0, 300, 44))
		var ic: Texture2D = Art.item_icon(q.item) if q.item else Art.tex(q.monsters[0] + "_0") if q.monsters.size() else Art.tex("moeda") if q.kind == "ouro" else Art.icon("missoes")
		var s := ic.get_size()
		s *= 32.0 / maxf(s.x, s.y)
		draw_texture_rect(ic, Rect2(Vector2(25, 22) - s / 2, s), false)
		var f := Ui.bold()
		var what: String = Db.items[q.item].name if q.item else Db.monsters[q.monsters[0]].name if q.monsters.size() == 1 else QuestPanel.kind(q.kind)
		if g.ready:
			_text(f, what, Vector2(48, 18), 240, Ui.TEXT)
			_text(f, Db.t("Toque para receber a recompensa"), Vector2(48, 36), 244, Ui.GOLD)
			return
		var room := 200.0 if g.dir else 240.0
		var count := "%s/%s" % [Db.num(g.n), Db.num(q.goal)]
		var cw := f.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		_text(f, what, Vector2(48, 19), room - cw - 8, Ui.TEXT)
		_text(f, count, Vector2(48 + room - cw, 19), cw + 2, Ui.GOLD)
		if g.zone: _text(f, Db.zone_name(g.zone), Vector2(48, 37), room, Ui.SKY)
		else:
			Sheet.pill(self, Rect2(48, 27, room, 9), Color(0.05, 0.03, 0.03, 0.95))
			var v := clampf(float(g.n) / q.goal, 0, 1)
			if v > 0.02: Sheet.pill(self, Rect2(48, 27, maxf(9, room * v), 9), Ui.GOLD)
		if g.dir:
			var c := Vector2(273, 22)
			var d: float = g.dir
			Sheet.put(self, Sheet.DISC, c, 17, Ui.BORDER)
			draw_colored_polygon([c + Vector2(10 * d, 0), c + Vector2(-5 * d, -9), c + Vector2(-5 * d, 9)], Color.WHITE)
	## Texto numa linha: diminui a letra até caber.
	func _text(f: Font, s: String, at: Vector2, w: float, c: Color) -> void:
		var z := 15
		while z > 10 and f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, z).x > w: z -= 1
		draw_string_outline(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, w, z, 4, Color(0, 0, 0, 0.75))
		draw_string(f, at, s, HORIZONTAL_ALIGNMENT_LEFT, w, z, c)
	static var DONE := Ui.box(Color(0.3, 0.2, 0.05, 0.9), Ui.GOLD, 3, 14, 0)

func _init() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	theme = Ui.theme()

func _ready() -> void:
	touch.ui = self
	add_child(touch)
	add_child(_card)
	_card.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: open.emit("heroi"))
	add_child(_pet)
	_pet.choose.connect(open.emit.bind("pets"))
	add_child(_top_btn("pets", "pets"))
	_btns.pets.add_theme_stylebox_override("normal", Ui.box(Color("#d98f1c"), Ui.GOLD, 2, 13, 0))
	add_child(_quest)
	_quest.gui_input.connect(func(e):
		if not e is InputEventMouseButton or not e.pressed or _quest.g.is_empty(): return
		Settings.buzz(12)
		if _quest.g.ready: claim.emit(_quest.g.q)
		else: open.emit("missoes"))
	_log = Ui.col([], 1, false)
	add_child(_log)
	_menu = Ui.row([], 8)
	add_child(_menu)
	for m in [["chat", "chat"], ["diario", "presente"], ["loja", "elmoney"], ["amigos", "amigos"], ["missoes", "missoes"], ["mapa", "mapa"], ["inventario", "inventario"], ["opcoes", "opcoes"]]:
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
	_pet.position = Vector2(s.x + 308, 52)
	_btns.pets.position = Vector2(s.x + 490, 54)
	_quest.position = Vector2(s.x, 104)
	_log.position = Vector2(s.x + 4, 156 if _quest.visible else 112)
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

## O que o servidor disse da Loja: liga o botão e mostra o saldo no quadro do herói.
func wallet(info: Dictionary) -> void:
	shop_on = info.enabled
	_card.elmoney = int(info.elmoney) if shop_on else -1
	badges()

func badges() -> void:
	_btns.chat.visible = Net.online
	_btns.loja.visible = shop_on
	var pets := State.pets.size() if State.character.id != "" else 0
	_btns.pets.visible = pets > 0
	_btns.diario.visible = daily != null and daily.on
	var ready := 0
	for id in State.data.quests.active: if State.quest_status(Db.quest(id)) == "pronta": ready += 1
	for x in [["diario", daily.ready_count() if daily else 0], ["missoes", ready if ready else State.data.quests.active.size()], ["inventario", State.best_gear().size()], ["pets", pets]]:
		var b: Button = _btns[x[0]]
		if b.get_meta("n", -1) == x[1]: continue
		b.set_meta("n", x[1])
		for k in b.get_children(): k.queue_free()
		if x[1]: b.add_child(Modal.badge(x[1]))
		# aqui é quantos tem, não um aviso
		if x[0] == "pets" and x[1]: b.get_child(-1).add_theme_stylebox_override("normal", Ui.box(Color("#7a3fc0"), Color.WHITE, 1, 10, 2))
	if learning: for b in _menu.get_children(): b.visible = b == _btns.opcoes
	else: for id in ["amigos", "missoes", "mapa", "inventario"]: _btns[id].visible = true
	_place()

## Começa ou termina o tutorial, conforme o lugar.
func teach(on: bool) -> void:
	learning = on
	if is_instance_valid(coach): coach.queue_free()
	coach = null
	if on:
		coach = Coach.new(self)
		add_child(coach)
	else: touch.only([])
	badges()

## Um toque aqui é da interface, não do jogo?
func covers(p: Vector2) -> bool:
	if is_instance_valid(coach) and coach.covers(p): return true
	if _card.get_global_rect().has_point(p) or _menu.get_global_rect().grow(6).has_point(p): return true
	if _pet.visible and _pet.get_global_rect().has_point(p): return true
	if _btns.pets.visible and _btns.pets.get_global_rect().grow(4).has_point(p): return true
	if _quest.visible and _quest.get_global_rect().has_point(p): return true
	for x in _toasts.get_children(): if not x.is_queued_for_deletion() and x.get_global_rect().has_point(p): return true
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

## Aviso com botões. actions: [[texto, tipo, função]]; se a função devolver false, o aviso continua aberto.
## secs 0 = fica até ser respondido. Devolve o cartão (feche com `dismiss`).
func toast(text: String, head := "", actions := [], secs := 8.0, pic: Control = null) -> Control:
	# o cartão nasce antes dos botões: uma lambda guarda o valor que a variável tem quando ela é criada
	var c := Ui.card(Control.new(), Ui.BORDER, Color(Ui.WOOD, 0.95), 10)
	c.get_child(0).free()
	var bs := []
	for a in actions:
		bs.append(Ui.grow(Ui.btn(a[0], a[1], func():
			if c.has_meta("fechado"): return
			c.set_meta("fechado", true)
			var r = a[2].call() if a[2].is_valid() else null
			if r is bool and not r: c.remove_meta("fechado")
			else: dismiss(c)
			, 14)))
	var body := [Ui.label(head, 15, Ui.GOLD, false, true) if head else null, Ui.hint(text, 14, Ui.TEXT)]
	if bs.size(): body.append(Ui.row(bs, 6))
	c.add_child(Ui.row([pic, Ui.col(body, 4)], 10))
	c.mouse_filter = MOUSE_FILTER_STOP
	c.custom_minimum_size.x = 330
	_toasts.add_child(c)
	c.modulate.a = 0
	var tw := c.create_tween()
	tw.tween_property(c, "modulate:a", 1.0, 0.2)
	if secs > 0:
		tw.tween_interval(secs)
		tw.tween_callback(dismiss.bind(c))
	c.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed and actions.is_empty(): dismiss(c))
	var open_ := _toasts.get_children().filter(func(x): return not x.has_meta("fechado"))
	for i in open_.size() - 3: dismiss(open_[i])
	return c

func dismiss(c: Variant) -> void:
	if not is_instance_valid(c) or c.is_queued_for_deletion(): return
	c.set_meta("fechado", true)
	c.queue_free()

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
	var had := _quest.visible
	_quest.update(world)
	if had != _quest.visible: _place()
	_zone.text = Db.zone_name(world.zone.id)
	var n: int = Net.roster.size() + (0 if Net.roster.has(Net.my_id) else 1)
	_net.text = ("● " + (t("1 jogador aqui") if n == 1 else t("{n} jogadores aqui", {"n": n}))) if Net.online else t("○ Reconectando...")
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
		_fps.position = Vector2(x0 + (184 if _pet.visible else 0), 50)

func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)
