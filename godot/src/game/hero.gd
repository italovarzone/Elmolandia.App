class_name Hero extends Node2D
## O boneco: capa, braço de trás, corpo e braço da frente com a arma. Serve para o jogador,
## para os outros da zona e para as telas.

const SHOULDER := Vector2(1, -26)
const REST := {"guerreiro": -25.0, "arqueiro": -15.0, "mago": -40.0}
const REACH := {"guerreiro": 46.0, "arqueiro": 18.0, "mago": 47.0}
const CAPE_AT := Vector2(-6, -28)

var rig := Node2D.new()
var cape := Img.new(null, Vector2(1, 0))
var back := Img.new(null, Vector2(0.5, 0))
var body := Img.new(null, Vector2(0.5, 1))
var front := Img.new(null, Vector2(0.5, 0))
var tex := {}
var helmet := "guerreiro"
var gear := "00000"
var facing := 1
var frame := "idle"
var action_until := 0.0
var spin_until := 0.0
var squash_v := Vector2.ONE
var lean := 0.0
var now := 0.0
var _arm: Tween
var _cape_ang := 0.0
var _cape_t := randf() * 1000

func _init() -> void:
	add_child(rig)
	rig.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for p in [cape, back, body, front]:
		rig.add_child(p)
	back.position = Vector2(-3, SHOULDER.y)
	front.position = SHOULDER
	cape.position = CAPE_AT

func dress(h: String, look: Dictionary, g: String, motion := true) -> void:
	helmet = h
	gear = g
	tex = Art.hero(h, look, g, motion)
	set_frame(frame if tex.has("n_" + frame) else "idle")
	front.texture = tex.arm
	back.texture = tex.back
	cape.visible = tex.has("cape0")
	if cape.visible: cape.texture = tex.cape0

func set_frame(f: String) -> void:
	frame = f
	body.texture = tex["n_" + f]
	var d := Art.drop_of(f)
	front.position.y = SHOULDER.y + d
	back.position.y = SHOULDER.y + d
	cape.position.y = CAPE_AT.y + d

func parts() -> Array:
	return [cape, back, body, front]

func tick_cape(delta: float, vx: float, vy: float, grounded: bool, running: bool) -> void:
	if not cape.visible:
		return
	var sp := absf(vx)
	var target := 4.0
	var rate := 420.0
	if not grounded:
		target = 78.0 if vy > 120 else 30.0
		rate = 90
	elif running or sp > 300:
		target = 58
		rate = 70
	elif sp > 20:
		target = 20 + sp / 25
		rate = 120
	_cape_t += delta
	var fl := sin(_cape_t / (rate * 0.8)) * (6 if target > 10 else 3)
	_cape_ang = lerpf(_cape_ang, target + fl, minf(1, delta / 140))
	cape.rotation_degrees = _cape_ang
	cape.texture = tex["cape%d" % (int(_cape_t / rate) % (3 if target > 10 else 2))]

func settle(delta: float, arm: float, back_arm: float, lean_to := 0.0, breathe := 0.0) -> void:
	now += delta
	if now >= action_until:
		front.rotation_degrees = lerpf(front.rotation_degrees, arm, minf(1, delta / 60))
	back.rotation_degrees = lerpf(back.rotation_degrees, back_arm, minf(1, delta / 60))
	squash_v = squash_v.lerp(Vector2.ONE, minf(1, delta / 90))
	lean = lerpf(lean, lean_to, minf(1, delta / 120))
	if now >= spin_until:
		rig.rotation_degrees = facing * lean
	rig.scale = Vector2(facing * squash_v.x, squash_v.y * (1 + breathe))

func squash(x: float, y: float) -> void:
	squash_v = Vector2(x, y)

func swing(from: Variant, to: float, ms: float, hold := 80.0, trans := Tween.TRANS_CUBIC) -> void:
	if _arm: _arm.kill()
	if from != null: front.rotation_degrees = from
	action_until = now + ms + hold
	_arm = create_tween()
	_arm.tween_property(front, "rotation_degrees", to, ms / 1000).set_trans(trans).set_ease(Tween.EASE_OUT)

func push_arm(from: float, to: float, ms: float, back_ := false) -> void:
	front.position.x = from
	var t := create_tween()
	t.tween_property(front, "position:x", to, ms / 1000).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	if back_: t.tween_property(front, "position:x", from, ms / 1000).set_delay(0.12)
	t.tween_callback(func(): front.position.x = SHOULDER.x)

func spin(ms: float) -> void:
	if _arm: _arm.kill()
	action_until = now + ms
	spin_until = now + ms + 20
	front.rotation_degrees = -90
	rig.rotation = 0
	var t := create_tween()
	t.tween_property(rig, "rotation", TAU * facing, ms / 1000)
	t.tween_callback(func(): rig.rotation = 0)

func fill(c: Color, on: bool) -> void:
	for p in parts():
		p.material = Art.fill_mat if on else null
		p.modulate = c if on else Color.WHITE

func flash(ms := 80) -> void:
	fill(Color.WHITE, true)
	create_tween().tween_callback(fill.bind(Color.WHITE, false)).set_delay(ms / 1000.0)

func tip(angle: float) -> Vector2:
	var a := deg_to_rad(angle)
	var len_: float = REACH[helmet] + Art.reach_bonus(helmet, gear)
	return position + Vector2((SHOULDER.x - sin(a) * len_) * facing, SHOULDER.y + cos(a) * len_)

## Animação parada ou andando, para telas (sem física).
func idle(delta: float, moving := false) -> void:
	var t := now
	if moving:
		set_frame(Art.step_frame("w", t / 90))
	else:
		set_frame("blink" if fmod(t, 3700) < 130 and tex.has("n_blink") else "idle")
	var s := sin(t / 90) * 22 if moving else sin(t / 380) * 4
	settle(delta, REST[helmet] - (8 if moving else 0) + s, 12 - s, 2.0 if moving else 0.0, 0.0 if moving else sin(t / 380) * 0.025)
	tick_cape(delta, 140.0 if moving else 0.0, 0, true, false)
