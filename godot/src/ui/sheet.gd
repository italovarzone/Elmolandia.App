class_name Sheet
## Peças de art/controles.png (feitas por tools/controles.py): [recorte, centro, raio], em pixels da folha.

const BUTTON := [Rect2(0, 0, 256, 256), Vector2(128, 124), 112.0]
const BASE := [Rect2(256, 0, 256, 256), Vector2(128, 128), 126.0]
const KNOB := [Rect2(0, 256, 128, 128), Vector2(64, 62), 54.0]
const DISC := [Rect2(128, 256, 128, 128), Vector2(64, 64), 62.0]
const UP := [Rect2(256, 256, 128, 128), Vector2(64, 64), 60.0]
const SIDE := [Rect2(384, 256, 128, 128), Vector2(64, 64), 60.0]
const LOCK := [Rect2(0, 384, 64, 64), Vector2(32, 32), 30.0]
const HALO := [Rect2(128, 384, 128, 128), Vector2(64, 64), 60.0]
const FULL := Rect2(76, 396, 8, 8)

static var tex: Texture2D = load("res://art/controles.png")

static func put(c: CanvasItem, p: Array, at: Vector2, r: float, tint := Color.WHITE) -> void:
	var k: float = r / p[2]
	c.draw_texture_rect_region(tex, Rect2(at - p[1] * k, p[0].size * k), p[0], tint)

static func rect(c: CanvasItem, r: Rect2, tint: Color) -> void:
	c.draw_texture_rect_region(tex, r, FULL, tint)

## Linha reta de espessura w.
static func line(c: CanvasItem, a: Vector2, b: Vector2, w: float, tint: Color) -> void:
	c.draw_set_transform(a, (b - a).angle())
	rect(c, Rect2(0, -w / 2, a.distance_to(b), w), tint)
	c.draw_set_transform(Vector2.ZERO)

## Barra de pontas redondas.
static func pill(c: CanvasItem, r: Rect2, tint: Color) -> void:
	var h := minf(r.size.y, r.size.x) / 2
	var d: Rect2 = DISC[0]
	var cut := Rect2(d.position + Vector2(2, 2), Vector2(62, 124))
	c.draw_texture_rect_region(tex, Rect2(r.position, Vector2(h, r.size.y)), cut, tint)
	if r.size.x > h * 2: rect(c, Rect2(r.position.x + h, r.position.y, r.size.x - h * 2, r.size.y), tint)
	cut.position.x += 62
	c.draw_texture_rect_region(tex, Rect2(r.end.x - h, r.position.y, h, r.size.y), cut, tint)
