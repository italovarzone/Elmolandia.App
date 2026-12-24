class_name Coach extends Control
## Tutorial da trilha: a Capitã Iara pede uma coisa de cada vez, uma mão mostra o botão
## e a próxima lição só vem depois que a pessoa fez. Os botões aparecem conforme ela aprende.

signal skip

const T := 32.0
## [lição, a partir de que ponto da trilha, texto, botão que ela ensina]
const STEPS := [
	["andar", 0, "Arraste o dedo para a direita para andar.", ""],
	["pular", 8, "Agora toque no botão azul para pular.", "jump"],
	["buraco", 24, "Um buraco! Ande e pule na beira.", ""],
	["esquiva", 64, "Toque na seta dupla para se esquivar.", "dash"],
	["atacar", 78, "Uma gosma! Chegue perto e toque na arma para atacar.", "attack"],
	["curar", 78, "Você se machucou! Toque no frasco vermelho para se curar.", "q0"],
	["portal", 78, "Muito bem! Entre no portal no fim da trilha.", ""],
]
const EARLY := {"q0": ["q0", "q1"]}

static var enabled := true ## desligado só pelas ferramentas de teste

var hud: Hud
var step := 0
var _now := 0.0
var _card: PanelContainer
var _text: Label
var _dots: Control
var _skip: Button
var _x0 := -1.0
var _was_ground := true
var _kills := 0
var _potions := 0
var _shown := -2
var _cheer := 0.0 ## tempo que falta do "Isso!"
var _ring := 0.0
var _tip := ""

func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)

func _init(h: Hud) -> void:
	hud = h
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func _ready() -> void:
	_text = Ui.label("", 20, Ui.TEXT, true, true)
	_text.custom_minimum_size = Vector2(400, 54)
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dots = Control.new()
	_dots.custom_minimum_size = Vector2(400, 12)
	_dots.draw.connect(_draw_dots)
	_card = Ui.card(Ui.row([Ui.image(Art.tex(Db.npcs.iara.texture + "_0"), 76), Ui.col([Ui.label(Db.npcs.iara.name, 14, Ui.GOLD, false, true), _text, _dots], 2)], 12), Ui.GOLD, Color(Ui.WOOD, 0.95), 10)
	_card.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_card)
	_skip = Ui.btn(t("Pular tutorial"), "madeira", func():
		if await Ui.ask(t("Pular o tutorial e ir direto para o acampamento?"), t("Pular"), "verde"): skip.emit(), 15)
	add_child(_skip)
	resized.connect(_place)
	_kills = _killed()
	_potions = _flasks()
	_place()
	_start()

func _place() -> void:
	var s := Ui.safe(self)
	_card.reset_size()
	# entre o quadro do herói e os botões de ação, sem cobrir o caminho
	_card.position = Vector2(maxf(s.x + 316, (size.x - _card.size.x) / 2), 62)
	_skip.reset_size()
	_skip.position = Vector2(size.x - s.y - 62 - _skip.size.x, 10)

func covers(p: Vector2) -> bool:
	return _skip.get_global_rect().grow(4).has_point(p)

func _killed() -> int:
	return int(State.data.kills.get("gosma_1", 0))

func _flasks() -> int:
	return State.count_item("pocao_vida")

## Quem volta no meio da trilha continua de onde parou.
func _start() -> void:
	var x: float = hud.world.player.px / T
	if x > 9: step = 1
	if x > 21: step = 2
	if x > 38: step = 3
	if x > 79: step = 4
	if _kills > 0: step = 6
	_show_btns(false)

## Só os botões já ensinados ficam na tela (mais o da lição atual).
func _show_btns(pop := true) -> void:
	var on := ["interact"]
	for i in step + 1:
		var b: String = STEPS[i][3]
		if b != "" and (i < step or _here()): on.append_array(EARLY.get(b, [b]))
	hud.touch.only(on, pop)
	if is_instance_valid(hud.world): hud.world.manual = step < 4 or (step == 4 and _cheer <= 0)

func _here() -> bool:
	return hud.world.player.px >= STEPS[step][1] * T

func _process(d: float) -> void:
	_now += d
	visible = is_instance_valid(hud.world) and not hud.world.ui_open and not hud.world.leaving
	if not is_instance_valid(hud.world) or hud.world.player == null: return
	var p := hud.world.player
	if _x0 < 0: _x0 = p.px
	if _cheer > 0:
		_cheer -= d
		if _cheer <= 0:
			step += 1
			_shown = -2
	elif visible and _done(p): _learned()
	_was_ground = p.b.down
	var key := -1 if _cheer > 0 else step * 2 + int(_here())
	if key != _shown:
		_shown = key
		_say()
	queue_redraw()

func _done(p: Player) -> bool:
	match STEPS[step][0]:
		"andar": return absf(p.px - _x0) > 90
		"pular": return _here() and _was_ground and not p.b.down and hud.world.input.jump
		"buraco": return p.px > 38.5 * T and p.b.down
		"esquiva": return (_here() and p.dashing) or p.px > 84 * T
		"atacar": return _killed() > _kills
		"curar": return State.hp >= State.max_hp * 0.8 or _flasks() < _potions or _flasks() == 0
	return false

func _learned() -> void:
	# quem não se machucou não precisa da lição do frasco: ela passa sem festa
	if STEPS[step][0] == "curar" and _flasks() == _potions or STEPS[step][0] == "esquiva" and not hud.world.player.dashing:
		step += 1
		_shown = -2
		return
	_cheer = 0.9
	_tip = [t("Isso!"), t("Boa!"), t("Mandou bem!")][step % 3]
	Sfx.play("questDone", {"vol": 0.6})
	Settings.buzz(20)
	var pl := hud.world.player
	hud.world.fx.burst(pl.position + Vector2(0, -30), Color("#ffd34d"), 12, 40)

func _say() -> void:
	_show_btns()
	_text.text = _tip if _cheer > 0 else t(STEPS[step][2]) if _here() else t("Siga em frente!")
	_text.add_theme_color_override("font_color", Ui.OK if _cheer > 0 else Ui.TEXT)
	_dots.queue_redraw()
	_ring = 0
	_card.pivot_offset = _card.size / 2
	var tw := create_tween()
	tw.tween_property(_card, "scale", Vector2.ONE, 0.25).from(Vector2.ONE * 1.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _draw_dots() -> void:
	for i in STEPS.size():
		var done := i < step or (i == step and _cheer > 0)
		_dots.draw_circle(Vector2(7 + i * 20, 6), 5, Ui.GOLD if done else Color(1, 1, 1, 0.55 if i == step else 0.18))

func _hand(at: Vector2, press: float, a := 1.0) -> void:
	var s := 74.0 * (1 - press * 0.12)
	# a ponta do dedo fica no alvo
	draw_texture_rect(Art.icon("mao"), Rect2(at - Vector2(s * 0.36, s * 0.13) + Vector2(1, 1) * (1 - press) * 12, Vector2(s, s)), false, Color(1, 1, 1, a))

func _pulse(at: Vector2, r: float) -> void:
	for k in 2:
		var f := fposmod(_now * 0.9 + k * 0.5, 1)
		draw_arc(at, r + 4 + f * 26, 0, TAU, 48, Color(1, 0.83, 0.3, (1 - f) * 0.95), 5, true)

func _arrows(dir: int) -> void:
	var c := Vector2(size.x / 2 + dir * 210, size.y * 0.5)
	for i in 3:
		var a := 0.25 + 0.75 * maxf(0, sin(_now * 6 - i * 0.9))
		var at := c + Vector2(dir * i * 30, 0)
		var pts := PackedVector2Array([at + Vector2(-dir * 12, -20), at + Vector2(dir * 8, 0), at + Vector2(-dir * 12, 20)])
		draw_polyline(pts, Color(0.16, 0.1, 0.05, a), 15, true)
		draw_polyline(pts, Color(1, 0.83, 0.3, a), 8, true)

func _draw() -> void:
	if _cheer > 0 or not is_instance_valid(hud.world): return
	var tap := pow(maxf(0, sin(_now * 5)), 2)
	var id: String = STEPS[step][0]
	if not _here():
		_arrows(1)
		return
	match id:
		"andar":
			if hud.world.input.right: return
			var home := hud.touch.home()
			var f := clampf(fposmod(_now * 0.7, 1.0) * 1.5, 0, 1)
			var at := home + Vector2(ease(f, -2) * 78, 0)
			draw_line(home, at, Color(1, 0.83, 0.3, 0.7), 10, true)
			_hand(at, 1, 1 - maxf(0, fposmod(_now * 0.7, 1.0) - 0.85) / 0.15)
		"buraco":
			_arrows(1)
			_pulse(hud.touch.spot("jump"), 44)
		"portal":
			if hud.touch.hinting(): _aim("interact", tap)
			else: _arrows(1)
		"atacar":
			var e := _foe()
			if e == null: return # outro jogador venceu: logo nasce mais uma
			var far: float = e.px - hud.world.player.px
			var reach := 90.0 if State.data.current == "guerreiro" else 330.0
			if absf(far) > reach: _arrows(1 if far > 0 else -1)
			else: _aim("attack", tap)
		"curar": _aim("q0", tap)
		_: _aim(STEPS[step][3], tap)

func _aim(b: String, tap: float) -> void:
	var at := hud.touch.spot(b)
	_pulse(at, 30.0 if b in ["q0", "interact"] else 46.0)
	_hand(at, tap)

func _foe() -> Enemy:
	var best: Enemy = null
	for e in hud.world.enemies:
		if e.alive and (best == null or absf(e.px - hud.world.player.px) < absf(best.px - hud.world.player.px)): best = e
	return best
