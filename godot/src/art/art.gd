extends Node
## Texturas: o atlas exportado da versão web (dobro da resolução) e o herói, montado aqui
## a partir da aparência e do equipamento. Tamanhos sempre em unidades do jogo (metade dos pixels).

const S := 0.5
## Uma letra por kit na chave do equipamento: 0 é sem peça, j é o kit 19.
const TIERS := "0123456789abcdefghij"
const OUTLINE := 0x1b1b2a
const HIP_Y := 34
const BONE := 6.0
const FOOT_H := 2.0
const HERO_H := 48
const HERO_W := 32
## Tela do corpo inteiro, em pixels da imagem: os pés ficam no meio da borda de baixo.
const BODY_W := 112
const BODY_H := 124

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
var _pieces: Dictionary ## peças dos kits (data/kits.json): [x, y, largura, altura, deslocamento x, y]
var _kits: Image
var _leg_px := {} ## pontos das peças das pernas já usadas

func _ready() -> void:
	A = Db.art.hero
	var f: Dictionary = Db.read_json("res://data/folhas.json")
	mobs = f.mobs
	_acts = f.acts
	var faces: Texture2D = load("res://art/mob/retratos.webp")
	for id in mobs: _tex[id + "_0"] = _cut(faces, mobs[id].face)
	for n in f.ondas: _tex["onda_" + n] = _cut(faces, f.ondas[n])
	var k: Dictionary = Db.read_json("res://data/kits.json")
	_pieces = k.pecas
	_kits = (load("res://art/kits.webp") as Texture2D).get_image()
	if _kits.is_compressed(): _kits.decompress()
	_kits.convert(Image.FORMAT_RGBA8)
	var icons: Texture2D = load("res://art/kits_icones.webp")
	for id in k.icones: _tex["item_" + id] = _cut(icons, k.icones[id])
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
	var t := maxi(0, TIERS.find(gear.substr(0, 1)))
	if t == 0: return 0.0
	if helmet == "guerreiro": return t * 2.0
	if helmet == "mago": return roundf(t * 1.5) + roundf(t * 0.3)
	return 0.0

func _palette(look: Dictionary) -> Dictionary:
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
	return p

## Pinta uma peça com a origem dela (pés, ombro, quadril...) em x, y.
func _piece(img: Image, key: String, x: int, y: int) -> void:
	var p: Array = _pieces[key]
	img.blend_rect(_kits, Rect2i(p[0], p[1], p[2], p[3]), Vector2i(x + int(p[4]), y + int(p[5])))

## Pontos cheios de uma peça da perna, por linha, para girar depressa.
func _piece_px(key: String) -> PackedInt32Array:
	if not _leg_px.has(key):
		var p: Array = _pieces[key]
		_leg_px[key] = _kits.get_region(Rect2i(p[0], p[1], p[2], p[3])).get_data().to_int32_array()
	return _leg_px[key]

## Peça da perna girada em torno da origem (graus, no sentido do relógio), sem borrar.
func _piece_turned(out: PackedInt32Array, px: PackedInt32Array, p: Array, at: Vector2, deg: float) -> void:
	var t := Transform2D(deg_to_rad(deg), at)
	var pw := int(p[2])
	var ph := int(p[3])
	var box := t * Rect2(p[4], p[5], pw, ph)
	var inv := t.affine_inverse()
	var x0 := maxi(0, floori(box.position.x))
	var x1 := mini(BODY_W, ceili(box.end.x))
	var du := inv.x.x
	var dv := inv.x.y
	for y in range(maxi(0, floori(box.position.y)), mini(BODY_H, ceili(box.end.y))):
		var q := inv * Vector2(x0 + 0.5, y + 0.5)
		var u := q.x - float(p[4])
		var v := q.y - float(p[5])
		var o := y * BODY_W
		for x in range(x0, x1):
			if u >= 0.0 and v >= 0.0 and u < pw and v < ph:
				var c := px[int(v) * pw + int(u)]
				if c < 0: out[o + x] = c # opaco: o alfa cheio deixa o número negativo
			u += du
			v += dv

## As peças de cada parte do boneco: a do kit vestido ou a da aparência.
func _worn(helmet: String, look: Dictionary, gear: String) -> Dictionary:
	var t := []
	for c in gear: t.append(maxi(0, TIERS.find(c)))
	var kit := func(part: String, tier: int) -> String: return "%s_%s_%d" % [part, helmet, tier]
	return {
		"arma": kit.call("arma", t[0]),
		"elmo": kit.call("elmo", t[1]) if t[1] else "",
		"peito": kit.call("peito", t[2]) if t[2] else "",
		"manga": kit.call("manga", t[2]) if t[2] else "%s_roupa_%d" % ["longa" if helmet == "arqueiro" else "manga", look.tunic],
		"tras": kit.call("tras", t[2]) if t[2] else "tras_roupa_%d" % look.tunic,
		"coxa": ["coxa", "_%s_%d" % [helmet, t[3]] if t[3] else "_calca_%d" % look.pants],
		"canela": ["canela", "_%s_%d" % [helmet, t[4]] if t[4] else "_pele_%d" % look.skin if t[3] else "_calca_%d" % look.pants],
		"pe": ["pe", "_%s_%d" % [helmet, t[4]] if t[4] else "_bota_%d" % look.boots],
	}

## Conjunto de texturas do herói vestido: {idle, n_<quadro>, cape0..2, arm, back}. Gerado uma vez por combinação.
func hero(helmet: String, look: Dictionary, gear := "00000", motion := true) -> Dictionary:
	if gear.length() != 5:
		gear = "00000"
	var key := "%s_%s_%s" % [helmet, look_key(look), gear]
	var set_: Dictionary = _hero.get(key, {})
	if set_ and (set_.motion or not motion):
		return set_
	var worn := _worn(helmet, look, gear)
	var pal := _palette(look)
	var front := [[] if worn.peito else A.OUTFIT_LAYERS[look.outfit], A.EYE_LAYERS[look.eyes], A.BROW_LAYERS[look.brows], A.BEARD_LAYERS[look.beard], A.GLASSES_LAYERS[look.glasses], A.HAIR_LAYERS[look.hair] if worn.elmo else []]
	var hi := [A.FACE_DETAIL]
	if not worn.elmo: hi.append(A.EAR_DETAIL)
	# a túnica do mago tem cintura fina: o tronco reto de baixo não aparece
	var robe: bool = helmet == "mago" and worn.peito != ""
	if not robe: hi.append(A.OUTFIT_DETAIL)
	if not worn.elmo: hi.append(A.HAIR_HI[look.hair])
	if look.eyes == 0 and look.glasses == 0: hi.append(A.EYE_SPARKLE)
	var body: Array = [A.HEAD if robe else A.HEAD + A.TORSO] + front
	# cabeça e tronco são os mesmos em todos os quadros, menos no que pisca
	var top := _upper(body, hi, pal)
	var jobs := [] # [nome, quadro, tronco]
	if not set_:
		jobs.append(["idle", "idle", _upper([A.CAPE_LAYER] + body, hi, pal) if look.cape else top])
		jobs.append(["n_idle", "idle", top])
	if motion:
		for f in A.HERO_POSES:
			if f != "idle":
				jobs.append(["n_" + f, f, _upper(body, hi + [A.BLINK_DETAIL], pal) if f == "blink" and look.glasses == 0 else top])
	var out := []
	out.resize(jobs.size())
	for p in [worn.canela, worn.pe, worn.coxa]: # antes dos trabalhos em paralelo, que só leem
		for fill in ["", "_"]: _piece_px(p[0] + fill + p[1])
	var work := func(i: int) -> void: out[i] = _body(jobs[i][2], worn, A.HERO_POSES[jobs[i][1]])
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
		set_.arm = _arm([worn.arma, worn.manga], "punho_%d" % look.skin, 16 if helmet == "arqueiro" else 12)
		set_.back = _arm([worn.tras], "punho_tras_%d" % look.skin, 12)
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

func _upper(layers: Array, hi: Array, pal: Dictionary) -> Image:
	var px := _epx(_low(layers, pal, 16, 24), 16, 24)
	_stamp_hi(px, hi, pal)
	return _finish(px, HERO_W, HERO_H, false)

## Um quadro do corpo: a perna de trás na sombra, a da frente, o tronco, o peitoral e o elmo.
func _body(top: Image, worn: Dictionary, pose: Dictionary) -> Image:
	var px := PackedInt32Array()
	px.resize(BODY_W * BODY_H)
	var drop := int(pose.drop)
	for leg in [[-4, pose.far], [4, pose.near]]:
		var bend: float = leg[1].k - leg[1].a
		var a := deg_to_rad(leg[1].a)
		var hip := Vector2(BODY_W / 2.0 + leg[0], BODY_H + (HIP_Y + drop - 1 - HERO_H) * 2)
		var knee := hip + Vector2(sin(a), cos(a)) * BONE * 2
		var ank := knee + Vector2(sin(deg_to_rad(-bend)), cos(deg_to_rad(-bend))) * BONE * 2
		# primeiro todos os contornos, depois os miolos: não fica risco nas juntas
		for fill in ["", "_"]:
			for p in [[worn.canela, knee, bend], [worn.pe, ank, maxf(-12, bend * 0.55)], [worn.coxa, hip, -leg[1].a]]:
				var key: String = p[0][0] + fill + p[0][1]
				_piece_turned(px, _leg_px[key], _pieces[key], (p[1] + Vector2(0.5, 0.5)).floor(), p[2])
		if leg[0] < 0: # a de trás fica na sombra
			for i in range(BODY_W * (BODY_H - 60), px.size()):
				var c := px[i]
				if c: px[i] = (((c & 255) * 184) >> 8) | ((((c >> 8) & 255) * 184) & 0xff00) | (((((c >> 16) & 255) * 184) & 0xff00) << 8) | -16777216
	var img := Image.create_from_data(BODY_W, BODY_H, false, Image.FORMAT_RGBA8, px.to_byte_array())
	img.blend_rect(top, Rect2i(0, 0, top.get_width(), top.get_height()), Vector2i((BODY_W - top.get_width()) / 2, BODY_H - top.get_height() + drop * 2))
	for k in [worn.peito, worn.elmo]: if k: _piece(img, k, BODY_W / 2, BODY_H + drop * 2)
	img.fix_alpha_edges()
	return img

## Um braço apontado para baixo, com o ombro no meio da borda de cima; `hand` é a altura da mão.
func _arm(keys: Array, fist: String, hand: int) -> Texture2D:
	var half := 2
	var tall := (hand + 6) * 2
	for k in keys:
		var p: Array = _pieces[k]
		half = maxi(half, maxi(-int(p[4]), int(p[4] + p[2])))
		tall = maxi(tall, int(p[5] + p[3]))
	var img := Image.create_empty(half * 2, tall, false, Image.FORMAT_RGBA8)
	for k in keys: _piece(img, k, half, 0)
	_piece(img, fist, half, hand * 2)
	img.fix_alpha_edges()
	return ImageTexture.create_from_image(img)

## Luz na borda de cima, sombra embaixo e contornos internos na cor da parte; depois amplia mais uma vez.
func _finish(px: PackedInt32Array, w: int, h: int, bleed := true) -> Image:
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
	if bleed: img.fix_alpha_edges()
	return img
