class_name World extends Node2D
## Uma zona do jogo: cenário, heróis, monstros, combate, portais e moradores.

signal level_up
signal coin(at: Vector2) ## moeda apanhada, na posição da tela
signal panel(kind: String, arg: Variant) ## loja, banco, missões, mercado, diálogo, perfil
signal travel(zone: String, opts: Dictionary)
signal hint_changed(text: String)

const T := 32.0
const ZOOM := 1.2
const VIEW_H := 540.0 / ZOOM
const BOTTOM := 598.0
const GROUND := 480.0
const ARROW_V := 720.0
const ARROW_G := 650.0
const ARROW_RANGE := 640.0
const FIRE_RANGE := 560.0
const SPARK := 0.8 ## dano da faísca do mago sem mana, em vezes do ataque
const DARK := {"gruta": Color(0.79, 0.78, 0.88), "vulcao": Color(0.89, 0.83, 0.83), "pantano": Color(0.92, 0.96, 0.92),
	"noite": Color(0.88, 0.86, 0.93), "sombra": Color(0.84, 0.82, 0.92)}

class Proj:
	var n: Img
	var b: Phys.Body
	var kind := ""
	var dmg := 0.0
	var dir := 1
	var from: Vector2
	var pierce := 0
	var slow := 0.0
	var radius := 0.0
	var splash := 0.0
	var other := false
	var hits := []
	var dies := 0.0
	var on := true
	var trail := 0.0

class Pick:
	var n: Img
	var b: Phys.Body
	var id := ""
	var qty := 0
	var ready := 0.0
	var dies := 0.0

static var last_announced := ""

var zone: Dictionary
var now := 0.0
var phys := Phys.new()
var fx := Fx.new()
var player: Player
var enemies: Array[Enemy] = []
var remotes := {}
var pet: Pet: ## o que acompanha
	get: return crew.pet if crew else null
var crew: Pet.Crew ## os meus mascotes: o que acompanha e as essências dos guardados
const PET_REACH := Vector2(300, 140)
const PET_PREY_MS := 4000.0 ## por quanto tempo ele dá preferência a quem você acertou
var _pet_prey := {} ## quando cada monstro levou o último golpe do herói
var _pet_bitten := {} ## quem ele mordeu, para a Matilha
var _pet_bite_at := 0.0
var _pet_bites := 0
var _pet_kills := 0
var _pet_heal_at := 0.0
var _pet_save_at := 0.0
var _pet_safe := 0.0 ## até quando ele não leva outro golpe
var _pet_hurt_at := 0.0
var _pet_rest_at := 0.0
var _pet_tired := false ## quase desmaiando: fica perto do herói até se recuperar
var _pet_warned := false
var _pet_y := 0.0 ## último chão pisado: o mascote não pula junto
var _pets := {} ## mascotes dos outros jogadores
var input := {"left": false, "right": false, "up": false, "down": false, "jump": false, "attack": false}
var taps := {}
var ui_open := false
var manual := false ## tutorial: sem ataque automático até a pessoa aprender a atacar
var leaving := false
var cd_until := {}
var cd_total := {}
var buff_until := 0.0
var next_item := 0.0
var cam := Camera2D.new()

var _projs: Array[Proj] = []
var _picks: Array[Pick] = []
var _portals := []
var _npcs := []
var _doors := []
var clock_test := -1.0 ## os testes adiantam o relógio das plataformas móveis
var _movers := []
var _springs := []
var _bg: CanvasLayer
var _layers := []
var _sun: Img
var _amb: CanvasLayer
var _hint := Txt.new("", 13, Color(1, 0.97, 0.76), 300)
var _tag: Txt
var _bubble: Txt
var _next_attack := 0.0
var _combo := -1
var _combo_until := 0.0
var _strike_until := 0.0
var _dash_mult := 1.8
var _dash_hits := []
var _buff := {"bonus": 0.0, "reduce": 0.0}
var _hurt_at := -99999.0
var _safe := Vector2.ZERO
var _regen_t := 0.0
var _bag_warn := 0.0
var _steal_end := 0.0
var _steal_left := 0.0
var _prev_up := false
var _shared := false
var _mob_send := 0.0
var _mob_full := 0.0
var _mob_sent := {}
var _net_at := 0.0
var _net_last := ""
var _ground := {}
var _asked := {}
var _ignored := {}
var _last_drop := {}
var _refund := {} ## item largado que o servidor ainda não confirmou
var _drop_at := 0.0
var _ground_warn := 0.0
var _touched := 0.0 ## última vez que a pessoa mexeu nos controles
var _potion_at := 0.0
var _dry := false ## mago sem mana: solta faíscas até ela voltar
var _potion_warn := 0.0
var _cam_y := 395.0
var _look := 0.0
var _shadow: Img
var _lamp: PointLight2D

func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)

# ---------- montagem ----------

func setup(id: String, o := {}) -> void:
	zone = Db.zones[Db.normalize_zone(id)]
	State.set_zone(zone.id)
	phys.world_w = zone.widthTiles * T
	add_child(fx)
	Art.drop_villages("v%d" % int(zone.phase))
	Art.drop_mobs(zone.spawns.map(func(s): return s.monster))
	if zone.get("interior", false): _hall()
	else: _background()
	_platforms()
	if not zone.get("interior", false): _decorations()
	_ambience()
	_build_portals()
	_village()
	_signs()
	var at := _arrival(o)
	player = Player.new()
	player.setup(self, at)
	_shadow = _make_shadow()
	add_child(_shadow)
	add_child(player)
	if o.has("spot"): player.inv_until = 2000
	_safe = at
	_tag = Txt.new(State.character.name, 11, Color(1, 0.97, 0.76), 100)
	_tag.position.y = -54
	player.add_child(_tag)
	for i in zone.spawns.size():
		var e := Enemy.new()
		e.setup(self, zone.spawns[i], i)
		set_chase(e)
		add_child(e)
		enemies.append(e)
	_hint.bg = Color(0.08, 0.05, 0.12, 0.8)
	_hint.outline = 0
	_hint.visible = false
	_hint.position.y = -76
	player.add_child(_hint)
	_camera(at)
	_lights()
	_arrive()
	_net()
	Settings.changed.connect(_scenery)
	State.gear_changed.connect(player.relook)
	State.helmet_changed.connect(player.change_helmet)

func _arrival(o: Dictionary) -> Vector2:
	if o.has("portal"):
		for p in zone.portals:
			if int(p.index) == int(o.portal):
				return Vector2((p.x + (2 if int(p.index) == 0 and zone.phase > 0 else -2)) * T + 16, p.get("y", 15) * T)
	if o.has("spot"):
		var px := clampf(o.spot.x, T, zone.widthTiles * T - T)
		var land := {}
		for p in zone.platforms:
			var inside: bool = px >= p.x * T and px < (p.x + p.w) * T
			if inside and p.get("oneWay", false) and not p.has("move") and absf(p.y * T - o.spot.y) < 4: return Vector2(px, p.y * T)
			if inside and not p.get("oneWay", false) and land.is_empty(): land = p
		if land: return Vector2(px, clampf(minf(o.spot.y, land.y * T), 0, GROUND))
	var col: float = o.get("col", 4)
	return Vector2(col * T + 16, phys.ground_below(col * T + 16, 200))

func _camera(at: Vector2) -> void:
	cam.zoom = Vector2.ONE * ZOOM
	cam.process_callback = Camera2D.CAMERA2D_PROCESS_PHYSICS
	cam.limit_left = 0
	cam.limit_right = int(zone.widthTiles * T)
	cam.limit_bottom = int(BOTTOM)
	cam.limit_top = -800
	add_child(cam)
	_cam_y = minf(BOTTOM - VIEW_H / 2, at.y + 90)
	cam.position = Vector2(at.x, _cam_y)
	cam.make_current()
	cam.reset_smoothing()

func _process(_d: float) -> void:
	# tremida e fundo acompanham a câmera já interpolada: suave em telas de 90 e 120 Hz
	if fx.shake_until > Time.get_ticks_msec() and Settings.shake:
		cam.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * fx.shake_v * 900
	elif cam.offset != Vector2.ZERO:
		cam.offset = Vector2.ZERO
	var xf := get_viewport().canvas_transform
	var left := -xf.origin.x / ZOOM
	var top := -xf.origin.y / ZOOM
	var view := get_viewport_rect().size
	for l in _layers:
		var s: Sprite2D = l[0]
		var tw: float = s.texture.get_width() * s.scale.x
		s.region_rect = Rect2(fposmod(left * l[1] * ZOOM + now * l[2], tw) / s.scale.x, l[4], view.x / s.scale.x + 2, l[5])
		s.position.y = l[3] - (top - (BOTTOM - VIEW_H)) * ZOOM * l[1] * 0.5

func shake(ms: float, k: float) -> void:
	fx.shake_v = maxf(k, fx.shake_v if fx.shake_until > Time.get_ticks_msec() else 0.0)
	fx.shake_until = maxf(fx.shake_until, Time.get_ticks_msec() + ms)

func _background() -> void:
	var th: String = zone.theme
	var art: Dictionary = Db.art.themes[th]
	var view := get_viewport_rect().size
	_bg = CanvasLayer.new()
	_bg.layer = -10
	add_child(_bg)
	var sky := TextureRect.new()
	sky.texture = Art.tex("ceu_" + th)
	sky.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sky.stretch_mode = TextureRect.STRETCH_SCALE
	sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.add_child(sky)
	if zone.phase > 0: sky.modulate = Art.rgb(int(Db.ambience[str(int(zone.phase))].sky))
	if art.has("sun"):
		var at := Vector2(view.x * art.sun.x, 540 * art.sun.y)
		var halo := Img.new(Art.glow())
		halo.position = at
		halo.scale = Vector2.ONE * art.sun.r / 9.0
		halo.modulate = Color(Art.rgb(int(art.sun.glow)), 0.55)
		halo.material = Art.add_mat
		_bg.add_child(halo)
		var tw := halo.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		tw.tween_property(halo, "scale", halo.scale * 1.12, 3.0)
		tw.tween_property(halo, "scale", halo.scale, 3.0)
		_sun = Img.new("sol_" + th)
		_sun.position = at
		_bg.add_child(_sun)
	# a base das serras fica escondida atrás do chão da tela
	var base := (GROUND + 34 - (BOTTOM - VIEW_H)) * ZOOM
	if art.has("clouds"): _layer("nuvens_" + th, 10, 0.06, 0.004)
	_layer("longe_" + th, base, 0.12, 0, true)
	if Art.has("teto_" + th): _layer("teto_" + th, 0, 0.2)
	_layer("meio_" + th, base, 0.3, 0, true)
	if art.has("fog"): _layer("nevoa_" + th, base - 40, 0.45, 0.012, true, 0.85)
	_layer("perto_" + th, base, 0.55, 0, true)
	_scenery()

func _layer(key: String, y: float, factor: float, drift := 0.0, bottom := false, a := 1.0) -> void:
	var s := Sprite2D.new()
	s.texture = Art.tex(key)
	s.centered = false
	s.region_enabled = true
	s.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	s.scale = Vector2.ONE * 0.6
	if zone.phase > 0: s.modulate = Art.rgb(int(Db.ambience[str(int(zone.phase))]["sky" if key.begins_with("nuvens") else "land"]))
	s.modulate.a = a
	s.set_meta("fog", key.begins_with("nevoa"))
	_bg.add_child(s)
	# só a faixa que tem desenho: o resto da imagem é transparente e custaria à toa
	var cut: Array = Db.strips.get(key, [0, s.texture.get_height()])
	_layers.append([s, factor, drift, (y - s.texture.get_height() * 0.6 if bottom else y) + cut[0] * 0.6, cut[0], cut[1] - cut[0]])

func _scenery() -> void:
	for l in _layers:
		if l[0].get_meta("fog"): l[0].visible = Settings.scenery
	if _amb:
		_amb.queue_free()
		_amb = null
	if zone.get("interior", false): return
	_amb = CanvasLayer.new()
	_amb.layer = 2
	add_child(_amb)
	var view := get_viewport_rect().size
	var art: Dictionary = Db.art.themes[zone.theme]
	if Settings.ambient > 0: _amb.add_child(Ambient.new(Db.ambience[str(int(zone.phase))].particles if zone.phase > 0 else art.particles, view))
	if Settings.scenery:
		var v := TextureRect.new()
		v.texture = Art.tex("vinheta")
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		v.stretch_mode = TextureRect.STRETCH_SCALE
		v.modulate.a = art.get("vignette", 0.22)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_amb.add_child(v)

func _lights() -> void:
	if not Settings.lights or not DARK.has(zone.theme) or zone.get("interior", false): return
	var m := CanvasModulate.new()
	m.color = DARK[zone.theme]
	add_child(m)
	_lamp = PointLight2D.new()
	_lamp.texture = Art.glow()
	_lamp.texture_scale = 4.4
	_lamp.energy = 0.7
	_lamp.color = Color(1, 0.9, 0.7)
	_lamp.position.y = -24
	_lamp.range_layer_min = 0
	_lamp.range_layer_max = 0
	player.add_child(_lamp)

func _tile(key: String, x: float, y: float, w_: float, h: float, z: int) -> void:
	add_child(Tile.new(key, x, y, w_, h, z))

func _platforms() -> void:
	var th: String = zone.theme
	var inside: bool = zone.get("interior", false)
	if not inside:
		# fundo dos abismos: escurece até sumir
		var g := Abyss.new(phys.world_w, Art.rgb(int(Db.art.themes[th].sky[0])).darkened(0.75))
		add_child(g)
	for p in zone.platforms:
		var x: float = p.x * T
		var y: float = p.y * T
		var w_: float = p.w * T
		if p.get("oneWay", false):
			if p.has("move"):
				var d: float = p.move.dx * T
				var tile := Mover.new(th, w_)
				tile.position = Vector2(x, y)
				tile.rail = d
				add_child(tile)
				_movers.append({"s": phys.add(Rect2(x, y, w_, 14), true, Rect2(x + minf(d, 0), y, w_ + absf(d), 14)), "x": x, "dx": d, "ms": float(p.move.ms), "tile": tile})
				continue
			_tile("plat_" + th, x, y, w_, 16, 20)
			var s := phys.add(Rect2(x, y, w_, 14), true)
			if p.has("spring"):
				var pad := SpringPad.new(minf(40, w_ / 2 - 4))
				pad.position = Vector2(x + w_ / 2, y)
				add_child(pad)
				_springs.append([s, pad])
			continue
		var h := 720.0 - y
		phys.add(Rect2(x, y, w_, h), false)
		if inside: continue
		_tile("chao_" + th, x, y, w_, T, 20)
		_tile("chao_fundo_" + th, x, y + T, w_, h - T, 20)
		_tile("chao_borda_" + th, x, y + 6, 4, h, 20)
		_tile("chao_borda_" + th, x + w_ - 4, y + 6, 4, h, 20)
	if not inside:
		var s := Supports.new()
		s.w = self
		s.z_index = 10
		add_child(s)
		var depth := Depth.new(phys.world_w)
		add_child(depth)

## Plataformas móveis levam quem está em cima; o trampolim joga para o alto.
func _ride() -> void:
	var on := func(s: Phys.Solid) -> bool:
		return player.b.down and absf(player.b.y + player.b.h - s.r.position.y) < 3 and player.b.x + player.b.w > s.r.position.x and player.b.x < s.r.end.x
	var clock := Time.get_unix_time_from_system() * 1000 if clock_test < 0 else clock_test
	for m in _movers:
		var s: Phys.Solid = m.s
		var to: float = m.x + (1 - cos(fmod(clock, m.ms) / m.ms * TAU)) / 2 * m.dx
		if on.call(s): player.b.x += to - s.r.position.x
		s.r.position.x = to
		m.tile.position.x = to
	for p in _springs:
		if on.call(p[0]):
			player.spring()
			p[1].scale = Vector2(1, 0.45)
			p[1].create_tween().set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT).tween_property(p[1], "scale", Vector2.ONE, 0.45)

## A ambientação da fase: torres, árvores, ruínas, pedras e mato (feitos por tools/cenario.cjs).
func _ambience() -> void:
	if zone.get("interior", false) or zone.phase < 1: return
	var a: Dictionary = Db.ambience[str(int(zone.phase))]
	var sheet: Texture2D = load("res://art/cenario/%d.webp" % int(zone.phase))
	var sway := ShaderMaterial.new()
	sway.shader = load("res://shaders/balanco.gdshader")
	sway.set_shader_parameter("forca", 0.016)
	var wall: int = a.ids.find("torre")
	for t in zone.get("towers", []):
		var y: float = t.top
		while y < t.bottom:
			_piece(a, sheet, wall, Vector2(t.x, y - a.pad), false, 2, 0.0)
			y += a.wall
		_piece(a, sheet, a.ids.find("topo"), Vector2(t.x, t.top + 12), false, 3, 1.0)
	var shade := WallShade.new()
	shade.w = self
	add_child(shade)
	var depth := [1, 5, 30, 110, 20]
	var hang: int = a.ids.find("h")
	var list: PackedFloat64Array = str(zone.get("scenery", "")).split_floats(",")
	for i in range(0, list.size() - 4, 5):
		var k := int(list[i])
		var layer := int(list[i + 4])
		# gráficos baixos: metade do mato
		if not Settings.scenery and layer > 1 and layer < 4 and i % 2: continue
		var up: float = a.pad / (a.frames[k][3] / 2.0)
		var p := _piece(a, sheet, k, Vector2(list[i + 1], list[i + 2]), list[i + 3] > 0, depth[layer], up if k == hang else 1.0 - up)
		if layer == 3: p.modulate.a = 0.92
		if Settings.scenery and a.sway[k] and k != hang: p.material = sway

func _piece(a: Dictionary, sheet: Texture2D, k: int, at: Vector2, flip: bool, z: int, oy: float) -> Piece:
	var f: Array = a.frames[k]
	var p := Piece.new(sheet, Rect2(f[0], f[1], f[2], f[3]), flip, oy)
	p.position = at
	p.z_index = z
	add_child(p)
	return p

func _decorations() -> void:
	var r := Db.Rng.new("deco-" + zone.id)
	var sway := ShaderMaterial.new()
	sway.shader = load("res://shaders/balanco.gdshader")
	for g in zone.platforms:
		if g.get("oneWay", false): continue
		var x: float = g.x * T + 10
		while x < (g.x + g.w) * T - 10:
			var blocked: bool = zone.portals.any(func(p): return absf(p.x * T + 16 - x) < 50) or zone.get("buildings", []).any(func(b): return absf(b.x * T - x) < 90)
			if not blocked:
				var key := "deco_%s_%d" % [zone.theme, r.between(0, 4)]
				var front := r.frac() < 0.18
				var d := Img.new(key, Vector2(0.5, 1), 110 if front else 30)
				d.position = Vector2(x, g.y * T + 2)
				d.modulate.a = 0.85 if front else 1.0
				d.flip = r.frac() < 0.5
				if Settings.scenery and zone.theme in ["campos", "floresta", "pantano", "ceu", "jurassico", "mar"]: d.material = sway
				fx.add_child(d)
			x += r.between(40, 110)

func _build_portals() -> void:
	for p in zone.portals:
		var x: float = p.x * T + 16
		var y: float = p.get("y", 15) * T
		var glow := fx.ellipse(Vector2(x, y - 2), Vector2(170, 34), Color(0.69, 0.55, 1, 0.7), 40)
		glow.material = Art.add_mat
		var halo := fx.ellipse(Vector2(x, y - 58), Vector2(230, 260), Color(0.6, 0.42, 1, 0.38), 39)
		halo.material = Art.add_mat
		for h in [glow, halo]:
			var tw: Tween = h.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
			tw.tween_property(h, "modulate:a", h.modulate.a * 0.5, 0.9)
			tw.tween_property(h, "modulate:a", h.modulate.a, 0.9)
		var hold := Node2D.new()
		hold.position = Vector2(x, y - 56)
		hold.scale = Vector2(0.76, 1.02)
		hold.z_index = 40
		var spin := Img.new("portal_vortice")
		hold.add_child(spin)
		fx.add_child(hold)
		spin.create_tween().set_loops().tween_property(spin, "rotation", TAU, 2.6).from(0.0)
		var arch := Img.new("portal", Vector2(0.5, 1), 50)
		arch.position = Vector2(x, y)
		fx.add_child(arch)
		var sp := CPUParticles2D.new()
		sp.texture = Art.tex("px")
		sp.position = Vector2(x, y - 12)
		sp.z_index = 60
		sp.amount = Settings.count(12)
		sp.lifetime = 1.6
		sp.preprocess = 1.6
		sp.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		sp.emission_rect_extents = Vector2(20, 4)
		sp.direction = Vector2.UP
		sp.spread = 8
		sp.gravity = Vector2.ZERO
		sp.initial_velocity_min = 36
		sp.initial_velocity_max = 66
		sp.scale_amount_min = 0.2
		sp.scale_amount_max = 0.4
		sp.color = Color(0.9, 0.86, 1)
		sp.color_ramp = Fx._fade()
		sp.material = Art.add_mat
		fx.add_child(sp)
		var l := Txt.new(_portal_label(int(p.index)), 12, Color(0.9, 0.86, 1), 60)
		l.position = Vector2(x, y - 128)
		fx.add_child(l)
		_portals.append([Vector2(x, y), int(p.index)])

func _dest(i: int) -> Dictionary:
	for d in zone.dest:
		if int(d.index) == i: return d
	return {"zone": "fase_1_1", "portal": 0}

func _portal_label(i: int) -> String:
	var phase := int(zone.phase)
	var area := int(zone.get("area", 1))
	if zone.id == "tutorial": return Db.phase_name(1) + " →"
	if phase == Db.PHASES and i == 1 and area == Db.AREAS: return t("{place} (fim da jornada!) →", {"place": Db.phase_name(1)})
	var dp := Db.phase_of(_dest(i).zone)
	if i == 0: return t("← Voltar") if dp == phase else "← " + Db.phase_name(dp)
	if dp == phase: return t("Avançar →")
	return t("{place} → (vença o chefe)", {"place": Db.phase_name(dp)}) if area == Db.AREAS and phase in Db.BOSS_PHASES else Db.phase_name(dp) + " →"

func _signs() -> void:
	var texts: Array = SIGNS if zone.id == "tutorial" else Db.names[zone.id].signs
	for i in zone.get("signs", []).size():
		if texts == SIGNS and texts[i] == "": continue
		var s: Dictionary = zone.signs[i]
		var n := SignBoard.new()
		n.text = t(texts[i]) if i < texts.size() else t(s.text)
		n.position = Vector2(s.x * T + 16, phys.ground_below(s.x * T + 16, 200))
		n.z_index = 30
		fx.add_child(n)

# o tutorial (Coach) ensina o resto na prática: ficam só as placas do que é opcional
const SIGNS := [
	"", "", "",
	"Tábuas: suba pulando\nPara descer: direcional para baixo + ▲",
	"Correr: toque duas vezes para o lado\nCorrer gasta mana",
	"", "", "", "",
]

const NPC_OFF := {"barraca": 0.0, "banco": -64.0, "acougue": 74.0, "quadro": 56.0}
const SIGN_Y := {"banco": 108.0, "acougue": 113.0, "quadro": 90.0}

func _village() -> void:
	var phase := int(zone.phase)
	var inside: bool = zone.get("interior", false)
	if not zone.get("buildings", []).size() and not inside: return
	var v := Village.new(self)
	add_child(v)
	if inside:
		var hall: Dictionary = Db.villages.hall
		var texts := {}
		for p in Db.village_texts.get("hall", []): texts[int(p[0])] = p[1]
		v.build(hall.ops, texts)
		var home: String = State.data.get("marketFrom", "fase_1_1")
		_doors.append([float(hall.door), t("Voltar para {place}", {"place": Db.zone_name(home)}), func(): _leave(home, Db.MARKET_TILE)])
		_npcs.append([Vector2(v.nodes[int(hall.zefa)].position.x, GROUND), "zefa"])
		return
	var d: Dictionary = Db.villages[str(phase)]
	var texts := {}
	for p in Db.village_texts.get(str(phase), []): texts[int(p[0])] = p[1]
	v.build(d.ops, texts)
	_doors.append([float(d.door), t("Entrar no Mercadão"), _market])
	for i in zone.buildings.size():
		var b: Dictionary = zone.buildings[i]
		var x: float = b.x * T + 16
		var n := Img.new("v%d_%s" % [phase, b.kind], Vector2(0.5, 1), 50 if b.kind in ["poste", "cerca"] else 30)
		n.position = Vector2(x, GROUND)
		fx.add_child(n)
		if b.has("sign"):
			var l := Txt.new(Db.names[zone.id].bs[i], 11 if b.kind == "banco" else 12, Color("#3a2a1d") if b.kind == "banco" else Color("#5e1f18"), 40)
			l.outline = 0
			l.anchor = 0.5
			l.position = Vector2(x, GROUND - SIGN_Y.get(b.kind, 100.0))
			fx.add_child(l)
		if not b.has("npc"): continue
		var def: Dictionary = Db.npcs[b.npc]
		var nx: float = x + NPC_OFF.get(b.kind, 0.0)
		var sh := _make_shadow()
		sh.position = Vector2(nx, GROUND)
		fx.add_child(sh)
		var s := Img.new(def.texture + "_0", Vector2(0.5, 1), 60)
		s.position = Vector2(nx, GROUND - 1)
		s.flip = nx > x or b.kind == "barraca"
		fx.add_child(s)
		var tw := s.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		var dur := randf_range(0.6, 0.8)
		tw.tween_property(s, "scale", Vector2(0.985, 1.03), dur)
		tw.tween_property(s, "scale", Vector2(1.01, 0.985), dur)
		var l := Txt.new(def.name, 12, Color(1, 0.83, 0.3), 70)
		l.position = Vector2(nx, GROUND - 52)
		fx.add_child(l)
		_npcs.append([Vector2(nx, GROUND), b.npc])
	var post := Txt.new("%s\n%s" % [t("← Acampamento"), t("Monstros →")], 12, Color(1, 0.97, 0.76), 70)
	post.position = Vector2(zone.safeUntil * T - 48, GROUND - 74)
	fx.add_child(post)

func _hall() -> void:
	var c := ColorRect.new()
	_bg = CanvasLayer.new()
	_bg.layer = -10
	c.color = Color(0.1, 0.06, 0.04)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.add_child(c)
	add_child(_bg)

func _make_shadow() -> Img:
	var s := Img.new(Art.glow(), Vector2(0.5, 0.5), 25)
	s.scale = Vector2(0.62, 0.13)
	s.modulate = Color(0, 0, 0, 0.55)
	return s

func _market() -> void:
	State.data.marketFrom = zone.id
	State.save()
	_leave("mercadao", 6)

func _leave(id: String, col: int) -> void:
	if leaving: return
	leaving = true
	Sfx.play("open")
	travel.emit(id, {"col": col})

func travel_to_camp(phase: int) -> void:
	_leave(Db.area_id(phase, 1), Db.MARKET_TILE)

func _arrive() -> void:
	var phase := int(zone.phase)
	var area := int(zone.get("area", 1))
	if phase > 0:
		if State.discover_portal(phase, area - 1) and area == 1:
			State.say(t("Novo lugar alcançado: {place}!", {"place": Db.phase_name(phase)}), "#d8c8ff")
		State.quest_arrive(phase, area)
	Sfx.ambience(zone.theme)
	Sfx.music(zone.theme)
	last_announced = Db.zone_name(zone.id)

# ---------- quadro ----------

func later(ms: float, fn: Callable) -> void:
	create_tween().tween_callback(fn).set_delay(ms / 1000)

func _physics_process(_d: float) -> void:
	var delta := 1000.0 / 60
	now += delta
	phys.now = now
	if leaving:
		if player.b.enable: phys.step(player.b, 1.0 / 60)
		player.position = Vector2(player.px, player.py)
		return
	if player.active:
		if ui_open:
			player.move({"left": false, "right": false, "jump": false, "drop": false}, delta)
			_set_hint("")
		else: _handle(delta)
	taps.clear()
	_auto_potion()
	phys.step(player.b, 1.0 / 60)
	player.position = Vector2(player.px, player.py)
	_shadow_tick()
	_ride()
	_bodies(delta)
	_ground_items()
	_monsters_attack()
	if now < _strike_until: _dash_strike()
	_sync_net(delta)
	_pet_tick(delta)
	_send_mobs()
	_camera_tick(delta)
	if player.b.down and now - _hurt_at > 500 and _firm(player.position):
		_safe = player.position
		State.set_spot(_safe)
	if player.py > BOTTOM + 70: _pit()
	_regen_t += delta
	if _regen_t >= 1000:
		_regen_t -= 1000
		_regen()
	State.quest_clock(delta, int(zone.phase), int(zone.get("area", 1)))
	Sfx.listener_x = player.px

func _shadow_tick() -> void:
	var gy := phys.ground_below(player.px, player.py, 9999)
	var k := clampf(1 - (gy - player.py) / 160, 0, 1)
	_shadow.position = Vector2(player.px, gy)
	_shadow.scale = Vector2(0.62, 0.13) * (0.5 + 0.5 * k)
	_shadow.modulate.a = 0.55 * k

func _camera_tick(delta: float) -> void:
	var half := get_viewport_rect().size.x / ZOOM / 2
	_look = lerpf(_look, player.facing * (70 if absf(player.b.vx) > 20 else 34), minf(1, delta / 420))
	var tx := clampf(player.px + _look, half, maxf(half, zone.widthTiles * T - half))
	var top := BOTTOM - VIEW_H / 2
	_cam_y = clampf(_cam_y, player.py - 85, player.py + 90)
	# de pé: assenta aos poucos mostrando mais do que vem por cima
	if player.b.down: _cam_y = lerpf(_cam_y, player.py - 62, 1 - exp(-delta / 420))
	_cam_y = minf(top, _cam_y)
	cam.position = Vector2(lerpf(cam.position.x, tx, 0.14), lerpf(cam.position.y, _cam_y, 0.12))

func _handle(delta: float) -> void:
	var near := _near()
	var up: bool = taps.has("interact") or (input.up and not _prev_up)
	_prev_up = input.up
	if near and up:
		player.move({"left": false, "right": false, "jump": false, "drop": false}, delta)
		near[1].call()
		return
	_set_hint(near[0] if near else "")
	if taps.has("run"): player.start_run(-1 if input.left else 1 if input.right else player.facing)
	player.move({"left": input.left, "right": input.right, "jump": input.jump or (input.up and near.is_empty()), "drop": input.down}, delta)
	if taps.has("dash") and player.dash():
		_combo = -1
		_share("dash", {})
	if taps.size() or input.values().has(true): _touched = now
	if input.attack: _attack()
	else: _auto_attack()
	for k in ["K", "R", "F"]:
		if taps.has(k): _cast(k)
	for q in 2:
		if taps.has("q%d" % q): _quick(q)

func _set_hint(s: String) -> void:
	if s == _hint.text: return
	_hint.text = s
	_hint.visible = s != ""
	hint_changed.emit(s)

func _near() -> Array:
	var p := player.position
	for q in _portals:
		if absf(q[0].x - p.x) < 34 and absf(q[0].y - p.y) < 50: return [t("Usar portal"), _use_portal.bind(q[1])]
	for d in _doors:
		if absf(d[0] - p.x) < 34 and absf(GROUND - p.y) < 50: return [d[1], d[2]]
	for n in _npcs:
		if absf(n[0].x - p.x) < 46 and absf(n[0].y - p.y) < 50: return [Db.npcs[n[1]].prompt.trim_prefix("E  "), _talk_to.bind(n[1])]
	return []

func _bodies(delta: float) -> void:
	var dt := 1.0 / 60
	var all := _shared and Net.is_host and remotes.size() > 0
	for e in enemies:
		if e.puppet:
			e.puppet_tick(delta)
			continue
		# longe da tela o monstro descansa: menos conta para o celular
		if not e.alive or (not all and absf(e.px - player.px) > 1100 and e._mode == Enemy.PATROL): continue
		var to := _aggro(e)
		e.tick(delta, to.x, to.y)
		phys.step(e.b, dt)
		if e.py > BOTTOM + 60: e.go_home()
	for p in _projs.duplicate():
		if not p.on: continue
		if p.b.enable:
			var was: Rect2 = p.b.rect()
			phys.step(p.b, dt)
			p.n.position = p.b.center()
			if p.kind == "flecha": p.n.rotation = atan2(p.b.vy, p.b.vx)
			if p.b.hit:
				# a queda é rápida: num quadro a flecha está acima do monstro e no outro já cravou no chão
				if p.kind == "flecha": _proj_hits(p, was.merge(p.b.rect()))
				if p.on: _hit_ground(p)
			else: _proj_hits(p, p.b.rect())
			if p.on and p.b.enable: _trail(p, delta)
		if p.on and now > p.dies:
			if p.kind == "fogo": _explode(p)
			else: _kill_proj(p)
	for it in _picks.duplicate():
		if not it.b.down or it.b.vx or it.b.vy: phys.step(it.b, dt)
		it.n.position = it.b.center()
		if now > it.dies: _drop_pick(it)
		elif now >= it.ready:
			var d: Vector2 = player.position + Vector2(0, -18) - it.n.position
			# moedas e itens são puxados para o herói quando ele chega perto
			if d.length() < 64 and (it.id == "moeda" or State.room_for(it.id) > 0):
				it.b.x += d.x * 0.16
				it.b.y += d.y * 0.16
			if it.b.overlaps(player.b): _collect(it)

func _firm(at: Vector2) -> bool:
	for p in zone.platforms:
		if p.has("move") or p.has("spring"): continue
		if absf(p.y * T - at.y) < 6 and at.x >= p.x * T + 64 and at.x <= (p.x + p.w) * T - 64: return true
	return false

# ---------- combate ----------

func _roll(base: float) -> Array:
	var crit := randf() < State.crit_chance
	var k: float = 1 + _buff.bonus if now < buff_until else 1.0
	return [maxi(1, roundi(base * State.damage_mult * k * randf_range(0.85, 1.15) * (1.6 if crit else 1.0))), crit]

func _aim(reach: float) -> Variant:
	var best = null
	var bd := INF
	for e in enemies:
		if not e.alive: continue
		var c := e.b.center()
		var dx := (c.x - player.px) * player.facing
		var dy := c.y - (player.py - 22)
		if dx < -8 or dx > reach or absf(dy) > 260: continue
		var d := Vector2(dx, dy).length()
		if d < bd:
			bd = d
			best = c
	return best

## Monstro vivo mais perto. side 0 = dos dois lados; senão só para aquele lado.
func _target(reach: float, high: float, side := 0, clear := false) -> Enemy:
	var best: Enemy = null
	var bd := INF
	var from := Vector2(player.px, player.py - 22)
	for e in enemies:
		if not e.alive: continue
		var d := e.b.center() - from
		if absf(d.x) > reach or absf(d.y) > high or (side != 0 and d.x * side < -8) or d.length() >= bd: continue
		if clear and not phys.clear_line(from, e.b.center()): continue
		bd = d.length()
		best = e
	return best

## Sem empurrar o analógico, o herói se vira para o monstro mais perto antes de golpear.
func _face(reach: float, high: float) -> void:
	if input.left or input.right or player.dashing or now < player.locked_until: return
	var e := _target(reach, high)
	if e and absf(e.px - player.px) > 6: player.facing = 1 if e.px > player.px else -1

const AUTO_REST := 20000.0

## Ataque automático: só com a pessoa jogando (para depois de 20 s sem toque), e só em quem dá para acertar.
func _auto_attack() -> void:
	if manual or not Settings.auto_attack or now - _touched > AUTO_REST or _in_safe(): return
	if now < _next_attack or player.dashing or now < player.locked_until: return
	var side := int(input.right) - int(input.left)
	if State.data.current == "guerreiro":
		if _target(62, 50, side) == null: return
		# o terceiro golpe avança: na beira de um buraco, recomeça a sequência
		var ahead := player.px + player.facing * 90
		if _combo == 1 and phys.ground_below(ahead, player.py, INF) == INF: _combo_until = 0
	else:
		if _target(380, 130, side, true) == null: return
		# o mago guarda um pouco de mana para os poderes
		if State.data.current == "mago" and State.mp < maxf(6, State.max_mp * 0.2): return
	_attack()

const LOW_HP := 0.35

func _auto_potion() -> void:
	if not Settings.auto_potion or not player.active or leaving or now < _potion_at or now < next_item: return
	if State.hp <= 0 or State.hp > State.max_hp * LOW_HP or _in_safe(): return
	var heals := range(2).filter(func(q):
		var id = State.data.quick[q]
		return id != null and (Db.items[id].get("heal", 0) or Db.items[id].get("healPct", 0)))
	for q in heals:
		if State.count_item(State.data.quick[q]) > 0:
			_potion_at = now + 2500
			_quick(q)
			return
	if now >= _potion_warn:
		_potion_warn = now + 60000
		State.say(t("Vida baixa e sem poção de vida nos atalhos!"), "#ff9f8a")

func _act(ms: float, fn: Callable) -> void:
	later(ms, func():
		if player.active and not leaving: fn.call())

func _attack() -> void:
	var p := player
	if now < _next_attack or p.dashing or now < p.locked_until: return
	var h: Dictionary = State.helmet
	if h.id == "guerreiro": _face(90, 60)
	else: _face(ARROW_RANGE if h.id == "arqueiro" else FIRE_RANGE, 260)
	if h.id == "guerreiro":
		_combo = (_combo + 1) % 3 if now < _combo_until else 0
		var s := _combo
		var fin := s == 2
		_next_attack = now + (460 if fin else 250) * State.attack_cooldown_mult
		_combo_until = 0.0 if fin else now + 520
		p.slash(s)
		_share("slash", {"s": s})
		Sfx.play("thrust" if fin else "swing%d" % s)
		_act(40 if fin else 60, _sword.bind(s))
	elif h.id == "arqueiro":
		_next_attack = now + h.attackCooldown * State.attack_cooldown_mult
		var shot := _launch(_aim(ARROW_RANGE))
		p.shoot_pose(shot[1])
		_act(60, func():
			var tip := p.tip(shot[1])
			fx.flash(tip, Color("#f2e6a0"), 0.6)
			Sfx.play("bow")
			_arrow(tip, shot[0], State.attack)
			_share("arrow", {"x": tip.x, "y": tip.y, "a": shot[0], "arm": shot[1]}))
	else:
		# sem mana, faíscas de graça (mais fracas) até ela voltar a um bom tanto: o mago nunca fica sem atacar
		if _dry and State.mp >= State.max_mp * 0.3: _dry = false
		var spark := _dry or not State.use_mp(6)
		if spark and not _dry:
			_dry = true
			State.say(t("Sem mana: o cajado solta faíscas até ela voltar. Uma poção resolve na hora."), "#9fb8ff")
			Sfx.play("noMana")
		_next_attack = now + h.attackCooldown * State.attack_cooldown_mult
		var to = _aim(FIRE_RANGE)
		var arm := p.aim_angle(to) if to != null else -95.0
		p.cast_pose(false, arm)
		_act(110, func():
			var tip := p.tip(arm)
			fx.flash(tip, Color("#ffb03a"), 0.5 if spark else 1.0)
			Sfx.play("fire", {"pitch": 1.5 if spark else 1.0})
			var a := (to - tip as Vector2).angle() if to != null else (0.0 if p.facing == 1 else PI)
			_fireball(tip, a, State.attack * (SPARK if spark else 1.4) * (1 + State.passive("chama_viva", "bonus")), false, 0.6 if spark else 1.0)
			_share("fire", {"x": tip.x, "y": tip.y, "a": a, "arm": arm}))

## [ângulo do disparo, ângulo do braço]: compensa a queda da flecha.
func _launch(to: Variant) -> Array:
	var p := player
	if to == null: return [-0.06 if p.facing == 1 else PI + 0.06, -93.0]
	var from := p.tip(p.aim_angle(to))
	var side := 1 if to.x >= from.x else -1
	var x := maxf(1, absf(to.x - from.x))
	var h: float = from.y - to.y
	var v2 := ARROW_V * ARROW_V
	var disc := v2 * v2 - ARROW_G * (ARROW_G * x * x + 2 * h * v2)
	var el := atan((v2 - sqrt(disc)) / (ARROW_G * x)) if disc >= 0 else PI / 4
	var a := -el if side == 1 else PI + el
	return [a, p.aim_angle(Vector2(p.px, p.py - 22) + Vector2.from_angle(a) * 100)]

func _sword(s: int) -> void:
	var p := player
	var f := p.facing
	var fin := s == 2
	var reach := 84.0 if fin else 64.0
	fx.sword(p.position, f, s)
	var box := Rect2(p.px - 6 if f == 1 else p.px - reach + 6, p.py - 56, reach, 60)
	var hit := false
	for e in enemies:
		if e.alive and box.intersects(e.b.rect()):
			_damage(e, State.attack * [1.0, 1.1, 1.7][s], f, 340 if fin else 180)
			hit = true
	if hit:
		Sfx.play("swordHit", {"pitch": 0.8 if fin else 1.0})
		_hitstop(90 if fin else 45, 0.006 if fin else 0.003)

func _cast(key: String) -> void:
	var def := Db.active_power(State.data.current, key)
	var lv := State.power_level(def.id)
	if lv == 0:
		State.say(t("{name} ainda não foi aprendido. Abra o botão Poderes.", {"name": def.name}), "#cccccc")
		return
	var p := player
	if p.dashing or now < p.locked_until or now < cd_until.get(def.id, 0): return
	var st := Db.power_stats(def.id, lv)
	var cost := roundi(st.mp * (1 - State.passive("mente_clara", "cost")))
	if not State.use_mp(cost):
		State.say(t("Mana insuficiente para {name} ({n} MP).", {"name": def.name, "n": cost}), "#9fb8ff")
		Sfx.play("noMana")
		return
	_face(320.0 if def.helmet == "guerreiro" else ARROW_RANGE if def.helmet == "arqueiro" else FIRE_RANGE, 80.0 if def.helmet == "guerreiro" else 260.0)
	cd_until[def.id] = now + st.cooldown
	cd_total[def.id] = st.cooldown
	fx.say(p.position + Vector2(0, -74), def.name, Art.rgb(int(def.color)), 13)
	_share("power", {"p": def.id})
	match def.id:
		"investida":
			_dash_hits.clear()
			_dash_mult = st.mult
			_strike_until = now + st.duration
			p.charge(st.duration)
			_share("charge", {"d": st.duration})
			Sfx.play("charge")
		"giro":
			_share("spin", {"n": st.hits, "r": st.radius})
			for i in int(st.hits):
				_act(i * 140 + 1, func():
					p.spin(130)
					Sfx.play("spin")
					fx.ring(p.position + Vector2(0, -24), Color("#d9e2ee"), 0.35, st.radius / 64 * 1.1, 180)
					if _area(p.position + Vector2(0, -24), st.radius, State.attack * st.mult, 200): _hitstop(35, 0.003))
		"grito":
			_buff = {"bonus": st.bonus, "reduce": st.reduce}
			buff_until = now + st.duration
			p.squash(0.85, 1.25)
			Sfx.play("warCry")
			shake(200, 0.006)
			_share("cry", {})
			_cry_fx(p.position)
			State.say(t("Grito de Guerra: +{a}% de dano por {b}s.", {"a": roundi(st.bonus * 100), "b": roundi(st.duration / 1000)}), "#ff9f8a")
		"tripla":
			var to = _aim(ARROW_RANGE)
			p.b.vel(-p.facing * 230, -340)
			p.locked_until = now + 260
			fx.dust(p.position, 5, p.facing)
			p.shoot_pose(_launch(to)[1])
			_act(90, func():
				var s := _launch(to)
				var tip := p.tip(s[1])
				fx.flash(tip, Color("#f2e6a0"), 0.9)
				Sfx.play("bow", {"pitch": 1.15})
				Sfx.play("volley", {"vol": 0.6})
				_fan(tip, s[0], int(st.arrows), State.attack * st.mult)
				_share("fan", {"x": tip.x, "y": tip.y, "a": s[0], "arm": s[1], "n": st.arrows}))
		"perfurante":
			var to = _aim(ARROW_RANGE + 200)
			if to != null: to.y -= 5
			var arm := p.aim_angle(to) if to != null else -90.0
			p.shoot_pose(arm)
			_act(70, func():
				var tip := p.tip(arm)
				var a := (to - tip as Vector2).angle() if to != null else (0.0 if p.facing == 1 else PI)
				fx.flash(tip, Color("#ffcf5a"), 1.1)
				Sfx.play("bowHeavy")
				_arrow(tip, a, State.attack * st.mult, {"pierce": int(st.pierce), "speed": 1.35, "grav": 0.0, "tint": Color("#ffcf5a")})
				_share("pierce", {"x": tip.x, "y": tip.y, "a": a, "arm": arm}))
		"chuva":
			var c := _area_target(ARROW_RANGE)
			p.shoot_pose(-165)
			Sfx.play("bow", {"pitch": 0.9})
			_share("rain", {"x": c.x, "y": c.y, "r": st.radius, "n": st.arrows})
			_rain(c, st.radius, int(st.arrows), State.attack * st.mult, false)
		"nova":
			p.cast_pose(true)
			p.b.vy = -260
			p.locked_until = now + 300
			_share("nova", {"r": st.radius})
			Sfx.play("novaCharge")
			_nova_charge(p.position)
			_act(230, func():
				_nova_blast(p.position, st.radius)
				Sfx.play("nova")
				shake(160, 0.006)
				if _area(p.position + Vector2(0, -22), st.radius, State.attack * st.mult, 300): _hitstop(70, 0))
		"gelo":
			var to = _aim(FIRE_RANGE)
			var arm := p.aim_angle(to) if to != null else -95.0
			p.cast_pose(false, arm)
			_act(100, func():
				var tip := p.tip(arm)
				fx.flash(tip, Color("#8ad8ff"), 1)
				Sfx.play("ice")
				var a := (to - tip as Vector2).angle() if to != null else (0.0 if p.facing == 1 else PI)
				_ice(tip, a, State.attack * st.mult, roundf(st.slow), st.get("radius", 0), st.get("splash", 0))
				_share("ice", {"x": tip.x, "y": tip.y, "a": a, "arm": arm, "r": st.get("radius", 0)}))
		"meteoro":
			var c := _area_target(FIRE_RANGE + 100)
			p.cast_pose(true)
			p.locked_until = now + 300
			c.y = phys.ground_below(c.x, c.y)
			_share("meteor", {"x": c.x, "y": c.y, "r": st.radius})
			_meteor(c, st.radius, func():
				shake(260, 0.01)
				if _area(c + Vector2(0, -20), st.radius, State.attack * st.mult, 360): _hitstop(90, 0))

func _area_target(r: float) -> Vector2:
	var a = _aim(r)
	return a if a != null else player.position + Vector2(player.facing * 220, -10)

func _cry_fx(at: Vector2) -> void:
	for i in 3: fx.ring(at + Vector2(0, -26), Color("#ff7a5a"), 0.3, 2, 420, i * 120)
	fx.light(at + Vector2(0, -26), Color("#ff7a5a"), 320, 500)

func _nova_charge(at: Vector2) -> void:
	var c := fx.img("brilho", at + Vector2(0, -30), 120, {"tint": Color("#b08cff"), "scale": Vector2.ONE * 0.3, "add": true})
	fx.go(c, 220, {"scale": Vector2.ONE * 1.6, "modulate:a": 0.3})

func _nova_blast(at: Vector2, r: float) -> void:
	fx.ring(at + Vector2(0, -22), Color("#c8a8ff"), 0.2, 2.2 * r / 140, 400)
	fx.burst(at + Vector2(0, -22), Color("#b08cff"), 24, r * 0.7)
	fx.light(at + Vector2(0, -22), Color("#b08cff"), r * 3, 420, 0.8)

func _meteor(at: Vector2, r: float, impact := Callable()) -> void:
	var warn := fx.ellipse(at + Vector2(0, -4), Vector2(r * 2.6, 34), Color(1, 0.48, 0.1, 0.4), 45)
	var tw := warn.create_tween().set_loops(3)
	tw.tween_property(warn, "modulate:a", 0.9, 0.12)
	tw.tween_property(warn, "modulate:a", 0.35, 0.12)
	Sfx.play("meteorFall")
	var rock := fx.img("bola_fogo", at + Vector2(160, -520), 120, {"scale": Vector2.ONE * 2.4, "rot": 1.9})
	var tail := fx.img(Art.glow(), Vector2.ZERO, 0, {"add": true, "tint": Color(1, 0.5, 0.15, 0.8), "scale": Vector2.ONE * 1.1})
	tail.reparent(rock, false)
	var t2 := rock.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t2.tween_property(rock, "position", at + Vector2(0, -12), 0.65)
	t2.tween_callback(func():
		rock.queue_free()
		warn.queue_free()
		_boom(at + Vector2(0, -12), r / 9, 380)
		fx.burst(at + Vector2(0, -12), Color("#ff7a1a"), 30, r * 0.8)
		fx.light(at, Color("#ff8a2a"), r * 4, 520, 0.9)
		Sfx.play("meteor")
		if impact.is_valid(): impact.call())

func _boom(at: Vector2, s: float, ms: float) -> void:
	var b := fx.img("bola_fogo", at, 120, {"add": true})
	fx.go(b, ms, {"scale": Vector2.ONE * s, "modulate:a": 0.0}, Tween.TRANS_QUAD)

func _rain(c: Vector2, r: float, n: int, dmg: float, other: bool) -> void:
	later(150, func(): Sfx.play("volley"))
	var m := fx.ellipse(c + Vector2(0, 10), Vector2(r * 2.6, 30), Color(1, 0.75, 0.35, 0.5), 45)
	fx.go(m, 500, {"modulate:a": 0.0}, Tween.TRANS_LINEAR, Tween.EASE_IN, 600)
	for i in n:
		later(150 + i * 55, func():
			var x := c.x + randf_range(-r, r)
			_arrow(Vector2(x - 40, c.y - 420), atan2(420, 40), dmg, {"speed": 1.1, "tint": Color("#e8d4b0"), "other": other}))

func _area(at: Vector2, r: float, base: float, knock: float) -> bool:
	var hit := false
	for e in enemies:
		if e.alive and _dist(at, e.b.rect()) <= r:
			_damage(e, base, -1 if e.px < at.x else 1, knock)
			hit = true
	return hit

static func _dist(p: Vector2, r: Rect2) -> float:
	return p.distance_to(p.clamp(r.position, r.end))

func _dash_strike() -> void:
	var box := player.b.rect().grow_individual(10, 0, 10, 0)
	for e in enemies:
		if e.alive and not e in _dash_hits and box.intersects(e.b.rect()):
			_dash_hits.append(e)
			_damage(e, State.attack * _dash_mult, player.facing, 320)
			_hitstop(60, 0.004)

## Peso do golpe: tremida e, jogando sozinho, um instante quase parado.
func _hitstop(ms: float, k: float) -> void:
	if k > 0: shake(ms + 40, k)
	if remotes.is_empty() and Engine.time_scale == 1.0:
		Engine.time_scale = 0.08
		await get_tree().create_timer(ms / 1000 * 0.7, true, false, true).timeout
		Engine.time_scale = 1.0

func _exit_tree() -> void:
	Engine.time_scale = 1.0

# ---------- projéteis ----------

func _add_proj(p: Proj, z := 110) -> void:
	p.b.hit_solid = true
	p.b.through = true
	p.n.z_index = z
	p.n.position = p.b.center()
	add_child(p.n)
	_projs.append(p)

func _kill_proj(p: Proj) -> void:
	if not p.on: return
	p.on = false
	p.n.queue_free()
	_projs.erase(p)

func _arrow(at: Vector2, a: float, dmg: float, o := {}) -> void:
	var p := Proj.new()
	p.kind = "flecha"
	p.n = Img.new("flecha")
	p.n.rotation = a
	p.n.modulate = o.get("tint", Color.WHITE)
	p.b = Phys.Body.new(at.x - 9, at.y - 6, 18, 12)
	p.b.gravity_y = ARROW_G * o.get("grav", 1.0) - 1100
	var v: Vector2 = Vector2.from_angle(a) * ARROW_V * o.get("speed", 1.0)
	p.b.vel(v.x, v.y)
	p.dmg = dmg
	p.dir = 1 if v.x >= 0 else -1
	p.from = at
	p.pierce = o.get("pierce", 0)
	p.other = o.get("other", false)
	p.dies = now + 2200
	_add_proj(p)

func _fan(at: Vector2, a: float, n: int, dmg: float, other := false) -> void:
	for i in n: _arrow(at, a + (i - (n - 1) / 2.0) * (0.34 / maxi(1, n - 1)) * 2, dmg, {"other": other})

func _glowing(p: Proj, c: Color, s: float) -> void:
	if Settings.lights:
		var g := Img.new(Art.glow())
		g.modulate = c
		g.scale = Vector2.ONE * s
		g.material = Art.add_mat
		p.n.add_child(g)

func _fireball(at: Vector2, a: float, dmg: float, other := false, size := 1.0) -> void:
	var p := Proj.new()
	p.kind = "fogo"
	p.n = Img.new("bola_fogo")
	p.n.scale *= size
	p.b = Phys.Body.new(at.x - 10, at.y - 10, 20, 20)
	p.b.gravity = false
	p.b.vel(cos(a) * 440, sin(a) * 440)
	p.dmg = dmg
	p.dir = 1 if cos(a) >= 0 else -1
	p.other = other
	p.dies = now + FIRE_RANGE / 440 * 1000
	_glowing(p, Color(1, 0.55, 0.2, 0.7), 1.3)
	_add_proj(p)

func _ice(at: Vector2, a: float, dmg: float, slow: float, r: float, splash: float, other := false) -> void:
	var p := Proj.new()
	p.kind = "gelo"
	p.n = Img.new("gelo")
	p.n.rotation = a
	p.b = Phys.Body.new(at.x - 10, at.y - 6, 20, 12)
	p.b.gravity = false
	p.b.vel(cos(a) * 560, sin(a) * 560)
	p.dmg = dmg
	p.dir = 1 if cos(a) >= 0 else -1
	p.slow = slow
	p.radius = r
	p.splash = splash
	p.other = other
	p.dies = now + 1200
	_glowing(p, Color(0.4, 0.8, 1, 0.6), 1.2)
	_add_proj(p)

func _trail(p: Proj, delta: float) -> void:
	if not Settings.trails: return
	p.trail += delta
	if p.trail < 34: return
	p.trail = 0
	var c := Color(1, 0.6, 0.2, 0.7) if p.kind == "fogo" else Color(0.6, 0.9, 1, 0.7) if p.kind == "gelo" else Color(1, 1, 0.9, 0.22)
	var i := fx.img("brilho" if p.kind != "flecha" else p.n.texture, p.n.position, 105, {"tint": c, "add": true, "rot": p.n.rotation, "scale": Vector2.ONE * (0.55 if p.kind != "flecha" else 1.0)})
	fx.go(i, 260, {"scale": i.scale * 0.2 if p.kind != "flecha" else i.scale, "modulate:a": 0.0})

func _proj_hits(p: Proj, box: Rect2) -> void:
	for e in enemies:
		if not p.on: return
		if not e.alive or not box.intersects(e.b.rect()): continue
		if p.kind == "fogo": _explode(p)
		elif p.kind == "gelo":
			if not p.other: _damage(e, p.dmg, p.dir, 120, p.slow)
			_shatter(p, e)
		elif not e in p.hits:
			p.hits.append(e)
			if not p.other:
				var d := p.n.position.distance_to(p.from)
				_damage(e, p.dmg * (1.0 if d <= 320 else maxf(0.6, 1 - (d - 320) / 900)), p.dir)
			if p.hits.size() > p.pierce: _kill_proj(p)

func _hit_ground(p: Proj) -> void:
	if p.kind == "fogo": _explode(p)
	elif p.kind == "gelo": _shatter(p, null)
	else:
		p.b.enable = false
		p.dies = now + 1300
		p.n.create_tween().tween_property(p.n, "modulate:a", 0.0, 0.4).set_delay(0.9)

func _explode(p: Proj) -> void:
	if not p.on: return
	var c := p.b.center()
	_kill_proj(p)
	_boom(c, 3, 240)
	fx.burst(c, Color("#ffb03a"), 12, 40)
	fx.light(c, Color("#ff9a3a"), 190, 260, 0.7)
	Sfx.play("boom", {"x": c.x})
	if p.other: return
	var reach := 46.0 + State.passive("chama_viva", "splash")
	for e in enemies:
		if e.alive and _dist(c, e.b.rect()) <= reach: _damage(e, p.dmg, p.dir)

func _shatter(p: Proj, struck: Variant) -> void:
	var c := p.b.center()
	_kill_proj(p)
	Sfx.play("iceHit", {"x": c.x})
	fx.burst(c, Color("#8ad8ff"), 14, maxf(30, p.radius * 0.6))
	fx.light(c, Color("#8ad8ff"), maxf(120, p.radius * 2.4), 300)
	if p.radius <= 0: return
	fx.ring(c, Color("#aee6ff"), 0.2, p.radius / 64, 320)
	if p.other or p.splash <= 0: return
	for e in enemies:
		if e.alive and e != struck and _dist(c, e.b.rect()) <= p.radius: _damage(e, p.dmg * p.splash, p.dir, 60, p.slow)

func _damage(e: Enemy, base: float, dir: int, knock := 180.0, slow_ms := 0.0) -> void:
	_pet_prey[e] = now
	if now - _pet_bitten.get(e, -INF) < PET_PREY_MS: base *= 1 + State.pet_stat("pack") / 100
	var r := _roll(base)
	if slow_ms > 0: e.slow(slow_ms)
	var died := e.hurt(r[0], dir, knock)
	Sfx.play("enemyHit", {"pitch": 1 / maxf(0.7, e.def.scale), "x": e.px, "voice": e.def.archetype if randf() < 0.35 else ""})
	if r[1]: Sfx.play("crit")
	if _shared: Net.send({"t": "hit", "i": e.idx, "d": r[0], "s": roundi(slow_ms), "k": dir})
	_steal(r[0])
	fx.burst(e.position + Vector2(0, -e.tall / 2), Color("#ffcf5a") if r[1] else Color.WHITE, 10 if r[1] else 6, 46 if r[1] else 30)
	fx.number(e.position + Vector2(0, -e.tall), "%d!" % r[0] if r[1] else str(r[0]), Color("#ffcf5a") if r[1] else Color.WHITE, 21 if r[1] else 15)
	if died: _reward(e)

func _steal(d: float) -> void:
	var s := State.passive("vampirismo", "steal")
	if s <= 0: return
	if now >= _steal_end:
		_steal_end = now + 1000
		_steal_left = State.max_hp * Db.LIFE_STEAL_CAP
	var a := minf(d * s, _steal_left)
	_steal_left -= a
	if a > 0: State.heal(a)

func _give_xp(e: Enemy, k: float) -> void:
	var xp := maxi(1, roundi(e.def.xp * Db.xp_factor(State.level, int(e.def.level), int(e.def.phase)) * k))
	fx.say(e.position + Vector2(0, -e.tall - 18), "+%d XP" % xp + ("" if k == 1 else " (%s)" % t("ajuda")), Color("#9fe0ff"), 13)
	if State.gain_xp(xp) > 0: celebrate()
	State.quest_kill(e.def.id)
	if State.record_kill(e.def.id): State.say(t("Nova espécie no bestiário: {name}.", {"name": e.def.name}), "#c6f5c2")

func _reward(e: Enemy) -> void:
	_give_xp(e, 1)
	var d: Dictionary = e.def
	var n := 8 if d.boss else randi_range(1, 2)
	var total := randi_range(int(d.gold[0]), int(d.gold[1])) * (1 + State.pet_stat("gold") / 100)
	for i in n: _pickup(e.position + Vector2(0, -20), "moeda", maxi(1, roundi(total / n)))
	var qty := 1 + floori((d.phase - 1) / 6.0)
	for x in d.drops:
		if randf() >= x.chance * (1 + State.pet_stat("loot") / 100): continue
		var material: bool = Db.items[x.item].kind == "material"
		var twice := 2 if material and randf() * 100 < State.pet_stat("double") else 1
		var item: String = Db.own_drop(x.item, State.data.current)
		_pickup(e.position + Vector2(0, -20), item, qty * twice if material else 1)
		if not Db.is_rare(item): continue
		State.say(t("Que sorte! {name} soltou {item}!", {"name": d.name, "item": Db.items[item].name}), "#ffd34d")
		Sfx.play("learn")
	_pet_kill(e)
	if d.boss:
		State.say(t("{name} foi derrotado! Ele vai se reerguer em 1 minuto.", {"name": d.name}), "#ffcf5a")
		shake(500, 0.008)

# ---------- monstros da zona ----------

func _aggro(e: Enemy) -> Vector2:
	var best := player.position
	if _shared:
		for r in remotes.values():
			if e.position.distance_to(r.position) < e.position.distance_to(best): best = r.position
	return best

func _in_safe() -> bool:
	return zone.safe or (zone.has("safeUntil") and player.px < zone.safeUntil * T)

func _monsters_attack() -> void:
	if now < player.inv_until or not player.active or _in_safe(): return
	var hero := player.b.rect()
	for e in enemies:
		if e.alive and e.can_hit() and e.b.rect().grow_individual(16, 10, 16, 10).intersects(hero):
			e.lunge(player.px)
			e.landed()
			_hurt(e.def.damage, 1 if e.px < player.px else -1, e)
			return

func set_chase(e: Enemy) -> void:
	if e.def.boss: return
	var safe: float = zone.get("safeUntil", 0) * T if zone.get("safeUntil") else 0.0
	var col := floori(e.px / T)
	var a := col
	var z := col + 1
	if e.def.flying:
		a -= 14
		z += 14
	else:
		var row := roundi(e.py / T)
		var parts: Array = zone.platforms.filter(func(q): return int(q.y) == row if q.get("oneWay", false) else absi(int(q.y) - row) <= 2)
		parts.sort_custom(func(p, q): return p.x < q.x)
		for i in parts.size():
			var q: Dictionary = parts[i]
			if col >= q.x and col < q.x + q.w and int(q.y) == row:
				a = q.x
				z = q.x + q.w
				var j := i + 1
				while j < parts.size() and parts[j].x <= z:
					z = maxi(z, parts[j].x + parts[j].w)
					j += 1
				j = i - 1
				while j >= 0 and parts[j].x + parts[j].w >= a:
					a = mini(a, parts[j].x)
					j -= 1
				break
	e.chase_min = maxf(a * T + 10, safe + T)
	e.chase_max = z * T - 10

func floor_below(x: float, y: float) -> bool:
	if x < ((zone.safeUntil if zone.get("safeUntil") else 0) + 1) * T: return false
	for s in phys._cols.get(floori(x / T), []):
		if s.r.position.y > y: return true
	return false

func slam(g: Enemy, mine := false) -> void:
	if mine and _shared and Net.is_host: Net.send({"t": "fx", "k": "slam", "i": g.idx})
	Sfx.play("slam", {"x": g.px})
	shake(220, 0.008)
	fx.dust(g.position + Vector2(-40, 0), 7, -1)
	fx.dust(g.position + Vector2(40, 0), 7, 1)
	fx.burst(g.position, Color("#d8ccb8"), 16, 60)
	fx.wave(g.position, "onda_%d" % int(g.def.phase))
	var p := player
	if p.b.down and absf(p.px - g.px) < 170 and absf(p.py - g.py) < 40 and now >= p.inv_until:
		_hurt(roundf(g.def.damage * 0.8), -1 if p.px < g.px else 1, g)
		State.say(t("A onda de choque de {name} te atingiu! Pule na hora da queda.", {"name": g.def.name}), "#ff9f8a")

func _hurt(raw: float, dir: int, from: Enemy) -> void:
	var p := player
	if randf() * 100 < State.pet_stat("dodge"):
		p.inv_until = now + 900
		fx.say(p.position + Vector2(0, -48), t("Atravessou!"), _pet_color(), 15)
		if pet: pet.cheer(now)
		return
	var red: float = _buff.reduce if now < buff_until else 0.0
	var n := maxi(1, roundi(raw * maxf(0.2, State.damage_taken_mult - red)))
	var save_s := State.pet_stat("save")
	var saved := save_s > 0 and n >= State.hp and State.hp > 0 and now >= _pet_save_at
	if saved:
		n = maxi(0, ceili(State.hp) - 1)
		_pet_save_at = now + save_s * 1000
		State.say(t("{name} segurou o golpe fatal!", {"name": _pet_name()}), "#" + _pet_color().to_html(false))
		fx.burst(p.position + Vector2(0, -24), _pet_color(), 20, 60)
		if pet: pet.cheer(now)
	State.quest_hit()
	State.damage(n)
	_hurt_at = now
	p.inv_until = now + (2000 if saved else 900)
	if p.running: p.b.vy = -140
	else:
		p.locked_until = now + 200
		p.b.vel(dir * 180, -220)
		p.facing = -dir
	p.hurt_pose()
	Sfx.play("hurt")
	Settings.buzz(40)
	_combo = -1
	fx.number(p.position + Vector2(0, -48), "-%d" % n, Color("#ff6b6b"), 17)
	shake(110, 0.005)
	var back := State.pet_stat("thorns")
	if back > 0 and from.alive: _pet_hit(from, n * back / 100)
	if State.hp <= 0: _die()

func _pit() -> void:
	if not player.active: return
	var n := maxi(1, roundi(State.max_hp * 0.15))
	State.damage(n)
	if State.hp <= 0:
		_die()
		return
	State.say(t("Você caiu! -{n} de vida.", {"n": n}), "#ff9f8a")
	Sfx.play("pit")
	player.put(_safe + Vector2(0, -4))
	player.inv_until = now + 1000

func _die() -> void:
	if leaving: return
	var lost := floori(State.data.gold * 0.7)
	State.add_gold(-lost)
	var phase := maxi(1, int(zone.phase))
	var tut: bool = zone.id == "tutorial"
	var where := t("no começo da trilha") if tut else t("no acampamento de {place}", {"place": Db.phase_name(phase)})
	State.say(t("Você desmaiou e acordou {where}. Perdeu {n} moedas, 70% do que levava (as do banco ficam seguras).", {"where": where, "n": lost}), "#ff6b6b")
	player.b.vx = 0
	player.defeated()
	leaving = true
	Sfx.play("faint")
	Settings.buzz(200)
	later(700, func():
		State.full_restore()
		travel.emit("tutorial" if tut else Db.area_id(phase, 1), {"col": 3 if tut else 9}))

func _regen() -> void:
	if not player.active: return
	var mana := not player.running and Time.get_ticks_msec() - State.last_mp_spent > 3000
	if _in_safe():
		State.heal(ceilf(State.max_hp * 0.08))
		if mana: State.restore_mp(State.max_mp * 0.01)
		return
	if mana: State.restore_mp(State.mana_regen)
	if now - _hurt_at > 5000: State.heal(maxi(1, roundi(State.max_hp * 0.01)))

func celebrate() -> void:
	var p := player
	Sfx.play("levelUp")
	Settings.buzz(80)
	State.say(t("{name} subiu para o nível {n}! Vida e mana restauradas.", {"name": State.helmet.name, "n": State.level}), "#ffcf5a")
	fx.burst(p.position + Vector2(0, -20), Color("#ffcf5a"), 26, 60)
	fx.ring(p.position + Vector2(0, -20), Color("#ffe9a3"), 0.2, 1.4, 600)
	var beam := fx.img(Art.glow(), p.position + Vector2(0, -90), 95, {"add": true, "tint": Color(1, 0.85, 0.4, 0.9), "scale": Vector2(1.2, 6)})
	fx.go(beam, 900, {"scale:x": 0.1, "modulate:a": 0.0})
	level_up.emit()

func _quick(i: int) -> void:
	var id = State.data.quick[i]
	if id == null:
		State.say(t("Atalho {n} vazio. Escolha um consumível na mochila.", {"n": i + 1}), "#cccccc")
		return
	if now < next_item: return
	var r := State.use_item(id)
	if not r.ok:
		Sfx.play("error")
		State.say(r.text, "#cccccc")
		return
	next_item = now + 800
	var c := Color("#7db8ff") if id == "pocao_mana" else Color("#ff9fd0") if id == "pocao_pet" else Color("#7dff8a")
	fx.say(player.position + Vector2(0, -50), r.text, c, 15)
	fx.burst(player.position + Vector2(0, -24), c, 10, 26)
	fx.light(player.position + Vector2(0, -24), c, 120, 350)

# ---------- coleta ----------

func _pickup(at: Vector2, id: String, qty: int) -> void:
	var p := Pick.new()
	p.id = id
	p.qty = qty
	p.n = Img.new("moeda" if id == "moeda" else "item_" + id, Vector2(0.5, 0.5), 90)
	if id.begins_with("eq_"): p.n.scale = Vector2(0.8, 0.8)
	var s := p.n.size * p.n.scale
	p.b = Phys.Body.new(at.x - s.x / 2, at.y - s.y / 2, s.x, s.y)
	p.b.bounce = 0.4
	p.b.drag = 300
	p.b.vel(randf_range(-140, 140), randf_range(-380, -260))
	p.ready = now + 300
	# achado raro espera um minuto: dá tempo de abrir espaço na mochila
	var rare := Db.is_rare(id)
	p.dies = now + (60000 if rare else 20000)
	p.n.position = at
	if rare: _shine(p.n)
	elif id != "moeda" and Settings.lights:
		var g := Img.new(Art.glow(), Vector2(0.5, 0.5), -1)
		g.scale = Vector2.ONE * 0.6
		g.modulate = Color(0.8, 1, 0.75, 0.5)
		g.material = Art.add_mat
		p.n.add_child(g)
	add_child(p.n)
	_picks.append(p)

## Coluna de luz dourada em volta do item raro no chão.
func _shine(n: Img) -> void:
	var beam: Img
	for big in [Vector2(0.6, 3.4), Vector2(1.3, 1.3)]:
		var g := Img.new(Art.glow(), Vector2(0.5, 0.78 if big.y > 2 else 0.5), -1)
		g.scale = big / n.scale
		g.modulate = Color(1, 0.83, 0.3, 0.75 if big.y > 2 else 0.5)
		g.material = Art.add_mat
		g.show_behind_parent = true
		n.add_child(g)
		if not beam: beam = g
	var tw := beam.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	tw.tween_property(beam, "scale:x", 0.9 / n.scale.x, 0.7)
	tw.tween_property(beam, "scale:x", 0.6 / n.scale.x, 0.7)

## Chão onde o mascote pisa: o mais perto abaixo da altura do herói, ou a própria altura sobre um buraco.
func _pet_floor(x: float, y: float) -> float:
	var g := phys.ground_below(x, y + 14, y)
	return g if g - y < 150 else y

## O instante em que um vira o outro: clarão, anel e faíscas.
func _pet_pop(at: Vector2, c: Color) -> void:
	fx.flash(at, Color.WHITE, 1.6)
	fx.ring(at, c, 0.15, 0.8, 420)
	fx.burst(at, c, 14, 44)

func _show_pet(first := false) -> void:
	var out = State.pet_out
	var away := State.pets_away.map(func(id): return [id, State.pet_of(id).level])
	var old := pet
	# ao entrar na área eles já estão ali; quem desmaia tomba no _pet_hurt
	var changed := crew.show_pets(out, away, player.facing, first)
	if pet != old:
		_pet_y = player.py
		_pet_tired = false
		_pet_safe = now + 2500 # acabou de chegar ou de voltar: tempo de se ajeitar
		_pet_bite_at = now + 900
	if changed and not first: Sfx.play("learn", {"pitch": 1.3 if pet else 0.85})

## `view`: o da vez, o nível (pl), se está guardado (pg) ou desmaiado (pd) e todos os guardados (po).
func _show_other_pet(id: int, view: Dictionary) -> void:
	if not remotes.has(id): return
	var known: bool = _pets.has(id) # quem acaba de chegar já vem com eles
	if not known: _pets[id] = Pet.Crew.make(self, remotes[id], true)
	var c: Pet.Crew = _pets[id]
	var id_ = view.get("pet")
	var away: bool = view.get("pg") == true
	var down: bool = view.get("pd") == true
	var po = view.get("po")
	if not po is Array: po = [[id_, int(view.get("pl", 1))]] if away and not down and id_ != null else []
	var was := c.pet
	c.show_pets(null if away or down else id_, po, remotes[id].facing, not known or down)
	if c.pet and c.pet != was: c.pet.set_meta("chao", remotes[id].position.y)

func _pet_color() -> Color:
	return Pet.COLORS.get(State.character.get("pet"), Color.WHITE)

func _pet_name() -> String:
	return State.pet_name(State.character.pet)

func _pet_level_up(level: int, id: String, before: int) -> void:
	var c: Color = Pet.COLORS[id]
	var with_: bool = pet != null and pet.id == id
	var at := (pet.position if with_ else player.position) + Vector2(0, -20)
	if with_: pet.cheer(now)
	elif crew.orbs.has(id):
		crew.orbs[id].level = level
		at = crew.orbs[id].core_at()
	fx.burst(at, c, 16, 50)
	fx.ring(at, c, 0.15, 0.9, 500)
	# com oito guardados seria aviso o tempo todo: deles, só de 5 em 5 níveis
	if not with_ and level < Pet.MAX_LEVEL and level / 5 == before / 5: return
	var who := {"name": State.pet_name(id), "n": level}
	State.say(t("{name} chegou ao nível máximo!", who) if level >= Pet.MAX_LEVEL else t("{name} subiu para o nível {n}!", who), "#" + c.to_html(false))
	Sfx.play("questDone")

## Golpe do mascote: sem crítico, sem roubo de vida do herói e sem empurrar.
func _pet_hit(e: Enemy, damage: float, slow_ms := 0.0) -> void:
	var n := maxi(1, roundi(damage))
	if slow_ms > 0: e.slow(slow_ms)
	var died := e.hurt(n, -1 if e.px < player.px else 1, 0)
	if _shared: Net.send({"t": "hit", "i": e.idx, "d": n, "s": roundi(slow_ms), "k": 1})
	fx.burst(e.position + Vector2(0, -e.tall / 2), _pet_color(), 5, 26)
	fx.number(e.position + Vector2(14, -e.tall + 6), str(n), _pet_color(), 13)
	if died: _reward(e)

## Mordida, com o que cada espécie acrescenta.
func _pet_attack(e: Enemy) -> void:
	var lv: int = State.pet_of(State.character.pet).level
	var power := Pet.power(lv, int(e.def.level))
	if power < 1 and not _pet_warned:
		_pet_warned = true
		State.say(t("{name} ainda é pequeno para estes monstros: luta bem até o Nv {n}.", {"name": _pet_name(), "n": Pet.match_level(lv)}), "#ffcf5a")
	var base := State.attack * State.damage_mult * Pet.bite(lv) * power * randf_range(0.85, 1.15)
	_pet_bite_at = now + Pet.BITE_MS
	_pet_bitten[e] = now
	pet.cheer(now)
	Sfx.play("enemyHit", {"pitch": 1.5, "x": e.px})
	_pet_hit(e, base, State.pet_stat("slow") * 1000)
	var vamp := State.pet_stat("vamp")
	if vamp > 0: State.heal(base * vamp / 100)
	var poison := State.pet_stat("poison")
	if poison > 0:
		for i in 3: later((i + 1) * 1000, func(): if is_instance_valid(e) and e.alive: _pet_hit(e, base * poison / 300))
	_pet_quake(e, base)
	# o monstro revida; o chefe já machuca só de encostar
	if e.alive and not e.def.boss and now >= _pet_safe and randf() < Pet.COUNTER:
		e.lunge(pet.position.x)
		_pet_hurt(e)

func _pet_quake(e: Enemy, base: float) -> void:
	var quake := State.pet_stat("quake")
	if quake <= 0: return
	_pet_bites += 1
	if _pet_bites % 4: return
	Sfx.play("slam", {"x": e.px})
	shake(140, 0.004)
	var at := e.position
	for x in enemies.duplicate():
		if x.alive and absf(x.position.x - at.x) < 130 and absf(x.position.y - at.y) < 70: _pet_hit(x, base * quake / 100)

func _pet_hurt(e: Enemy) -> void:
	var p := pet
	if not p: return
	var big := randf() < Pet.BIG_CHANCE
	var n := maxi(1, roundi(e.def.damage * Pet.taken(State.pet_of(p.id).level) * randf_range(0.8, 1.2) * (Pet.BIG_MULT if big else 1.0)))
	_pet_safe = now + Pet.SAFE_MS
	_pet_hurt_at = now
	fx.say(p.position + Vector2(0, -48), "-%d" % n, Color("#ff6b6b") if big else Color("#ff9f8a"), 17 if big else 13)
	Sfx.play("hurt", {"pitch": 1.6, "x": p.position.x})
	p.hurt()
	if n >= State.pet_of(p.id).hp: crew.pet = null # o _show_pet não apaga: ele tomba e some sozinho
	State.pet_life(-n)
	if pet: return
	p.faint()
	fx.burst(p.position + Vector2(0, -20), _pet_color(), 18, 50)
	State.say(t("{name} desmaiou! Use uma Poção Pet, do Mercador Bento, para ele voltar.", {"name": _pet_name()}), "#ff9f8a")

## O bote de um monstro também pega o mascote que estiver no caminho.
func _pet_danger() -> void:
	if not pet or now < _pet_safe or State.hp <= 0 or _in_safe(): return
	var box := Rect2(pet.position + Vector2(-12, -28), Vector2(24, 28))
	for e in enemies:
		if e.alive and e.can_hit() and e.b.rect().grow_individual(16, 10, 16, 10).intersects(box):
			_pet_hurt(e)
			return

## Longe da briga ele se recupera: devagar no campo, mais rápido guardado e na vila.
func _pet_rest() -> void:
	if now < _pet_rest_at: return
	_pet_rest_at = now + 1000
	var safe := _in_safe()
	var out = State.pet_out
	for id in State.pets_away + ([out] if out != null else []):
		var k := State.pet_life_of(id)
		if k < 1 and (id != out or now - _pet_hurt_at > 4000):
			State.pet_life(maxf(1, Pet.max_hp(id, State.pet_of(id).level) * (0.1 if safe else 0.04 if id == out else 0.06)), id)
		if id == out and k >= Pet.BACK: _pet_tired = false

## O que o mascote faz quando você derruba um monstro.
func _pet_kill(e: Enemy) -> void:
	var soul := State.pet_stat("soul")
	if soul > 0: State.restore_mp(State.max_mp * soul / 100)
	var at := pet.position if pet else e.position
	if randf() * 100 < State.pet_stat("gift"):
		_pickup(at + Vector2(0, -24), "pocao_vida" if randf() < 0.6 else "pocao_mana", 1)
		if pet: pet.cheer(now)
	var dig := roundi(State.pet_stat("dig"))
	if dig <= 0: return
	_pet_kills += 1
	if _pet_kills < dig: return
	_pet_kills = 0
	for i in 5: _pickup(at + Vector2(0, -16), "moeda", maxi(1, roundi(e.def.gold[1] * 3 / 5.0)))
	if pet: pet.cheer(now)

## O mascote segue o herói, morde quem ele atacou e busca as moedas e os itens que caíram perto.
func _pet_tick(delta: float) -> void:
	for id in _pets:
		var r: Remote = remotes[id]
		var o: Pet = _pets[id].pet
		if not o: continue
		if not r.frame in ["jump", "fall"]: o.set_meta("chao", r.position.y)
		o.tick(now, delta, Vector2(r.position.x, o.get_meta("chao")), r.facing, _pet_floor)
	_pet_rest()
	_pet_danger()
	if not pet: return
	pet.life = State.pet_life_of(pet.id)
	if pet.life < Pet.TIRED: _pet_tired = true
	if player.b.down: _pet_y = player.py
	var heal := State.pet_stat("heal")
	if heal > 0 and now >= _pet_heal_at and State.hp > 0 and State.hp < State.max_hp:
		_pet_heal_at = now + 6000
		var n := maxi(1, roundi(State.max_hp * heal / 100))
		State.heal(n)
		fx.say(player.position + Vector2(0, -48), "+%d" % n, Color("#8ff08a"), 13)
	var reach := 1 + State.pet_stat("reach") / 100
	var best: Pick = null
	var near := INF
	for it in _picks:
		if now < it.ready + 250: continue
		if absf(it.n.position.x - player.px) > PET_REACH.x * reach or absf(it.n.position.y - player.py) > PET_REACH.y * reach: continue
		# mochila cheia: deixa no chão, sem ficar tentando
		if it.id != "moeda" and State.room_for(it.id) <= 0: continue
		var d := it.n.position.distance_to(pet.position)
		if d < near:
			near = d
			best = it
	var prey: Enemy = null
	near = INF
	# ataca sozinho quem estiver por perto, com o ataque automático ligado ou não; primeiro, quem o herói já enfrenta
	var safe := _in_safe()
	for e in enemies:
		if not e.alive: continue
		var mine: bool = now - _pet_prey.get(e, -INF) < PET_PREY_MS
		if safe and not mine: continue
		var d: float = e.position.distance_to(pet.position) + (0.0 if mine else 1000.0)
		if absf(e.px - player.px) < PET_REACH.x and absf(e.position.y - player.py) < PET_REACH.y and d < near and not _pet_tired:
			near = d
			prey = e
	var hero := Vector2(player.px, _pet_y)
	# enquanto recupera o fôlego entre as mordidas, busca o que caiu
	if prey and (now >= _pet_bite_at or not best):
		var side := -1 if pet.position.x < prey.px else 1
		var spot := prey.position + Vector2(side * minf(34, prey.tall * 0.4), -10)
		pet.tick(now, delta, hero, player.facing, _pet_floor, spot)
		if now >= _pet_bite_at and pet.position.distance_to(spot + Vector2(0, 10)) < 30: _pet_attack(prey)
		return
	pet.tick(now, delta, hero, player.facing, _pet_floor, best.n.position if best else null)
	if best and (best.n.position + Vector2(0, 10)).distance_to(pet.position) < 20:
		_collect(best)
		pet.cheer(now)

func _drop_pick(p: Pick) -> void:
	p.n.queue_free()
	_picks.erase(p)

func _collect(p: Pick) -> void:
	var at := p.n.position + Vector2(0, -10)
	if p.id == "moeda":
		State.add_gold(p.qty)
		Sfx.play("coin")
		coin.emit(get_viewport().canvas_transform * at)
		fx.say(at, "+%d" % p.qty, Color("#ffd34d"), 12)
		fx.flash(at, Color("#ffd34d"), 0.5)
		_drop_pick(p)
		return
	var left := State.add_item(p.id, p.qty)
	if left == p.qty:
		if now > _bag_warn:
			_bag_warn = now + 3000
			State.say(t("Mochila cheia! Venda materiais ao mercador ou descarte itens."), "#ff9f8a")
		return
	Sfx.play("pickup")
	fx.say(at, "+" + Db.items[p.id].name, Color("#ffd34d" if Db.is_rare(p.id) else "#c6f5c2"), 14 if Db.is_rare(p.id) else 12)
	if left > 0: p.qty = left
	else: _drop_pick(p)

# ---------- portais e moradores ----------

func _use_portal(i: int) -> void:
	var phase := int(zone.phase)
	var area := int(zone.get("area", 1))
	if i == 1 and area == Db.AREAS and phase in Db.BOSS_PHASES and int(State.data.kills.get("chefe_%d" % phase, 0)) == 0:
		State.say(t("O portal está selado. Derrote {name} para seguir em frente.", {"name": Db.monsters["chefe_%d" % phase].name}), "#ff9f8a")
		Sfx.play("sealed")
		return
	var d := _dest(i)
	if zone.id == "tutorial": State.say(t("Bem-vindo a {place}! Converse com os moradores e siga em frente.", {"place": Db.phase_name(1)}), "#ffcf5a")
	elif phase == Db.PHASES and area == Db.AREAS and i == 1: State.say(t("Você completou toda a jornada! Bem-vindo de volta ao começo, herói."), "#ffcf5a")
	var tp := Db.phase_of(d.zone)
	if tp > 0:
		var lo: int = int(Db.phases[tp - 1].levels[0])
		if State.level + 3 < lo: State.say(t("Cuidado: {place} tem monstros de nível {n}+.", {"place": Db.zone_name(d.zone), "n": lo}), "#ff9f8a")
	leaving = true
	Sfx.play("portal")
	fx.light(player.position + Vector2(0, -30), Color(0.7, 0.55, 1), 400, 500, 0.9)
	travel.emit(d.zone, {"portal": d.portal})

func _talk_to(npc: String) -> void:
	player.b.vx = 0
	panel.emit("npc", npc)

func bubble(at: Vector2, text: String, secs: float, parent: Node = null) -> Txt:
	var l := Txt.new(text, 11, Color("#1b1b2a"), 310)
	l.outline = 0
	l.bg = Color("#f4efe0")
	if l.measure().x > 200: l.wrap = 200
	l.position = at
	(parent if parent else fx).add_child(l)
	var tw := l.create_tween()
	l.scale = Vector2.ONE * 0.5
	tw.tween_property(l, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(secs)
	tw.tween_property(l, "modulate:a", 0.0, 0.2)
	tw.tween_callback(l.queue_free)
	return l

## Toque no mundo (posição da tela): abre o perfil do jogador tocado.
func tap_at(at: Vector2) -> bool:
	var p := get_viewport().canvas_transform.affine_inverse() * at
	for r in remotes.values():
		if absf(p.x - r.position.x) <= 24 and p.y >= r.position.y - 76 and p.y <= r.position.y + 6:
			panel.emit("perfil", r.nick)
			return true
	return false

# ---------- online ----------

func _share(k: String, o: Dictionary) -> void:
	if remotes.is_empty(): return
	var m := {"k": k, "f": player.facing}
	for x in o:
		m[x] = snappedf(o[x], 0.001) if x == "a" else roundi(o[x]) if x in ["x", "y", "arm"] else o[x]
	Net.act(m)

func _net() -> void:
	Net.room.connect(func(l): _on_room(l))
	Net.joined.connect(func(p):
		_add_remote(p)
		State.say(t("{name} chegou em {place}.", {"name": p.name, "place": Db.zone_name(zone.id)}), "#9fe0ff"))
	Net.left.connect(func(id):
		if remotes.has(id):
			_pets[id].close()
			_pets.erase(id)
			remotes[id].queue_free()
			remotes.erase(id))
	Net.moved.connect(func(l):
		for s in l:
			var id := int(s[0])
			if remotes.has(id) and Net.roster.has(id): remotes[id].sync(Net.roster[id]))
	Net.status.connect(func(on): if not on: _on_room([]))
	Net.host_changed.connect(_net_mode)
	Net.mob_hit_by.connect(_mob_hit)
	Net.mob_died.connect(_mob_died)
	Net.mob_back.connect(func(i): if i < enemies.size(): enemies[i].respawn())
	Net.mob_moved.connect(func(l):
		for p in l:
			if int(p[0]) < enemies.size() and enemies[int(p[0])].puppet: enemies[int(p[0])].puppet_to(p))
	Net.mob_effect.connect(func(k, i): if k == "slam" and i < enemies.size() and enemies[i].alive: slam(enemies[i]))
	Net.acted.connect(_other_act)
	Net.pet_changed.connect(_show_other_pet)
	State.pet_changed.connect(_show_pet)
	State.pet_level.connect(_pet_level_up)
	crew = Pet.Crew.make(self, player, false)
	_show_pet(true)
	Net.ground_changed.connect(_sync_ground)
	Net.got.connect(_got)
	Net.drop_refused.connect(_drop_back)
	Net.chatted.connect(func(id, _n, text):
		if id == Net.my_id:
			if is_instance_valid(_bubble): _bubble.queue_free()
			_bubble = bubble(Vector2(0, -70), text, 5, player)
		elif remotes.has(id): bubble(Vector2(0, -70), text, 5, remotes[id]))
	if Net.roster_zone == zone.id: _on_room(Net.roster.values())
	_sync_ground()
	Net.set_zone(zone.id)

func _add_remote(p: Dictionary) -> void:
	var id := int(p.id)
	if id == Net.my_id or remotes.has(id): return
	var r := Remote.new()
	r.setup(p)
	add_child(r)
	remotes[id] = r
	_show_other_pet(id, p)

func _on_room(l: Array) -> void:
	for id in _pets: _pets[id].close()
	_pets.clear()
	for r in remotes.values(): r.queue_free()
	remotes.clear()
	for p in l: _add_remote(p)
	if Net.online and Net.roster_zone == zone.id: _join_mobs()
	else: _net_mode()

func _net_mode() -> void:
	var on: bool = Net.online and Net.roster_zone == zone.id and enemies.size() > 0
	var was := _shared
	_shared = on
	for e in enemies:
		e.networked = on
		e.set_puppet(on and not Net.is_host)
		if was and not on and not e.alive: e.revive_later()

func _join_mobs() -> void:
	if enemies.is_empty(): return
	if Net.mobs is Array:
		for r in Net.mobs:
			if int(r[0]) >= enemies.size(): continue
			var e := enemies[int(r[0])]
			if r[2] > 0:
				e.networked = true
				e.kill()
			else:
				e.respawn()
				e.set_hp(r[1])
	else:
		Net.send({"t": "mobs", "zone": zone.id, "list": enemies.map(func(e): return [e.idx, int(e.def.hp), int(e.def.respawnMs)])})
	_mob_sent.clear()
	_net_mode()

func _mob_hit(i: int, hp: int, by: int, d: int, s: int, k: int) -> void:
	if i >= enemies.size(): return
	var e := enemies[i]
	e.set_hp(hp)
	if by == Net.my_id: return
	if d > 0 and e.alive:
		fx.number(e.position + Vector2(0, -e.tall), str(d), Color("#c8d8ff"), 13)
		Sfx.play("enemyHit", {"vol": 0.5, "x": e.px})
	if not e.puppet:
		if d > 0: e.react(k)
		if s > 0: e.slow(s)

func _mob_died(i: int, by: int, assists: Array) -> void:
	if i >= enemies.size(): return
	var e := enemies[i]
	e.kill()
	if by == Net.my_id: _reward(e)
	elif assists.any(func(a): return int(a) == Net.my_id): _give_xp(e, 0.5)
	if e.def.boss and by != Net.my_id:
		State.say(t("{who} derrotou {name}!", {"who": remotes[by].nick if remotes.has(by) else t("Alguém"), "name": e.def.name}), "#ffcf5a")

func _send_mobs() -> void:
	if not _shared or not Net.is_host or remotes.is_empty() or now - _mob_send < 100: return
	var full := now - _mob_full > 1000
	var l := []
	for e in enemies:
		if not e.alive: continue
		var s := e.net_state()
		if full or _mob_sent.get(e.idx) != s:
			_mob_sent[e.idx] = s
			l.append(s)
	_mob_send = now
	if full: _mob_full = now
	if l.size() or full: Net.send({"t": "mp", "p": l})

func _sync_net(delta: float) -> void:
	for r in remotes.values(): r.tick(delta)
	if not Net.online or now - _net_at < 100: return
	var s := player.net_state()
	var k := str(s)
	if k == _net_last and now - _net_at < 1000: return
	_net_at = now
	_net_last = k
	s.t = "s"
	Net.send(s)

func _other_act(id: int, a: Dictionary) -> void:
	if not remotes.has(id): return
	var r: Remote = remotes[id]
	if a.has("f"): r.facing = -1 if a.f < 0 else 1
	var f := r.facing
	var at := Vector2(a.get("x", r.position.x), a.get("y", r.position.y - 26))
	var ang: float = a.get("a", 0.0 if f == 1 else PI)
	var arm: float = a.get("arm", -90)
	var rad: float = a.get("r", 100)
	var B := Tween.TRANS_BACK
	match a.k:
		"power":
			if Db.powers.has(a.get("p")): fx.say(r.position + Vector2(0, -74), Db.powers[a.p].name, Art.rgb(int(Db.powers[a.p].color)), 12)
		"slash":
			var s := int(a.get("s", 0))
			if s == 0: r.swing(-175, -15, 150)
			elif s == 1: r.swing(-10, -170, 150)
			else: r.swing(-60, -92, 90, 160, B)
			r.squash(0.92 if s == 1 else 1.12, 1.1 if s == 1 else 0.92)
			Sfx.play("thrust" if s == 2 else "swing%d" % s, {"x": r.position.x})
			later(50, func(): if is_instance_valid(r): fx.sword(r.position, f, s))
		"arrow", "fan", "pierce":
			r.swing(arm + 30, arm, 70, 140)
			fx.flash(at, Color("#f2e6a0"), 0.8)
			if a.k == "arrow":
				Sfx.play("bow", {"x": at.x})
				_arrow(at, ang, 0, {"other": true})
			elif a.k == "fan":
				Sfx.play("volley", {"vol": 0.6, "x": at.x})
				_fan(at, ang, int(a.get("n", 3)), 0, true)
			else:
				Sfx.play("bowHeavy", {"x": at.x})
				_arrow(at, ang, 0, {"other": true, "pierce": 99, "speed": 1.35, "grav": 0.0, "tint": Color("#ffcf5a")})
		"rain":
			r.swing(-135, -165, 70, 140)
			_rain(at, rad, int(a.get("n", 8)), 0, true)
		"fire":
			r.swing(-165, arm, 110, 140, B)
			fx.flash(at, Color("#ffb03a"), 1)
			Sfx.play("fire", {"x": at.x})
			_fireball(at, ang, 0, true)
		"ice":
			r.swing(-165, arm, 110, 140, B)
			fx.flash(at, Color("#8ad8ff"), 1)
			Sfx.play("ice", {"x": at.x})
			_ice(at, ang, 0, 0, a.get("r", 0), 0, true)
		"nova":
			r.swing(-80, -178, 220, 220, B)
			r.squash(0.85, 1.2)
			Sfx.play("novaCharge", {"x": at.x})
			_nova_charge(r.position)
			later(230, func():
				if is_instance_valid(r):
					_nova_blast(r.position, rad)
					Sfx.play("nova", {"x": at.x}))
		"meteor":
			r.swing(-80, -178, 220, 220, B)
			_meteor(at, rad)
		"spin":
			for i in int(a.get("n", 3)):
				later(i * 140 + 1, func():
					if is_instance_valid(r):
						r.spin(130)
						Sfx.play("spin", {"x": at.x})
						fx.ring(r.position + Vector2(0, -24), Color("#d9e2ee"), 0.35, rad / 64 * 1.1, 180))
		"cry":
			r.squash(0.85, 1.25)
			Sfx.play("warCry", {"x": at.x})
			_cry_fx(r.position)
		"charge", "dash":
			if a.k == "charge": r.swing(-60, -92, 80, a.get("d", 300), B)
			r.squash(1.38, 0.76)
			Sfx.play(a.k, {"x": at.x})
			fx.lines(r.position, f)

# ---------- itens no chão, de todos da zona ----------

func drop_slot(i: int) -> void:
	if not Net.online:
		State.say(t("Sem conexão: não dá para largar itens agora."), "#ff9f8a")
		return
	# o servidor ignora itens largados rápido demais: espera antes de tirar da mochila
	if now < _drop_at:
		State.say(t("Espere um instante para largar outro item."), "#ff9f8a")
		return
	var s = State.take_slot(i)
	if s == null: return
	_drop_at = now + 1200
	_refund = s
	Net.send({"t": "drop", "item": s.id, "qty": s.qty, "x": roundi(player.px + player.facing * 36), "y": roundi(player.py - 8)})
	_last_drop = {"item": s.id, "qty": s.qty, "at": now}
	Sfx.play("unequip")
	State.say(t("Você largou {n}× {name} no chão.", {"n": s.qty, "name": Db.items[s.id].name}), "#cccccc")

## O servidor recusou (chão cheio): o item volta para a mochila, ou para o cofre se não couber mais.
func _drop_back() -> void:
	if _refund.is_empty(): return
	var s := _refund
	_refund = {}
	_last_drop = {}
	State.give_back(s.id, s.qty)

func _sync_ground() -> void:
	for g in _ground.keys():
		if not Net.ground.has(g):
			_ground[g].queue_free()
			_ground.erase(g)
			_asked.erase(g)
			_ignored.erase(g)
	for g in Net.ground.values():
		if _ground.has(g.gid): continue
		var n := fx.img("item_" + g.item if Art.has("item_" + g.item) else "moeda", Vector2(g.x, g.y - 14), 90, {"scale": Vector2(0.8, 0.8)} if g.item.begins_with("eq_") else {})
		if _last_drop and _last_drop.item == g.item and _last_drop.qty == int(g.qty) and now - _last_drop.at < 3000:
			_ignored[g.gid] = true
			_last_drop = {}
			_refund = {}
		var tw := n.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
		tw.tween_property(n, "position:y", g.y - 20.0, 0.7)
		tw.tween_property(n, "position:y", g.y - 14.0, 0.7)
		_ground[g.gid] = n

func _ground_items() -> void:
	for gid in _ground:
		var n: Img = _ground[gid]
		var dx := absf(n.position.x - player.px)
		if _ignored.has(gid):
			if dx > 60: _ignored.erase(gid)
			continue
		if dx > 26 or absf(n.position.y - player.py + 12) > 40 or now < _asked.get(gid, 0): continue
		var g: Dictionary = Net.ground.get(gid, {})
		if g.is_empty() or not Db.items.has(g.item): continue
		if State.room_for(g.item) < g.qty:
			if now > _ground_warn:
				_ground_warn = now + 3000
				State.say(t("Inventário cheio: abra espaço para pegar esse item."), "#ff9f8a")
			continue
		_asked[gid] = now + 1500
		Net.send({"t": "pick", "gid": gid})

func _got(item: String, qty: int) -> void:
	if not Db.items.has(item): return
	var left := State.add_item(item, qty)
	Sfx.play("pickup")
	fx.say(player.position + Vector2(0, -50), "+" + Db.items[item].name + (" ×%d" % qty if qty > 1 else ""), Color("#c6f5c2"), 12)
	if left > 0: Net.send({"t": "drop", "item": item, "qty": left, "x": roundi(player.px), "y": roundi(player.py - 8)})

# ---------- desenhos do terreno ----------

class Abyss extends Node2D:
	var wd: float
	var c: Color
	func _init(w_: float, c_: Color) -> void:
		wd = w_
		c = c_
	func _draw() -> void:
		var a := Color(c, 0)
		draw_polygon(PackedVector2Array([Vector2(0, 470), Vector2(wd, 470), Vector2(wd, 600), Vector2(0, 600)]), PackedColorArray([a, a, c, c]))
		draw_rect(Rect2(0, 600, wd, 200), c)

## Escurece o chão com a profundidade.
class Depth extends Node2D:
	var wd: float
	func _init(w_: float) -> void:
		wd = w_
		z_index = 21
	func _draw() -> void:
		var a := Color(0.03, 0.02, 0.06, 0)
		var z := Color(0.03, 0.02, 0.06, 0.62)
		draw_polygon(PackedVector2Array([Vector2(0, 500), Vector2(wd, 500), Vector2(wd, 640), Vector2(0, 640)]), PackedColorArray([a, a, z, z]))
		draw_rect(Rect2(0, 640, wd, 100), z)

class SignBoard extends Node2D:
	var text := ""
	func _ready() -> void:
		var l := Txt.new(text, 12, Color("#3a2410"), 10)
		l.outline = 0
		l.anchor = 0.5
		var m := l.measure()
		l.position.y = -30 - (m.y + 14) / 2
		add_child(l)
	func _draw() -> void:
		var m := (get_child(0) as Txt).measure()
		var s := Vector2(m.x + 24, m.y + 14)
		var r := Rect2(-s.x / 2, -30 - s.y, s.x, s.y)
		draw_rect(Rect2(-5, -34, 10, 38), Color("#3a2410"))
		draw_rect(Rect2(-3, -34, 6, 38), Color("#7a4f2a"))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("#d4a868")
		sb.border_color = Color("#3a2410")
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(6)
		draw_style_box(sb, r.grow(3))
		var y := r.position.y + 7
		while y < r.end.y - 3:
			draw_rect(Rect2(r.position.x + 4, y, s.x - 8, 1), Color("#b98a4e"))
			y += 9
		for k in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			draw_circle(r.get_center() + k * (s / 2 - Vector2(6, 5)), 1.6, Color("#5a3a1c"))

## Pontes, estacas, galhos e estalactites que seguram as plataformas.
class Piece extends Node2D:
	var tex: Texture2D
	var src: Rect2
	var flip: bool
	var oy: float
	func _init(t: Texture2D, s: Rect2, f: bool, o: float) -> void:
		tex = t
		src = s
		flip = f
		oy = o
		physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	func _draw() -> void:
		var s := src.size / 2
		if flip: draw_set_transform(Vector2.ZERO, 0, Vector2(-1, 1))
		draw_texture_rect_region(tex, Rect2(Vector2(-s.x / 2, -s.y * oy), s), src)

## Terra funda escurece nos paredões.
class WallShade extends Node2D:
	var w
	func _init() -> void:
		z_index = 21
	func _draw() -> void:
		var a := Color(0.03, 0.02, 0.06, 0)
		var z := Color(0.03, 0.02, 0.06, 0.34)
		for g in w.zone.platforms:
			if g.get("oneWay", false) or g.y > 13: continue
			var l: float = g.x * 32
			var r: float = (g.x + g.w) * 32
			draw_polygon(PackedVector2Array([Vector2(l, g.y * 32 + 64), Vector2(r, g.y * 32 + 64), Vector2(r, 572), Vector2(l, 572)]), PackedColorArray([a, a, z, z]))
			draw_rect(Rect2(l, 572, r - l, 168), z)

## Plataforma que vai e volta, com um brilho por baixo para não confundir com as paradas.
class Mover extends Node2D:
	var wd: float
	var rail := 0.0
	var tex: Texture2D
	func _init(th: String, w_: float) -> void:
		wd = w_
		tex = Art.tex("plat_" + th)
		z_index = 20
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	func _ready() -> void:
		# o trilho pontilhado fica parado e mostra até onde ela vai
		var r := Rail.new()
		r.dx = rail
		r.position = position + Vector2(wd / 2, 7)
		add_sibling.call_deferred(r)
	func _draw() -> void:
		Sheet.put(self, Sheet.HALO, Vector2(wd / 2, 18), wd * 0.5, Color(1, 0.95, 0.69, 0.35))
		draw_colored_polygon(PackedVector2Array([Vector2(6, 14), Vector2(wd - 6, 14), Vector2(wd / 2, 28)]), Color("#2a1c20"))
		Sheet.put(self, Sheet.DISC, Vector2(wd / 2, 18), 4, Color("#ffe07a"))
		draw_set_transform(Vector2.ZERO, 0, Vector2(0.5, 0.5))
		draw_texture_rect(tex, Rect2(0, 0, wd * 2, 32), true)

class Rail extends Node2D:
	var dx := 0.0
	func _init() -> void:
		z_index = 9
	func _draw() -> void:
		var k := 0.0
		while k <= absf(dx):
			Sheet.put(self, Sheet.DISC, Vector2(k * signf(dx), 0), 2, Color(1, 1, 1, 0.4))
			k += 16

## Trampolim: cogumelo fofo com a seta para cima, igual em toda parte para ser reconhecido.
class SpringPad extends Node2D:
	var r: float
	func _init(r_: float) -> void:
		r = r_
		z_index = 22
	func _oval(x: float, y: float, wd: float, h: float, c: Color) -> void:
		draw_set_transform(Vector2(x, y), 0, Vector2(wd / 2, h / 2) / 62.0)
		Sheet.put(self, Sheet.DISC, Vector2.ZERO, 62, c)
		draw_set_transform(Vector2.ZERO)
	func _draw() -> void:
		_oval(0, 1, r * 2 + 4, 20, Color("#4a1e2a"))
		_oval(0, 0, r * 2, 16, Color("#e84a6a"))
		_oval(0, -2.5, r * 1.6, 8, Color("#ff8aa0"))
		_oval(-r * 0.62, 0, 9, 6, Color.WHITE)
		_oval(r * 0.62, 0, 9, 6, Color.WHITE)
		draw_colored_polygon(PackedVector2Array([Vector2(-7, 3), Vector2(7, 3), Vector2(0, -6)]), Color.WHITE)

class Supports extends Node2D:
	var w
	func _ground_top(px: float) -> float:
		for p in w.zone.platforms:
			if not p.get("oneWay", false) and px >= p.x * 32 and px < (p.x + p.w) * 32: return p.y * 32
		return 720
	func _box(x: float, y: float, wd: float, h: float, c: Color) -> void:
		Sheet.rect(self, Rect2(x, y, wd, h), c)
	func _tri(a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
		draw_primitive(PackedVector2Array([a, b, c]), PackedColorArray([col, col, col]), PackedVector2Array())
	## O mesmo, nas regiões distantes: a cor e o jeito vêm do cenário.
	func _far(s: Dictionary, x: float, y: float, wd: float) -> void:
		var main := Art.rgb(int(s.main))
		var accent := Art.rgb(int(s.accent))
		var dark := main.darkened(0.45)
		match s.style:
			"andaime": # dois postes listrados (bastão doce, cano de latão)
				for px in [x + 6, x + wd - 13]:
					var bt := _ground_top(px + 3)
					_box(px - 1, y, 9, bt - y, dark)
					_box(px, y, 7, bt - y, main)
					var k := y + 4
					while k < bt - 6:
						_tri(Vector2(px, k + 6), Vector2(px + 7, k), Vector2(px + 7, k + 5), accent)
						_tri(Vector2(px, k + 6), Vector2(px, k + 11), Vector2(px + 7, k + 5), accent)
						k += 14
			"tronco":
				var cx := x + wd / 2
				var bt := _ground_top(cx)
				_box(cx - 10, y - 2, 20, bt - y + 2, dark)
				_box(cx - 8, y - 2, 16, bt - y + 2, main)
				var k := y + 10
				while k < bt:
					_box(cx - 4, k, 3, 8, Color(0, 0, 0, 0.18))
					k += 18
				for o in [[-14, 7], [14, 7], [-6, 9], [7, 9]]: Sheet.put(self, Sheet.DISC, Vector2(cx + o[0], y + 4), o[1], accent)
			"nuvem":
				var n := maxi(3, roundi(wd / 26))
				for l in [[accent, 7], [main, 2]]:
					for k in n: Sheet.put(self, Sheet.DISC, Vector2(x + (k + 0.5) * wd / n, y + l[1]), 13 - absf(k - (n - 1) / 2.0) * 1.5, l[0])
			_:
				var n := maxi(2, floori(wd / 18))
				for k in n:
					var kx := x + k * wd / n
					_tri(Vector2(kx, y - 2), Vector2(kx + wd / n, y - 2), Vector2(kx + wd / n / 2, y + 16 + (k * 13) % 22), main)
				_box(x + wd / 2 - 1, y + 2, 2, 12, Color(accent, 0.85))
	# tudo sai da mesma folha de formas; os triângulos usam um comando que a placa de vídeo agrupa
	func _draw() -> void:
		var th: String = w.zone.theme
		for p in w.zone.platforms:
			var x: float = p.x * 32
			var y: float = p.y * 32 + 14
			var wd: float = p.w * 32
			if not p.get("oneWay", false) or p.has("move"): continue
			if p.kind == "ledge" or p.has("spring"):
				# mãos-francesas: a saliência está presa na parede da torre
				var a: Dictionary = Db.ambience[str(int(w.zone.phase))]
				for q in [[5, 20, a.edge], [7, 13, a.light]]:
					for o in [[x + q[0], 1], [x + wd - q[0], -1]]: _tri(Vector2(o[0], y), Vector2(o[0] + o[1] * q[1], y), Vector2(o[0], y + q[1]), Art.rgb(int(q[2])))
				continue
			if p.kind == "bridge":
				var top := y - 36
				_box(x + 2, top, 6, 24, Color("#5a3a1e"))
				_box(x + wd - 8, top, 6, 24, Color("#5a3a1e"))
				var at := Vector2(x + 5, top + 2)
				for k in range(1, 13):
					var to := Vector2(x + 5 + (wd - 10) * k / 12.0, top + 2 + sin(k / 12.0 * PI) * 10)
					Sheet.line(self, at, to, 2, Color("#c8a070"))
					at = to
				continue
			var far: Dictionary = Db.art.themes[th].get("support", {})
			if far:
				_far(far, x, y, wd)
				continue
			match th:
				"campos", "deserto":
					var wood := Color("#9a6a3a") if th == "deserto" else Color("#7a5230")
					for px in [x + 6, x + wd - 12]:
						var bt := _ground_top(px + 3)
						_box(px - 1, y, 8, bt - y, Color("#2a1a0c"))
						_box(px, y, 6, bt - y, wood)
					var mid := minf(_ground_top(x + 8), _ground_top(x + wd - 8))
					if mid < 700 and mid - y > 40: Sheet.line(self, Vector2(x + 9, y + 6), Vector2(x + wd - 9, mid - 6), 4, wood)
				"floresta", "pantano":
					var cx := x + wd / 2
					var bt := _ground_top(cx)
					_box(cx - 10, y - 4, 20, bt - y + 4, Color("#1e140c"))
					_box(cx - 8, y - 4, 16, bt - y + 4, Color("#4a4030") if th == "pantano" else Color("#5a3a22"))
					var k := y + 10
					while k < bt:
						_box(cx - 4, k, 3, 8, Color(0, 0, 0, 0.2))
						k += 18
					var leaf := Color("#5f7a3a") if th == "pantano" else Color("#3f8a3a")
					for ex in [x + 4, x + wd - 4]:
						Sheet.put(self, Sheet.DISC, Vector2(ex, y - 18), 10, leaf)
						Sheet.put(self, Sheet.DISC, Vector2(ex - 8, y - 12), 8, leaf)
						Sheet.put(self, Sheet.DISC, Vector2(ex + 8, y - 12), 8, leaf)
				"neve":
					var k := x + 4
					while k < x + wd - 4:
						_tri(Vector2(k, y - 2), Vector2(k + 7, y - 2), Vector2(k + 3, y + 8 + fmod(k * 7, 14)), Color(0.6, 0.86, 0.94, 0.9))
						k += 9
				_:
					var rock := Color("#2a1a1a") if th == "vulcao" else Color("#3a3450")
					var n := maxi(2, floori(wd / 18))
					for k in n:
						var kx := x + k * wd / n
						_tri(Vector2(kx, y - 2), Vector2(kx + wd / n, y - 2), Vector2(kx + wd / n / 2, y + 16 + (k * 13) % 22), rock)
		if th == "vulcao":
			for p in w.zone.platforms:
				if p.get("oneWay", false) and p.kind != "bridge": _box((p.x + p.w / 2.0) * 32 - 1, p.y * 32 + 16, 2, 10, Color(1, 0.42, 0.1, 0.8))
