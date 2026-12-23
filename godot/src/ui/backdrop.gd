class_name Backdrop extends Control
## Fundo das telas iniciais e do carregamento: a paisagem de uma região passando.

var th := "campos"
var gap := 66.0 ## altura do chão, da borda de baixo
var speed := 40.0 ## 0: só as nuvens andam
var _x := 0.0
var _sky := 0.0
var _old := "" ## região que está saindo
var _fade := 1.0

func _init(theme_ := "campos", gap_ := 66.0, speed_ := 40.0) -> void:
	th = theme_
	gap = gap_
	speed = speed_
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

## Troca de região: a nova aparece por cima da antiga.
func to(theme_: String) -> void:
	if theme_ == th: return
	_old = th
	th = theme_
	_fade = 0.0

func ground() -> float:
	return size.y - gap

func _process(d: float) -> void:
	_x += d * speed
	_sky += d * 6
	if _fade < 1:
		_fade = minf(1, _fade + d * 2.2)
		if _fade >= 1: _old = ""
	queue_redraw()

func _draw() -> void:
	if _old != "": _paint(_old, 1)
	_paint(th, _fade)

func _paint(t: String, a: float) -> void:
	var m := Color(1, 1, 1, a)
	draw_texture_rect(Art.tex("ceu_" + t), Rect2(Vector2.ZERO, size), false, m)
	var g := ground()
	var sun: Variant = Db.art.themes[t].get("sun")
	if sun is Dictionary:
		var s := Art.size("sol_" + t)
		draw_texture_rect(Art.tex("sol_" + t), Rect2(Vector2(size.x * sun.x, size.y * sun.y + 30) - s / 2, s), false, m)
	for l in [["nuvens_", 0.0, 10.0, false], ["teto_", 0.1, 0.0, false], ["longe_", 0.15, g + 14, true], ["meio_", 0.4, g + 14, true], ["perto_", 0.8, g + 18, true]]:
		if not Art.has(l[0] + t): continue
		var tx := Art.tex(l[0] + t)
		var s := tx.get_size() * 0.55
		var x := -fposmod(_x * l[1] + (_sky if l[0] == "nuvens_" else 0.0), s.x)
		while x < size.x:
			draw_texture_rect(tx, Rect2(x, l[2] - (s.y if l[3] else 0.0), s.x + 0.5, s.y), false, m)
			x += s.x
	var y := g
	for i in ceili(gap / 32) + 1:
		_tiles(("chao_" if i == 0 else "chao_fundo_") + t, y, m)
		y += 32

func _tiles(key: String, y: float, m: Color) -> void:
	if not Art.has(key): return
	var tx := Art.tex(key)
	var s := tx.get_size() * 0.5
	var x := -fposmod(_x, s.x)
	while x < size.x:
		draw_texture_rect(tx, Rect2(x, y, s.x + 0.5, s.y), false, m)
		x += s.x
