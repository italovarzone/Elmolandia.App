class_name TitleScreen extends Control
## Abertura: entrar ou criar a conta. O jogo é sempre online.

signal entered
signal options

var _err: Label
var _new := false
var _user := ""
var _pass := ""
var _busy := false
var _msg := "" ## por que voltou para cá
var _form: Control
var _status: Label

func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)

func _init(msg := "") -> void:
	_msg = msg

func _ready() -> void:
	# quem nunca entrou neste aparelho começa criando a conta
	_new = Settings.user == ""
	_user = Settings.user
	add_child(Backdrop.new())
	_render(_msg)

func _render(err := "") -> void:
	if is_instance_valid(_form): _form.queue_free()
	var logo := Ui.stroke(Ui.label(t("Elmolândia"), 62, Color("#ffe08a"), false, true), 18)
	var sub := Ui.stroke(Ui.label(t("Cada capacete, um herói diferente."), 18), 6)
	var heroes := []
	for h in Db.HELMET_ORDER:
		var look := State.default_look()
		look.cape = 1 + Db.HELMET_ORDER.find(h)
		look.hair = Db.HELMET_ORDER.find(h)
		heroes.append(HeroPreview.new(h, look, "33333", 2.3, 170))
		heroes[-1].moving = true
	var left := Ui.col([logo, sub, Ui.gap(0, 40), Ui.row(heroes, 6)], 2, false)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	var us := Ui.field(t("Usuário"), _user, 20)
	var pw := Ui.field(t("Senha"), _pass, 72, true)
	var p2 := Ui.field(t("Confirmar senha"), "", 72, true)
	p2.visible = _new
	var eye := Ui.btn("", "madeira")
	eye.icon = Art.icon("olho")
	eye.expand_icon = true
	eye.add_theme_constant_override("icon_max_width", 26)
	eye.custom_minimum_size = Vector2(52, 46)
	eye.tooltip_text = t("Mostrar senha")
	eye.pressed.connect(func():
		pw.secret = not pw.secret
		p2.secret = pw.secret
		eye.icon = Art.icon("olho" if pw.secret else "olho_fechado"))
	# as regras ficam à vista e ganham um ✓ quando estão certas
	var r1 := Ui.label("", 13, Ui.MUTED)
	var r2 := Ui.label("", 13, Ui.MUTED)
	var rules := func(_x = ""):
		_user = us.text
		_pass = pw.text
		for x in [[r1, _good_user(us.text), t("3 a 20 letras, números ou _")], [r2, pw.text.length() >= 6, t("6 caracteres ou mais")]]:
			x[0].text = ("✓ " if x[1] else "• ") + x[2]
			x[0].add_theme_color_override("font_color", Ui.OK if x[1] else Ui.MUTED)
	us.text_changed.connect(rules)
	pw.text_changed.connect(rules)
	rules.call()
	r1.visible = _new
	r2.visible = _new
	_status = Ui.label("", 14, Ui.MUTED)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var go := func(_x = ""):
		if _busy: return
		Settings.user = us.text.strip_edges()
		if Settings.user == "" or pw.text == "":
			_fail(t("Preencha usuário e senha."))
			return
		if _new and not _good_user(Settings.user):
			_fail(t("Usuário: {rule}.", {"rule": t("3 a 20 letras, números ou _")}))
			return
		if _new and pw.text.length() < 6:
			_fail(t("Senha: {rule}.", {"rule": t("6 caracteres ou mais")}))
			return
		if _new and pw.text != p2.text:
			_fail(t("As senhas não conferem."))
			return
		_busy = true
		_fail(t("Entrando..."), Ui.MUTED)
		var r := await Api.sign(_new, Settings.user, pw.text)
		_busy = false
		if not is_inside_tree(): return
		if not r.ok:
			_fail(r.error)
			return
		Settings.token = Api.token
		Settings.save()
		entered.emit()
	pw.text_submitted.connect(func(s): if not _new: go.call(s))
	p2.text_submitted.connect(go)
	var k := [Ui.row([Ui.grow(Ui.btn(t("Entrar"), "ouro" if not _new else "madeira", _mode.bind(false), 15)), Ui.grow(Ui.btn(t("Criar conta"), "ouro" if _new else "madeira", _mode.bind(true), 15))]),
		_status, us, r1, Ui.row([pw, eye], 6), r2, p2, Ui.btn(t("Criar conta") if _new else t("Entrar"), "verde", go, 20), Ui.btn(t("Opções"), "link", options.emit, 14)]
	_err = Ui.hint(err, 15, Ui.DANGER)
	k.append(_err)
	var box := Ui.card(Ui.col(k, 5 if _new else 7), Ui.BORDER, Color(Ui.WOOD, 0.94), 18)
	box.custom_minimum_size.x = 420
	box.size_flags_horizontal = SIZE_SHRINK_CENTER
	box.size_flags_vertical = SIZE_SHRINK_CENTER
	left.size_flags_horizontal = SIZE_EXPAND | SIZE_SHRINK_CENTER
	var r := Ui.row([left, box, Ui.gap(20)], 20)
	r.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 20)
	_form = r
	add_child(r)
	_check()

func _good_user(s: String) -> bool:
	return RegEx.create_from_string("^[a-zA-Z0-9_]{3,20}$").search(s.strip_edges()) != null

func _mode(n: bool) -> void:
	_new = n
	_render()

func _fail(s: String, c := Ui.DANGER) -> void:
	_err.text = s
	_err.add_theme_color_override("font_color", c)

func _check() -> void:
	var l := _status
	l.text = t("verificando quem está online")
	var h := await Api.health()
	if not is_instance_valid(l): return
	l.text = t("servidor indisponível no momento") if not h.ok else t("servidor online") if h.online == 0 else "%d %s" % [h.online, t("jogador online agora") if h.online == 1 else t("jogadores online agora")]
	l.add_theme_color_override("font_color", Ui.OK if h.ok else Ui.DANGER)
