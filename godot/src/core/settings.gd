extends Node
## Preferências do aparelho: idioma, qualidade dos gráficos e volumes.

signal changed

const FILE := "user://opcoes.cfg"
const LEVELS := {
	"baixo": {"ambient": 0.0, "fx": 0.4, "trails": false, "scenery": false, "lights": false},
	"medio": {"ambient": 0.6, "fx": 0.8, "trails": true, "scenery": true, "lights": true},
	"alto": {"ambient": 1.0, "fx": 1.0, "trails": true, "scenery": true, "lights": true},
}

var lang := "pt"
var quality := "alto"
var auto_quality := true ## baixa sozinha se o aparelho não acompanhar, até a pessoa escolher
var sharp := "auto" ## resolução do mundo: auto, alta ou leve (a interface é sempre nítida)
var res_step := 1 ## degrau em que o automático parou neste aparelho
var show_fps := false
var fx := 0.8
var amb := 0.5
var music := 0.45
var music_on := true
var muted := false
var vibrate := true
var auto_attack := true ## ataca sozinho quem está ao alcance
var auto_potion := true ## usa a poção do atalho com a vida baixa
var auto_seen := false ## já leu o aviso sobre as ajudas automáticas
var shake := true
var token := ""
var user := ""
var last_char := ""
var device := "" ## sorteado uma vez: diz ao servidor qual aparelho salvou por último

func _init() -> void:
	var c := ConfigFile.new()
	if c.load(FILE) == OK:
		for k in ["lang", "quality", "auto_quality", "sharp", "res_step", "show_fps", "fx", "amb", "music", "music_on", "muted", "vibrate", "auto_attack", "auto_potion", "auto_seen", "shake", "token", "user", "last_char", "device"]:
			set(k, c.get_value("o", k, get(k)))
	else:
		var l := OS.get_locale_language()
		lang = l if l in ["pt", "en", "es"] else "pt"
	if not quality in LEVELS:
		quality = "alto"
	if device == "":
		device = Crypto.new().generate_random_bytes(16).hex_encode()
		save()

func save() -> void:
	var c := ConfigFile.new()
	for k in ["lang", "quality", "auto_quality", "sharp", "res_step", "show_fps", "fx", "amb", "music", "music_on", "muted", "vibrate", "auto_attack", "auto_potion", "auto_seen", "shake", "token", "user", "last_char", "device"]:
		c.set_value("o", k, get(k))
	c.save(FILE)
	changed.emit()

var ambient: float:
	get: return LEVELS[quality].ambient
var trails: bool:
	get: return LEVELS[quality].trails
var scenery: bool:
	get: return LEVELS[quality].scenery
var lights: bool:
	get: return LEVELS[quality].lights

## Quantas faíscas soltar num efeito que no alto solta `n` (sempre pelo menos 1).
func count(n: int) -> int:
	return maxi(1, roundi(n * LEVELS[quality].fx))

func buzz(ms: int) -> void:
	if vibrate and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)
