extends Node2D
## Folha com os kits de uma classe (0 a 10; com um terceiro argumento, 11 a 19), em quadros diferentes. Uso: godot --path . res://tools/kits.tscn -- classe saida.png

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	RenderingServer.set_default_clear_color(Color("#6fae7c"))
	var ms := 0
	var far := a.size() > 2
	for t in range(9 if far else 11):
		var look := State.default_look()
		look.merge({"cape": t % 4, "hair": t % 6, "skin": t % 6, "beard": t % 5 if a[0] == "guerreiro" else 0, "tunic": t % 8, "pants": t % 6, "boots": t % 5}, true)
		var gear := Art.TIERS[t + 11 if far else t].repeat(5)
		var t0 := Time.get_ticks_msec()
		Art.hero(a[0], look, gear)
		ms += Time.get_ticks_msec() - t0
		var i := 0
		for f in ["idle", "w1", "r2", "jump"]:
			var h := Hero.new()
			add_child(h)
			h.dress(a[0], look, gear)
			h.set_frame(f)
			h.scale = Vector2(1.5, 1.5)
			h.position = Vector2(70 + (t % 6) * 265 + (i % 2) * 125, (150 if t < 6 else 510) + floorf(i / 2.0) * 160)
			h.front.rotation_degrees = [-25, -60, -40, -90][i]
			i += 1
	print("ms por conjunto ", ms / 11)
	for i in 3: await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(a[1])
	get_tree().quit()
