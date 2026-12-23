class_name Pet extends Node2D
## Mascote: filhote de monstro que segue o herói e, quando recebe um alvo, vai até ele. Só desenho e movimento: quem dá o golpe é o mundo.
## A arte e a ordem das linhas vêm da versão web (tools/mascotes.py e src/pets.ts). Os preços são do servidor.

const CELL := 80
const LIST := [
	["gosmito", "Gosmito", "Pulou no seu bolso e não saiu mais. Gruda em tudo."],
	["cogumirim", "Cogumirim", "Cogumelo bravo do bosque. Morde primeiro, pergunta depois."],
	["besourico", "Besourico", "Casco duro, cabeça mais dura ainda."],
	["uivinho", "Uivinho", "Filhote de lobo perdido da matilha. Agora a matilha é você."],
	["morceguim", "Morceguim", "Saiu da gruta escura atrás de luz, moedas e confusão."],
	["oitopatas", "Oitopatas", "Tem uma pata para cada tipo de item que você deixa cair."],
	["ossudo", "Ossudo", "Cão-caveira que enterrou o próprio osso e se perdeu."],
	["assombrinho", "Assombrinho", "Tenta dar susto em golem. Nunca funcionou."],
	["mordebau", "Mordebaú", "Baú que cansou de ser aberto e aprendeu a morder."],
	["pedrusco", "Pedrusco", "Caiu do Golem Ancião quando ainda era pedrinha."],
]
const FLIES := ["morceguim", "assombrinho"]
## Passivas: chave, nome, texto, força no nível 1 e no 50. Só valem com ele acompanhando.
const PASSIVES := {
	"gosmito": [["slow", "Baba Grudenta", "A mordida gruda: o monstro fica lento por {n} s.", 1, 3]],
	"cogumirim": [["heal", "Esporos do Bem", "A cada 6 segundos, cura {n}% da sua vida.", 1, 3]],
	"besourico": [["shell", "Casco Emprestado", "Você recebe {n}% menos dano.", 3, 12]],
	"uivinho": [["pack", "Instinto de Matilha", "O monstro que ele morde leva {n}% mais dano seu.", 4, 15]],
	"morceguim": [["vamp", "Mordida Vampira", "{n}% do dano da mordida vira vida para você.", 20, 60], ["crit", "Sonar", "Acha o ponto fraco: +{n}% de chance de crítico.", 2, 8]],
	"oitopatas": [["poison", "Veneno Caseiro", "A mordida envenena: mais {n}% do dano em 3 segundos.", 40, 150], ["loot", "Teia da Sorte", "Monstros soltam itens {n}% mais vezes.", 5, 25]],
	"ossudo": [["dig", "Cova do Tesouro", "A cada {n} monstros derrotados, desenterra um saco de moedas.", 12, 6], ["double", "Faro de Osso", "{n}% de chance de o material cair em dobro.", 4, 15]],
	"assombrinho": [["dodge", "Corpo de Fumaça", "{n}% de chance de o golpe atravessar você.", 4, 12], ["soul", "Colhe-almas", "Cada monstro derrotado devolve {n}% da sua mana.", 1, 4], ["save", "Ainda Não!", "Um golpe fatal deixa você com 1 de vida. Recarrega em {n} s.", 180, 90]],
	"mordebau": [["gold", "Barriga de Moeda", "Monstros soltam {n}% mais moedas.", 5, 25], ["reach", "Linguão", "Busca o que caiu {n}% mais longe.", 20, 100], ["gift", "Baú Surpresa", "{n}% de chance de cuspir uma poção quando um monstro cai.", 2, 8]],
	"pedrusco": [["hp", "Pele de Pedra", "+{n}% de vida máxima.", 4, 15], ["quake", "Terremoto", "A cada 4 mordidas, treme o chão: {n}% do dano em todos por perto.", 60, 150], ["thorns", "Bateu, Levou", "Devolve {n}% do dano que você recebe.", 15, 60]],
}
const COLORS := {"gosmito": Color("#5fd35a"), "cogumirim": Color("#e5483f"), "besourico": Color("#7f5cf0"), "uivinho": Color("#e0913a"), "morceguim": Color("#e0407a"), "oitopatas": Color("#b04ad8"), "ossudo": Color("#f2e6c4"), "assombrinho": Color("#7fe0ff"), "mordebau": Color("#ffb02e"), "pedrusco": Color("#8fa8bc")}
const MAX_LEVEL := 50
const AWAY_XP := 0.2 ## guardado, aprende só esta parte da experiência
const BITE_MS := 1200.0

static func at_level(a: float, b: float, level: int) -> float:
	return a + (b - a) * (level - 1) / (MAX_LEVEL - 1)

## Dano da mordida, em relação ao ataque do herói.
static func bite(level: int) -> float:
	return at_level(0.2, 0.65, level)

# ---- equilíbrio com os monstros (os mesmos números de src/pets.ts na web)
## Vida, em relação à do nível: casca dura aguenta mais, quem voa aguenta menos.
const HP := {"gosmito": 1.15, "cogumirim": 1.1, "besourico": 1.25, "uivinho": 1.0, "morceguim": 0.85, "oitopatas": 1.0, "ossudo": 1.05, "assombrinho": 0.85, "mordebau": 1.15, "pedrusco": 1.35}
const COUNTER := 0.25 ## chance de o monstro revidar a mordida
const BIG_CHANCE := 0.1 ## de vez em quando o golpe pega em cheio
const BIG_MULT := 2.5
const SAFE_MS := 1500.0 ## tempo sem levar outro golpe
const TIRED := 0.2 ## abaixo disto ele recua, e só volta à briga com BACK
const BACK := 0.5

## Até que nível de monstro ele luta com a força toda: cada nível dele vale por dois.
static func match_level(level: int) -> int: return level * 2
## Contra monstro forte demais, a mordida perde 3% por nível de diferença (sobra ao menos 30%).
static func power(level: int, monster: int) -> float: return maxf(0.3, 1 - 0.03 * maxi(0, monster - match_level(level)))
static func max_hp(pet: Variant, level: int) -> int: return roundi((60 + 20 * level + 0.5 * level * level) * HP.get(pet, 1.0))
## Parte do dano do monstro que ele leva: aprende a se defender.
static func taken(level: int) -> float: return at_level(0.6, 0.3, level)

static func _short(n: float) -> String:
	var s := str(roundi(n)) if n >= 10 else str(snappedf(n, 0.1)).trim_suffix(".0")
	return s if Settings.lang == "en" else s.replace(".", ",")

## Texto da passiva. Nível 0 (ainda não comprado): mostra do nível 1 ao 50.
static func passive_text(p: Array, level: int) -> String:
	return Db.t(p[2], {"n": _short(at_level(p[3], p[4], level)) if level else Db.t("{a} a {b}", {"a": _short(p[3]), "b": _short(p[4])})})
const HAPPY := 420.0
static var sheet: Texture2D = load("res://art/mascotes.png")

var id := ""
var _row := 0
var _fly := false
var _frame := 0
var _face := 1
var _happy := 0.0
var _seed := randf() * 5000

static func row_of(pet: Variant) -> int:
	for i in LIST.size():
		if LIST[i][0] == pet: return i
	return -1

static func cell(row: int, frame: int) -> Rect2:
	return Rect2(frame * CELL, row * CELL, CELL, CELL)

## null se o servidor mandou um mascote que esta versão não conhece.
static func make(pet: Variant, at: Vector2, facing: int, z: int) -> Pet:
	var r := row_of(pet)
	if r < 0: return null
	var p := Pet.new()
	p.id = pet
	p._row = r
	p._fly = pet in FLIES
	p._face = facing
	p.z_index = z
	p.position = at - Vector2(facing * 40, 0)
	return p

## `floor_at`: altura do chão naquele ponto, a partir da altura do herói. `target`: onde caiu algo, ou null.
func tick(now: float, delta: float, hero: Vector2, facing: int, floor_at: Callable, target: Variant = null) -> void:
	var t := now + _seed
	var goal_x: float = target.x if target != null else hero.x - facing * 40
	# longe demais (portal, teleporte, queda): aparece direto do lado do herói
	if position.distance_to(hero) > 760:
		position = Vector2(goal_x, hero.y)
		reset_physics_interpolation()
	var dx := goal_x - position.x
	var moving := absf(dx) > (1.0 if target != null else 7.0)
	if moving:
		var top := 430.0 if target != null else 360.0
		position.x += clampf(dx * 5, -top, top) * delta / 1000
		_face = 1 if dx > 0 else -1
	elif target == null: _face = facing
	var goal_y: float
	if target != null: goal_y = target.y + (16 if _fly else 10)
	elif _fly: goal_y = hero.y - 24 + sin(t / 420) * 4
	else: goal_y = floor_at.call(position.x, hero.y)
	position.y = lerpf(position.y, goal_y, minf(1, delta / (70.0 if target != null else 90.0)))
	var f := 0
	if now < _happy: f = 7
	elif moving and absf(dx) > 12: f = 3 + int(t / 95) % 4
	elif fmod(t, 3400) < 140: f = 2
	else: f = int(t / (170.0 if _fly else 460.0)) % 2
	if f != _frame or now < _happy + 40 or scale.x != _face:
		_frame = f
		scale.x = _face
		_hop = sin((_happy - now) / HAPPY * PI) * 9 if now < _happy else 0.0
		queue_redraw()

var _hop := 0.0
var life := 1.0: ## fração da vida: a barrinha só aparece com ele machucado
	set(v):
		if is_equal_approx(v, life): return
		life = v
		queue_redraw()

## Levou um golpe: pisca.
func hurt() -> void:
	modulate = Color(1, 0.45, 0.45)
	create_tween().tween_property(self, "modulate", Color.WHITE, 0.2)

## Desmaiou: tomba, some e se apaga sozinho.
func faint() -> void:
	life = 1
	z_index -= 1
	modulate = Color(0.6, 0.6, 0.68)
	var t := create_tween()
	t.tween_property(self, "rotation_degrees", -90.0 * _face, 0.26)
	t.tween_interval(0.8)
	t.tween_property(self, "modulate:a", 0.0, 0.9)
	t.parallel().tween_property(self, "position:y", position.y - 48, 0.9)
	t.tween_callback(queue_free)

## Apanhou algo: dá um pulinho.
func cheer(now: float) -> void:
	_happy = now + HAPPY

func _draw() -> void:
	draw_texture_rect_region(sheet, Rect2(-20, -40 - _hop, 40, 40), cell(_row, _frame))
	if life >= 1: return
	draw_rect(Rect2(-16, -49, 32, 5), Color("#1b1b2ad9"))
	var w := 30 * maxf(0, life)
	draw_rect(Rect2(-15 if _face > 0 else 15 - w, -48, w, 3), life_color(life))

static func life_color(k: float) -> Color:
	return Color("#7fdc68") if k > 0.5 else Color("#ffcf5a") if k > TIRED else Color("#e0414f")

## Mascote guardado: a essência dele, na cor dele, gira em volta do herói e cresce com o nível.
class Orb extends Node2D:
	var id := ""
	var level := 1: set = _set_level
	var _z := 0
	var _t := randf() * 6000
	var _size := 0.5
	var _tail := 1
	var _parts: Array[Sprite2D] = []
	var _core: Node2D

	static func make(pet: Variant, lv: int, z: int) -> Orb:
		if Pet.row_of(pet) < 0: return null
		var o := Orb.new()
		o.id = pet
		o._z = z
		o.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		for i in 4:
			var s := Sprite2D.new()
			s.texture = Art.glow()
			s.modulate = Pet.COLORS[pet]
			o._parts.append(s)
			o.add_child(s)
		o._core = Node2D.new()
		o._core.draw.connect(func():
			var c: Color = Pet.COLORS[pet]
			Sheet.put(o._core, Sheet.DISC, Vector2.ZERO, 11, c.darkened(0.55))
			Sheet.put(o._core, Sheet.DISC, Vector2.ZERO, 9, c)
			Sheet.put(o._core, Sheet.DISC, Vector2(-3, -3), 3.2, Color(1, 1, 1, 0.85)))
		o.add_child(o._core)
		o.level = lv
		return o

	func _set_level(v: int) -> void:
		level = v
		var k := float(v - 1) / (Pet.MAX_LEVEL - 1)
		_size = 0.5 + 1.1 * k
		_tail = 1 + roundi(2 * k)

	## `hero`: os pés do herói.
	func tick(now: float, hero: Vector2) -> void:
		position = hero
		var beat := 1 + sin(now / 260) * 0.08
		for i in 4:
			var a := (now + _t) / 620 - i * 0.34
			var at := Vector2(cos(a) * (26 + _size * 5), -26 + sin(a) * 9 + sin((now + _t) / 500) * 3)
			var front := sin(a) > 0
			_parts[i].visible = i <= _tail
			_parts[i].position = at
			_parts[i].scale = Vector2.ONE * _size * beat * (1.5 if i == 0 else 0.95 - 0.2 * i) * 0.25
			_parts[i].z_index = _z + 2 if front else _z - 15
			if i == 0:
				_core.position = at
				_core.scale = Vector2.ONE * _size * beat / 1.6
				_core.z_index = _z + 3 if front else _z - 14

## O mascote animado dentro das telas.
class Face extends Control:
	var row := 0
	var walking := false
	var _f := -1

	func _init(r: int, side: float, walk: bool) -> void:
		row = r
		walking = walk
		custom_minimum_size = Vector2(side, side)
		size_flags_horizontal = SIZE_SHRINK_CENTER
		mouse_filter = MOUSE_FILTER_IGNORE

	func _process(_d: float) -> void:
		var ms := Time.get_ticks_msec()
		var f := 3 + (ms / 110) % 4 if walking else (ms / 450) % 2
		if f != _f:
			_f = f
			queue_redraw()

	func _draw() -> void:
		draw_texture_rect_region(Pet.sheet, Rect2(Vector2.ZERO, size), Pet.cell(row, maxi(0, _f)))

## Vida e nível, com a barra do que falta para o próximo.
class Bar extends Control:
	var level := 1
	var xp := 0
	var life := 1.0

	func _init(l: int, x: int, k: float) -> void:
		level = l
		xp = x
		life = k
		custom_minimum_size = Vector2(110, 28)
		mouse_filter = MOUSE_FILTER_IGNORE

	func _draw() -> void:
		Pet.draw_life(self, Rect2(0, 0, size.x, 8), life)
		Pet.draw_level(self, Rect2(0, 10, size.x, 18), level, xp)

static func draw_life(c: CanvasItem, r: Rect2, k: float) -> void:
	Sheet.pill(c, r, Color(0.05, 0.03, 0.03, 0.95))
	if k > 0.01: Sheet.pill(c, Rect2(r.position + Vector2.ONE, Vector2(maxf(r.size.y - 2, (r.size.x - 2) * k), r.size.y - 2)), Color("#e0414f") if k > 0.5 else life_color(k))

static func draw_level(c: CanvasItem, r: Rect2, level: int, xp: int) -> void:
	var top := level >= MAX_LEVEL
	var text := Db.t("Nv {n}", {"n": level})
	var f := Ui.bold()
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 6
	var b := Rect2(r.position + Vector2(w, r.size.y / 2 - 4), Vector2(r.size.x - w, 8))
	Sheet.pill(c, b, Color(0.05, 0.03, 0.03, 0.95))
	var k := 1.0 if top else clampf(float(xp) / Db.xp_to_next(level), 0, 1)
	if k > 0.01: Sheet.pill(c, Rect2(b.position + Vector2.ONE, Vector2(maxf(6, (b.size.x - 2) * k), 6)), Ui.GOLD if top else Color("#7fdc68"))
	var at := r.position + Vector2(0, r.size.y / 2 + 5)
	c.draw_string_outline(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0, 0.75))
	c.draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Ui.GOLD if top else Color.WHITE)
