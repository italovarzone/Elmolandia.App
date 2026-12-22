class_name Village extends Node2D
## Monta um acampamento (ou o Mercadão) a partir da lista de desenhos exportada da versão web.

var nodes := []
var world

func _init(w) -> void:
	world = w
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func build(ops: Array, texts: Dictionary) -> void:
	var beams := Settings.scenery
	for i in ops.size():
		var o: Dictionary = ops[i]
		var z := roundi(float(o.get("z", 0)) * 10)
		var n: Node2D = null
		match o.t:
			"image":
				n = Img.new(o.key, Vector2(o.get("ox", 0.5), o.get("oy", 0.5)), z)
				n.scale = Vector2(o.get("sx", 1), o.get("sy", 1))
				if o.has("dw"): n.scale = Vector2(o.dw, o.dh) / n.size
				if o.has("tint"): n.modulate = Art.rgb(int(o.tint))
				if o.has("a"): n.modulate.a = o.a
				if o.has("rot"): n.rotation_degrees = o.rot
				if o.get("fx", false): n.flip = true
				if o.get("add", false): n.material = Art.add_mat
				if o.has("frames"): _frames(n, o.frames, o.ms)
			"tile":
				n = Tile.new(o.key, o.x, o.y, o.w, o.h, z)
			"rect":
				n = Box.new(o)
				n.z_index = z
			"poly":
				if not beams: nodes.append(null); continue
				n = Polygon2D.new()
				var pts := PackedVector2Array()
				for k in range(0, o.pts.size(), 2): pts.append(Vector2(o.pts[k] - 120, o.pts[k + 1]))
				n.polygon = pts
				n.color = Color(Art.rgb(int(o.fill)), o.get("fa", 1))
				n.z_index = z
				if o.get("add", false): n.material = Art.add_mat
			"gfx":
				n = Tris.new(o.tris)
				n.z_index = z
			"text":
				var st: Dictionary = o.style
				var t := Txt.new(texts.get(i, o.text), int(str(st.fontSize)), Color(st.color), z)
				t.outline = int(st.strokeThickness) if st.has("strokeThickness") else 0
				t.anchor = o.get("oy", 0.5)
				n = t
			"parts":
				if Settings.ambient <= 0: nodes.append(null); continue
				n = _parts(o)
				n.z_index = z
			"tween":
				if nodes[o.i]: _tween(nodes[o.i], o)
			"critter":
				if Settings.ambient > 0: _critter(o)
			"butterfly":
				_butterfly(o)
			"talk":
				_talk()
		if n:
			if not o.t in ["tile"]: n.position = Vector2(o.get("x", 0), o.get("y", 0))
			add_child(n)
		nodes.append(n)

func _frames(n: Img, keys: Array, ms: float) -> void:
	var ts := keys.filter(func(k): return Art.has(k)).map(func(k): return Art.tex(k))
	if ts.size() < 2: return
	var t := create_tween().set_loops()
	for x in ts:
		t.tween_callback(func(): n.texture = x).set_delay(ms / 1000)

func _tween(n: Node2D, o: Dictionary) -> void:
	var map := {"alpha": "modulate:a", "scaleX": "scale:x", "scaleY": "scale:y", "angle": "rotation_degrees", "x": "position:x", "y": "position:y"}
	var loops: int = o.get("repeat", 0)
	var d: float = maxf(0.05, o.duration / 1000.0)
	var sine: bool = o.has("ease")
	for k in map:
		if not o.has(k): continue
		var from = n.get_indexed(map[k])
		var t := n.create_tween()
		if loops == -1: t.set_loops()
		if sine: t.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		if k == "x" and n is Img: t.tween_callback(func(): n.flip = o[k] < from)
		t.tween_property(n, map[k], o[k], d).from(from)
		if o.get("hold", 0): t.tween_interval(o.hold / 1000.0)
		if o.get("yoyo", false):
			if k == "x" and n is Img: t.tween_callback(func(): n.flip = o[k] > from)
			t.tween_property(n, map[k], from, d)
		if o.get("repeatDelay", 0): t.tween_interval(o.repeatDelay / 1000.0)
		if o.get("delay", 0): t.custom_step(fmod(o.delay / 1000.0, d))

func _rng(v: Variant) -> Array:
	return [v.min, v.max] if v is Dictionary else [v, v]

func _parts(o: Dictionary) -> CPUParticles2D:
	var c: Dictionary = o.cfg
	var p := CPUParticles2D.new()
	p.texture = Art.tex(o.key)
	p.lifetime = c.lifespan / 1000.0
	p.amount = maxi(1, roundi(c.lifespan / c.frequency * c.get("quantity", 1) * Settings.ambient))
	p.preprocess = p.lifetime
	p.gravity = Vector2(0, c.get("gravityY", 0))
	if c.has("quantity"): p.explosiveness = 0.9
	if c.has("speed"):
		var a := _rng(c.angle)
		p.direction = Vector2.from_angle(deg_to_rad((a[0] + a[1]) / 2))
		p.spread = (a[1] - a[0]) / 2
		p.initial_velocity_min = c.speed.min
		p.initial_velocity_max = c.speed.max
	else:
		var x := _rng(c.speedX)
		var y := _rng(c.speedY)
		var v := Vector2((x[0] + x[1]) / 2.0, (y[0] + y[1]) / 2.0)
		p.direction = v if v.length() > 0.5 else Vector2.UP
		p.spread = clampf(rad_to_deg(atan2((x[1] - x[0]) / 2.0, maxf(4, absf(v.y)))), 4, 180)
		p.initial_velocity_min = maxf(2, minf(absf(y[0]), absf(y[1])))
		p.initial_velocity_max = maxf(absf(y[0]), absf(y[1]))
	if c.has("x"):
		p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
		p.emission_rect_extents = Vector2(c.x.max, c.y.max)
	var top: float = maxf(c.scale.start, c.scale.end)
	p.scale_amount_min = top * 0.5
	p.scale_amount_max = top * 0.5
	var cv := Curve.new()
	cv.add_point(Vector2(0, c.scale.start / top))
	cv.add_point(Vector2(1, c.scale.end / top))
	p.scale_amount_curve = cv
	var a: Dictionary = c.get("alpha", {"start": 1, "end": 1})
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, a.start))
	g.set_color(1, Color(1, 1, 1, a.end))
	p.color_ramp = g
	var tint = c.get("tint", 0xffffff)
	if tint is Array:
		var gi := Gradient.new()
		gi.set_color(0, Art.rgb(int(tint[0])))
		gi.set_color(1, Art.rgb(int(tint[1])))
		p.color_initial_ramp = gi
	else:
		p.color = Art.rgb(int(tint))
	if c.get("blendMode") == "ADD": p.material = Art.add_mat
	return p

func _critter(o: Dictionary) -> void:
	var a := Img.new("v_bicho_%s_0" % o.theme, Vector2(0.5, 1), 50)
	a.position = Vector2(o.from, o.y)
	add_child(a)
	_frames(a, ["v_bicho_%s_0" % o.theme, "v_bicho_%s_1" % o.theme], 170)
	var d: float = absf(o.to - o.from) / o.speed
	var t := a.create_tween().set_loops()
	t.tween_callback(func(): a.flip = o.to < o.from)
	t.tween_property(a, "position:x", o.to, d)
	t.tween_interval(randf_range(0.8, 3.4))
	t.tween_callback(func(): a.flip = o.to > o.from)
	t.tween_property(a, "position:x", o.from, d)
	t.tween_interval(randf_range(0.8, 3.4))

func _butterfly(o: Dictionary) -> void:
	var b := Img.new("v_borboleta_0", Vector2(0.5, 0.5), 70)
	b.position = Vector2(o.x, o.y)
	b.modulate = Art.rgb(int(o.tint))
	add_child(b)
	_frames(b, ["v_borboleta_0", "v_borboleta_1"], 130)
	var dx := randf_range(70, 130)
	var t := b.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	t.tween_property(b, "position:x", o.x + dx, 4.2)
	t.tween_callback(func(): b.flip = true)
	t.tween_property(b, "position:x", o.x, 4.2)
	t.tween_callback(func(): b.flip = false)
	var u := b.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	u.tween_property(b, "position:y", o.y - 26, 0.9)
	u.tween_property(b, "position:y", o.y, 0.9)

func _talk() -> void:
	var t := create_tween().set_loops()
	t.tween_callback(func():
		var s: Dictionary = Db.stalls.pick_random()
		if s.lines.size(): world.bubble(Vector2(s.tile * 32 + 56, 414), s.lines.pick_random(), 3.0)
	).set_delay(4.2)

class Box extends Node2D:
	var o: Dictionary
	func _init(o_: Dictionary) -> void:
		o = o_
	func _draw() -> void:
		var r := Rect2(-o.w * o.get("ox", 0.5), -o.h * o.get("oy", 0.5), o.w, o.h)
		if o.has("sw"): draw_rect(r.grow(o.sw / 2.0), Art.rgb(int(o.sc)))
		draw_rect(r, Color(Art.rgb(int(o.fill)), o.get("fa", 1)))

class Tris extends Node2D:
	var tris: Array
	func _init(t: Array) -> void:
		tris = t
	func _draw() -> void:
		for t in tris:
			draw_colored_polygon(PackedVector2Array([Vector2(t[1], t[2]), Vector2(t[3], t[4]), Vector2(t[5], t[6])]), Art.rgb(int(t[0])))
