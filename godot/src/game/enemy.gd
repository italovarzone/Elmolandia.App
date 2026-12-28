class_name Enemy extends Node2D
## Monstro: patrulha, percebe, persegue, arma o bote e ataca. Mesmas regras da versão web.

## Caixa de colisão: largura, altura e o alto dela acima dos pés.
const BODY := {"gosma": [26, 18, 18], "besouro": [26, 18, 18], "morcego": [24, 16, 20], "cogumelo": [22, 22, 22], "lobo": [28, 16, 16], "esqueleto": [16, 28, 28], "espirito": [22, 20, 26], "aranha": [26, 12, 12], "golem": [60, 84, 84],
	"harpia": [26, 20, 24], "peixe": [28, 18, 22], "caranguejo": [32, 20, 20], "biscoito": [20, 32, 32], "robo": [24, 36, 36], "abobora": [24, 34, 34], "alien": [18, 34, 34], "dino": [30, 28, 28], "olho": [24, 22, 27], "armadura": [22, 40, 40]}
## Ações na ordem em que viajam pela rede (igual à web).
const ACTS := ["idle", "walk", "windup", "strike", "hurt", "salto", "pisao"]
## Duração das ações que não repetem, em ms (o preparo e o bote dos comuns seguem o relógio da IA).
const LAST := {"windup": 380.0, "strike": 300.0, "hurt": 150.0, "pisao": 380.0, "salto": 420.0}
## Quanto chão cada bicho cobre num ciclo do passo: o pé não escorrega.
const STRIDE := {"gosma": 42, "besouro": 28, "cogumelo": 26, "lobo": 66, "esqueleto": 34, "aranha": 32,
	"caranguejo": 30, "biscoito": 34, "robo": 30, "abobora": 32, "alien": 34, "dino": 60, "armadura": 34,
	"chefe_24": 66, "chefe_27": 44, "chefe_30": 44, "chefe_33": 50, "chefe_36": 46, "chefe_39": 56, "chefe_42": 72, "chefe_45": 50, "chefe_48": 58,
	"chefe_5": 62, "chefe_10": 54, "chefe_15": 46, "chefe_20": 46, "chefe_21": 72}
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
var tall := 0.0 ## altura parado, para a barra de vida e os números
var act := "idle"
var _act_at := 0.0
var _cycle := randf() ## volta do passo ou do respiro; cada um começa num ponto
var _pose := "" ## pose passageira (apanhou, golpeou, caiu do salto)
var _pose_until := 0.0
var _pain_at := 0.0
var _ghost_at := 0.0
var _mode_at := 0.0
var _p_act := "" ## marionete: a ação que o anfitrião mandou ("" = anfitrião antigo)
var _p_speed := 0.0
var _shade: Img
var _floor := 0.0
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
var _fade: Tween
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
	z_index = 80
	var sheet: Dictionary = Art.mobs[def.id]
	tall = sheet.tall * def.scale
	if not def.flying:
		_shade = Img.new(Art.glow(), Vector2(0.5, 0.5), -1)
		_shade.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_shade.modulate = Color(0, 0, 0, 0.55)
		add_child(_shade)
	spr = Img.new(Art.mob(def.id, "idle", _cycle), Vector2(0.5, sheet.foot / sheet.h))
	spr.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(spr)
	_bar.e = self
	_bar.z_index = 20
	add_child(_bar)
	var d: Array = BODY[def.archetype]
	var sc: float = def.scale
	_off = Vector2(-d[0] / 2.0, -d[2]) * sc
	_floor = home.y
	b = Phys.Body.new(home.x + _off.x, home.y + _off.y, d[0] * sc, d[1] * sc)
	b.gravity = not def.flying
	spr.scale = Vector2.ONE * sc
	position = home

var px: float:
	get: return b.x - _off.x
var py: float:
	get: return b.y - _off.y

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
	if time < _stun_until:
		_animate(delta, b.vx)
		return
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
	spr.flip = _dir == -1
	_animate(delta, b.vx)

# ---------- animação ----------

## O que ele está fazendo, para escolher os quadros.
func _pick(vx: float) -> String:
	var time: float = w.now
	if _pose != "" and time < _pose_until: return _pose
	_pose = ""
	if puppet and _p_act != "": return _p_act
	if puppet and _p_strike and not def.boss: return "strike"
	if def.boss and not puppet:
		if _airborne: return "salto"
		# agacha um instante antes de pular: o aviso para o herói se preparar
		if _seen_at == time and _next_jump > 0 and _next_jump - time < 380: return "windup"
	if _mode == WINDUP: return "windup"
	if _mode == STRIKE: return "strike"
	return "walk" if absf(vx) > 8 or (def.flying and _mode != PATROL) else "idle"

func _pace(vx: float) -> float:
	if def.archetype == "espirito": return 1.1 + absf(vx) / 400
	if def.flying: return 1.7 + absf(vx) / 160
	return minf(3.2, absf(vx) / (STRIDE.get(def.id if def.boss else def.archetype, 40) * def.scale))

func _animate(delta: float, vx: float) -> void:
	var time: float = w.now
	var a := _pick(vx)
	if a != act:
		act = a
		_act_at = time
		if a == "strike" and not def.flying: w.fx.dust(position - Vector2(_dir * 12 * def.scale, 0), 4, -_dir)
	_cycle += delta / 1000 * (_pace(vx) if a == "walk" else 1.35 if def.flying else 0.85)
	var k := _cycle
	if a == "salto": k = (time - _act_at) / LAST.salto if puppet else 0.0 if b.vy < 0 else 0.9
	elif a != "idle" and a != "walk":
		var timed: bool = not puppet and not def.boss and ((a == "windup" and _mode == WINDUP) or (a == "strike" and _mode == STRIKE))
		k = (time - _mode_at) / maxf(1, _mode_until - _mode_at) if timed else (time - _act_at) / LAST[a]
	spr.texture = Art.mob(def.id, a, k)
	# rastro de vulto no bote de quem voa e do lobo
	if a == "strike" and Settings.trails and (def.flying or def.archetype == "lobo") and time > _ghost_at:
		_ghost_at = time + 55
		var g: Img = w.fx.img(spr.texture, position, 79, {"origin": spr.origin, "scale": spr.scale, "tint": Color(Art.rgb(int(def.color)), 0.35)})
		g.flip = spr.flip
		w.fx.go(g, 220, {"modulate:a": 0.0})
	if _shade: _place_shade()

## Sombra no chão: encolhe quando ele salta.
func _place_shade() -> void:
	if act != "salto" if puppet else b.down: _floor = py
	var up := clampf((_floor - py) / 160, 0, 1)
	var wd: float = BODY[def.archetype][0] * def.scale * (1.5 - 0.6 * up)
	_shade.position.y = _floor - py
	_shade.scale = Vector2(wd, wd * 0.2) / 64
	# caindo num buraco não há chão para a sombra
	_shade.modulate.a = 0.0 if py > _floor + 4 else 0.55 - 0.3 * up

## Uma pose passageira por cima do que ele estiver fazendo.
func _show(a: String) -> void:
	_pose = a
	_pose_until = w.now + LAST[a]
	act = "" # repetir a mesma pose recomeça os quadros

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
	_mode_at = w.now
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
	# o golpe termina de aparecer antes de ele recuar
	_pose = "strike"
	_pose_until = w.now + 150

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
			spr.rotation_degrees = sin(time / 24) * 2
			if time > _mode_until:
				_go(STRIKE, time + 240)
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
			spr.rotation_degrees = sin(time / 24) * 2.5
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
	# de frente para o herói quando briga; no passeio e no rasante, para onde vai
	var ahead := b.vx if _mode in [PATROL, RECOVER] else _swoop.x if _mode == STRIKE else _seen.x - px
	if absf(ahead) > 10: _dir = -1 if ahead < 0 else 1

func _golem(aggro: bool, dx: float) -> void:
	var time: float = w.now
	if _airborne and b.down and b.vy >= 0:
		_airborne = false
		_show("pisao")
		w.slam(self, true)
		b.vx = 0
	if not b.down: return
	if aggro:
		# com o herói embaixo dele, não fica virando de um lado para o outro
		if absf(dx) > 14: _dir = -1 if dx < 0 else 1
		if time > _next_jump:
			_next_jump = time + 2600
			_airborne = true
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
	if not puppet: _dir = s
	spr.flip = s == -1
	if act not in ["strike", "pisao", "salto"]: _show("strike")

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
	_sq = Vector2(0.94, 1.06)
	# a careta de dor não corta o golpe (nem deixa o chefe travado apanhando sem parar)
	if act in ["idle", "walk"] and w.now > _pain_at:
		_pain_at = w.now + (900 if def.boss else 260)
		_show("hurt")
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
	_p_act = ACTS[int(p[6])] if p.size() > 6 and int(p[6]) >= 0 and int(p[6]) < ACTS.size() else ""

func puppet_tick(delta: float) -> void:
	if not alive: return
	var at := Vector2(px, py)
	var from := at.x
	var far := at.distance_to(_target) > 200
	at = _target if far else at.lerp(_target, minf(1, delta / 90))
	# a velocidade do passo vem do quanto ele andou, amaciada
	if delta > 0: _p_speed = lerpf(_p_speed, 0.0 if far else (at.x - from) / delta * 1000, minf(1, delta / 120))
	_place(at)
	b.vel(0, 0)
	spr.flip = _dir == -1
	position = at
	_animate(delta, _p_speed)
	_visual(delta)

func net_state() -> Array:
	var old := 1 if act == "walk" and int(_cycle * 2) % 2 else 0
	return [idx, roundi(px), roundi(py), _dir, old, 1 if _mode == STRIKE else 0, maxi(0, ACTS.find(act))]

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
	spr.modulate = Color.WHITE
	spr.rotation = 0
	spr.scale = Vector2.ONE * def.scale
	_pose = ""
	# cai, se desmancha e some
	var s := 1.0 if def.boss else 0.42
	if _fade: _fade.kill()
	_fade = create_tween().set_parallel()
	_fade.tween_method(func(k: float): spr.texture = Art.mob(def.id, "death", k), 0.0, 1.0, s)
	_fade.tween_property(self, "modulate:a", 0.0, s * 0.5).set_delay(s * 0.7)
	_fade.chain().tween_callback(hide)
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
	_next_jump = 0
	_airborne = false
	_floor = home.y
	act = "idle"
	_pose = ""
	go_home()
	# aparece aos poucos em vez de surgir do nada
	if _fade: _fade.kill()
	modulate.a = 0
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 1.0, 0.26)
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
