extends Node
## Entrada do app: telas iniciais (login, personagens, criação) e a partida.

var _ui := CanvasLayer.new()
var _ask := CanvasLayer.new()
var _screen: Control
var _game: Game
var _load: LoadingScreen ## carregamento aberto
var _load_layer := CanvasLayer.new()
var _back := Callable()
var _shift := 0.0

func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)

func _ready() -> void:
	get_tree().auto_accept_quit = false
	_ui.layer = 5
	_ask.layer = 40
	_load_layer.layer = 35
	add_child(_ui)
	add_child(_load_layer)
	add_child(_ask)
	Ui.layer = _ask
	Api.unauthorized.connect(_expired)
	Api.replaced.connect(_replaced)
	if Settings.token != "":
		Api.token = Settings.token
		Api.username = Settings.user
		_select()
	else: _title()

func _put(c: Control, back := Callable()) -> void:
	if is_instance_valid(_screen): _screen.queue_free()
	c.theme = Ui.theme()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen = c
	_back = back
	_ui.add_child(c)

func _title(msg := "") -> void:
	Sfx.music("campos")
	var s := TitleScreen.new(msg)
	s.entered.connect(_select)
	s.options.connect(_options)
	_put(s, func(): if await Ui.ask(t("Sair do jogo?"), t("Sair")): get_tree().quit())

func _options() -> void:
	var o := OptionsPanel.new(false)
	o.language.connect(func():
		o.close_it()
		_title())
	_screen.add_child(o)

func _select(msg := "", bad := false) -> void:
	var s := SelectScreen.new(msg, bad)
	var out := func():
		await Api.logout()
		Settings.token = ""
		Settings.save()
		_title()
	s.create.connect(_create)
	s.leave.connect(out)
	s.play.connect(_play)
	_put(s, func(): if await Ui.ask(t("Sair do jogo?"), t("Sair")): get_tree().quit())

func _create() -> void:
	var s := CreateScreen.new()
	s.back.connect(_select)
	# herói novo entra direto no jogo
	s.created.connect(func(c): _play(c, c.helmet))
	_put(s, s.go_back)

func _play(c: Dictionary, helmet: String) -> void:
	_back = Callable()
	_load = LoadingScreen.new(c, helmet)
	_load.theme = Ui.theme()
	_load_layer.add_child(_load)
	var began := Time.get_ticks_msec()
	var r := await State.load_character(str(c.id), helmet)
	if not r.ok:
		_unload()
		# sessão vencida já voltou para o login
		if Api.token != "": _select(r.error, true)
		return
	Settings.last_char = str(c.id)
	Settings.save()
	if is_instance_valid(_screen): _screen.queue_free()
	# a cena aparece por inteiro antes de o jogo montar o mundo
	var left := 1100 - (Time.get_ticks_msec() - began)
	if left > 0: await get_tree().create_timer(left / 1000.0).timeout
	_open()

func _open() -> void:
	_game = Game.new()
	_game.arrived.connect(_arrived, CONNECT_ONE_SHOT)
	add_child(_game)
	_game.exited.connect(func():
		_unload()
		_game.queue_free()
		_game = null
		_select() if Api.token != "" else _title())

func _arrived() -> void:
	if not is_instance_valid(_load): return
	await _load.finish()
	_load = null

func _unload() -> void:
	if is_instance_valid(_load): _load.queue_free()
	_load = null

func _expired() -> void:
	Settings.token = ""
	Settings.save()
	if _game == null: _title()
	else: _game._block(t("Sua sessão terminou. Entre de novo para continuar."), true)

func _replaced() -> void:
	Settings.token = ""
	Settings.save()
	Net.stop()
	var why := t("Sua conta entrou em outro aparelho.") + "\n" + t("Só dá para jogar em um aparelho por vez. Seu progresso está salvo: continue por lá ou entre de novo aqui.")
	if _game == null:
		_unload()
		_title(why)
	else: _game._block(why, true)

func _notification(w: int) -> void:
	if w == NOTIFICATION_WM_GO_BACK_REQUEST: _go_back()
	elif w == NOTIFICATION_WM_CLOSE_REQUEST:
		if _game: await State.flush()
		get_tree().quit()

func _go_back() -> void:
	if _ask.get_child_count():
		_ask.get_child(_ask.get_child_count() - 1)._end(false)
	elif _load: return
	elif _game: _game.back()
	elif _back.is_valid(): _back.call()

## Com o teclado aberto, sobe a tela para o campo não ficar escondido.
func _process(d: float) -> void:
	var k := 0.0
	if OS.has_feature("mobile"):
		var h := DisplayServer.virtual_keyboard_get_height()
		var f := get_viewport().gui_get_focus_owner()
		if h > 0 and f is LineEdit:
			var view := get_viewport().get_visible_rect().size.y
			var top := view - h * view / maxf(1, DisplayServer.window_get_size().y)
			k = maxf(0, f.get_global_transform_with_canvas().origin.y + f.size.y + 12 + _shift - top)
	if k == _shift and k == 0: return
	_shift = k if absf(k - _shift) < 1 else lerpf(_shift, k, minf(1, d * 14))
	_ui.offset.y = -_shift
	_ask.offset.y = -_shift
	if _game: _game._win_layer.offset.y = -_shift
