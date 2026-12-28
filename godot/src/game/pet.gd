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
	"besourico": [["shell", "Casco Emprestado", "Você recebe {n}% menos dano.", 5, 18]],
	"uivinho": [["pack", "Instinto de Matilha", "O monstro que ele morde leva {n}% mais dano seu.", 6, 25]],
	"morceguim": [["vamp", "Mordida Vampira", "{n}% do dano da mordida vira vida para você.", 20, 60], ["crit", "Sonar", "Acha o ponto fraco: +{n}% de chance de crítico.", 4, 14]],
	"oitopatas": [["poison", "Veneno Caseiro", "A mordida envenena: mais {n}% do dano em 3 segundos.", 40, 150], ["loot", "Teia da Sorte", "Monstros soltam itens {n}% mais vezes.", 5, 25]],
	"ossudo": [["dig", "Cova do Tesouro", "A cada {n} monstros derrotados, desenterra um saco de moedas.", 12, 6], ["double", "Faro de Osso", "{n}% de chance de o material cair em dobro.", 4, 15]],
	"assombrinho": [["dodge", "Corpo de Fumaça", "{n}% de chance de o golpe atravessar você.", 4, 12], ["soul", "Colhe-almas", "Cada monstro derrotado devolve {n}% da sua mana.", 1, 4], ["save", "Ainda Não!", "Um golpe fatal deixa você com 1 de vida. Recarrega em {n} s.", 180, 90]],
	"mordebau": [["gold", "Barriga de Moeda", "Monstros soltam {n}% mais moedas.", 5, 25], ["reach", "Linguão", "Busca o que caiu {n}% mais longe.", 20, 100], ["gift", "Baú Surpresa", "{n}% de chance de cuspir uma poção quando um monstro cai.", 2, 8]],
	"pedrusco": [["hp", "Pele de Pedra", "+{n}% de vida máxima.", 6, 25], ["quake", "Terremoto", "A cada 4 mordidas, treme o chão: {n}% do dano em todos por perto.", 60, 150], ["thorns", "Bateu, Levou", "Devolve {n}% do dano que você recebe.", 15, 60]],
}
const COLORS := {"gosmito": Color("#5fd35a"), "cogumirim": Color("#e5483f"), "besourico": Color("#7f5cf0"), "uivinho": Color("#e0913a"), "morceguim": Color("#e0407a"), "oitopatas": Color("#b04ad8"), "ossudo": Color("#f2e6c4"), "assombrinho": Color("#7fe0ff"), "mordebau": Color("#ffb02e"), "pedrusco": Color("#8fa8bc")}
const MAX_LEVEL := 50
const MAX_PETS := 8 ## quantos uma conta pode ter (o servidor também confere)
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

## Além do nível 100 ele cresce junto com o herói, senão ficaria para trás.
static func hero_growth() -> float: return maxf(1, State.level / 100.0)
## Até que nível de monstro ele luta com a força toda: cada nível dele vale por dois.
static func match_level(level: int) -> int: return roundi(level * 2 * hero_growth())
## Contra monstro forte demais, a mordida perde 3% por nível de diferença (sobra ao menos 30%).
static func power(level: int, monster: int) -> float: return maxf(0.3, 1 - 0.03 * maxi(0, monster - match_level(level) - (25 if State.level > 100 else 0)) / hero_growth())
static func max_hp(pet: Variant, level: int) -> int: return roundi((Db.life_growth[State.level - 100] if State.level > 100 else 1.0) * (60 + 20 * level + 0.5 * level * level) * HP.get(pet, 1.0))
## Parte do dano do monstro que ele leva: aprende a se defender.
static func taken(level: int) -> float: return at_level(0.6, 0.3, level)

## Os atributos que ele dá ao herói: o principal (metade dos pontos), o segundo e o terceiro. Valem como pontos gastos.
const ATTRS := {"gosmito": ["vida", "recuperacao", "forca"], "cogumirim": ["recuperacao", "vida", "defesa"], "besourico": ["defesa", "vida", "forca"], "uivinho": ["forca", "velocidade", "agilidade"], "morceguim": ["agilidade", "velocidade", "forca"], "oitopatas": ["agilidade", "mana", "forca"], "ossudo": ["forca", "defesa", "vida"], "assombrinho": ["mana", "recuperacao", "forca"], "mordebau": ["vida", "forca", "defesa"], "pedrusco": ["defesa", "forca", "vida"]}
## Acompanhando vai de 4 a 40 pontos; guardado, de 1 a 12. Com 8 no nível 50 são 124: uns 40% do que o herói junta.
static func attr_points(level: int, away: bool) -> int:
	return floori((1 + floori(level * 11.0 / MAX_LEVEL) if away else 4 + floori(level * 36.0 / MAX_LEVEL)) * hero_growth())
## Metade no principal, 30% no segundo e o resto no terceiro.
static func attrs(pet: String, level: int, away: bool) -> Dictionary:
	var n := attr_points(level, away)
	var second := floori(n * 0.3 + 0.5)
	var third := floori(n * 0.2)
	return {ATTRS[pet][0]: n - second - third, ATTRS[pet][1]: second, ATTRS[pet][2]: third}
## Laço: quem acompanha ainda aumenta o dano e a vida máxima do herói, em porcentagem.
static func bond(level: int) -> float: return at_level(3, 15, level)
static func bond_text(level: int) -> String: return Ui.t("+{n}% de dano e de vida", {"n": _short(bond(level))})
static func attr_text(sum: Dictionary) -> String:
	var l := []
	for a in Db.attributes: if sum.get(a.id, 0): l.append("+%d %s" % [sum[a.id], a.name])
	return ", ".join(l)

static func _short(n: float) -> String:
	var s := str(roundi(n)) if n >= 10 else str(snappedf(n, 0.1)).trim_suffix(".0")
	return s if Settings.lang == "en" else s.replace(".", ",")

## Texto da passiva. Nível 0 (ainda não comprado): mostra do nível 1 ao 50.
static func passive_text(p: Array, level: int) -> String:
	return Db.t(p[2], {"n": _short(at_level(p[3], p[4], level)) if level else Db.t("{a} a {b}", {"a": _short(p[3]), "b": _short(p[4])})})
const HAPPY := 420.0
## Guardar: ele se desfaz em luz (CONDENSE) e a essência voa até o herói (FLY). Chamar: ela volta (LEAVE) e ele cresce (GROW).
const CONDENSE := 420.0
const FLY := 560.0
const LEAVE := 380.0
const GROW := 460.0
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
	p._prev = p.position
	return p

## `floor_at`: altura do chão naquele ponto, a partir da altura do herói. `target`: onde caiu algo, ou null.
func tick(now: float, delta: float, hero: Vector2, facing: int, floor_at: Callable, target: Variant = null) -> void:
	_prev = position
	var t := now + _seed
	var goal_x: float = target.x if target != null else hero.x - facing * 40
	# longe demais (portal, teleporte, queda): aparece direto do lado do herói
	if position.distance_to(hero) > 760:
		position = Vector2(goal_x, hero.y)
		_prev = position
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
	if f != _frame:
		_frame = f
		queue_redraw()
	if _turn != _face:
		_turn = _face
		queue_redraw()

var _hop := 0.0
var _hop_t := 0.0
var _turn := 1 ## para que lado o desenho está virado: na escala do nó, a suavização o espremeria na virada
var _prev := Vector2.ZERO
var _wait := 0.0
var grow := 1.0 ## o quanto já cresceu ao ser chamado (1 = pronto)
signal born

## O meio do corpo na posição suavizada deste quadro: de onde a essência sai e para onde ela volta.
func center() -> Vector2:
	return _prev.lerp(position, Engine.get_physics_interpolation_fraction()) + Vector2(0, -18)

## Nasce da luz depois de `wait` ms.
func emerge(wait: float) -> void:
	_wait = wait
	grow = 0
	visible = false

## Pulo e crescimento andam no ritmo da tela, não no da física: lisos em 90 e 120 Hz.
func _process(d: float) -> void:
	if _hop_t > 0:
		_hop_t = maxf(0, _hop_t - d * 1000)
		_hop = sin(_hop_t / HAPPY * PI) * 9
		queue_redraw()
	if grow >= 1: return
	if _wait > 0:
		_wait -= d * 1000
		if _wait > 0: return
		visible = true
		born.emit()
	grow = minf(1, grow + d * 1000 / GROW)
	material = Art.fill_mat if grow < 0.4 else null
	modulate = Color.WHITE if grow < 0.2 or grow >= 0.4 else COLORS[id]
	queue_redraw()

## Vira essência: achata, estica já em luz e encolhe até um ponto; aí chama `done` e se apaga sozinho.
func condense(done: Callable) -> void:
	set_process(false)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if grow < 0.3: # ainda nem tinha aparecido
		done.call()
		queue_free()
		return
	position = center() + Vector2(0, 18)
	grow = 1
	life = 1
	_hop = 0
	queue_redraw()
	var y := position.y
	var t := create_tween()
	var step := func(to: Vector2, k: float, trans: int, e: int):
		t.tween_property(self, "scale", to, CONDENSE * k / 1000).set_trans(trans).set_ease(e)
		t.parallel().tween_property(self, "position:y", y - 20 * (1 - to.y), CONDENSE * k / 1000).set_trans(trans).set_ease(e)
	step.call(Vector2(1.3, 0.72), 0.28, Tween.TRANS_SINE, Tween.EASE_OUT)
	t.tween_callback(func():
		material = Art.fill_mat
		modulate = Color.WHITE)
	step.call(Vector2(0.66, 1.3), 0.3, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	t.tween_callback(func(): modulate = COLORS[id])
	step.call(Vector2.ONE * 0.01, 0.42, Tween.TRANS_BACK, Tween.EASE_IN)
	t.tween_callback(func():
		done.call()
		queue_free())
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
	grow = 1
	material = null
	set_process(false)
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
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
	_hop_t = HAPPY

func _draw() -> void:
	var k := Vector2.ONE
	if grow < 1: # estica, passa um pouco do tamanho e assenta
		var u := grow - 1
		var top := 1 + 3 * u * u * u + 2 * u * u
		var w := sin(grow * TAU) * 0.28 * (1 - grow)
		k = Vector2(top * (1 - w), top * (1 + w))
	draw_set_transform(Vector2.ZERO, 0, Vector2(k.x * _turn, k.y))
	draw_texture_rect_region(sheet, Rect2(-20, -40 - _hop, 40, 40), cell(_row, _frame))
	draw_set_transform(Vector2.ZERO)
	if life >= 1 or grow < 1: return
	draw_rect(Rect2(-16, -49, 32, 5), Color("#1b1b2ad9"))
	var w := 30 * maxf(0, life)
	draw_rect(Rect2(-15, -48, w, 3), life_color(life))

static func life_color(k: float) -> Color:
	return Color("#7fdc68") if k > 0.5 else Color("#ffcf5a") if k > TIRED else Color("#e0414f")

## Mascote guardado: a essência dele, na cor dele, gira em volta do herói e cresce com o nível. Quem move é o Crew.
class Orb extends Node2D:
	var id := ""
	var level := 1: set = _set_level
	var side := 1 ## em qual dos dois anéis gira (e em que sentido). Não muda: trocar daria um salto
	var z := 0
	var _size := 0.5
	var _tail := 1
	var _parts: Array[Sprite2D] = []
	var _core: Node2D
	var _angle := 0.0
	var _ring := Vector4(0, 9, 0, 1) ## raio a mais, altura, inclinação e tamanho
	var _max_tail := 3
	var _waiting := false
	var fly := 1.0 ## 0 a 1. Chegando, vai de _from à órbita; saindo, da órbita a _to
	var _from: Variant = null
	var _to: Variant = null

	static func make(pet: Variant, lv: int, depth: int, side_: int) -> Orb:
		if Pet.row_of(pet) < 0: return null
		var o := Orb.new()
		o.id = pet
		o.z = depth
		o.side = side_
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

	## Sai de um ponto (null = do próprio herói) e entra em órbita; com `waiting`, só depois do go().
	func arrive(from: Variant, waiting := false) -> void:
		_from = from
		fly = 0
		_waiting = waiting
		visible = not waiting

	func go() -> void:
		_waiting = false
		visible = true

	## Deixa a órbita e voa até o ponto que `to` devolve.
	func leave(to: Callable) -> void:
		_to = to
		fly = 0
		go()

	func leaving() -> bool: return _to is Callable
	## Já chegou no mascote, ou ele foi guardado de novo antes de nascer.
	func done() -> bool: return leaving() and (fly >= 1 or not _to.is_valid())
	func core_at() -> Vector2: return _core.position

	## Vai para o lugar dela na roda. Com `d` 0 já entra nele; senão desliza, abrindo espaço para quem entrou.
	func steer(angle: float, ring: Vector4, d: float, max_tail: int) -> void:
		var keep := exp(-d / 0.26) if d else 0.0
		_angle = angle - angle_difference(_angle, angle) * keep
		_ring = ring.lerp(_ring, keep)
		_max_tail = max_tail

	func drift(step: float) -> void: _angle += step

	## `h`: o herói, na posição suavizada deste quadro.
	func place(h: Vector2, clock: float, d: float) -> void:
		if _waiting: return
		var out := leaving()
		if out and not _to.is_valid(): return
		if fly < 1: fly = minf(1, fly + d * 1000 / (Pet.LEAVE if out else Pet.FLY))
		var flying := fly < 1 or out
		var beat := 1 + sin(clock / 260) * 0.08
		var mid := h + Vector2(0, -26 + sin(clock / 500) * 3)
		# com muitas elas encolhem, mas as de nível baixo menos: senão sumiriam
		var size := (_size * _ring.w + 0.4 * (1 - _ring.w)) * beat
		for i in 4:
			var on := flying or i <= mini(_tail, _max_tail)
			_parts[i].visible = on
			if not on: continue
			var a := _angle - i * 0.34 * side
			var v := sin(a) * _ring.y
			var at := mid + Vector2(cos(a) * (26 + _ring.x + _size * 5), v).rotated(_ring.z)
			var front := v > 0 or flying
			var big := 1.0
			if flying: # cada pedaço do rastro sai um pouco depois do outro
				var k := -(cos(PI * clampf(fly * 1.35 - i * 0.12, 0, 1)) - 1) / 2
				at = (at.lerp(_to.call(), k) if out else (_from if _from != null else h + Vector2(0, -26)).lerp(at, k)) - Vector2(0, sin(k * PI) * 24)
				big = 1 + 0.5 * k if out else (1.5 - 0.5 * k) * minf(1, fly * 7)
			_parts[i].position = at
			_parts[i].scale = Vector2.ONE * size * big * (1.5 if i == 0 else 0.95 - 0.2 * i) * 0.25
			_parts[i].z_index = z + 2 if front else z - 15
			if i == 0:
				_core.position = at
				_core.scale = Vector2.ONE * size * big / 1.6
				_core.z_index = z + 3 if front else z - 14

## Todos os mascotes de um jogador na tela: o que acompanha e uma essência para cada guardado.
class Crew extends Node2D:
	var pet: Pet
	var orbs := {} ## id -> Orb
	var leaving: Array[Orb] = [] ## essências voando para virar mascote
	var world: World
	## As essências seguem o herói quadro a quadro: ele anda na física (60 por segundo) e aqui a posição é
	## suavizada como a do desenho dele. Seguindo a física direto, tremiam em telas de 90 e 120 Hz.
	var hero: Node2D
	var light := false ## dos outros jogadores, com vários: sem rastro, para o celular dar conta de muita gente
	var _was := Vector2.ZERO
	var _at := Vector2.ZERO
	var _clock := randf() * 6000 ## um relógio só para todas: a roda nunca dá saltos

	static func make(w: World, who: Node2D, others: bool) -> Crew:
		var c := Crew.new()
		c.world = w
		c.hero = who
		c.light = others
		c._was = who.position
		c._at = who.position
		c.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		w.add_child(c)
		return c

	## Quem acompanha (ou null) e quem está guardado ([id, nível]). O que mudou se transforma na tela: mascote vira
	## essência, essência vira mascote, um aparece ou some. `calm`: já estavam ali. Devolve se algo mudou.
	func show_pets(out: Variant, away: Array, facing: int, calm := false) -> bool:
		var changed := false
		var stay := {}
		for a in away: stay[a[0]] = int(a[1])
		if pet and pet.id != out:
			changed = true
			_store(pet, stay, calm)
			pet = null
		for id in orbs.keys():
			if stay.has(id) or id == out: continue
			changed = true
			if not calm: world._pet_pop(orbs[id].core_at(), Pet.COLORS[id])
			orbs[id].queue_free()
			orbs.erase(id)
		if Pet.row_of(out) >= 0 and not pet:
			changed = true
			_call(out, facing, calm)
		for id in stay:
			if orbs.has(id): orbs[id].level = stay[id]
			else:
				var fresh := _add(id, stay[id])
				if not fresh: continue
				changed = true
				if not calm: fresh.arrive(null)
		return changed

	func _store(old: Pet, stay: Dictionary, calm: bool) -> void:
		var c: Color = Pet.COLORS[old.id]
		var at := old.center()
		# guardado de novo enquanto a essência ainda voava até ele: ela volta de onde está
		for o in leaving.duplicate():
			if o.id != old.id: continue
			at = o.core_at()
			_drop(o)
		var orb: Orb = _add(old.id, stay[old.id]) if stay.has(old.id) else null
		if calm:
			old.queue_free()
			return
		if orb: orb.arrive(at, true)
		if old.grow >= 0.3: world.fx.gather(func(): return at, c, Pet.CONDENSE)
		var w := world
		var ref: WeakRef = weakref(orb) if orb else null # pode ser trocada de novo no meio
		old.condense(func():
			w._pet_pop(at, c)
			if ref and ref.get_ref(): ref.get_ref().go())

	func _call(id: String, facing: int, calm: bool) -> void:
		var next := Pet.make(id, hero.position, facing, 85 if light else 95)
		world.add_child(next)
		pet = next
		var orb: Orb = orbs.get(id)
		orbs.erase(id)
		if calm:
			if orb: orb.queue_free()
			return
		next.emerge(Pet.LEAVE)
		var w := world
		next.born.connect(func(): w._pet_pop(next.center(), Pet.COLORS[id]))
		if orb:
			orb.leave(next.center)
			leaving.append(orb)
		else: world.fx.gather(next.center, Pet.COLORS[id], Pet.LEAVE)

	## No anel com menos gente, para a roda ficar equilibrada.
	func _add(id: Variant, lv: int) -> Orb:
		var right := orbs.values().filter(func(o): return o.side == 1).size()
		var o := Orb.make(id, lv, hero.z_index, 1 if right * 2 <= orbs.size() else -1)
		if not o: return null
		orbs[id] = o
		add_child(o)
		_steer(0, o)
		o.place(_at, _clock, 0)
		return o

	## Uma só passa deitada; com mais, são dois anéis cruzados.
	func _steer(d: float, only: Orb = null) -> void:
		var n := orbs.size()
		var tail := 3 if n <= 1 else 0 if light else 2 if n <= 4 else 1
		for side in [1, -1]:
			var l := orbs.values().filter(func(o): return o.side == side)
			var ring := Vector4(0, 9, 0, 1) if n <= 1 else Vector4(4 + n, 10, side * 0.42, 1.05 - 0.05 * n)
			for i in l.size():
				if only == null or l[i] == only: l[i].steer(side * _clock / 620 + i * TAU / l.size(), ring, d, tail)

	func _drop(o: Orb) -> void:
		leaving.erase(o)
		o.queue_free()

	# roda depois do mundo, com o herói já no lugar deste passo
	func _physics_process(_d: float) -> void:
		if not is_instance_valid(hero): return
		_was = _at
		_at = hero.position
		if _was.distance_to(_at) > 200: _was = _at # portal ou teleporte

	func _process(d: float) -> void:
		_clock += d * 1000
		if orbs.is_empty() and leaving.is_empty(): return
		var h := _was.lerp(_at, Engine.get_physics_interpolation_fraction())
		_steer(d)
		for o in orbs.values(): o.place(h, _clock, d)
		for o in leaving.duplicate():
			o.drift(o.side * d * 1000 / 620)
			o.place(h, _clock, d)
			if o.done(): _drop(o)

	func close() -> void:
		if pet: pet.queue_free()
		pet = null
		queue_free()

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
