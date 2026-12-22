class_name Backdrop extends Control
## Fundo das telas iniciais: a paisagem passando devagar.

var th := "campos"
var _x := 0.0

func _init(theme_ := "campos") -> void:
	th = theme_
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE

func _process(d: float) -> void:
	_x += d * 40
	queue_redraw()

func _draw() -> void:
	draw_texture_rect(Art.tex("ceu_" + th), Rect2(Vector2.ZERO, size), false)
	var g := size.y - 66
	for l in [["nuvens_", 0.12, 20.0, false], ["longe_", 0.15, g, true], ["meio_", 0.4, g, true], ["perto_", 0.8, g + 4, true]]:
		if not Art.has(l[0] + th): continue
		var tx := Art.tex(l[0] + th)
		var s := tx.get_size() * 0.6
		var x := -fposmod(_x * l[1], s.x)
		while x < size.x:
			draw_texture_rect(tx, Rect2(x, l[2] - (s.y if l[3] else 0.0), s.x + 0.5, s.y), false)
			x += s.x
	for l in [["chao_borda_", g], ["chao_", g + 32]]:
		var tx := Art.tex(l[0] + th)
		var s := tx.get_size() * 0.5
		var x := -fposmod(_x, s.x)
		while x < size.x:
			draw_texture_rect(tx, Rect2(x, l[1], s.x + 0.5, s.y), false)
			x += s.x
