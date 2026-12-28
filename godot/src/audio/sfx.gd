extends Node
## Efeitos, ambiente e música. O Godot mistura tudo num fio próprio: tocar som não atrasa o quadro.

const GAPS := {"click": 30, "tick": 25, "step": 60, "coin": 45, "spin": 60, "boom": 50, "iceHit": 40, "enemyHit": 40}
const VOICES := {
	"gosma": [["gosma1", "gosma2", "gosma3", "gosma4", "gosma5"], 1.0],
	"cogumelo": [["gosma1", "gosma2", "gosma3", "gosma4", "gosma5"], 0.75],
	"besouro": [["mordida1", "mordida2", "mordida3"], 0.85],
	"aranha": [["mordida1", "mordida2", "mordida3"], 1.15],
	"morcego": [["sombra1", "sombra2", "sombra3", "sombra4", "sombra5"], 1.5],
	"espirito": [["sombra1", "sombra2", "sombra3", "sombra4", "sombra5"], 1.0],
	"lobo": [["lobisomem", "fera1", "fera2"], 1.15],
	"esqueleto": [["fera3", "fera4", "fera5", "fera6"], 1.3],
	"harpia": [["fera1", "fera2"], 1.8],
	"peixe": [["gosma1", "gosma2", "gosma3", "gosma4", "gosma5"], 1.35],
	"caranguejo": [["mordida1", "mordida2", "mordida3"], 0.75],
	"biscoito": [["mordida1", "mordida2", "mordida3"], 1.4],
	"robo": [["cota1", "cota2", "armadura"], 1.3],
	"abobora": [["sombra1", "sombra2", "sombra3", "sombra4", "sombra5"], 0.8],
	"alien": [["gosma1", "gosma2", "gosma3", "gosma4", "gosma5"], 1.7],
	"dino": [["lobisomem", "fera1", "fera2"], 0.85],
	"olho": [["sombra1", "sombra2", "sombra3", "sombra4", "sombra5"], 1.25],
	"armadura": [["armadura", "cota1", "cota2"], 0.75],
	"golem": [["gigante1", "gigante2", "gigante3", "gigante4", "gigante5"], 1.0],
}
const AMB := {
	"campos": [[0.35, 0.28], [[18, 34, 0.18]]],
	"floresta": [[0.32, 0.12], [[5, 11, 1.0], [14, 28, 0.14]]],
	"pantano": [[0.45], [[4, 9, 0.25]]],
	"gruta": [[0.4, 0.32], [[9, 20, 0.22], [16, 34, 0.18]]],
	"deserto": [[0.4], [[6, 13, 1.0]]],
	"neve": [[0.38], [[4, 9, 1.0]]],
	"vulcao": [[0.32, 0.4], [[2, 5, 0.3], [18, 36, 0.15]]],
	"ceu": [[0.32], [[10, 22, 0.18], [6, 12, 1.0]]],
	"mar": [[0.34], [[2, 5, 0.3]]],
	"doces": [[0.3], [[4, 9, 0.2]]],
	"relogio": [[0.14], [[0.96, 1.04, 0.1], [8, 16, 0.16], [5, 11, 1.0]]],
	"noite": [[0.2, 0.18], [[14, 30, 0.12]]],
	"lua": [[0.24], [[9, 18, 0.12]]],
	"jurassico": [[0.26, 0.18], [[10, 22, 0.16], [22, 44, 0.1]]],
	"sombra": [[0.36, 0.12], [[9, 20, 0.14]]],
	"divino": [[0.22, 0.1], [[6, 13, 1.0], [20, 36, 0.12]]],
}

var listener_x := NAN
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _last := {}
var _cache := {}
var _amb := ""
var _song := ""
var _loops: Array = [] # {p, level, target, fade, music}
var _events: Array = [] # {theme, i, at, def}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in ["Efeitos", "Ambiente", "Musica"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
	for i in 20:
		var p := AudioStreamPlayer.new()
		p.bus = "Efeitos"
		add_child(p)
		_pool.append(p)
	Settings.changed.connect(apply)
	apply()

func apply() -> void:
	var g := func(v: float) -> float: return minf(1.0, v * v * 1.4)
	for x in [["Efeitos", Settings.fx, true], ["Ambiente", Settings.amb, true], ["Musica", Settings.music, Settings.music_on]]:
		var i := AudioServer.get_bus_index(x[0])
		var v: float = g.call(x[1])
		AudioServer.set_bus_mute(i, Settings.muted or not x[2] or v <= 0.0001)
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		AudioServer.set_bus_mute(0, true)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		AudioServer.set_bus_mute(0, false)

func _stream(file: String, loop := false) -> AudioStream:
	if not _cache.has(file):
		var path := "res://audio/%s.ogg" % file
		if not ResourceLoader.exists(path):
			push_warning("som ausente: " + file)
			_cache[file] = null
		else:
			var s: AudioStreamOggVorbis = load(path)
			s.loop = loop
			_cache[file] = s
	return _cache[file]

## `x` no mundo deixa o som mais baixo com a distância; `pitch` muda a velocidade; `voice` soma a voz do monstro.
func play(id: String, o := {}) -> void:
	if Settings.muted:
		return
	var now := Time.get_ticks_msec()
	if now - _last.get(id, -1000) < GAPS.get(id, 20):
		return
	_last[id] = now
	var vol: float = o.get("vol", 1.0)
	if o.has("x") and not is_nan(listener_x):
		vol *= maxf(0, 1.0 - absf(o.x - listener_x) / 1000.0)
	if vol < 0.03:
		return
	var pitch: float = o.get("pitch", 1.0)
	_fire("fx_%s_%d" % [id, randi() % 3], vol, pitch, "Efeitos")
	if o.get("voice", "") in VOICES:
		var v: Array = VOICES[o.voice]
		_fire("voz_" + v[0].pick_random(), vol * 0.75, pitch * v[1], "Efeitos")

func _fire(file: String, vol: float, pitch: float, bus: String) -> void:
	var s := _stream(file)
	if s == null:
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = s
	p.bus = bus
	p.volume_db = linear_to_db(vol)
	p.pitch_scale = clampf(pitch, 0.4, 2.2)
	p.play()

func _loop(file: String, level: float, music: bool) -> void:
	var s := _stream(file, true)
	if s == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = "Musica" if music else "Ambiente"
	p.volume_db = -80
	add_child(p)
	p.play()
	_loops.append({"p": p, "level": level, "target": 1.0, "fade": 0.0, "music": music})

func ambience(theme: String) -> void:
	if theme == _amb:
		return
	_amb = theme
	for l in _loops:
		if not l.music: l.target = 0.0
	_events.clear()
	if theme in AMB:
		var d: Array = AMB[theme]
		for i in d[0].size():
			_loop("amb_%s_%d" % [theme, i], d[0][i], false)
		for i in d[1].size():
			_events.append({"i": i, "at": Time.get_ticks_msec() + randf_range(d[1][i][0], d[1][i][1]) * 1000, "def": d[1][i]})

func music(id: String) -> void:
	if id == _song:
		return
	_song = id
	for l in _loops:
		if l.music: l.target = 0.0
	if id != "":
		_loop("musica_" + id, 1.0, true)

func _process(delta: float) -> void:
	for l in _loops.duplicate():
		if l.fade != l.target:
			l.fade = move_toward(l.fade, l.target, delta * (0.35 if l.music else 0.5))
			l.p.volume_db = linear_to_db(maxf(0.0001, l.fade * l.level))
		elif l.target == 0.0:
			l.p.queue_free()
			_loops.erase(l)
	var now := Time.get_ticks_msec()
	for e in _events:
		if now > e.at:
			e.at = now + randf_range(e.def[0], e.def[1]) * 1000
			_fire("ev_%s_%d_%d" % [_amb, e.i, randi() % 3], e.def[2], 1.0, "Ambiente")
