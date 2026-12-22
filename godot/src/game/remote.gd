class_name Remote extends Hero
## Outro jogador da zona: só visual, seguindo a posição que chega do servidor.

var id := 0
var nick := ""
var look: Dictionary
var _to: Vector2
var _f := "idle"
var _a := 0.0
var tag: Txt

func setup(p: Dictionary) -> void:
	id = int(p.id)
	nick = p.name
	look = State.clamp_look(p.get("look"))
	z_index = 90
	position = Vector2(p.x, p.y)
	modulate.a = 0.94
	dress(p.h if p.h in Db.HELMET_ORDER else "guerreiro", look, _gear(p.get("g")))
	tag = Txt.new(nick, 11, Color(0.62, 0.88, 1), 100)
	tag.position.y = -54
	add_child(tag)
	sync(p)

func _gear(g: Variant) -> String:
	return g if g is String and g.length() == 5 else "00000"

func sync(p: Dictionary) -> void:
	_to = Vector2(p.x, p.y)
	facing = -1 if p.f == -1 else 1
	if tex.has("n_" + str(p.fr)): _f = p.fr
	_a = p.arm
	if p.h in Db.HELMET_ORDER and (p.h != helmet or _gear(p.get("g")) != gear):
		dress(p.h, look, _gear(p.get("g")))

func tick(delta: float) -> void:
	var from := position
	if position.distance_to(_to) > 320:
		position = _to
		reset_physics_interpolation()
	else:
		position = position.lerp(_to, minf(1, delta / 90))
	var v := (position - from) / maxf(0.001, delta / 1000)
	set_frame(_f)
	tick_cape(delta, v.x, v.y, not _f in ["jump", "fall"], absf(v.x) > 300)
	settle(delta, _a, 12)
