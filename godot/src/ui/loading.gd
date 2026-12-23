class_name LoadingScreen extends Control
## Carregamento: o herói corre pela região onde parou, com o mascote ao lado e os monstros de lá atrás.
## A barra anda com o tempo, mas só chega ao fim quando o mundo está pronto (finish).

const GAP := 132.0
const RUN_ARM := {"guerreiro": -72.0, "arqueiro": -55.0, "mago": -58.0}
## Dicas que valem no toque (as outras falam de teclado).
const TOUCH_TIPS := [3, 4, 5, 6, 7, 8, 10, 11, 12]

var _bg: Backdrop
var _hero := Hero.new()
var _helmet := "guerreiro"
var _pet: Sprite2D
var _pet_row := -1
var _pet_fly := false
var _foes := [] ## [Img, id, voa, x, escala]
var _shown := 0.0
var _goal := 88.0
var _now := 0.0
var _track := Ui.box(Color("#1a120c"), Color("#8a5a2c"), 4, 18, 0)
var _fill := Ui.box(Color("#ffc93d"), Color("#ffe58a"), 0, 14, 0)
var _bar := Control.new()
var _pct: Label

func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)

func _init(c: Dictionary, helmet: String) -> void:
	_helmet = helmet
	var zone := Db.normalize_zone(c.zone)
	_bg = Backdrop.new(Db.zones[zone].theme, GAP, 170)
	add_child(_bg)
	_monsters(maxi(1, Db.phase_of(zone)))
	var gear: Variant = c.get("gear", {}).get(helmet)
	_hero.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	_hero.dress(helmet, State.clamp_look(c.appearance), gear if gear else "00000")
	_hero.scale = Vector2.ONE * 2.6
	if c.get("petAway") != true: _pet_row = Pet.row_of(c.get("pet"))
	if _pet_row >= 0:
		_pet = pet_sprite(_pet_row, 1.25)
		_pet_fly = c.pet in Pet.FLIES
		add_child(_pet)
	add_child(_hero)
	var shade := TextureRect.new()
	shade.texture = Art.tex("vinheta")
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.modulate.a = 0.5
	add_child(shade)
	_bar.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_bar.mouse_filter = MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	add_child(_bar)
	var logo := Ui.stroke(Ui.label(Db.game_name(), 66, Ui.GOLD, false, true), 20)
	var place := Ui.stroke(Ui.label(Db.zone_name(zone), 27, Ui.TEXT, false, true), 11)
	var status := Ui.stroke(Ui.label(t("Entrando no mundo") + "...", 17, Ui.TEXT, false, true), 8)
	var tip := Ui.stroke(Ui.label(t("Dica:") + " " + Db.tips[TOUCH_TIPS.pick_random()], 15), 6)
	_pct = Ui.stroke(Ui.label("0%", 16, Color.WHITE, false, true), 7)
	for l in [[logo, 0.0, 22, 84], [place, 0.0, 104, 40], [status, 1.0, -112, 26], [_pct, 1.0, -80, 34], [tip, 1.0, -38, 26]]:
		var k: Label = l[0]
		k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		k.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		k.anchor_right = 1
		k.anchor_top = l[1]
		k.anchor_bottom = l[1]
		k.offset_top = l[2]
		k.offset_bottom = l[2] + l[3]
		add_child(k)

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP

## Um mascote para as telas, com os pés na origem.
static func pet_sprite(row: int, zoom: float) -> Sprite2D:
	var s := Sprite2D.new()
	s.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	s.texture = load("res://art/mascotes.png")
	s.region_enabled = true
	s.region_filter_clip_enabled = true
	s.region_rect = Pet.cell(row, 0)
	s.offset = Vector2(0, -Pet.CELL / 2.0)
	s.scale = Vector2.ONE * zoom
	return s

func _monsters(phase: int) -> void:
	var walk := []
	var fly := []
	for id in Db.monsters:
		var m: Dictionary = Db.monsters[id]
		if int(m.phase) != phase or m.boss: continue
		(fly if m.flying else walk).append(id)
	if walk.is_empty(): walk = ["gosma_1"]
	for f in [[walk[0], 0.27, 1.9, false], [walk[-1], 0.15, 1.6, false]] + ([[fly[0], 0.2, 1.8, true]] if fly else []):
		var im := Img.new(f[0] + "_0", Vector2(0.5, 1))
		im.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
		im.scale = Vector2.ONE * f[2]
		add_child(im)
		_foes.append([im, f[0], f[3], f[1], f[2]])

func _process(d: float) -> void:
	_now += d
	var g := _bg.ground() + 4
	var x := size.x * 0.56
	_hero.position = Vector2(x, g)
	_hero.idle(d * 1000, true)
	_hero.tick_cape(d * 1000, 260, 0, true, true)
	_hero.front.rotation_degrees = RUN_ARM[_helmet] + sin(_hero.now / 90) * 20
	if _pet:
		_pet.region_rect = Pet.cell(_pet_row, 3 + int(_now * 10) % 4)
		_pet.position = Vector2(x - 118, g + 2 - (48 + sin(_now * 3.4) * 9 if _pet_fly else 0.0))
	for i in _foes.size():
		var f: Array = _foes[i]
		var p := _now * 5.2 + i * 1.7
		f[0].texture = Art.tex("%s_%d" % [f[1], int(_now * (7.0 if f[2] else 4.5) + i) % 2])
		if f[2]: f[0].position = Vector2(size.x * f[3] + sin(p * 0.4) * 12, g - 120 + sin(p * 0.8) * 12)
		else:
			var hop := absf(sin(p))
			f[0].position = Vector2(size.x * f[3] + hop * 6, g - hop * 20)
			f[0].scale = Vector2(1.06 - hop * 0.1, 0.94 + hop * 0.1) * f[4]
	# até o mundo ficar pronto ela se aproxima do limite sem parar de vez
	_shown = minf(100, lerpf(_shown, _goal, 1 - exp(-d * (9.0 if _goal > 99 else 1.7))))
	_pct.text = "%d%%" % roundi(_shown)
	_bar.queue_redraw()

func _draw_bar() -> void:
	var w := minf(620, size.x * 0.8)
	var r := Rect2((size.x - w) / 2, size.y - 82, w, 38)
	_bar.draw_style_box(_track, r)
	r = r.grow(-6)
	r.size.x = maxf(r.size.y, r.size.x * _shown / 100)
	_bar.draw_style_box(_fill, r)
	_bar.draw_rect(Rect2(r.position + Vector2(12, 4), Vector2(maxf(0, r.size.x - 24), 5)), Color(1, 1, 1, 0.45))

## O mundo está pronto: completa a barra, some e se solta.
func finish() -> void:
	_goal = 100.6
	while _shown < 99.5: await get_tree().process_frame
	mouse_filter = MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 0.0, 0.35)
	await tw.finished
	queue_free()
