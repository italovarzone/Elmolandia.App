class_name Ambient extends Node2D
## Clima da zona, preso à tela: pólen, folhas, vaga-lumes, poeira, areia, neve ou brasas.

const DEF := {
	# textura, quantidade, vida, vx, vy, escala, aditivo, de onde nasce
	"polen": ["p_polen", 24, 6.0, [6, 20], [-8, 4], [0.8, 1.4], true, "tela"],
	"folhas": ["p_folha", 20, 9.0, [-30, 10], [30, 62], [0.9, 1.2], false, "topo"],
	"vagalumes": ["p_vagalume", 20, 4.0, [-12, 12], [-12, 6], [0.6, 1.0], true, "tela"],
	"poeira": ["p_poeira", 34, 7.0, [-6, 6], [2, 10], [0.5, 1.2], true, "tela"],
	"areia": ["p_areia", 60, 4.5, [260, 420], [-10, 10], [1, 1], false, "lado"],
	"neve": ["p_neve", 170, 10.0, [5, 30], [45, 85], [0.5, 1.3], false, "topo"],
	"bolhas": ["p_bolha", 50, 9.0, [-12, 12], [-70, -35], [0.4, 1.4], false, "base"],
	"confeitos": ["p_confeito", 30, 9.0, [-14, 14], [34, 60], [0.9, 1.1], false, "topo"],
	"faiscas": ["p_faisca", 16, 2.6, [-16, 16], [-50, -16], [0.5, 1.0], true, "tela"],
	"estrelas": ["p_estrela", 24, 4.2, [-4, 4], [-4, 6], [0.4, 1.1], true, "tela"],
	"brasas": ["p_brasa", 56, 5.0, [-20, 20], [-100, -45], [0.5, 1.0], true, "base"],
}

func _init(kind: String, view: Vector2) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var d: Array = DEF[kind]
	var p := CPUParticles2D.new()
	p.texture = Art.tex(d[0])
	p.amount = maxi(1, roundi(d[1] * Settings.ambient))
	p.lifetime = d[2]
	p.preprocess = d[2]
	p.randomness = 1.0
	p.gravity = Vector2.ZERO
	p.spread = 0
	var v := Vector2((d[3][0] + d[3][1]) / 2.0, (d[4][0] + d[4][1]) / 2.0)
	p.direction = v if v.length() > 1 else Vector2.UP
	p.initial_velocity_min = v.length() * 0.7
	p.initial_velocity_max = v.length() * 1.3 + 4
	p.spread = 60 if d[7] == "tela" else 18
	p.scale_amount_min = d[5][0] * 0.5
	p.scale_amount_max = d[5][1] * 0.5
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	match d[7]:
		"tela":
			p.position = view / 2 - Vector2(0, 40)
			p.emission_rect_extents = view / 2
		"topo":
			p.position = Vector2(view.x / 2, -12)
			p.emission_rect_extents = Vector2(view.x / 2 + 80, 2)
		"base":
			p.position = Vector2(view.x / 2, view.y + 10)
			p.emission_rect_extents = Vector2(view.x / 2, 2)
		"lado":
			p.position = Vector2(-10, view.y * 0.6)
			p.emission_rect_extents = Vector2(2, view.y * 0.35)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0, 0.25, 0.75, 1])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0)])
	p.color_ramp = g
	if kind == "folhas" or kind == "confeitos":
		p.angular_velocity_min = -60
		p.angular_velocity_max = 60
	if d[6]: p.material = Art.add_mat
	add_child(p)
