extends Node
## Entrada do app: telas iniciais (login, personagens, criação) e a partida.

var _ui := CanvasLayer.new()
var _ask := CanvasLayer.new()
var _screen: Control
var _game: Game
var _back := Callable()
var _shift := 0.0

func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)

func _ready() -> void:
	get_tree().auto_accept_quit = false
	_ui.layer = 5
	_ask.layer = 40
	add_child(_ui)
	add_child(_ask)
	Ui.layer = _ask
	Api.unauthorized.connect(_expired)
	Settings.changed.connect(_sharpness)
	_sharpness()
	if Settings.token != "" and Settings.server != "":
		Api.token = Settings.token
		Api.username = Settings.user
		Api.local = false
		_select()
	else: _title()

## No gráfico baixo o jogo é desenhado em meia resolução e ampliado: bem mais leve para a placa de vídeo.
func _sharpness() -> void:
	get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT if Settings.quality == "baixo" else Window.CONTENT_SCALE_MODE_CANVAS_ITEMS

func _put(c: Control, back := Callable()) -> void:
	if is_instance_valid(_screen): _screen.queue_free()
	c.theme = Ui.theme()
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen = c
	_back = back
	_ui.add_child(c)

func _title() -> void:
	Sfx.music("campos")
	var s := TitleScreen.new()
	s.entered.connect(_select)
	s.options.connect(_options)
	_put(s, func(): if await Ui.ask(t("Sair do jogo?"), t("Sair")): get_tree().quit())

func _options() -> void:
	var o := OptionsPanel.new(false)
	o.language.connect(func():
		o.close_it()
		_title())
	_screen.add_child(o)

func _select(msg := "") -> void:
	var s := SelectScreen.new(msg)
	var out := func():
		await Api.logout()
		Settings.token = ""
		Settings.save()
		_title()
	s.create.connect(_create)
	s.leave.connect(out)
	s.play.connect(_play)
	_put(s, out if Api.local else Callable())

func _create() -> void:
	var s := CreateScreen.new()
	s.back.connect(_select)
	s.created.connect(func(n): _select(t("{name} está pronto para a aventura!", {"name": n})))
	_put(s, _select)

func _play() -> void:
	if is_instance_valid(_screen): _screen.queue_free()
	_back = Callable()
	_game = Game.new()
	add_child(_game)
	_game.exited.connect(func():
		_game.queue_free()
		_game = null
		_select() if Api.local or Api.token != "" else _title())

func _expired() -> void:
	Settings.token = ""
	Settings.save()
	if _game == null: _title()
	else: State.say(t("Sua sessão terminou. Saia e entre de novo para salvar no servidor."), "#ff9f8a")

func _notification(w: int) -> void:
	if w == NOTIFICATION_WM_GO_BACK_REQUEST: _go_back()
	elif w == NOTIFICATION_WM_CLOSE_REQUEST:
		if _game: await State.flush()
		get_tree().quit()

func _go_back() -> void:
	if _ask.get_child_count():
		_ask.get_child(_ask.get_child_count() - 1)._end(false)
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
	if _game: _game._win_layer.offset.y = -_shift
