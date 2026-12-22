class_name Tile extends Node2D
## Textura repetida numa área, desenhada num retângulo só.
var tex: Texture2D
var area: Vector2

func _init(key: String, x: float, y: float, w: float, h: float, z := 0) -> void:
	tex = Art.tex(key)
	position = Vector2(x, y)
	area = Vector2(w, h)
	z_index = z
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0, Vector2(0.5, 0.5))
	draw_texture_rect(tex, Rect2(Vector2.ZERO, area * 2), true)
