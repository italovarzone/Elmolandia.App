class_name Fx extends Node2D
## Efeitos curtos do mundo: faíscas, clarões, rastros, números. Só desenho.

const ADD := true
var shake_v := 0.0
var shake_until := 0.0

func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func img(key: Variant, at: Vector2, z: int, o := {}) -> Img:
	var i := Img.new(key, o.get("origin", Vector2(0.5, 0.5)), z)
	i.position = at
	i.modulate = o.get("tint", Color.WHITE)
	if o.get("fill", false): i.material = Art.fill_mat
	if o.get("add", false): i.material = Art.add_mat
	i.scale = o.get("scale", Vector2.ONE)
	i.rotation = o.get("rot", 0.0)
	add_child(i)
	return i

## Anima propriedades e some.
func go(n: Node2D, ms: float, props: Dictionary, trans := Tween.TRANS_LINEAR, ease_ := Tween.EASE_OUT, delay := 0.0) -> Tween:
	var t := n.create_tween().set_parallel().set_trans(trans).set_ease(ease_)
	for k in props:
		t.tween_property(n, k, props[k], ms / 1000).set_delay(delay / 1000)
	t.chain().tween_callback(n.queue_free)
	return t

## Halo de luz somado à cena.
func light(at: Vector2, c: Color, size: float, ms: float, a := 0.6) -> void:
	if not Settings.lights:
		return
	var i := img(Art.glow(), at, 125, {"add": true, "tint": Color(c, a), "scale": Vector2.ONE * size / 64.0})
	go(i, ms, {"modulate:a": 0.0})

func flash(at: Vector2, c: Color, s: float) -> void:
	var f := img("brilho", at, 130, {"tint": c, "scale": Vector2.ONE * s * 0.5, "add": true})
	go(f, 140, {"scale": Vector2.ONE * s * 1.2, "modulate:a": 0.0})
	light(at, c, 90 * s, 180)

func burst(at: Vector2, c: Color, total: int, radius: float) -> void:
	var p := CPUParticles2D.new()
	p.texture = Art.tex("px")
	p.position = at
	p.z_index = 130
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = Settings.count(total)
	p.lifetime = 0.45
	p.spread = 180
	p.gravity = Vector2(0, 160)
	p.initial_velocity_min = radius * 2.2
	p.initial_velocity_max = radius * 4.0
	p.damping_min = radius * 5
	p.damping_max = radius * 6
	p.scale_amount_min = 0.35
	p.scale_amount_max = 0.75
	p.color = c
	p.color_ramp = _fade()
	add_child(p)
	p.finished.connect(p.queue_free)
	p.emitting = true

static var _ramp: Gradient
static func _fade() -> Gradient:
	if _ramp == null:
		_ramp = Gradient.new()
		_ramp.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
		_ramp.offsets = PackedFloat32Array([0.4, 1])
	return _ramp

## Faíscas que espiralam para dentro de um ponto, que pode estar andando.
func gather(center: Callable, c: Color, ms: float) -> void:
	var n := Settings.count(16)
	for i in n:
		var a := TAU * i / n + randf() * 0.4
		var far := randf_range(30, 48)
		var s := img("px", Vector2.ZERO, 130, {"tint": Color(c if i % 3 else Color.WHITE, 0.0)})
		var t := s.create_tween()
		t.tween_method(func(k: float):
			if not center.is_valid(): return
			s.position = center.call() + Vector2.from_angle(a + k * 2.6) * far * (1 - k)
			s.modulate.a = minf(1, k * 5), 0.0, 1.0, ms * 0.0007).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(randf() * ms * 0.0003)
		t.tween_callback(s.queue_free)

func dust(at: Vector2, n: int, dir: int) -> void:
	for i in Settings.count(n):
		var s := randf_range(0.4, 0.9)
		var d := img("poeira", at + Vector2(randi_range(-10, 10), -2), 110, {"tint": Color(0.85, 0.82, 0.75, 0.8), "scale": Vector2.ONE * s})
		var dx := randi_range(-30, 30) if dir == 0 else dir * randi_range(10, 40)
		go(d, randi_range(260, 420), {"position": d.position + Vector2(dx, -randi_range(4, 16)), "scale": Vector2.ONE * s * 1.8, "modulate:a": 0.0}, Tween.TRANS_CUBIC)

func lines(at: Vector2, f: int, n := 6) -> void:
	if not Settings.trails:
		return
	for i in n:
		var l := img("linha", at + Vector2(-f * randi_range(0, 20), -randi_range(6, 40)), 90, {"tint": Color(1, 1, 1, 0.8)})
		go(l, 220, {"position:x": l.position.x - f * randi_range(40, 90), "scale:x": 0.3, "modulate:a": 0.0})

func ghost(h: Hero, c: Color, ms: float) -> void:
	if not Settings.trails:
		return
	var g := Node2D.new()
	g.position = h.position
	g.z_index = 90
	g.transform = h.transform * h.rig.transform
	g.modulate.a = c.a
	for p in h.parts():
		if not p.visible: continue
		var i := Img.new(p.texture, p.origin)
		i.transform = p.transform
		i.material = Art.fill_mat
		i.modulate = Color(c, 1)
		g.add_child(i)
	add_child(g)
	go(g, ms, {"modulate:a": 0.0})

## Número de dano: salta, cresce e cai.
func number(at: Vector2, text: String, c: Color, size: int) -> void:
	var l := Txt.new(text, size, c, 400)
	l.outline = 6
	l.anchor = 0.5
	l.position = at + Vector2(randi_range(-8, 8), 0)
	l.scale = Vector2.ONE * 0.4
	add_child(l)
	var dx := randf_range(-16, 16)
	var t := l.create_tween()
	t.set_parallel()
	t.tween_property(l, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "position:x", l.position.x + dx, 0.8)
	t.tween_property(l, "position:y", l.position.y - 38, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "position:y", l.position.y - 22, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN).set_delay(0.35)
	t.tween_property(l, "modulate:a", 0.0, 0.3).set_delay(0.5)
	t.chain().tween_callback(l.queue_free)

func say(at: Vector2, text: String, c: Color, size: int) -> void:
	var l := Txt.new(text, size, c, 400)
	l.position = at
	add_child(l)
	go(l, 1000, {"position:y": at.y - 36, "modulate:a": 0.0}, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)

func ring(at: Vector2, c: Color, from: float, to: float, ms: float, delay := 0.0) -> void:
	var r := img("anel", at, 120, {"tint": c, "scale": Vector2.ONE * from})
	if delay > 0:
		r.visible = false
		r.create_tween().tween_callback(r.show).set_delay(delay / 1000)
	go(r, ms, {"scale": Vector2.ONE * to, "modulate:a": 0.0, "rotation": 1.5}, Tween.TRANS_QUAD, Tween.EASE_OUT, delay)

## A onda do chefe corre pelo chão até onde alcança: raízes, cristais, areia, lava ou fogo.
func wave(at: Vector2, key: String) -> void:
	for side in [-1, 1]:
		for i in 5:
			var p := img(key, at + Vector2(side * (46 + i * 29), 2), 90, {"origin": Vector2(0.5, 1), "scale": Vector2(0.5, 0.01), "rot": side * 0.14})
			p.flip = side < 0
			var k := (0.78 - i * 0.07) * randf_range(0.92, 1.08)
			var t := p.create_tween()
			t.tween_interval(0.034 * i + 0.001)
			t.tween_property(p, "scale", Vector2(k, k), 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			t.tween_interval(0.12)
			t.tween_property(p, "scale:y", 0.01, 0.19).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			t.parallel().tween_property(p, "modulate:a", 0.2, 0.19)
			t.tween_callback(p.queue_free)

func sword(at: Vector2, f: int, step: int) -> void:
	if step == 2:
		var e := img("estocada", at + Vector2(f * 8, -22), 120, {"origin": Vector2(0, 0.5), "scale": Vector2(f, 1), "add": true})
		go(e, 180, {"scale:x": f * 1.4, "modulate:a": 0.0})
	else:
		var s := 1 if step == 0 else -1
		var e := img("corte", at + Vector2(f * 14, -24), 120, {"origin": Vector2(0.1, 0.5), "scale": Vector2(f, s), "add": true})
		go(e, 190, {"scale": Vector2(f * 1.35, s * 1.1), "modulate:a": 0.0})
	light(at + Vector2(f * 34, -24), Color(0.75, 0.88, 1), 110, 160, 0.35)

func ellipse(at: Vector2, size: Vector2, c: Color, z: int) -> Img:
	return img(Art.glow(), at, z, {"tint": c, "scale": size / 64.0})
