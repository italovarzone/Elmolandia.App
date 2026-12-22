class_name Enemy extends Node2D
## Monstro: patrulha, percebe, persegue, arma o bote e ataca. Mesmas regras da versão web.

const BODY := {"gosma": [26, 18], "besouro": [26, 18], "morcego": [24, 16, 2], "cogumelo": [22, 22], "lobo": [28, 16], "esqueleto": [16, 28], "espirito": [22, 20, 4], "aranha": [26, 12], "golem": [60, 84]}
enum {PATROL, NOTICE, CHASE, WINDUP, STRIKE, RECOVER}

var w ## World
var def: Dictionary
var idx := 0
var hp := 0.0
var alive := true
var networked := false
var puppet := false
var b: Phys.Body
var spr: Img
var home: Vector2
var min_x: float
var max_x: float
var chase_min: float
var chase_max: float
var _off: Vector2
var _dir := 1
var _ft := 0.0
var _fr := 0
var _tex := []
var _stun_until := 0.0
var _stun_at := -1e9
var _slow_until := 0.0
var _next_jump := 0.0
var _next_hop := 0.0
var _airborne := false
var _left_ground := false
var _away_at := 0.0
var _mode := PATROL
var _mode_until := 0.0
var _seen := Vector2.ZERO
var _seen_at := -1e9
var _turn_at := 0.0
var _next_attack := 0.0
var _idle_until := 0.0
var _next_idle := 0.0
var _swoop := Vector2.ZERO
var _target := Vector2.ZERO
var _p_strike: Variant = null
var _alert: Txt
var _hit_t: Tween
var _bar_t := 0.0
var _hp_show := 0.0
var _sq := Vector2.ONE
var _reaction := randf_range(220, 600)
var _turn_delay := randf_range(120, 340)
var _mul := randf_range(0.85, 1.15)
var _windup := randf_range(260, 460)
var _cooldown := randf_range(700, 1400)
var _side := -1 if randf() < 0.5 else 1
var _bar := Bar.new()

func setup(world, s: Dictionary, i: int) -> void:
	w = world
	idx = i
	def = Db.monsters[s.monster]
	hp = def.hp
	_hp_show = hp
	home = Vector2(s.x * 32 + 16, s.y * 32 + 32)
	min_x = home.x - s.range * 32
	max_x = home.x + s.range * 32
	chase_min = min_x
	chase_max = max_x
	_target = home
	_tex = [Art.tex(def.id + "_0"), Art.tex(def.id + "_1")]
	z_index = 80
	spr = Img.new(_tex[0], Vector2(0.5, 1))
	spr.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(spr)
	_bar.e = self
	_bar.z_index = 20
	add_child(_bar)
	var sz := spr.size
	var d: Array = BODY[def.archetype]
	var sc: float = def.scale
	var top: float = d[2] if d.size() > 2 else sz.y - d[1]
	_off = Vector2(-d[0] / 2.0 * sc, (top - sz.y) * sc)
	b = Phys.Body.new(home.x + _off.x, home.y + _off.y, d[0] * sc, d[1] * sc)
	b.gravity = not def.flying
	spr.scale = Vector2.ONE * sc
	position = home

var px: float:
	get: return b.x - _off.x
var py: float:
	get: return b.y - _off.y
var tall: float:
	get: return spr.size.y * def.scale

func _place(p: Vector2) -> void:
	b.x = p.x + _off.x
	b.y = p.y + _off.y

func tick(delta: float, tx: float, ty: float) -> void:
	if not alive: return
	var time: float = w.now
	position = Vector2(px, py)
	_visual(delta)
	var dx := tx - px
	var dy := ty - py
	var aggro: bool = Vector2(dx, dy).length() < def.aggroRange
	if time < _stun_until: return
	var sees: bool = aggro and absf(dy) < 220
	if sees:
		_seen = Vector2(tx, ty)
		_seen_at = time
		if _mode == PATROL:
			_go(NOTICE, time + _reaction)
			_show_alert()
	elif _mode != PATROL and time - _seen_at > 2200:
		_go(PATROL, 0)
	if def.flying: _fly(delta, tx, ty)
	elif def.boss: _golem(aggro, dx)
	else:
		_ground(delta, tx, ty, sees)
		if not b.down: _left_ground = true
		elif _left_ground:
			_left_ground = false
			w.set_chase(self)
	if time < _slow_until:
		b.vx *= 0.4
		if def.flying: b.vy *= 0.4
	spr.flip = not def.flying and _dir == -1
	if def.flying or absf(b.vx) > 1: _ft += delta
	if _ft > (140 if def.flying else 260):
		_ft = 0
		_fr = 1 - _fr
		spr.texture = _tex[_fr]
		if def.archetype == "gosma": _sq = Vector2(1.1, 0.9)

func _visual(delta: float) -> void:
	_sq = _sq.lerp(Vector2.ONE, minf(1, delta / 110))
	spr.scale = _sq * def.scale
	if _hp_show != hp:
		_hp_show = lerpf(_hp_show, hp, minf(1, delta / 180))
		if absf(_hp_show - hp) < 0.5: _hp_show = hp
		_bar.queue_redraw()
	if _hit_t == null or not _hit_t.is_running():
		spr.modulate = Color(0.6, 0.85, 1) if w.now < _slow_until else Color.WHITE

func _go(m: int, until: float) -> void:
	_mode = m
	_mode_until = until
	if m != WINDUP: spr.rotation = 0

func _show_alert() -> void:
	if _alert == null:
		_alert = Txt.new("!", 20, Color(1, 0.88, 0.4), 130)
		_alert.outline = 6
		add_child(_alert)
	_alert.position = Vector2(0, -tall - 12)
	_alert.modulate.a = 1
	_alert.scale = Vector2.ONE * 0.4
	var t := _alert.create_tween()
	t.tween_property(_alert, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(0.5)
	t.tween_property(_alert, "modulate:a", 0.0, 0.25)

func _steer(target: float, delta: float, acc: float) -> void:
	b.vx = move_toward(b.vx, target, acc * delta / 1000)

func can_hit() -> bool:
	if def.boss: return true
	if puppet: return _p_strike if _p_strike != null else true
	return _mode == STRIKE

func landed() -> void:
	if puppet or def.boss: return
	_go(RECOVER, w.now + randf_range(500, 800))
	_next_attack = w.now + _cooldown

func _ground(delta: float, tx: float, ty: float, sees: bool) -> void:
	var time: float = w.now
	var to := Vector2(tx, ty) if sees else _seen
	var dx := to.x - px
	var dy := to.y - py
	var sp := maxf(90, def.speed * 1.25) * _mul
	var want := -1 if dx < 0 else 1
	match _mode:
		PATROL:
			if time > _next_idle:
				_idle_until = time + randf_range(600, 1800)
				_next_idle = _idle_until + randf_range(2500, 6500)
			if px <= min_x: _dir = 1
			elif px >= max_x: _dir = -1
			_steer(0.0 if time < _idle_until else _dir * def.speed * 0.5, delta, 400)
			if absf(py - home.y) > 32:
				if _away_at == 0: _away_at = time + 6000
				if time > _away_at: go_home()
			else: _away_at = 0
			return
		NOTICE:
			_steer(0, delta, 900)
			_dir = want
			if time > _mode_until: _go(CHASE, 0)
			return
		WINDUP:
			_steer(0, delta, 1400)
			spr.rotation_degrees = sin(time / 28) * 7 * _dir
			_sq = Vector2(1.12, 0.88)
			if time > _mode_until:
				_go(STRIKE, time + 240)
				_sq = Vector2(0.85, 1.18)
				b.vx = _dir * maxf(240, sp * 2.2)
				if b.down: b.vy = -300 if def.archetype == "gosma" else -140
			return
		STRIKE:
			if time > _mode_until:
				_go(RECOVER, time + randf_range(450, 800))
				_next_attack = time + _cooldown
			return
		RECOVER:
			_steer(-_dir * 40.0 if time < _mode_until - 250 else 0.0, delta, 800)
			if time > _mode_until: _go(CHASE, 0)
			return
	if absf(dx) > 18 and want != _dir:
		if _turn_at == 0: _turn_at = time + _turn_delay
		if time >= _turn_at:
			_dir = want
			_turn_at = 0
	else: _turn_at = 0
	var below := dy > 24
	var descend: bool = not b.down or (below and w.floor_below(px + _dir * 32, py) and w.floor_below(px + _dir * 64, py))
	var edge := not descend and ((_dir == -1 and px <= chase_min) or (_dir == 1 and px >= chase_max))
	if b.down and below and absf(dx) < 70: b.drop_until = time + 250
	var reach: float = 26 + 14 * def.scale
	if sees and b.down and absf(dx) < reach and absf(dy) < 40 and time > _next_attack and want == _dir:
		_go(WINDUP, time + _windup)
		return
	var arrived := not sees and absf(dx) < 20
	_steer(0.0 if edge or arrived or absf(dx) < reach * 0.6 else _dir * sp, delta, 700)
	var above := dy < -24 and dy > -150 and absf(dx) < 110
	if b.down and (above or b.left or b.right) and time > _next_hop:
		_next_hop = time + randf_range(1100, 1600)
		b.vy = -430
	_away_at = 0

func _fly_to(tx: float, ty: float, speed: float, acc: float, delta: float) -> void:
	var d := Vector2(clampf(tx, chase_min, chase_max) - px, ty - py)
	var v := d.normalized() * minf(speed, d.length() * 2.5)
	b.vx = move_toward(b.vx, v.x, acc * delta / 1000)
	b.vy = move_toward(b.vy, v.y, acc * delta / 1000)

func _fly(delta: float, tx: float, ty: float) -> void:
	var time: float = w.now
	var sp: float = def.speed * _mul
	match _mode:
		PATROL: _fly_to(home.x + sin(time / 900) * (max_x - home.x), home.y + sin(time / 400) * 14, sp * 0.5, 200, delta)
		NOTICE:
			_fly_to(px, py - 6, sp, 300, delta)
			if time > _mode_until: _go(CHASE, 0)
		CHASE:
			var side := -1 if px < _seen.x else 1
			var h := Vector2(_seen.x + side * 80 + sin(time / 500 + _side) * 24, _seen.y - 70 + sin(time / 330) * 16)
			_fly_to(h.x, h.y, sp, 320, delta)
			if h.distance_to(Vector2(px, py)) < 50 and time > _next_attack and time - _seen_at < 200: _go(WINDUP, time + _windup + 120)
		WINDUP:
			_fly_to(px, py - 10, sp, 500, delta)
			spr.rotation_degrees = sin(time / 26) * 10
			if time > _mode_until:
				var d := Vector2(tx - px, ty - 22 - py)
				var s := maxf(260, sp * 2.6)
				_swoop = d.normalized() * s
				_go(STRIKE, time + minf(650, d.length() / s * 1000 + 120))
		STRIKE:
			b.vel(_swoop.x, _swoop.y)
			if time > _mode_until:
				_go(RECOVER, time + 700)
				_next_attack = time + _cooldown + 600
		RECOVER:
			_fly_to(px - (signf(_swoop.x) if _swoop.x else 1.0) * 40, _seen.y - 90, sp, 260, delta)
			if time > _mode_until: _go(CHASE, 0)
	_dir = -1 if b.vx < 0 else 1

func _golem(aggro: bool, dx: float) -> void:
	var time: float = w.now
	if _airborne and b.down and b.vy >= 0:
		_airborne = false
		_sq = Vector2(1.18, 0.82)
		w.slam(self, true)
		b.vx = 0
	if not b.down: return
	if aggro:
		_dir = -1 if dx < 0 else 1
		if time > _next_jump:
			_next_jump = time + 2600
			_airborne = true
			_sq = Vector2(0.88, 1.14)
			Sfx.play("golemJump")
			b.vel(clampf(clampf(px + dx, min_x, max_x) - px, -220, 220), -560)
			return
		b.vx = _dir * def.speed
	else:
		if px <= min_x: _dir = 1
		if px >= max_x: _dir = -1
		b.vx = _dir * def.speed * 0.5
	if px <= min_x and b.vx < 0: b.vx = 0
	if px >= max_x and b.vx > 0: b.vx = 0

func lunge(tx: float) -> void:
	if not alive: return
	var s := -1 if tx < px else 1
	if not def.flying and not puppet: _dir = s
	spr.flip = not def.flying and s == -1
	var t := spr.create_tween()
	t.tween_property(spr, "rotation_degrees", s * 16, 0.09)
	t.tween_property(spr, "rotation_degrees", 0, 0.09)

func slow(ms: float) -> void:
	_slow_until = maxf(_slow_until, w.now + ms)

## Verdadeiro se morreu. Online, a morte vem do servidor (ver kill).
func hurt(n: float, dir: int, knock := 180.0) -> bool:
	if not alive: return false
	hp = maxf(0, hp - n)
	react(dir, knock)
	if hp <= 0 and not networked:
		kill()
		return true
	return false

func react(dir: int, knock := 180.0) -> void:
	if not alive: return
	_bar.show()
	_bar.queue_redraw()
	spr.material = Art.fill_mat
	spr.modulate = Color.WHITE
	_sq = Vector2(0.86, 1.14)
	if _hit_t: _hit_t.kill()
	_hit_t = create_tween()
	_hit_t.tween_callback(func():
		spr.material = null
		spr.modulate = Color(1, 0.5, 0.5)).set_delay(0.07)
	_hit_t.tween_callback(func(): spr.modulate = Color.WHITE).set_delay(0.09)
	if not def.boss and not puppet:
		if _mode in [WINDUP, STRIKE] or w.now - _stun_at < 700: return
		_stun_at = w.now
		_stun_until = w.now + 120 + knock / 4
		b.vel(dir * knock, -60.0 if def.flying else -120 - knock / 3)

func set_hp(v: float) -> void:
	hp = clampf(v, 0, def.hp)
	_bar.queue_redraw()

func set_puppet(on: bool) -> void:
	if on == puppet: return
	puppet = on
	b.vel(0, 0)
	b.gravity = not on and not def.flying
	_target = Vector2(px, py)

func puppet_to(p: Array) -> void:
	_p_strike = p[5] == 1 if p.size() > 5 else null
	_target = Vector2(p[1], p[2])
	_dir = int(p[3])
	_fr = int(p[4]) & 1
	spr.texture = _tex[_fr]

func puppet_tick(delta: float) -> void:
	if not alive: return
	var at := Vector2(px, py)
	at = _target if at.distance_to(_target) > 200 else at.lerp(_target, minf(1, delta / 90))
	_place(at)
	b.vel(0, 0)
	spr.flip = not def.flying and _dir == -1
	position = at
	_visual(delta)

func net_state() -> Array:
	return [idx, roundi(px), roundi(py), _dir, _fr, 1 if _mode == STRIKE else 0]

func go_home() -> void:
	_place(home)
	b.vel(0, 0)
	_away_at = 0
	_left_ground = true
	position = home
	reset_physics_interpolation()

func kill() -> void:
	if not alive: return
	alive = false
	hp = 0
	Sfx.play("bossDie" if def.boss else "enemyDie", {"pitch": 1 / maxf(0.7, def.scale), "x": px, "voice": "" if def.boss else def.archetype})
	b.enable = false
	_bar.hide()
	if _alert: _alert.modulate.a = 0
	var c := position + Vector2(0, -tall / 2)
	w.fx.burst(c, Art.rgb(int(def.color)), 26 if def.boss else 12, 70 if def.boss else 34)
	w.fx.dust(position, 6, 0)
	if _hit_t: _hit_t.kill()
	spr.material = null
	spr.modulate = Color(1.0, 0.6, 0.6)
	var t := create_tween().set_parallel()
	t.tween_property(spr, "modulate:a", 0.0, 0.28)
	t.tween_property(spr, "scale", Vector2(1.3, 0.15) * def.scale, 0.28).set_trans(Tween.TRANS_QUAD)
	t.chain().tween_callback(hide)
	if not networked: revive_later()

func revive_later() -> void:
	w.later(def.respawnMs, respawn)

func respawn() -> void:
	if alive: return
	hp = def.hp
	_hp_show = hp
	alive = true
	b.enable = true
	_slow_until = 0
	_go(PATROL, 0)
	_seen_at = -1e9
	_target = home
	spr.modulate = Color.WHITE
	_sq = Vector2(0.4, 0.4)
	go_home()
	show()
	_bar.hide()

class Bar extends Node2D:
	var e
	func _init() -> void:
		visible = false
	func _draw() -> void:
		var top: float = -e.tall - 8
		var wd: float = 90.0 if e.def.boss else roundf(30 * e.def.scale)
		var r := Rect2(-wd / 2, top, wd, 4)
		draw_rect(r.grow(1.5), Color(0.07, 0.04, 0.09, 0.85))
		draw_rect(Rect2(r.position, Vector2(wd * clampf(e._hp_show / e.def.hp, 0, 1), 4)), Color(1, 0.85, 0.55))
		draw_rect(Rect2(r.position, Vector2(wd * clampf(e.hp / e.def.hp, 0, 1), 4)), Color(0.9, 0.25, 0.3))
		draw_rect(Rect2(r.position, Vector2(wd * clampf(e.hp / e.def.hp, 0, 1), 1.4)), Color(1, 0.55, 0.55))
