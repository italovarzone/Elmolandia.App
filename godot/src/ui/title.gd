class_name TitleScreen extends Control
## Abertura: jogar offline ou entrar com a conta do servidor.

signal entered
signal options

var _err: Label
var _online := false
var _new := false
var _busy := false
var _form: Control
var _status: Label

func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)

func _ready() -> void:
	add_child(Backdrop.new())
	_online = Settings.server != ""
	_render()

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
	var k := []
	if not _online:
		var off := Ui.btn(t("Jogar"), "verde", _offline, 26)
		off.custom_minimum_size.y = 72
		k = [off, Ui.hint(t("Offline: seus heróis ficam salvos neste aparelho.")), Ui.gap(0, 8), Ui.btn(t("Jogar online"), "azul", func():
			_online = true
			_render(), 18), Ui.btn(t("Opções"), "madeira", options.emit)]
	else:
		var sv := Ui.field(t("meusite.com ou 192.168.0.10:3001"), Settings.server)
		sv.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_URL
		var us := Ui.field(t("Usuário"), Settings.user, 20)
		var pw := Ui.field(t("Senha"), "", 72, true)
		var p2 := Ui.field(t("Confirmar senha"), "", 72, true)
		p2.visible = _new
		_status = Ui.label("", 13, Ui.MUTED)
		var go := func(_x = ""):
			if _busy: return
			Settings.server = sv.text.strip_edges()
			Settings.user = us.text.strip_edges()
			Settings.save()
			if Settings.server == "":
				_fail(t("Informe o endereço do servidor (ou jogue offline)."))
				return
			if _new and pw.text != p2.text:
				_fail(t("As senhas não conferem."))
				return
			_busy = true
			_fail(t("Entrando..."), Ui.MUTED)
			var r := await Api.sign(_new, us.text.strip_edges(), pw.text)
			_busy = false
			if not is_inside_tree(): return
			if not r.ok:
				_fail(r.error)
				return
			Settings.token = Api.token
			Settings.save()
			entered.emit()
		sv.text_submitted.connect(func(_s):
			Settings.server = sv.text.strip_edges()
			_check())
		pw.text_submitted.connect(func(s): if not _new: go.call(s))
		p2.text_submitted.connect(go)
		k = [Ui.row([Ui.grow(Ui.btn(t("Entrar"), "ouro" if not _new else "madeira", _mode.bind(false), 15)), Ui.grow(Ui.btn(t("Criar conta"), "ouro" if _new else "madeira", _mode.bind(true), 15))]),
			Ui.label(t("Servidor"), 13, Ui.MUTED), sv, _status, us, pw, p2, Ui.btn(t("Criar conta") if _new else t("Entrar"), "verde", go, 20),
			Ui.btn(t("Jogar offline (salva no aparelho)"), "link", _offline, 14)]
	_err = Ui.hint(err, 15, Ui.DANGER)
	k.append(_err)
	var box := Ui.card(Ui.col(k, 7), Ui.BORDER, Color(Ui.WOOD, 0.94), 18)
	box.custom_minimum_size.x = 400
	box.size_flags_horizontal = SIZE_SHRINK_CENTER
	box.size_flags_vertical = SIZE_SHRINK_CENTER
	left.size_flags_horizontal = SIZE_EXPAND | SIZE_SHRINK_CENTER
	var r := Ui.row([left, box, Ui.gap(20)], 20)
	r.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 20)
	_form = r
	add_child(r)
	if _online: _check()

func _mode(n: bool) -> void:
	_new = n
	_render()

func _offline() -> void:
	Api.play_offline()
	entered.emit()

func _fail(s: String, c := Ui.DANGER) -> void:
	_err.text = s
	_err.add_theme_color_override("font_color", c)

func _check() -> void:
	if Settings.server == "":
		_status.text = t("informe o endereço do servidor para jogar online")
		return
	var l := _status
	l.text = t("verificando quem está online")
	var h := await Api.health()
	if not is_instance_valid(l): return
	l.text = t("servidor indisponível no momento") if not h.ok else "%d %s" % [h.online, t("jogador online agora") if h.online == 1 else t("jogadores online agora")]
	l.add_theme_color_override("font_color", Ui.OK if h.ok else Ui.DANGER)
