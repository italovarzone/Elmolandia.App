extends Node
## Tabelas do jogo (exportadas da versão web) e tradução dos textos.

const TILE := 32.0
const GAME_H := 540.0
const GROUND_ROW := 15
const GRAVITY := 1100.0
const PHASES := 48
const FAR_PHASE := 22 ## daqui em diante são as regiões distantes, além do nível 100
const AREAS := 6
const BOSS_PHASES := [5, 10, 15, 20, 21, 24, 27, 30, 33, 36, 39, 42, 45, 48]
const MAX_LEVEL := 1000
const HELMET_ORDER := ["guerreiro", "arqueiro", "mago"]
const GEAR_SLOTS := ["arma", "elmo", "peitoral", "shorts", "bota"]
const SET_DAMAGE := 0.1
const SET_HP := 0.1
const POINTS_PER_LEVEL := 3
const LIFE_STEAL_CAP := 0.04
const BAG_SIZE := 24
const BIG_BAG_SIZE := 36 ## com a Mochila maior, da Loja
const BANK_SIZE := 36
const MARKET_TILE := 51

const MAX_ACTIVE_QUESTS := 3
const MAX_QUEST_OFFERS := 5
const QUEST_FIRST_OFFER_MS := 20000.0
const QUEST_OFFER_MS := 120000.0
const QUEST_KINDS := ["caca", "dupla", "limpeza", "coleta", "chefe", "ouro", "intacto", "jornada"]

var zones: Dictionary
var ambience: Dictionary ## por fase: cores do dia e folha de desenhos do cenário
var villages: Dictionary
var art: Dictionary
var atlas: Dictionary
var life_growth: Array ## quantas vezes a vida cresce do nível 100 em diante (balance.ts)
var strips: Dictionary ## linhas usadas de cada camada do fundo

var names: Dictionary
var monsters: Dictionary
var archetypes: Dictionary
var phases: Array
var items: Dictionary
var gear: Dictionary
var kits: Dictionary
var slot_label: Dictionary
var powers: Dictionary
var helmets: Dictionary
var npcs: Dictionary
var attributes: Array
var stories: Dictionary
var vendors: Dictionary
var tips: Array
var changelog: Array
var help: Array
var looks: Array
var village_texts: Dictionary
var stalls: Array

var _dicts: Dictionary
var _dict: Dictionary
var _server: Array = []
var _quests := {}

func _init() -> void:
	var w: Dictionary = read_json("res://data/mundo.json")
	zones = w.zones
	ambience = w.ambience
	villages = w.villages
	art = w.art
	life_growth = w.lifeGrowth
	atlas = read_json("res://data/atlas.json")
	strips = read_json("res://data/faixas.json")
	_dicts = read_json("res://data/dic.json")

func _enter_tree() -> void:
	load_lang()

static func read_json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func load_lang() -> void:
	var l: Dictionary = read_json("res://data/lang_%s.json" % Settings.lang)
	names = l.names
	monsters = l.monsters
	archetypes = l.archetypes
	phases = l.phases
	items = l.items
	gear = l.gear
	kits = l.kits
	slot_label = l.slots
	powers = l.powers
	helmets = l.helmets
	npcs = l.npcs
	attributes = l.attributes
	stories = l.stories
	vendors = l.vendors
	tips = l.tips
	changelog = l.changelog
	help = l.help
	looks = l.looks
	village_texts = l.villages
	stalls = l.stalls
	_dict = _dicts.get(Settings.lang, {})
	_quests.clear()
	_server.clear()
	for k in l.server:
		var r := RegEx.create_from_string(k.src)
		_server.append([r, k.fields, k.out])

## Texto no idioma do jogador, com os {campos} preenchidos. Sem tradução, fica em português.
func t(text: String, vars: Dictionary = {}) -> String:
	var out: String = _dict.get(text, text)
	for k in vars:
		var v = vars[k]
		out = out.replace("{%s}" % k, num(v) if v is float and v == floorf(v) else str(v))
	return out

## Traduz uma mensagem do servidor; frase desconhecida fica como veio.
func server_text(text: String) -> String:
	for k in _server:
		var m: RegExMatch = k[0].search(text)
		if m:
			var out: String = k[2]
			for i in k[1].size():
				out = out.replace("{%s}" % k[1][i], m.get_string(i + 1))
			return out
	return text

func num(v: float) -> String:
	return big(v)

## Número com separador de milhar do idioma.
## Achado que merece festa: qualquer peça de equipamento e a Poção Pet.
static func is_rare(id: String) -> bool:
	return id.begins_with("eq_") or id == "pocao_pet"

## Chance para ler, com dois algarismos: "15%", "1,5%", "0,021%".
func chance(c: float) -> String:
	var v := c * 100
	var places := clampi(1 - floori(log(v) / log(10) + 1e-9), 0, 4)
	var s := String.num(v, places).trim_suffix(".0")
	return (s if Settings.lang == "en" else s.replace(".", ",")) + "%"

func big(v: float) -> String:
	var s := str(absi(int(v)))
	var sep := "," if Settings.lang == "en" else "."
	var out := ""
	while s.length() > 3:
		out = sep + s.right(3) + out
		s = s.left(s.length() - 3)
	return ("-" if v < 0 else "") + s + out

func game_name() -> String:
	return "Elmolândia" if Settings.lang == "pt" else "Elmolandia"

# ---------- zonas ----------

func area_id(phase: int, area: int) -> String:
	return "fase_%d_%d" % [phase, area]

func zone_name(id: String) -> String:
	return names[normalize_zone(id)].name

func phase_name(p: int) -> String:
	return phases[p - 1].name

func phase_of(id: String) -> int:
	return int(zones[id].phase) if zones.has(id) else 0

func area_of(id: String) -> int:
	return int(zones[id].get("area", 0)) if zones.has(id) else 0

func normalize_zone(id: Variant) -> String:
	if id is String:
		if zones.has(id):
			return id
		if id == "gruta":
			return "fase_3_1"
		if zones.has(id + "_1"):
			return id + "_1"
	return "fase_1_1"

# ---------- progressão ----------

func xp_to_next(level: int) -> int:
	return floori(25.0 * pow(level, 1.55))

## Parte da experiência que um monstro rende pela diferença de nível; nas terras distantes os níveis contam menos.
func xp_factor(hero: int, monster: int, phase: int) -> float:
	var gap := (hero - monster) * (0.25 if phase >= FAR_PHASE else 1.0)
	return clampf(1 - (gap - 3) * 0.15, 0.2, 1.2)

## Faixa de níveis do kit: "30" ou "105 a 175" (nas regiões distantes, cada peça pede um).
func kit_levels(helmet: String, tier: int) -> String:
	var l := GEAR_SLOTS.map(func(s): return int(gear["eq_%s_%d_%s" % [helmet, tier, s]].level))
	return str(l.min()) if l.min() == l.max() else t("{a} a {b}", {"a": l.min(), "b": l.max()})

## A peça que cai para este herói: metade das de outra classe vem na versão da classe dele.
func own_drop(item: String, helmet: String) -> String:
	if not gear.has(item) or gear[item].helmet == helmet or randf() >= 0.5: return item
	var own := "eq_%s_%d_%s" % [helmet, int(gear[item].tier), gear[item].slot]
	return own if gear.has(own) else item

func power_level_cost(level: int) -> int:
	return 1 + 3 * floori((level - 1) / 5.0)

func power_points_between(from: int, to: int) -> int:
	var sum := 0
	for l in range(from + 1, to + 1):
		sum += power_level_cost(l)
	return sum

func power_stats(id: String, level: int) -> Dictionary:
	return powers[id].stats[clampi(level, 1, 100) - 1]

func power_desc(id: String, level: int) -> String:
	return powers[id].desc[clampi(level, 1, 100) - 1]

func active_power(helmet: String, key: String) -> Dictionary:
	for p in powers.values():
		if p.helmet == helmet and p.kind == "ativo" and p.get("key", "") == key:
			return p
	return {}

func respec_cost(levels: int) -> int:
	return 40 + levels * 10

func defense_mult(points: float) -> float:
	return 60.0 / (60.0 + points)

func shop_price(id: String, phase: int) -> int:
	# o que cura uma fração da vida sobe mais depressa: continua valendo a pena em qualquer nível
	var n := maxi(0, phase - 1)
	var k := 1.0 + 0.35 * n + 0.05 * n * n if items[id].get("healPct") else 1.0 + 0.25 * n
	return roundi(float(items[id].get("price", 0)) * k)

# ---------- missões ----------

var _seed := 0

func _roll(n: int) -> int:
	_seed = (_seed * 1664525 + 1013904223) & 0xffffffff
	return (_seed >> 8) % n

func _between(lo: int, hi: int) -> int:
	return lo + _roll(hi - lo + 1)

func _pick(list: Array) -> Variant:
	return list[_roll(list.size())]

func species_of(phase: int) -> Array:
	var out := []
	for id in phases[phase - 1].monsters:
		if not monsters[id].boss:
			out.append(monsters[id])
	return out

## Monta a missão a partir do id (g<lugar>_<tipo>_<semente>); vazio se o id não vale.
func quest(id: String) -> Dictionary:
	if _quests.has(id):
		return _quests[id]
	var p := id.split("_")
	if p.size() != 3 or not p[0].begins_with("g") or not p[2].is_valid_int() or p[2].length() > 7:
		return {}
	var phase := p[0].substr(1).to_int()
	var kind := p[1]
	if phase < 1 or phase > PHASES or not kind in QUEST_KINDS or p[2].begins_with("-"):
		return {}
	if kind == "dupla" and species_of(phase).size() < 2:
		return {}
	if kind == "chefe" and not phase in BOSS_PHASES:
		return {}
	var q := _build_quest(id, phase, kind, p[2].to_int())
	_quests[id] = q
	return q

func _build_quest(id: String, phase: int, kind: String, seed_: int) -> Dictionary:
	_seed = seed_
	var place := phase_name(phase)
	var species := species_of(phase)
	var level: int = species[0].level
	var avg_xp := 0.0
	for m in species:
		avg_xp += m.xp
	avg_xp /= species.size()
	var scale := floori(phase / 3.0)
	var title := ""
	var text := ""
	var goal := 1
	var mons := []
	var item := ""
	var source := ""
	var effort := 10.0
	var gold_share := 1.0
	match kind:
		"caca":
			var m = _pick(species)
			goal = _between(6, 14) + scale
			mons = [m.id]
			title = _pick([t("Caçada: {name}", {"name": m.name}), t("Recompensa por {name}", {"name": m.name}), t("Fora daqui, {name}!", {"name": m.name})])
			text = _pick([
				t("Monstros do tipo {name} estão atacando quem passa por {place}. Derrote {n} deles.", {"name": m.name, "place": place, "n": goal}),
				t("Um viajante pagou para tirar {name} do caminho. Derrote {n}.", {"name": m.name, "n": goal}),
			])
			effort = goal
		"dupla":
			var a = _pick(species)
			var rest := species.filter(func(m): return m.id != a.id)
			var b = _pick(rest)
			goal = _between(10, 18) + scale
			mons = [a.id, b.id]
			title = t("Praga dupla")
			text = t("{a} e {b} estão tomando conta de {place}. Derrote {n} deles, de qualquer um dos dois.", {"a": a.name, "b": b.name, "place": place, "n": goal})
			effort = goal
		"limpeza":
			goal = _between(15, 30) + scale
			title = _pick([t("Limpeza de {place}", {"place": place}), t("Estrada segura"), t("Batida da guarda")])
			text = t("Mostre que {place} é seguro: derrote {n} monstros quaisquer daqui.", {"place": place, "n": goal})
			effort = goal
		"coleta":
			var m = _pick(species)
			item = m.drops[0].item
			source = m.id
			goal = _between(2, 4) + floori(phase / 6.0)
			title = _pick([t("Encomenda da vila"), t("Pedido do mercador"), t("Material para a guarda")])
			text = t("Precisam de {n} × {item}. Esse material cai de {name} em {place}.", {"n": goal, "item": items[item].name, "name": m.name, "place": place})
			effort = goal * 4
		"chefe":
			var boss = monsters["chefe_%d" % phase]
			mons = [boss.id]
			title = t("Derrube {name}", {"name": boss.name})
			text = t("{name} domina o fim de {place}. Acabe com esse reinado (ajudar outro jogador também vale).", {"name": boss.name, "place": place})
			effort = 40
		"ouro":
			var avg_gold := 0.0
			for m in species:
				avg_gold += (m.gold[0] + m.gold[1]) / 2.0
			avg_gold /= species.size()
			effort = _between(10, 20)
			goal = maxi(10, roundi(avg_gold * effort))
			title = _pick([t("Bolsos cheios"), t("Tesouro da estrada")])
			text = t("Recolha {n} moedas dos monstros que caírem. A bolsa é sua, e a guarda ainda paga um extra.", {"n": goal})
			gold_share = 0.5
		"intacto":
			goal = _between(3, 6)
			title = _pick([t("Sem um arranhão"), t("Mão firme")])
			text = t("Derrote {n} monstros de {place} seguidos sem levar nenhum golpe. Apanhou, a contagem zera.", {"n": goal, "place": place})
			effort = goal * 3
		"jornada":
			title = _pick([t("Mensageiro"), t("Patrulha até o fim")])
			text = t("Leve um recado até o portal do fim de {place}. Basta chegar ao último trecho do caminho.", {"place": place})
			effort = 8
	var potion := "pocao_grande" if phase >= 10 else "pocao_vida"
	var its := []
	if kind == "chefe":
		its = [{"id": "pocao_grande", "qty": 3}]
	elif _roll(2):
		var pid := potion if _roll(2) else "pocao_mana"
		its = [{"id": pid, "qty": _between(1, 2)}]
	return {
		"id": id, "phase": phase, "kind": kind, "title": title, "text": text, "goal": goal, "monsters": mons, "item": item, "source": source,
		"reward": {"gold": floori((20 + level * 9) * effort * gold_share / 20.0 + 0.5), "xp": floori(avg_xp * effort * 0.4 + 0.5), "items": its},
	}

## Gera uma missão para o lugar, evitando repetir os tipos em `avoid` enquanto houver outros.
func roll_quest(phase: int, area: int, avoid: Array) -> Dictionary:
	var kinds := ["caca", "limpeza", "coleta", "ouro", "intacto"]
	if species_of(phase).size() > 1:
		kinds.append("dupla")
	if phase in BOSS_PHASES:
		kinds.append("chefe")
	if area < AREAS:
		kinds.append("jornada")
	var fresh := kinds.filter(func(k): return not k in avoid)
	var from := fresh if fresh.size() else kinds
	return quest("g%d_%s_%d" % [phase, from.pick_random(), randi_range(0, 9999998)])

func quest_counts(q: Dictionary, monster: String) -> bool:
	if q.kind in ["coleta", "ouro", "jornada"]:
		return false
	if q.monsters.size():
		return monster in q.monsters
	var m = monsters.get(monster)
	return m != null and int(m.phase) == q.phase and not m.boss

# ---------- sorteio com semente (igual ao Phaser) ----------

class Rng:
	var c := 1.0
	var s0 := 0.0
	var s1 := 0.0
	var s2 := 0.0
	var n := 4022871197.0

	func _init(seed_: String) -> void:
		s0 = _hash(" ")
		s1 = _hash(" ")
		s2 = _hash(" ")
		s0 -= _hash(seed_)
		if s0 < 0: s0 += 1
		s1 -= _hash(seed_)
		if s1 < 0: s1 += 1
		s2 -= _hash(seed_)
		if s2 < 0: s2 += 1

	static func u32(x: float) -> float:
		return fposmod(floorf(x) if x >= 0 else ceilf(x), 4294967296.0)

	func _hash(d: String) -> float:
		for i in d.length():
			n += d.unicode_at(i)
			var h := 0.02519603282416938 * n
			n = u32(h)
			h -= n
			h *= n
			n = u32(h)
			h -= n
			n += h * 4294967296.0
		return u32(n) * 2.3283064365386963e-10

	func _rnd() -> float:
		var x := 2091639.0 * s0 + c * 2.3283064365386963e-10
		c = floorf(x)
		s0 = s1
		s1 = s2
		s2 = x - c
		return s2

	func frac() -> float:
		return _rnd() + floorf(_rnd() * 2097152.0) * 1.1102230246251565e-16

	func between(a: int, b: int) -> int:
		return floori(frac() * (b - a + 1) + a)
