class_name MapPanel extends Modal
## Mapa ilustrado: a trilha pelos 48 lugares, até onde você chegou e para onde vão as missões.

signal teleport(phase: int)

const THEMES := ["campos", "floresta", "pantano", "gruta", "deserto", "neve", "vulcao", "ceu", "mar", "doces", "relogio", "noite", "lua", "jurassico", "sombra", "divino"]
const TALL := 326.0 ## altura da trilha
const WIDE := TALL * 912 / 624 ## largura de uma região (3 lugares)

var perks := []
var shop_on := false
var here := 1
var pick := 1
var _trail: Trail
var _info: PanelContainer

## Altura de cada lugar na trilha: um zigue-zague suave.
static func spot(p: int) -> Vector2:
	return Vector2((p - 0.5) * WIDE / 3, TALL * [0.6, 0.76, 0.66, 0.8][p % 4])

static func image(phase: int) -> Texture2D:
	return load("res://art/mapa_%s.webp" % Db.phases[phase - 1].theme)

static func known(p: int) -> bool:
	return State.knows_phase(p) or p == Db.phase_of(State.data.zone)

func _init(at := 0) -> void:
	heading = t("Mapa")
	icon = Art.icon("mapa")
	watch = false
	var z: String = State.data.zone
	# no Mercadão, vale o lugar de onde a pessoa entrou
	here = maxi(1, Db.phase_of(z if Db.phase_of(z) else str(State.data.get("marketFrom", ""))))
	pick = at if at > 0 else here

func extras() -> Array:
	var n := range(1, Db.PHASES + 1).filter(known).size()
	return [Ui.label(t("{n} de {total} lugares", {"n": n, "total": Db.PHASES}), 15, Ui.MUTED)]

func build() -> Control:
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	sc.scroll_deadzone = 14
	sc.custom_minimum_size.y = TALL
	_trail = Trail.new(self)
	sc.add_child(_trail)
	_info = Ui.card(Control.new(), Ui.BORDER, Ui.WOOD2, 8)
	_info.custom_minimum_size.y = 82
	_paint_info()
	var c := Ui.col([sc, _info], 8)
	c.set_meta("fixo", true)
	_center.call_deferred(sc, false)
	return c

func _center(sc: ScrollContainer, smooth: bool) -> void:
	if not is_inside_tree(): return
	if not smooth: await get_tree().process_frame
	if not is_instance_valid(sc): return
	var x := int(spot(pick).x - sc.size.x / 2)
	if smooth: sc.create_tween().tween_property(sc, "scroll_horizontal", x, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else: sc.scroll_horizontal = x

func choose(p: int) -> void:
	pick = p
	Settings.buzz(12)
	Sfx.play("tick", {"vol": 0.5})
	_paint_info()
	_trail.repaint()
	_center(_trail.get_parent(), true)

func _paint_info() -> void:
	for k in _info.get_children():
		_info.remove_child(k)
		k.queue_free()
	var ph: Dictionary = Db.phases[pick - 1]
	if not known(pick):
		_info.add_child(Ui.row([Ui.image(Art.icon("ajuda"), 44, Ui.MUTED), Ui.col([Ui.label("%d · ???" % pick, 18, Ui.TEXT, false, true), Ui.hint(t("Siga a trilha para descobrir este lugar. Monstros de nível {n}+.", {"n": int(ph.levels[0])}))], 0)], 12))
		return
	var foes := []
	for id in ph.monsters:
		foes.append(Ui.monster(id, 44, int(State.data.kills.get(id, 0)) > 0))
	var n := range(Db.AREAS).filter(func(i): return "%d:%d" % [pick, i] in State.data.portals).size()
	var act: Control
	if pick == here: act = Ui.label(t("Você está aqui"), 16, Ui.OK, false, true)
	elif "teleporte" in perks:
		act = Ui.btn(t("Viajar"), "verde", func():
			close_it()
			teleport.emit(pick), 18)
		act.custom_minimum_size = Vector2(130, 50)
	else:
		act = Ui.hint(t("Com o Teleporte da Loja, você viaja na hora.") if shop_on else t("Siga pelos portais para chegar lá."), 13)
		act.custom_minimum_size.x = 170
		act.size_flags_horizontal = SIZE_FILL
	act.size_flags_vertical = SIZE_SHRINK_CENTER
	_info.add_child(Ui.row([Ui.col([Ui.label(ph.name, 19, Ui.GOLD, false, true), Ui.hint(t("Nível {a} a {b}", {"a": int(ph.levels[0]), "b": int(ph.levels[1])}) + " · " + t("{n}/{total} trechos", {"n": maxi(n, 1), "total": Db.AREAS}), 14)], 0), Ui.row(foes, 6), act], 14))

class Trail extends Control:
	var m: MapPanel
	var _top := Control.new()
	var _pin: HeroPreview
	var _t := 0.0
	var _down := Vector2.INF
	func _init(m_: MapPanel) -> void:
		m = m_
		custom_minimum_size = Vector2(WIDE * THEMES.size(), TALL)
		mouse_filter = MOUSE_FILTER_PASS
		for i in THEMES.size():
			var r := Region.new()
			r.i = i
			r.position.x = i * WIDE
			r.size = Vector2(WIDE, TALL)
			r.mouse_filter = MOUSE_FILTER_IGNORE
			add_child(r)
		_top.mouse_filter = MOUSE_FILTER_IGNORE
		_top.size = custom_minimum_size # sem tamanho, some quando o começo da trilha sai da tela
		_top.draw.connect(_paint)
		add_child(_top)
		_pin = HeroPreview.new(State.data.current, State.character.appearance, State.gear_key, 1.15, 70)
		_pin.size = Vector2(60, 70)
		add_child(_pin)
	func _process(d: float) -> void:
		_t += d
		_pin.position = MapPanel.spot(m.here) + Vector2(-30, -86 - 5 * absf(sin(_t * 3)))
	func repaint() -> void:
		_top.queue_redraw()
	func _gui_input(e: InputEvent) -> void:
		# toque sem arrastar escolhe o lugar
		if not e is InputEventMouseButton or e.button_index != MOUSE_BUTTON_LEFT: return
		if e.pressed: _down = e.global_position
		elif _down.distance_to(e.global_position) < 14:
			for p in range(1, Db.PHASES + 1):
				if MapPanel.spot(p).distance_to(e.position) < 48:
					m.choose(p)
					return
	func _paint() -> void:
		var c := _top
		var quests := {}
		for id in State.data.quests.active: quests[int(Db.quest(id).phase)] = true
		# trechos entre um lugar e o próximo: um ponto para cada área
		for p in range(1, Db.PHASES):
			var a := MapPanel.spot(p)
			var b := MapPanel.spot(p + 1)
			var bend := (a + b) / 2 + Vector2(0, 26 if p % 2 else -14)
			for i in range(1, Db.AREAS):
				var k := float(i) / Db.AREAS
				var at := a.lerp(bend, k).lerp(bend.lerp(b, k), k)
				var done: bool = "%d:%d" % [p, i] in State.data.portals or MapPanel.known(p + 1)
				Sheet.put(c, Sheet.DISC, at, 8, Color(0.12, 0.08, 0.05, 0.75))
				Sheet.put(c, Sheet.DISC, at, 5.5, Ui.GOLD if done else Color(1, 1, 1, 0.45))
		for p in range(1, Db.PHASES + 1):
			var at := MapPanel.spot(p)
			var on := MapPanel.known(p)
			var boss := p in Db.BOSS_PHASES
			var r := 29.0 if boss else 25.0
			if p == m.pick: Sheet.put(c, Sheet.DISC, at, r + 9, Color.WHITE)
			Sheet.put(c, Sheet.DISC, at + Vector2(0, 4), r + 4, Color(0.1, 0.06, 0.04, 0.8))
			Sheet.put(c, Sheet.DISC, at, r + 4, Ui.BORDER if on else Color("#5b5b66"))
			Sheet.put(c, Sheet.DISC, at, r, Color("#8a5a22") if on else Color("#33333d"))
		for p in range(1, Db.PHASES + 1):
			if MapPanel.known(p):
				var id: String = "chefe_%d" % p if p in Db.BOSS_PHASES else Db.phases[p - 1].monsters[0]
				var tx := Art.tex(id + "_0")
				var s := tx.get_size() * (44.0 if p in Db.BOSS_PHASES else 34.0) / maxf(tx.get_width(), tx.get_height())
				c.draw_texture_rect(tx, Rect2(MapPanel.spot(p) - s / 2, s), false)
			else: Sheet.put(c, Sheet.LOCK, MapPanel.spot(p), 17)
		var f := Ui.bold()
		for p in range(1, Db.PHASES + 1):
			var at := MapPanel.spot(p) + Vector2(0, 50 if p in Db.BOSS_PHASES else 46)
			var s: String = Db.phase_name(p) if MapPanel.known(p) else "???"
			var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			Sheet.pill(c, Rect2(at.x - w / 2 - 10, at.y - 11, w + 20, 21), Color(0.12, 0.08, 0.05, 0.85))
			c.draw_string(f, at + Vector2(-w / 2, 5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Ui.GOLD if p == m.here else Color.WHITE)
			if quests.has(p):
				var q := MapPanel.spot(p) + Vector2(25, -23)
				Sheet.put(c, Sheet.DISC, q, 12, Color.WHITE)
				Sheet.put(c, Sheet.DISC, q, 10, Color("#d23c3c"))
				c.draw_string(f, q + Vector2(-10, 6), "!", HORIZONTAL_ALIGNMENT_CENTER, 20, 16, Color.WHITE)

class Region extends Control:
	var _tex: Texture2D ## guardada: o desenho não segura a imagem sozinho
	const FADE := 90.0
	var i := 0
	func _draw() -> void:
		if _tex == null: _tex = load("res://art/mapa_%s.webp" % THEMES[i])
		var tx := _tex
		draw_texture_rect(tx, Rect2(0, 0, WIDE + 0.5, TALL), false)
		if i == 0: return
		# a região entra por cima da anterior aos poucos, sem emenda reta
		var u := FADE / WIDE
		var c := [Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)]
		draw_polygon([Vector2(-FADE, 0), Vector2.ZERO, Vector2(0, TALL), Vector2(-FADE, TALL)], c, [Vector2(u, 0), Vector2.ZERO, Vector2(0, 1), Vector2(u, 1)], tx)
