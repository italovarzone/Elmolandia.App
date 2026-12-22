class_name Pet extends Node2D
## Mascote: filhote de monstro que segue o herói e, quando recebe um alvo, vai até ele. Só visual, sem física.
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
	if position.distance_to(hero) > 420:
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

## Apanhou algo: dá um pulinho.
func cheer(now: float) -> void:
	_happy = now + HAPPY

func _draw() -> void:
	draw_texture_rect_region(sheet, Rect2(-20, -40 - _hop, 40, 40), cell(_row, _frame))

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
