class_name Img extends Node2D
## Imagem em unidades do jogo (a textura tem o dobro de pixels), com ponto de origem e espelho.

var texture: Texture2D: set = _set_tex
var origin := Vector2(0.5, 0.5)
var flip := false: set = _set_flip

func _init(t: Variant = null, o := Vector2(0.5, 0.5), z := 0) -> void:
	origin = o
	z_index = z
	if t is String: texture = Art.tex(t)
	elif t: texture = t

func _set_tex(t: Texture2D) -> void:
	if t != texture:
		texture = t
		queue_redraw()

func _set_flip(f: bool) -> void:
	if f != flip:
		flip = f
		queue_redraw()

var size: Vector2:
	get: return texture.get_size() * 0.5 if texture else Vector2.ZERO

func _draw() -> void:
	if texture:
		var s := size
		var r := Rect2(-s * origin, s)
		if flip:
			draw_set_transform(Vector2.ZERO, 0, Vector2(-1, 1))
			r.position.x = -s.x * (1.0 - origin.x)
		draw_texture_rect(texture, r, false)
