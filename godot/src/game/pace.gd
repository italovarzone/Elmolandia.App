class_name Pace extends Node
## Desenha o mundo numa resolução própria e a ajusta para o jogo acompanhar a tela (60, 90 ou 120 Hz).
## A interface fica de fora: continua sempre na resolução do aparelho.

signal reduced

const STEPS := [810, 720, 630, 540, 450, 380] ## alturas em pixels
const WINDOW := 1.5 ## segundos de cada medida

var view := SubViewport.new()
var hold := false ## não medir agora (troca de zona, janela aberta)
var _pic := TextureRect.new()
var _t := 0.0
var _n := 0
var _skip := 1.0
var _before := 0.0 ## quadros por segundo antes da última descida
var _useless := 0
var _from := 0 ## degrau de antes das descidas sem ganho
var _asked := false
var _cap := 999.0 ## alguns aparelhos seguram o app em 60 mesmo com a tela em 90

func _ready() -> void:
	view.gui_disable_input = true
	view.size_2d_override_stretch = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	add_child(view)
	var l := CanvasLayer.new()
	l.layer = 1
	add_child(l)
	_pic.texture = view.get_texture()
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_SCALE
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.add_child(_pic)
	get_tree().root.size_changed.connect(fit)
	Settings.changed.connect(fit)
	fit()

func fit() -> void:
	var win := Vector2(get_window().size)
	var logical := get_window().get_visible_rect().size
	if win.y < 1: return
	var h := win.y
	match Settings.sharp:
		"alta": h = minf(win.y, 1080)
		"leve": h = minf(win.y, 540)
		_: h = minf(win.y, STEPS[clampi(Settings.res_step, 0, STEPS.size() - 1)])
	var s := Vector2i((logical * h / logical.y).round())
	if s != view.size:
		view.size = s
		_skip = 0.6
	view.size_2d_override = Vector2i(logical.round())

## Quadros que a tela pede. Acima de 120 não compensa gastar bateria.
static func goal() -> float:
	var hz := DisplayServer.screen_get_refresh_rate()
	return clampf(hz if hz > 0 else 60.0, 30, 120)

func _process(d: float) -> void:
	if hold or _skip > 0 or d > 0.4:
		_skip = maxf(_skip - d, 0.5 if hold else 0.0)
		_t = 0
		_n = 0
		return
	_t += d
	_n += 1
	if _t < WINDOW: return
	var fps := _n / _t
	_t = 0
	_n = 0
	judge(fps, goal(), get_window().size.y)

## Decide com a média de uma janela. Separado do relógio para poder ser testado.
func judge(fps: float, want: float, tall: int) -> void:
	if _before > 0 and fps < _before * 1.06:
		_useless += 1
	elif _before > 0:
		_useless = 0
	_before = 0
	if _useless >= 2 and absf(fps - 60) < 1.5 and want > 61:
		_cap = 60
		_useless = 0
		Settings.res_step = _from
		Settings.save()
	want = minf(want, _cap)
	if fps >= want * 0.93: return
	# descer a resolução duas vezes sem ganho: o limite não é a placa de vídeo, então alivia os efeitos
	if Settings.sharp == "auto" and _useless < 2 and Settings.res_step < STEPS.size() - 1:
		_before = fps
		if _useless == 0: _from = Settings.res_step
		Settings.res_step += 1
		# degraus maiores que a tela não mudam nada
		while Settings.res_step < STEPS.size() - 1 and STEPS[Settings.res_step] >= tall: Settings.res_step += 1
		Settings.save()
	elif Settings.auto_quality and Settings.quality != "baixo" and fps < want * 0.85:
		if _useless >= 2: Settings.res_step = _from
		_useless = 0
		Settings.quality = "medio" if Settings.quality == "alto" else "baixo"
		Settings.save()
		if not _asked: reduced.emit()
		_asked = true
