class_name HeroPreview extends Control
## Herói animado dentro das telas.

var hero := Hero.new()
var zoom := 2.4
var moving := false

func _init(helmet: String, look: Dictionary, gear := "00000", z := 2.4, h := 150.0) -> void:
	zoom = z
	custom_minimum_size = Vector2(110, h)
	mouse_filter = MOUSE_FILTER_IGNORE
	hero.physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	hero.dress(helmet, look, gear)
	hero.scale = Vector2(z, z)
	add_child(hero)

func _process(d: float) -> void:
	hero.position = Vector2(size.x / 2, size.y - 10)
	hero.idle(d * 1000, moving)

func _draw() -> void:
	draw_set_transform(Vector2(size.x / 2, size.y - 9), 0, Vector2(1, 0.25))
	draw_circle(Vector2.ZERO, 17 * zoom, Color(0, 0, 0, 0.35))
