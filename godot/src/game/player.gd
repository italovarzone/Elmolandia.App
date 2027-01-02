class_name Player extends Hero
## O herói jogável: caixa de física, corrida, esquiva, golpes.

var w ## World
var b: Phys.Body
var inv_until := 0.0
var locked_until := 0.0
var dash_until := 0.0
var next_dash := 0.0
var running := false
var run_charge := 0.0
var active := true
var _run_dir := 1
var _tap_dir := 0
var _tap_at := -1000.0
var _pl := false
var _pr := false
var _run_fx := 0.0
var _phase := 0.0
var _step := 0
var _was_ground := true
var _fall := 0.0
var _sprung := false
var _jump_held := false
var _coyote := 0.0
var _jump_buf := -1000.0
var _air_dash := false
var _ghost_at := 0.0
var _pose := ""
var _pose_until := 0.0

func setup(world, at: Vector2) -> void:
	w = world
	z_index = 100
	b = Phys.Body.new(at.x - 8, at.y - 36, 18, 36)
	b.max_vy = 900
	b.world = true
	position = at
	relook()
	front.rotation_degrees = REST[State.data.current]

var px: float:
	get: return b.x + 8
var py: float:
	get: return b.y + 36
var dashing: bool:
	get: return w.now < dash_until

func relook() -> void:
	dress(State.data.current, State.character.appearance, State.gear_key)

func change_helmet() -> void:
	relook()
	front.rotation_degrees = REST[helmet]
	action_until = 0
	squash(0.8, 1.25)

func put(at: Vector2) -> void:
	b.x = at.x - 8
	b.y = at.y - 36
	b.vel(0, 0)
	position = at
	reset_physics_interpolation()

func move(i: Dictionary, delta: float) -> void:
	var time: float = w.now
	var grounded := b.down
	if grounded:
		_air_dash = false
		_coyote = time + 90
	if not dashing: b.gravity = true
	_run(i, delta)
	var speed := State.move_speed + (State.run_speed - State.move_speed) * run_charge * run_charge
	if i.jump and not _jump_held: _jump_buf = time
	if time >= locked_until:
		if i.left and not i.right:
			b.vx = -speed
			facing = -1
		elif i.right and not i.left:
			b.vx = speed
			facing = 1
		else:
			b.vx *= 0.7
			if absf(b.vx) < 8: b.vx = 0
		# tolerância: pular um instante antes de pousar ou depois de sair da beira também vale
		if time - _jump_buf < 110 and (grounded or time < _coyote):
			_jump_buf = -1000.0
			if i.drop:
				if grounded: b.drop_until = time + 250
			else:
				b.vy = -State.jump_power
				_coyote = 0
				Sfx.play("jump")
				squash(0.8, 1.2)
				w.fx.dust(position, 4, 0)
		if b.vy >= 0: _sprung = false
		if not i.jump and not _sprung and b.vy < -200: b.vy *= 0.85
	_jump_held = i.jump
	if grounded and not _was_ground and _fall > 260:
		var k := clampf(_fall / 900, 0.15, 0.4)
		squash(1 + k, 1 - k)
		w.fx.dust(position, 8 if _fall > 600 else 5, 0)
		Sfx.play("land", {"vol": clampf(_fall / 800, 0.35, 1)})
	if not grounded: _fall = maxf(0, b.vy)
	_was_ground = grounded
	if running and grounded and run_charge > 0.75 and time - _run_fx > 110:
		_run_fx = time
		w.fx.ghost(self, Color(1, 0.91, 0.64, 0.22 * run_charge), 150)
		if run_charge >= 1 and randf() < 0.35: w.fx.lines(position, facing, 1)
	if dashing and time - _ghost_at > 28:
		_ghost_at = time
		w.fx.ghost(self, Color(0.75, 0.89, 1, 0.45), 220)
	_animate(delta)

func _run(i: Dictionary, delta: float) -> void:
	var time: float = w.now
	var dir := (-1 if i.left and not i.right else 1 if i.right and not i.left else 0)
	var tap := (-1 if i.left and not _pl else 1 if i.right and not _pr else 0)
	_pl = i.left
	_pr = i.right
	if tap:
		if tap == _tap_dir and time - _tap_at < 280: start_run(tap)
		_tap_dir = tap
		_tap_at = time
	if not running:
		run_charge = 0
		return
	if dir != _run_dir:
		running = false
		run_charge = 0
		return
	if b.down: run_charge = minf(1, run_charge + delta / 1400)
	State.use_mp(minf(State.run_cost * delta / 1000, State.mp))
	if State.mp <= 0:
		running = false
		run_charge = 0
		State.say(Db.t("A mana acabou: você parou de correr."), "#8fb8ff")
		Sfx.play("noMana")

## Pisou no trampolim: sobe sozinho, sem precisar segurar o pulo.
func spring() -> void:
	b.vy = -760
	b.down = false
	_coyote = 0
	_sprung = true
	Sfx.play("jump", {"pitch": 1.5})
	squash(0.7, 1.35)
	w.fx.dust(position, 6, 0)

func start_run(dir: int) -> void:
	if State.mp < 1:
		State.say(Db.t("Sem mana para correr."), "#8fb8ff")
		Sfx.play("noMana")
		return
	running = true
	_run_dir = dir
	Sfx.play("run")

func _animate(delta: float) -> void:
	var time: float = w.now
	var rest: float = REST[helmet]
	var grounded := b.down
	var f := "idle"
	var arm := rest
	var ba := 15.0
	var br := 0.0
	var ln := 0.0
	if time < _pose_until:
		f = _pose
	elif dashing:
		f = "jump"
		arm = 50
		ba = 60
	elif not grounded and time > _coyote - 40:
		f = "jump" if b.vy < 0 else "fall"
		arm = -70.0 if b.vy < 0 else -120.0
		ba = 40.0 if b.vy < 0 else -110.0
	elif absf(b.vx) > 20:
		var c := run_charge
		_phase += delta / 1000 * absf(b.vx) / ((16 - 3 * c) if running else 15.0)
		var st := posmod(floori(_phase / PI), 2)
		if running:
			f = Art.step_frame("r", _phase)
			var s := sin(_phase) * (38 + 30 * c)
			arm = rest - 25 - 15 * c + s
			ba = 30 + 20 * c - s
			ln = 6 + 10 * c
		else:
			f = Art.step_frame("w", _phase)
			var s := sin(_phase) * 30
			arm = rest - 10 + s
			ba = 10 - s
			ln = 2
		if st != _step:
			_step = st
			if running:
				squash(1.06 + 0.04 * c, 0.94 - 0.03 * c)
				w.fx.dust(position, 2 if c > 0.5 else 1, -facing)
			Sfx.play("step", {"pitch": 1.1} if running else {"vol": 0.7})
	else:
		_phase = 0
		br = sin(time / 380) * 0.025
		arm = rest + sin(time / 380) * 4
		ba = 12 + sin(time / 380) * 3
		if fmod(time, 3700) < 130: f = "blink"
	set_frame(f)
	tick_cape(delta, b.vx, b.vy, grounded, running or dashing)
	settle(delta, arm, ba, ln, br)
	position = Vector2(px, py)
	modulate.a = 0.35 if time < inv_until and not dashing and int(time / 70) % 2 == 0 else 1.0

func slash(step: int) -> void:
	match step:
		0:
			swing(-175, -15, 150)
			squash(1.12, 0.92)
			b.vx += facing * 90
		1:
			swing(-10, -170, 150)
			squash(0.92, 1.1)
			b.vx += facing * 90
		_:
			swing(-60, -92, 90, 160, Tween.TRANS_BACK)
			push_arm(-3, 7, 90, true)
			squash(1.25, 0.85)
			locked_until = w.now + 180
			b.vx = facing * 330
			w.fx.dust(position, 4, -facing)

func aim_angle(at: Vector2) -> float:
	var dx := maxf(0, (at.x - (px + facing)) * facing)
	var dy := at.y - (py - 26)
	return clampf(rad_to_deg(atan2(-dx, dy)), -178, -2)

func shoot_pose(a := -90.0) -> void:
	swing(a + 30, a, 70, 140)
	push_arm(-2, 2, 70)
	back.rotation_degrees = -80
	squash(0.94, 1.04)

func cast_pose(big := false, a := -95.0) -> void:
	if big:
		swing(-80, -178, 220, 220, Tween.TRANS_BACK)
		_pose = "jump"
		_pose_until = w.now + 360
		squash(0.85, 1.2)
	else:
		swing(-165, a, 110, 140, Tween.TRANS_BACK)
		squash(1.06, 0.95)

func dash() -> bool:
	var time: float = w.now
	if time < next_dash or time < locked_until: return false
	if not b.down:
		if _air_dash: return false
		_air_dash = true
	next_dash = time + 1400 * State.dash_cooldown_mult
	dash_until = time + 170
	locked_until = time + 170
	inv_until = maxf(inv_until, time + 230)
	b.gravity = false
	b.vel(facing * 600, 0)
	squash(1.35, 0.78)
	Sfx.play("dash")
	w.fx.dust(position, 6, -facing)
	w.fx.lines(position, facing)
	return true

func charge(ms: float) -> void:
	dash_until = w.now + ms
	locked_until = w.now + ms
	inv_until = maxf(inv_until, w.now + ms + 100)
	swing(-60, -92, 80, ms, Tween.TRANS_BACK)
	b.gravity = false
	b.vel(facing * 680, 0)
	squash(1.4, 0.75)
	w.fx.dust(position, 8, -facing)
	w.fx.lines(position, facing)

func hurt_pose() -> void:
	if _arm: _arm.kill()
	action_until = now + 220
	front.rotation_degrees = 40
	back.rotation_degrees = 50
	squash(0.85, 1.15)
	flash()

func defeated() -> void:
	active = false
	for p in parts(): p.modulate = Color(0.4, 0.4, 0.4)
	front.rotation_degrees = 30
	create_tween().tween_property(rig, "rotation_degrees", -90.0 * facing, 0.45).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

func net_state() -> Dictionary:
	return {"x": roundi(px), "y": roundi(py), "f": facing, "fr": frame, "arm": roundi(front.rotation_degrees), "h": helmet, "g": gear}
