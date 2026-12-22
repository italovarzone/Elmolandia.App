class_name Txt extends Node2D
## Texto no mundo (nomes, números de dano, balões), centralizado no ponto.

static var FONT: Font = _font()

var text := "": set = _t
var size := 12
var color := Color.WHITE
var outline := 4
var outline_color := Color(0.16, 0.09, 0.05)
var bg := Color(0, 0, 0, 0)
var wrap := -1.0
var anchor := 1.0 ## 1 = o ponto é a base do texto; 0.5 = o meio

static func _font() -> Font:
	var f := FontVariation.new()
	f.base_font = load("res://fonts/titulo.woff2")
	f.fallbacks = [ThemeDB.fallback_font]
	return f

func _init(t := "", s := 12, c := Color.WHITE, z := 0) -> void:
	text = t
	size = s
	color = c
	z_index = z

func _t(v: String) -> void:
	if v != text:
		text = v
		queue_redraw()

func measure() -> Vector2:
	return FONT.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, wrap, size)

func _draw() -> void:
	if text == "":
		return
	var m := measure()
	var w := maxf(m.x, wrap if wrap > 0 and m.y > size * 2 else 0)
	var top := -m.y * anchor
	if bg.a > 0:
		var sb := StyleBoxFlat.new()
		sb.bg_color = bg
		sb.set_corner_radius_all(6)
		sb.anti_aliasing_size = 0.6
		draw_style_box(sb, Rect2(-w / 2 - 8, top - 3, w + 16, m.y + 6))
	var at := Vector2(-w / 2, top + FONT.get_ascent(size))
	if outline > 0:
		draw_multiline_string_outline(FONT, at, text, HORIZONTAL_ALIGNMENT_CENTER, w, size, -1, outline, outline_color)
	draw_multiline_string(FONT, at, text, HORIZONTAL_ALIGNMENT_CENTER, w, size, -1, color)
