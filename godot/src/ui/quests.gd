class_name QuestPanel extends Modal
## Missões em cartões grandes, lado a lado: o monstro, quanto falta, o prêmio e um botão.

signal levels
signal show_map(phase: int)

const COLORS := {"caca": Color("#ff9f8a"), "dupla": Color("#ffb14a"), "limpeza": Color("#9be59a"), "coleta": Color("#c9a0ff"), "chefe": Color("#ff6a5a"), "ouro": Color("#ffd34d"), "intacto": Color("#9fe0ff"), "jornada": Color("#7fd0c0")}
const CARD := 236.0

var _x := 0

func _init() -> void:
	heading = t("Missões")
	icon = Art.icon("missoes")

static func kind(k: String) -> String:
	return Db.t({"caca": "Caçada", "dupla": "Caçada dupla", "limpeza": "Limpeza", "coleta": "Coleta", "chefe": "Chefe", "ouro": "Moedas", "intacto": "Desafio", "jornada": "Jornada"}[k])

## O que fazer, em poucas palavras.
static func goal(q: Dictionary) -> String:
	match q.kind:
		"caca", "dupla": return Db.t("Derrote {n}", {"n": q.goal})
		"limpeza": return Db.t("Derrote {n} monstros quaisquer", {"n": q.goal})
		"coleta": return Db.t("Junte {n}", {"n": q.goal}) + " × " + Db.items[q.item].name
		"chefe": return Db.t("Vença o chefe")
		"ouro": return Db.t("Junte {n} moedas", {"n": Db.num(q.goal)})
		"intacto": return Db.t("Derrote {n} sem levar golpe", {"n": q.goal})
	return Db.t("Chegue ao fim do caminho")

static func who(q: Dictionary) -> String:
	if q.kind == "coleta": return Db.monsters[q.source].name
	if q.monsters.size() == 1: return Db.monsters[q.monsters[0]].name
	return kind(q.kind)

func extras() -> Array:
	return [Ui.label(t("Ativas ({a}/{b})", {"a": State.data.quests.active.size(), "b": Db.MAX_ACTIVE_QUESTS}), 16, Ui.GOLD, false, true)]

func build() -> Control:
	var act: Array = State.data.quests.active.keys().map(func(id): return Db.quest(id))
	var done := act.filter(func(q): return State.quest_status(q) == "pronta")
	var list: Array = done + act.filter(func(q): return not q in done) + State.data.quests.offers.map(func(id): return Db.quest(id))
	if list.is_empty():
		var l := Ui.label(t("Nada por enquanto. Fique por aqui: novas missões aparecem com o tempo."), 18, Ui.MUTED, true)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return Ui.col([Ui.gap(0, 90), Ui.image(Art.icon("missoes"), 80, Ui.WOOD3), l], 14)
	var sc := ScrollContainer.new()
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	sc.scroll_deadzone = 14
	var line := Ui.row(list.map(_card), 12)
	line.size_flags_vertical = SIZE_EXPAND_FILL
	sc.add_child(line)
	var c := Ui.col([sc], 0)
	sc.size_flags_vertical = SIZE_EXPAND_FILL
	c.set_meta("fixo", true)
	# a janela se refaz a cada mudança: continua no mesmo cartão
	sc.get_h_scroll_bar().value_changed.connect(func(v): if not sc.has_meta("indo"): _x = int(v))
	sc.set_meta("indo", true)
	_keep.call_deferred(sc)
	return c

func _keep(sc: ScrollContainer) -> void:
	if is_inside_tree(): await get_tree().process_frame
	if not is_instance_valid(sc): return
	sc.scroll_horizontal = _x
	sc.remove_meta("indo")

static func reward(q: Dictionary) -> HBoxContainer:
	var k := [Ui.price(q.reward.gold), Ui.label("%s XP" % Db.num(q.reward.xp), 15, Ui.SKY, false, true)]
	for it in q.reward.items: k.append(Ui.row([Ui.image(Art.item_icon(it.id), 24), Ui.label("×%d" % it.qty, 14)], 2))
	var r := Ui.row(k, 9)
	r.alignment = BoxContainer.ALIGNMENT_CENTER
	return r

func _card(q: Dictionary) -> Control:
	var st := State.quest_status(q)
	var n := State.quest_progress(q)
	var ready := st == "pronta"
	var b: Button
	if st == "disponivel": b = Ui.btn(t("Aceitar"), "verde", func(): say(State.accept_quest(q)), 18)
	elif ready:
		b = Ui.btn(t("Receber recompensa"), "ouro", func():
			var r := State.claim_quest(q)
			if r.levels > 0: levels.emit()
			say(r.text, not r.ok), 17)
	else: b = Ui.btn(t("Ver no mapa"), "madeira", func(): show_map.emit(q.phase), 16)
	b.custom_minimum_size.y = 50
	var bar: Control
	if st == "disponivel": bar = _line(t("Nível {a} a {b}", {"a": int(Db.phases[q.phase - 1].levels[0]), "b": int(Db.phases[q.phase - 1].levels[1])}), 14, COLORS[q.kind])
	else: bar = Ui.row([Ui.bar(float(n) / q.goal, Ui.OK if ready else Ui.GOLD, 14), Ui.label("%s/%s" % [Db.num(n), Db.num(q.goal)], 15, Ui.OK if ready else Ui.TEXT, false, true)], 8)
	bar.custom_minimum_size.y = 22
	var name_ := _line(who(q), 18, Ui.TEXT)
	var c := Ui.card(Ui.col([Scene.new(q, COLORS[q.kind]), name_, _line(goal(q), 14, Ui.MUTED), bar, reward(q), b], 5), Ui.GOLD if ready else COLORS[q.kind].darkened(0.35) if st != "disponivel" else Ui.WOOD3, Ui.WOOD2, 9)
	c.custom_minimum_size.x = CARD
	c.size_flags_horizontal = SIZE_FILL
	c.size_flags_vertical = SIZE_EXPAND_FILL
	var x := Ui.btn("✕", "madeira", func():
		if st == "disponivel": State.drop_quest(q)
		elif await Ui.ask(t("Abandonar \"{title}\"? O progresso dela volta a zero.", {"title": q.title}), t("Abandonar")): State.drop_quest(q)
		, 15)
	x.tooltip_text = t("Dispensar") if st == "disponivel" else t("Abandonar")
	x.size_flags_horizontal = SIZE_SHRINK_END
	x.size_flags_vertical = SIZE_SHRINK_BEGIN
	x.modulate.a = 0.85
	c.add_child(x)
	return c

func _line(s: String, z: int, c: Color) -> Label:
	var l := Ui.label(s, z, c, false, z > 15)
	var f := l.get_theme_font("font") if z <= 15 else Ui.bold()
	while z > 12 and f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, z).x > CARD - 24: z -= 1
	l.add_theme_font_size_override("font_size", z)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

## O alvo da missão em cima da paisagem do lugar.
class Scene extends Control:
	var q: Dictionary
	var pics := []
	var _bg: Texture2D
	var _t := randf() * 3
	func _init(q_: Dictionary, c: Color) -> void:
		q = q_
		_bg = MapPanel.image(q.phase)
		custom_minimum_size.y = 120
		size_flags_vertical = SIZE_EXPAND_FILL
		clip_contents = true
		mouse_filter = MOUSE_FILTER_IGNORE
		if q.item: pics = [[Art.item_icon(q.item), 66.0], [Art.tex(q.source + "_0"), 52.0]]
		elif q.monsters.size(): for id in q.monsters: pics.append([Art.tex(id + "_0"), 104.0 if q.kind == "chefe" else 84.0 if q.monsters.size() == 1 else 66.0])
		elif q.kind == "ouro": pics = [[Art.tex("moeda"), 64.0]]
		elif q.kind == "jornada": pics = [[Art.tex("portal"), 104.0]]
		else: for id in Db.phases[q.phase - 1].monsters.slice(0, 3): pics.append([Art.tex(id + "_0"), 54.0])
		var l := Ui.label(Db.phase_name(q.phase), 13, Color.WHITE, false, true)
		l.add_theme_stylebox_override("normal", Ui.box(Color(c.darkened(0.6), 0.9), Color.TRANSPARENT, 0, 8, 4))
		l.position = Vector2(4, 4)
		add_child(l)
	func _process(d: float) -> void:
		_t += d
		queue_redraw()
	func _draw() -> void:
		var tx := _bg
		var s := tx.get_size()
		var h := s.y * 0.7
		var w := minf(s.x, h * size.x / size.y)
		draw_texture_rect_region(tx, Rect2(Vector2.ZERO, size), Rect2((s.x - w) / 2, s.y * 0.02, w, w * size.y / size.x))
		var step := size.x / (pics.size() + 1)
		for i in pics.size():
			var im: Texture2D = pics[i][0]
			var z: Vector2 = im.get_size() * pics[i][1] / maxf(im.get_width(), im.get_height())
			var k := 1 + 0.03 * sin(_t * 3 + i)
			z = Vector2(z.x * (2 - k), z.y * k)
			var foot := Vector2(step * (i + 1), size.y - 14)
			draw_set_transform(foot, 0, Vector2(1, 0.22))
			draw_circle(Vector2.ZERO, z.x * 0.42, Color(0, 0, 0, 0.3))
			draw_set_transform(Vector2.ZERO)
			draw_texture_rect(im, Rect2(foot - Vector2(z.x / 2, z.y), z), false)
