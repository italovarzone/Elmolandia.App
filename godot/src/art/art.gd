extends Node
## Texturas: o atlas exportado da versão web (dobro da resolução) e o herói, montado aqui
## a partir da aparência e do equipamento. Tamanhos sempre em unidades do jogo (metade dos pixels).

const S := 0.5
const OUTLINE := 0x1b1b2a
const HIP_Y := 34
const BONE := 6.0
const FOOT_H := 2.0
const HERO_H := 48
const HERO_W := 32

var fill_mat: ShaderMaterial
var add_mat: CanvasItemMaterial
var _tex := {}
var _pages := {}
var _hero := {}
var _glow: GradientTexture2D
var _icons := {}
var A: Dictionary
var mobs: Dictionary ## folhas de quadros dos monstros (data/folhas.json)
var _acts: Dictionary
var _mob_pages := {}
var _mob_frames := {}

func _ready() -> void:
	A = Db.art.hero
	var f: Dictionary = Db.read_json("res://data/folhas.json")
	mobs = f.mobs
	_acts = f.acts
	var faces: Texture2D = load("res://art/mob/retratos.webp")
	for id in mobs: _tex[id + "_0"] = _cut(faces, mobs[id].face)
	for n in f.ondas: _tex["onda_" + n] = _cut(faces, f.ondas[n])
	fill_mat = ShaderMaterial.new()
	fill_mat.shader = load("res://shaders/cor.gdshader")
	add_mat = CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

func _page(p: String) -> Texture2D:
	if not _pages.has(p):
		_pages[p] = load("res://art/%s.png" % p)
	return _pages[p]

func _cut(page: Texture2D, r: Array) -> AtlasTexture:
	var a := AtlasTexture.new()
	a.atlas = page
	a.region = Rect2(r[0], r[1], r[2], r[3])
	a.filter_clip = true
	return a

## Quadro de um monstro numa ação; `k` de 0 a 1 é o quanto dela já passou (nas que repetem, dá a volta).
func mob(id: String, act: String, k: float) -> Texture2D:
	var a: Array = _acts[act]
	k = fposmod(k, 1.0) if act == "idle" or act == "walk" else clampf(k, 0, 0.999)
	var i := int(a[0]) + mini(int(a[1]) - 1, int(k * a[1]))
	var all: Dictionary = _mob_frames.get_or_add(id, {})
	if not all.has(i):
		var s: Dictionary = mobs[id]
		if not _mob_pages.has(s.page): _mob_pages[s.page] = load("res://art/mob/%s.webp" % s.page)
		var c := int(s.cols)
		all[i] = _cut(_mob_pages[s.page], [(i % c) * s.w, s.y + floori(i / float(c)) * s.h, s.w, s.h])
	return all[i]

## Solta as folhas dos monstros que não aparecem mais.
func drop_mobs(keep: Array) -> void:
	var pages := {}
	for id in keep: pages[mobs[id].page] = true
	for id in _mob_frames.keys():
		if not pages.has(mobs[id].page): _mob_frames.erase(id)
	for p in _mob_pages.keys():
		if not pages.has(p): _mob_pages.erase(p)

func has(key: String) -> bool:
	return Db.atlas.has(key) or _tex.has(key)

func tex(key: String) -> Texture2D:
	var t = _tex.get(key)
	if t:
		return t
	var m = Db.atlas.get(key)
	if m == null:
		push_warning("textura ausente: " + key)
		m = Db.atlas.px
	if m[0] == "solo":
		t = load("res://art/solo/%s.png" % key)
	else:
		var a := AtlasTexture.new()
		a.atlas = _page(m[0])
		a.region = Rect2(m[1], m[2], m[3], m[4])
		a.filter_clip = true
		t = a
	_tex[key] = t
	return t

func size(key: String) -> Vector2:
	return tex(key).get_size() * S

## Solta as páginas das vilas que não estão mais na tela.
func drop_villages(keep: String) -> void:
	for k in _tex.keys():
		if k.begins_with("v") and k.length() > 2 and k.substr(1, 1).is_valid_int() and not k.begins_with(keep + "_"):
			_tex.erase(k)
	for p in _pages.keys():
		if p.begins_with("v") and not p.begins_with(keep + "_"):
			_pages.erase(p)

func icon(name_: String) -> Texture2D:
	if not _icons.has(name_):
		var p := "res://art/ico/%s.svg" % name_
		_icons[name_] = load(p) if ResourceLoader.exists(p) else null
	return _icons[name_]

func item_icon(id: String) -> Texture2D:
	return tex("item_" + id)

## Luz redonda e macia, para brilhos e Light2D.
func glow() -> Texture2D:
	if _glow == null:
		var g := Gradient.new()
		g.offsets = PackedFloat32Array([0.0, 0.25, 0.55, 1.0])
		g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.16), Color(1, 1, 1, 0)])
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1, 0.5)
		_glow.width = 128
		_glow.height = 128
	return _glow

# ---------- cores ----------

static func rgb(c: int) -> Color:
	return Color8((c >> 16) & 255, (c >> 8) & 255, c & 255)

static func mix(a: int, b: int, t: float) -> int:
	var r := floori(((a >> 16) & 255) * (1 - t) + ((b >> 16) & 255) * t + 0.5)
	var g := floori(((a >> 8) & 255) * (1 - t) + ((b >> 8) & 255) * t + 0.5)
	var l := floori((a & 255) * (1 - t) + (b & 255) * t + 0.5)
	return (r << 16) | (g << 8) | l

static func tone(c: int, t: float) -> int:
	return mix(c, 0xffffff if t > 0 else 0, absf(t))

# ---------- herói ----------

func look_key(look: Dictionary) -> String:
	var k := ""
	for f in Db.looks:
		k += str(int(look.get(f.key, 0)))
	return k

func drop_of(frame: String) -> int:
	var p = A.HERO_POSES.get(frame)
	return int(p.drop) if p else 0

func step_frame(kind: String, phase: float) -> String:
	return "%s%d" % [kind, posmod(floori(phase / TAU * 8.0), 8)]

func reach_bonus(helmet: String, gear: String) -> float:
	var t := gear.substr(0, 1).hex_to_int()
	if t == 0: return 0.0
	if helmet == "guerreiro": return t * 2.0
	if helmet == "mago": return roundf(t * 1.5) + roundf(t * 0.3)
	return 0.0

func _palette(id: String, look: Dictionary) -> Dictionary:
	var d := Db.art
	var skin = d.skins[look.skin]
	var tunic = d.tunics[look.tunic]
	var hair = d.hairs[look.hairColor]
	var cape = d.capes[look.cape]
	var p := {
		"k": OUTLINE, "s": int(skin.base), "e": int(d.eyes[look.eyeColor].base), "m": int(skin.shade), "u": mix(int(skin.base), 0xe0604a, 0.3),
		"b": 0x6b4423, "y": 0xffd34d, "p": int(d.pants[look.pants].base), "o": int(d.boots[look.boots].base), "t": int(tunic.base), "T": int(tunic.shade),
		"r": int(hair.base), "R": int(hair.shade), "z": int(hair.shade), "G": 0x2a2a30, "L": 0x16161e, "W": 0xffffff,
		"V": mix(int(tunic.base), 0xffffff, 0.35), "X": mix(int(tunic.shade), 0, 0.25), "C": int(cape.base), "c": int(cape.shade),
	}
	for k in A.HELMET_PALETTES[id]:
		p[k] = int(A.HELMET_PALETTES[id][k])
	return p

func _kit(helmet: String, tier: int) -> Array:
	return Db.kits[helmet][tier - 1].colors.map(func(c): return int(c))

## Conjunto de texturas do herói vestido: {idle, n_<quadro>, cape0..2, arm, back}. Gerado uma vez por combinação.
func hero(helmet: String, look: Dictionary, gear := "00000", motion := true) -> Dictionary:
	if gear.length() != 5:
		gear = "00000"
	var key := "%s_%s_%s" % [helmet, look_key(look), gear]
	var set_: Dictionary = _hero.get(key, {})
	if set_ and (set_.motion or not motion):
		return set_
	var tier := []
	for c in gear:
		tier.append("0123456789a".find(c))
	var arma: int = tier[0]
	var elmo: int = tier[1]
	var peitoral: int = tier[2]
	var shorts: int = tier[3]
	var bota: int = tier[4]
	var pal := _palette(helmet, look)
	var helmet_layers := []
	if elmo:
		helmet_layers.append(A.HELMET_ART[helmet])
		var k := _kit(helmet, elmo)
		pal.h = k[0]; pal.H = k[2]; pal.g = k[1]
		if elmo >= 4: helmet_layers.append(A.HELMET_ORNAMENTS[helmet][1 if elmo >= 7 else 0])
		if elmo >= 10: helmet_layers.append(A.WINGS)
	var torso := []
	if peitoral:
		var k := _kit(helmet, peitoral)
		pal.t = k[0]; pal.T = k[2]; pal.y = k[1]; pal.b = k[2]
		if peitoral >= 4: torso.append(A.PAULDRONS)
		if peitoral >= 7: torso.append(A.EMBLEM)
	var thigh: int = _kit(helmet, shorts)[0] if shorts else pal.p
	var shin: int = _kit(helmet, bota)[2] if bota else (pal.s if shorts else pal.p)
	var boot: int = _kit(helmet, bota)[0] if bota else pal.o
	var front := [[] if peitoral else A.OUTFIT_LAYERS[look.outfit], A.EYE_LAYERS[look.eyes], A.BROW_LAYERS[look.brows], A.BEARD_LAYERS[look.beard], A.GLASSES_LAYERS[look.glasses], A.HAIR_LAYERS[look.hair] if elmo else []]
	var hi := [A.FACE_DETAIL]
	if not elmo: hi.append(A.EAR_DETAIL)
	if peitoral < 4: hi.append(A.OUTFIT_DETAIL)
	if not elmo: hi.append(A.HAIR_HI[look.hair])
	if look.eyes == 0 and look.glasses == 0: hi.append(A.EYE_SPARKLE)
	var body: Array = [A.HEAD + A.TORSO] + front + torso + helmet_layers
	var jobs := [] # [nome, quadro, camadas, detalhes]
	if not set_:
		jobs.append(["idle", "idle", ([A.CAPE_LAYER] if look.cape else []) + body, hi])
		jobs.append(["n_idle", "idle", body, hi])
	if motion:
		for f in A.HERO_POSES:
			if f != "idle":
				jobs.append(["n_" + f, f, body, hi + [A.BLINK_DETAIL] if f == "blink" and look.glasses == 0 else hi])
	var out := []
	out.resize(jobs.size())
	var work := func(i: int) -> void:
		var j: Array = jobs[i]
		var px := _epx(_low(j[2], pal, 16, 24), 16, 24)
		_stamp_hi(px, j[3], pal)
		_legs(px, A.HERO_POSES[j[1]], thigh, shin, boot)
		out[i] = _finish(px, HERO_W, HERO_H)
	if jobs.size() > 3:
		var id := WorkerThreadPool.add_group_task(work, jobs.size(), -1, true)
		WorkerThreadPool.wait_for_group_task_completion(id)
	else:
		for i in jobs.size(): work.call(i)
	for i in jobs.size():
		set_[jobs[i][0]] = ImageTexture.create_from_image(out[i])
	if not set_.has("arm"):
		if look.cape:
			for i in 3:
				set_["cape%d" % i] = ImageTexture.create_from_image(_finish(_epx(_low([A.CAPE_FRAMES[i]], pal, 4, 10), 4, 10), 8, 20))
		var skin = Db.art.skins[look.skin]
		var sk := [int(skin.base), int(skin.shade)]
		var tun = Db.art.tunics[look.tunic]
		set_.arm = _arm(helmet, arma, sk, _kit(helmet, peitoral)[0] if peitoral else int(tun.base))
		var p := Painter.new(10, 16)
		p.sleeve(5, _kit(helmet, peitoral)[2] if peitoral else int(tun.shade))
		p.fist(5, 8, [sk[1], mix(sk[1], 0, 0.25)])
		set_.back = p.done()
	set_.motion = motion or set_.get("motion", false)
	set_.key = key
	# guarda os conjuntos mais recentes: trocar de roupa muitas vezes não acumula memória
	if _hero.size() > 40:
		_hero.erase(_hero.keys()[0])
	_hero[key] = set_
	return set_

func _low(layers: Array, pal: Dictionary, w: int, h: int) -> PackedInt32Array:
	var px := PackedInt32Array()
	px.resize(w * h)
	px.fill(-1)
	for l in layers:
		for y in mini(l.size(), h):
			var row: String = l[y]
			for x in mini(row.length(), w):
				var c = pal.get(row[x])
				if c != null: px[y * w + x] = c
	return px

func _epx(src: PackedInt32Array, w: int, h: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(w * h * 4)
	var w2 := w * 2
	for y in h:
		for x in w:
			var i := y * w + x
			var p := src[i]
			var a := src[i - w] if y > 0 else -1
			var b := src[i + 1] if x < w - 1 else -1
			var c := src[i - 1] if x > 0 else -1
			var d := src[i + w] if y < h - 1 else -1
			var o := y * 2 * w2 + x * 2
			out[o] = a if c == a and c != d and a != b else p
			out[o + 1] = b if a == b and a != c and b != d else p
			out[o + w2] = c if d == c and d != b and c != a else p
			out[o + w2 + 1] = d if b == d and b != a and d != c else p
	return out

func _stamp_hi(px: PackedInt32Array, hi: Array, pal: Dictionary) -> void:
	for l in hi:
		for y in mini(l.size(), HERO_H):
			var row: String = l[y]
			for x in mini(row.length(), HERO_W):
				var c = pal.get(row[x])
				if c != null: px[y * HERO_W + x] = c

func _legs(px: PackedInt32Array, pose: Dictionary, thigh: int, shin: int, boot: int) -> void:
	var upper := px.duplicate()
	px.fill(-1)
	var drop := int(pose.drop)
	for leg in [[14.0, pose.far, -0.28], [18.0, pose.near, 0.0]]:
		var a := deg_to_rad(leg[1].a)
		var ak := deg_to_rad(leg[1].a - leg[1].k)
		var hip := Vector2(leg[0], HIP_Y + drop - 1)
		var knee := hip + Vector2(sin(a), cos(a)) * BONE
		var ank := knee + Vector2(sin(ak), cos(ak)) * BONE
		var tilt := deg_to_rad(maxf(-12, (leg[1].k - leg[1].a) * 0.55))
		var toe := ank + Vector2(cos(tilt), sin(tilt)) * 4
		var parts := [[hip, knee, 2.3, thigh], [knee, ank, 2.0, shin], [ank, ank, 2.3, boot], [ank, toe, 1.5, boot]]
		for p in parts: _bone(px, p[0], p[1], p[2] + 1, OUTLINE)
		for p in parts: _bone(px, p[0], p[1], p[2], tone(p[3], leg[2]) if leg[2] != 0.0 else p[3])
	for y in HERO_H - drop:
		for x in HERO_W:
			var c := upper[y * HERO_W + x]
			if c >= 0: px[(y + drop) * HERO_W + x] = c

func _bone(px: PackedInt32Array, a: Vector2, b: Vector2, r: float, c: int) -> void:
	var n := maxi(1, ceili(a.distance_to(b) * 2))
	var span := ceili(r)
	for i in n + 1:
		var cx := floori(a.x + (b.x - a.x) * i / n + 0.5)
		var cy := floori(a.y + (b.y - a.y) * i / n + 0.5)
		for dy in range(-span, span + 1):
			for dx in range(-span, span + 1):
				var x := cx + dx
				var y := cy + dy
				if dx * dx + dy * dy <= r * r and x >= 0 and y >= 0 and x < HERO_W and y < HERO_H:
					px[y * HERO_W + x] = c

## Luz na borda de cima, sombra embaixo e contornos internos na cor da parte; depois amplia mais uma vez.
func _finish(px: PackedInt32Array, w: int, h: int) -> Image:
	var out := px.duplicate()
	for y in h:
		for x in w:
			var i := y * w + x
			var p := px[i]
			if p < 0: continue
			var up := px[i - w] if y > 0 else -1
			var down := px[i + w] if y < h - 1 else -1
			var left := px[i - 1] if x > 0 else -1
			var right := px[i + 1] if x < w - 1 else -1
			if p == OUTLINE:
				if up < 0 or down < 0 or left < 0 or right < 0: continue
				for n in [down, right, up, left]:
					if n != OUTLINE:
						out[i] = tone(n, -0.55)
						break
				continue
			var eu := up < 0 or up == OUTLINE
			var ed := down < 0 or down == OUTLINE
			if eu and not ed: out[i] = tone(p, 0.22)
			elif ed and not eu: out[i] = tone(p, -0.2)
			elif right < 0 or right == OUTLINE: out[i] = tone(p, -0.1)
	var big := _epx(out, w, h)
	var bytes := PackedByteArray()
	bytes.resize(big.size() * 4)
	for i in big.size():
		var c := big[i]
		if c < 0: continue
		bytes[i * 4] = (c >> 16) & 255
		bytes[i * 4 + 1] = (c >> 8) & 255
		bytes[i * 4 + 2] = c & 255
		bytes[i * 4 + 3] = 255
	var img := Image.create_from_data(w * 2, h * 2, false, Image.FORMAT_RGBA8, bytes)
	img.fix_alpha_edges()
	return img

func _arm(helmet: String, tier: int, skin: Array, sleeve: int) -> Texture2D:
	var m := 0
	var l := 0
	var a := 0
	if tier:
		var k := _kit(helmet, tier)
		m = k[0]; l = k[1]; a = k[2]
	var p: Painter
	if helmet == "guerreiro":
		var blade := 24 + tier * 2 if tier else 26
		var w := 22 if tier >= 5 else 16
		var h := 18 + blade + 6 if tier else 48
		var cx := w / 2.0
		p = Painter.new(w, h)
		if tier >= 8: p.rect(cx - 6, 16, 12, blade + 6, l, 0.3)
		p.sleeve(cx, sleeve)
		p.rect(1, 14, w - 2, 5, OUTLINE)
		p.rect(2, 15, w - 4, 3, a if tier else 0xd9b24a)
		p.rect(cx - 4, 18, 8, blade, OUTLINE)
		p.tri(cx - 4, 18 + blade, cx + 4, 18 + blade, cx, h, OUTLINE)
		p.rect(cx - 3, 18, 6, blade - 1, l if tier else 0xdfe6ee)
		p.tri(cx - 3, 17 + blade, cx + 3, 17 + blade, cx, h - 2, l if tier else 0xdfe6ee)
		if tier: p.rect(cx, 20, 2, blade - 6, m)
		p.rect(cx - 3, 18, 1 if tier else 2, blade - 2, 0xffffff)
		p.fist(cx, 8, skin)
	elif helmet == "arqueiro":
		var r := 16 + roundi(tier * 0.8)
		var w := r * 2 + 6 if tier else 36
		p = Painter.new(w, maxi(24, r + 8))
		var cx := w / 2.0
		p.sleeve(cx, sleeve)
		p.arc(cx, 2, r, 15, 165, 5, OUTLINE)
		p.arc(cx, 2, r, 17, 163, 3, m if tier else 0x9a6a35)
		if tier:
			for d in [17.0, 163.0]:
				p.circle(cx + cos(deg_to_rad(d)) * r, 2 + sin(deg_to_rad(d)) * r, 3 if tier >= 6 else 2, a)
		var ey := 2 + sin(deg_to_rad(15)) * r
		var ex := cos(deg_to_rad(15)) * r - 0.5
		p.rect(cx - ex, ey - 0.5, ex * 2, 1, l if tier else 0xf4efe0)
		p.fist(cx, 12, skin)
	else:
		var staff := 40 + roundi(tier * 1.5)
		var orb := 5 + roundi(tier * 0.3)
		var w := orb * 2 + 12 if tier else 18
		p = Painter.new(w, staff + orb + 6 if tier else 54)
		var cx := w / 2.0
		var oy := staff + 2 if tier else 47
		p.rect(cx - 3, 4, 6, staff, OUTLINE)
		p.rect(cx - 2, 4, 4, staff, a if tier else 0x7a4f2c)
		p.sleeve(cx, sleeve)
		p.fist(cx, 8, skin)
		p.circle(cx, oy, orb + 3, l if tier else 0xffe066, 0.35)
		if tier >= 5:
			p.tri(cx - orb - 3, oy - orb, cx - orb + 1, oy - 1, cx - orb - 1, oy + orb + 2, OUTLINE)
			p.tri(cx + orb + 3, oy - orb, cx + orb - 1, oy - 1, cx + orb + 1, oy + orb + 2, OUTLINE)
		p.circle(cx, oy, orb + 1, OUTLINE)
		p.circle(cx, oy, orb, m if tier else 0x8ad8ff)
		p.rect(cx - 2, oy - 3, 2, 2, l if tier else 0xffffff)
	return p.done()

## Desenho de formas com bordas suaves, no dobro da resolução.
class Painter:
	var img: Image
	var w: int
	var h: int

	func _init(w_: int, h_: int) -> void:
		w = w_ * 2
		h = h_ * 2
		img = Image.create_empty(w, h, false, Image.FORMAT_RGBA8)

	func done() -> Texture2D:
		img.fix_alpha_edges()
		return ImageTexture.create_from_image(img)

	func _shape(r: Rect2, c: int, a: float, sdf: Callable) -> void:
		var col := Art.rgb(c)
		var x0 := maxi(0, floori(r.position.x * 2) - 1)
		var y0 := maxi(0, floori(r.position.y * 2) - 1)
		for y in range(y0, mini(h, ceili(r.end.y * 2) + 1)):
			for x in range(x0, mini(w, ceili(r.end.x * 2) + 1)):
				var d: float = sdf.call(Vector2(x + 0.5, y + 0.5) / 2.0)
				var k := clampf(0.5 - d * 2.0, 0, 1) * a
				if k > 0.0:
					col.a = k
					img.set_pixel(x, y, img.get_pixel(x, y).blend(col))

	func rect(x: float, y: float, rw: float, rh: float, c: int, a := 1.0) -> void:
		var r := Rect2(x, y, rw, rh)
		var ctr := r.get_center()
		var hs := r.size / 2
		_shape(r, c, a, func(p: Vector2) -> float:
			var q := (p - ctr).abs() - hs
			return maxf(q.x, q.y))

	func rrect(x: float, y: float, rw: float, rh: float, rad: float, c: int) -> void:
		var r := Rect2(x, y, rw, rh)
		var ctr := r.get_center()
		var hs := r.size / 2 - Vector2(rad, rad)
		_shape(r, c, 1.0, func(p: Vector2) -> float:
			var q := (p - ctr).abs() - hs
			return q.max(Vector2.ZERO).length() + minf(maxf(q.x, q.y), 0) - rad)

	func circle(x: float, y: float, rad: float, c: int, a := 1.0) -> void:
		_shape(Rect2(x - rad, y - rad, rad * 2, rad * 2), c, a, func(p: Vector2) -> float: return p.distance_to(Vector2(x, y)) - rad)

	func arc(x: float, y: float, rad: float, d0: float, d1: float, wid: float, c: int) -> void:
		_shape(Rect2(x - rad - wid, y - rad - wid, (rad + wid) * 2, (rad + wid) * 2), c, 1.0, func(p: Vector2) -> float:
			var v := p - Vector2(x, y)
			var ang := rad_to_deg(v.angle())
			if ang < d0 or ang > d1: return 9.0
			return absf(v.length() - rad) - wid / 2)

	func tri(x0: float, y0: float, x1: float, y1: float, x2: float, y2: float, c: int) -> void:
		var pts := [Vector2(x0, y0), Vector2(x1, y1), Vector2(x2, y2)]
		var sg := signf((pts[1] - pts[0]).cross(pts[2] - pts[0]))
		var r := Rect2(pts[0], Vector2.ZERO).expand(pts[1]).expand(pts[2])
		_shape(r, c, 1.0, func(p: Vector2) -> float:
			var d := -99.0
			for i in 3:
				var e: Vector2 = pts[(i + 1) % 3] - pts[i]
				d = maxf(d, -sg * e.cross(p - pts[i]) / e.length())
			return d)

	func sleeve(cx: float, c: int) -> void:
		rect(cx - 4, 0, 8, 10, Art.OUTLINE)
		rect(cx - 3, 1, 6, 8, c)
		rect(cx - 3, 7, 6, 2, Art.mix(c, 0, 0.3))

	func fist(cx: float, y: float, skin: Array) -> void:
		rrect(cx - 5, y, 10, 8, 3, Art.OUTLINE)
		rect(cx + 3, y + 2, 3, 4, Art.OUTLINE)
		rrect(cx - 4, y + 1, 8, 6, 2, skin[0])
		rect(cx + 4, y + 3, 1, 2, skin[0])
		rect(cx - 4, y + 5, 8, 1, skin[1])
		rect(cx - 3, y + 6, 6, 1, skin[1])
		for dx in [-3, -1, 1]: rect(cx + dx, y + 3, 1, 2, skin[1])
		rect(cx - 3, y + 1, 3, 1, Art.mix(skin[0], 0xffffff, 0.35))
