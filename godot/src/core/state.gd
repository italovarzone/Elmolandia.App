extends Node
## Estado do personagem em jogo. O formato do save é o mesmo da versão web:
## o mesmo personagem pode ser jogado no navegador e no celular.

signal changed
signal helmet_changed
signal gear_changed
signal pet_changed
signal pet_level(level: int, id: String, before: int)
signal message(text: String, color: Color)
signal quest_offer(q: Dictionary)
signal rewarded(gold: int, xp: int, items: Array) ## recompensa de missão entregue
signal synced(text: String)

const MAX_POCKET_GOLD := 1000000000

var data: Dictionary
var character := {"id": "", "name": "", "helmet": "guerreiro", "appearance": {}}
var hp := 0.0
var mp := 0.0
var online := false
var last_mp_spent := -1.0e9
var _save_at := -1.0
var _vitals := false
var _pushing := false
var _dirty := false
var _quest_place := 0
var _quest_timer := 0.0
var _emit := false

func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)

func _ready() -> void:
	character.appearance = default_look()
	data = fresh("guerreiro")

func _process(_d: float) -> void:
	if _emit:
		_emit = false
		changed.emit()
	if _save_at > 0 and _now() >= _save_at and not _pushing:
		push_remote()

func _now() -> float:
	return Time.get_ticks_msec()

func touch() -> void:
	_emit = true

func say(text: String, color: Variant = Color.WHITE) -> void:
	message.emit(text, Color(color))

# ---------- aparência ----------

static func default_look() -> Dictionary:
	return {"skin": 0, "hair": 0, "hairColor": 1, "eyes": 0, "eyeColor": 0, "brows": 1, "beard": 0, "glasses": 0, "outfit": 0, "tunic": 0, "pants": 0, "boots": 0, "cape": 0}

func clamp_look(a: Variant) -> Dictionary:
	var out := default_look()
	if a is Dictionary:
		for f in Db.looks:
			var v = a.get(f.key)
			if (v is float or v is int) and v >= 0 and v < f.options.size():
				out[f.key] = int(v)
	return out

func random_look() -> Dictionary:
	var out := default_look()
	for f in Db.looks:
		out[f.key] = randi() % f.options.size()
	if randf() < 0.5: out.glasses = 0
	if randf() < 0.4: out.beard = 0
	if randf() < 0.4: out.cape = 0
	return out

# ---------- save ----------

func _bag(n: int) -> Array:
	var a := []
	a.resize(n)
	return a

func fresh(helmet: String) -> Dictionary:
	var inv := _bag(Db.BAG_SIZE)
	inv[0] = {"id": "pocao_vida", "qty": 3}
	inv[1] = {"id": "pocao_mana", "qty": 1}
	var attrs := {}
	for a in Db.attributes:
		attrs[a.id] = 0
	return {
		"gold": 20, "owned": [helmet], "current": helmet,
		"progress": {"guerreiro": {"level": 1, "xp": 0}, "arqueiro": {"level": 1, "xp": 0}, "mago": {"level": 1, "xp": 0}},
		"zone": "tutorial", "attributes": attrs, "powers": {}, "inventory": inv, "quick": ["pocao_vida", "pocao_mana"],
		"bank": {"gold": 0, "items": _bag(Db.BANK_SIZE)}, "kills": {}, "quests": {"active": {}, "offers": [], "count": 0},
		"portals": [], "met": [], "pets": {}, "txApplied": [], "equipment": {"guerreiro": {}, "arqueiro": {}, "mago": {}}, "updatedAt": 0,
	}

static func _int(v: Variant, def := 0) -> int:
	return int(v) if v is float or v is int else def

func _slots(src: Variant, n: int) -> Array:
	var out := _bag(n)
	if src is Array:
		for i in mini(n, src.size()):
			var s = src[i]
			if s is Dictionary and Db.items.has(s.get("id")) and _int(s.get("qty")) > 0:
				out[i] = {"id": s.id, "qty": int(s.qty)}
	return out

func normalize(p: Variant, helmet: String) -> Dictionary:
	var d := fresh(helmet)
	if not p is Dictionary or p.is_empty():
		return d
	d.gold = maxi(0, _int(p.get("gold"), 20))
	var owned = p.get("owned")
	if owned is Array and owned.size():
		d.owned = owned.filter(func(h): return h in Db.HELMET_ORDER)
	if p.get("current") in Db.HELMET_ORDER:
		d.current = p.current
	for h in Db.HELMET_ORDER:
		var pr = p.get("progress", {}).get(h)
		if pr is Dictionary:
			d.progress[h] = {"level": clampi(_int(pr.get("level"), 1), 1, Db.MAX_LEVEL), "xp": maxi(0, _int(pr.get("xp")))}
	for a in d.attributes:
		d.attributes[a] = maxi(0, _int(p.get("attributes", {}).get(a)))
	d.updatedAt = _int(p.get("updatedAt"))
	if p.get("inventory") is Array:
		d.inventory = _slots(p.inventory, Db.BIG_BAG_SIZE if p.inventory.size() >= Db.BIG_BAG_SIZE else Db.BAG_SIZE)
	var quick = p.get("quick")
	if quick is Array:
		for i in 2:
			if i < quick.size() and Db.items.has(quick[i]):
				d.quick[i] = quick[i]
	var bank = p.get("bank")
	if bank is Dictionary:
		d.bank = {"gold": maxi(0, _int(bank.get("gold"))), "items": _slots(bank.get("items"), Db.BANK_SIZE)}
	# poderes não passam do nível da classe: o excedente volta como ponto livre
	for id in p.get("powers", {}):
		if not Db.powers.has(id):
			continue
		var bought := _int(p.powers[id])
		if bought <= 0:
			continue
		var def: Dictionary = Db.powers[id]
		var start := 1 if def.get("base", false) else 0
		d.powers[id] = mini(bought, maxi(0, mini(int(def.maxLevel), d.progress[def.helmet].level) - start))
	for h in Db.HELMET_ORDER:
		var eq = p.get("equipment", {}).get(h)
		if eq is Dictionary:
			for slot in Db.GEAR_SLOTS:
				var id = eq.get(slot)
				if id is String and Db.gear.has(id) and Db.gear[id].helmet == h and Db.gear[id].slot == slot:
					d.equipment[h][slot] = id
	d.zone = Db.normalize_zone(p.get("zone"))
	var spot = p.get("spot")
	if spot is Dictionary and d.zone == p.get("zone") and spot.has("x") and spot.has("y"):
		d.spot = {"x": _int(spot.x), "y": _int(spot.y)}
	var q = p.get("quests")
	if q is Dictionary:
		d.quests.count = _int(q.get("count")) + (q.done.size() if q.get("done") is Array else 0)
		if q.get("active") is Dictionary:
			for id in q.active:
				var def := Db.quest(id)
				if def:
					d.quests.active[id] = clampi(_int(q.active[id]), 0, def.goal)
		if q.get("offers") is Array:
			d.quests.offers = q.offers.filter(func(id): return id is String and not Db.quest(id).is_empty() and not d.quests.active.has(id)).slice(-Db.MAX_QUEST_OFFERS)
	for id in p.get("kills", {}):
		if Db.monsters.has(id) and _int(p.kills[id]) > 0:
			d.kills[id] = int(p.kills[id])
	if p.get("pets") is Dictionary:
		for id in p.pets:
			var x = p.pets[id]
			if Pet.row_of(id) >= 0 and x is Dictionary:
				d.pets[id] = {"level": clampi(_int(x.get("level"), 1), 1, Pet.MAX_LEVEL), "xp": maxi(0, _int(x.get("xp")))}
				if x.get("hp") != null: d.pets[id].hp = maxi(0, _int(x.hp))
				if x.get("name") is String: d.pets[id].name = x.name
	if p.get("portals") is Array:
		d.portals = p.portals.filter(func(x): return x is String)
	if p.get("met") is Array:
		d.met = p.met.filter(func(x): return Db.npcs.has(x))
	if p.get("txApplied") is Array:
		d.txApplied = p.txApplied.slice(-50)
	if p.get("marketFrom") is String:
		d.marketFrom = p.marketFrom
	if p.get("vitals") is Dictionary:
		d.vitals = {"hp": _int(p.vitals.get("hp")), "mp": _int(p.vitals.get("mp"))}
	return d

func _local_path(id: String) -> String:
	return "user://save-%s.json" % id.validate_filename()

func load_character(id: String, helmet := "") -> Dictionary:
	var r := await Api.get_character(id)
	if not r.ok:
		return r
	var full: Dictionary = r.data
	_frozen = false
	character = {"id": str(full.id), "name": full.name, "helmet": full.helmet, "appearance": clamp_look(full.get("appearance")), "pet": full.get("pet"), "petAway": full.get("petAway") == true}
	data = normalize(full.get("save"), full.helmet)
	var from_local := false
	if FileAccess.file_exists(_local_path(id)):
		var l = JSON.parse_string(FileAccess.get_file_as_string(_local_path(id)))
		# outro aparelho salvou por último: a cópia daqui é progresso velho, seja qual for o relógio
		if full.get("ownCopy") == false: DirAccess.remove_absolute(_local_path(id))
		elif l is Dictionary and _int(l.get("updatedAt")) > data.updatedAt:
			data = normalize(l, full.helmet)
			from_local = true
	# comprada: vale para todos os personagens, e também para uma cópia local de antes da compra
	perks = full.perks if full.get("perks") is Array else []
	_bonus_frame = -1
	if "mochila" in perks: _grow_bag()
	if helmet != "" and helmet != data.current and helmet in data.owned:
		data.current = helmet
		from_local = true
	online = true
	var v = data.get("vitals")
	if v is Dictionary and v.hp > 0:
		hp = minf(v.hp, max_hp)
		mp = clampf(v.mp, 0, max_mp)
	else:
		hp = max_hp
		mp = max_mp
	_quest_place = 0
	if from_local:
		save()
	sync_transfers()
	touch()
	return r

## Abre os espaços da Mochila maior. Devolve se mudou algo.
func _grow_bag() -> bool:
	if data.inventory.size() >= Db.BIG_BAG_SIZE: return false
	data.inventory.resize(Db.BIG_BAG_SIZE)
	return true

## Vantagens da conta, como a Loja informou.
func set_perks(owned: Array) -> void:
	if character.id == "": return
	var before := pets
	perks = owned
	_bonus_frame = -1
	if "mochila" in owned and _grow_bag():
		save()
		touch()
	# mascote novo na conta: entra na roda
	if pets != before:
		pet_changed.emit()
		touch()

var perks := [] ## vantagens da conta (mascotes, mochila, teleporte)

## Os mascotes deste jogador: os comprados na conta.
var pets: Array:
	get: return Pet.LIST.map(func(p): return p[0]).filter(func(id): return id == character.get("pet") or "pet_" + id in perks)

## O que está acompanhando (só um por vez), de pé, ou null.
var pet_out: Variant:
	get: return character.pet if Pet.row_of(character.get("pet")) >= 0 and character.get("petAway") != true and not pet_down else null

## Os guardados, de pé: cada um é uma essência em volta do herói.
var pets_away: Array:
	get:
		var out = pet_out
		return pets.filter(func(id): return id != out and pet_of(id).hp > 0)

var _bonus := {}
var _bonus_frame := -1 ## as contas do herói rodam muitas vezes por quadro: a soma é feita uma vez em cada

## Pontos de atributo que os mascotes somam ao herói.
var pet_bonus: Dictionary:
	get:
		if _peek or character.get("id", "") == "": return {}
		if _bonus_frame == Engine.get_process_frames(): return _bonus
		_bonus_frame = Engine.get_process_frames()
		_bonus = {}
		var out = pet_out
		for id in pets_away + ([out] if out != null else []):
			var a := Pet.attrs(id, pet_of(id).level, id != out)
			for k in a: _bonus[k] = _bonus.get(k, 0) + a[k]
		return _bonus

## O laço com quem acompanha: aumento do dano e da vida máxima, em fração.
var pet_bond: float:
	get:
		if _peek or character.get("id", "") == "": return 0.0
		var out = pet_out
		return Pet.bond(pet_of(out).level) / 100 if out != null else 0.0

func set_pet(pet: Variant, away := false) -> void:
	character.pet = pet
	character.petAway = away
	_bonus_frame = -1
	hp = minf(hp, max_hp)
	pet_changed.emit()
	touch()

## Escolhe o mascote e o modo no servidor; null deixa em casa. Devolve o erro, ou vazio.
func choose_pet(pet: Variant, away := false) -> String:
	var id: String = character.id
	var r := await Api.request(Api.POST, "/characters/%s/pet" % id, {"pet": pet, "away": away}, 15)
	if not r.ok: return str(r.error)
	if character.id == id: set_pet(r.data.pet, r.data.get("away") == true)
	return ""

func pet_of(id: Variant) -> Dictionary:
	var p: Dictionary = data.pets.get(id, {"level": 1, "xp": 0})
	var top := Pet.max_hp(id, p.level)
	var out := p.duplicate()
	out.hp = mini(top, p.get("hp", top))
	return out

## O nome que o jogador deu, ou o da espécie.
func pet_name(id: Variant) -> String:
	var own: String = data.pets.get(id, {}).get("name", "")
	return own if own else t(Pet.LIST[Pet.row_of(id)][1]) if Pet.row_of(id) >= 0 else ""

## Dá nome ao mascote; vazio volta ao da espécie.
func rename_pet(id: String, name_: String) -> void:
	var p := pet_of(id)
	p.name = name_
	data.pets[id] = p
	save()
	touch()

## Fração da vida do mascote.
func pet_life_of(id: Variant) -> float:
	var p := pet_of(id)
	return float(p.hp) / Pet.max_hp(id, p.level)

## O mascote da vez está desmaiado: não aparece, não ajuda e não aprende até a Poção Pet.
var pet_down: bool:
	get: return character.get("pet") != null and pet_of(character.pet).hp <= 0

## Muda a vida de um mascote (negativo = dano). Quem desmaiou só volta com revive_pet.
func pet_life(n: float, id: Variant = character.get("pet")) -> void:
	if id == null or pet_of(id).hp <= 0: return
	var p := pet_of(id)
	p.hp = clampi(p.hp + roundi(n), 0, Pet.max_hp(id, p.level))
	data.pets[id] = p
	if p.hp > 0: _vitals_changed()
	else:
		_bonus_frame = -1
		hp = minf(hp, max_hp)
		save()
		pet_changed.emit()
	touch()

## Usa a Poção Pet no mascote desmaiado (o da vez, se não disser qual).
func revive_pet(id: Variant = character.get("pet")) -> Dictionary:
	if Pet.row_of(id) < 0: return {"ok": false, "text": t("Nenhum mascote com você.")}
	var who := {"name": pet_name(id)}
	if pet_of(id).hp > 0: return {"ok": false, "text": t("{name} não está desmaiado. Guarde a poção.", who)}
	if count_item("pocao_pet") <= 0: return {"ok": false, "text": t("{name} desmaiou. O Mercador Bento vende a Poção Pet.", who)}
	var p := pet_of(id)
	p.hp = Pet.max_hp(id, p.level)
	data.pets[id] = p
	remove_item("pocao_pet", 1)
	Sfx.play("drink")
	save()
	_bonus_frame = -1
	pet_changed.emit()
	touch()
	return {"ok": true, "text": t("{name} voltou!", who)}

var _peek := false ## calculando os números de outro jogador: o meu mascote não entra

## Força de uma passiva do mascote que está acompanhando (0 se ele não tem essa, ou está guardado).
func pet_stat(key: String) -> float:
	var id = character.get("pet")
	if id == null or _peek or character.get("petAway") or pet_down: return 0.0
	for p in Pet.PASSIVES.get(id, []):
		if p[0] == key: return Pet.at_level(p[3], p[4], pet_of(id).level)
	return 0.0

var _pet_crumbs := {} ## fração de experiência de cada um que ainda não fechou 1 ponto

## Quem acompanha aprende tudo; cada guardado, uma parte.
func _pet_xp(n: int) -> void:
	var out = pet_out
	for id in pets_away: _teach(id, n * Pet.AWAY_XP)
	if out != null: _teach(out, n)

func _teach(id: String, n: float) -> void:
	var p := pet_of(id)
	if p.level >= Pet.MAX_LEVEL: return
	var sum: float = _pet_crumbs.get(id, 0.0) + n
	var whole := floori(sum + 0.000001)
	_pet_crumbs[id] = sum - whole
	p.xp += whole
	var before: int = p.level
	while p.level < Pet.MAX_LEVEL and p.xp >= Db.xp_to_next(p.level):
		p.xp -= Db.xp_to_next(p.level)
		p.level += 1
	if p.level >= Pet.MAX_LEVEL: p.xp = 0
	if p.level > before: p.hp = Pet.max_hp(id, p.level)
	data.pets[id] = p
	if p.level > before:
		_bonus_frame = -1
		pet_level.emit(p.level, id, before)

var _frozen := false

## A conta entrou em outro aparelho: nada mais é salvo daqui, nem no celular.
func freeze() -> void:
	_frozen = true
	_save_at = -1.0
	_dirty = false

func save() -> void:
	if character.id == "" or _frozen:
		return
	_stamp()
	_dirty = true
	_save_at = _now() + 1500

func _stamp() -> void:
	# além do teto o servidor recusaria o save inteiro
	data.gold = mini(data.gold, MAX_POCKET_GOLD)
	data.bank.gold = mini(data.bank.gold, MAX_POCKET_GOLD)
	data.vitals = {"hp": ceili(hp), "mp": floori(mp)}
	# sempre depois do save anterior: o relógio deste aparelho pode estar atrás do outro
	data.updatedAt = maxi(int(Time.get_unix_time_from_system() * 1000), data.updatedAt + 1)

func _vitals_changed() -> void:
	if character.id != "" and not _frozen and _save_at < 0:
		_save_at = _now() + 5000

## Grava já (ao sair, trocar de personagem ou o app ir para segundo plano).
func flush() -> void:
	while _pushing:
		await get_tree().process_frame
	if character.id != "" and (_save_at > 0 or _dirty):
		await push_remote()

func push_remote() -> void:
	if _frozen: return
	if _pushing:
		_dirty = true
		_save_at = _now() + 200
		return
	_save_at = -1.0
	_dirty = false
	_pushing = true
	var id: String = character.id
	_stamp()
	var snap: Dictionary = data.duplicate(true)
	# cópia de segurança só enquanto o servidor não confirma: se a conexão cair, nada se perde
	var f := FileAccess.open(_local_path(id), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(snap))
		f.close()
	snap.world = Db.PHASES # diz ao servidor que este aplicativo conhece as regiões distantes
	var r := await Api.put_save(id, snap)
	_pushing = false
	if _frozen: return
	if r.ok:
		DirAccess.remove_absolute(_local_path(id))
		if not online:
			synced.emit(t("Progresso salvo no servidor"))
		online = true
	elif r.status == 429:
		_save_at = _now() + 5000
	else:
		if online:
			synced.emit(t("Sem conexão com o servidor. Tentando de novo..."))
		online = false
		_dirty = true
		_save_at = _now() + 5000

func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_WM_GO_BACK_REQUEST] and data and character.id != "" and is_inside_tree():
		push_remote()

# ---------- trocas ----------

func sync_transfers() -> void:
	var id: String = character.id
	var r := await Api.request(Api.GET, "/characters/%s/transfers" % id)
	if not r.ok or not r.data is Array or r.data.is_empty() or character.id != id:
		return
	for tx in r.data:
		apply_transfer(tx)
	await flush()
	for tx in r.data:
		await Api.request(Api.POST, "/characters/%s/transfers/%s/ack" % [id, tx.id], {})
	await get_tree().create_timer(8).timeout
	for tx in r.data:
		if tx.get("note"):
			say(Db.server_text(tx.note), "#ffcf5a")

## Aplica uma troca no save, uma vez só. O que não couber na mochila vai para o banco.
func apply_transfer(tx: Dictionary) -> bool:
	if tx.id in data.txApplied:
		return false
	data.gold = maxi(0, data.gold + int(tx.gold))
	if data.gold > MAX_POCKET_GOLD:
		data.bank.gold += data.gold - MAX_POCKET_GOLD
		data.gold = MAX_POCKET_GOLD
	for it in tx.items:
		if not Db.items.has(it.id):
			continue
		var n := int(it.qty)
		if n < 0:
			remove_item(it.id, mini(-n, count_item(it.id)))
		else:
			var left := add_item(it.id, n)
			if left > 0:
				_fill(data.bank.items, it.id, left)
	data.txApplied.append(tx.id)
	data.txApplied = data.txApplied.slice(-50)
	save()
	touch()
	return true

func settle_transfer(tx: Dictionary) -> void:
	apply_transfer(tx)
	var id: String = character.id
	await flush()
	await Api.request(Api.POST, "/characters/%s/transfers/%s/ack" % [id, tx.id], {})

func can_receive(give: Array, get_: Array) -> bool:
	var inv: Array = data.inventory.duplicate(true)
	for it in give:
		_take(inv, it.id, int(it.qty))
	for it in get_:
		if not Db.items.has(it.id) or _fill(inv, it.id, int(it.qty)) > 0:
			return false
	return true

# ---------- números ----------

var helmet: Dictionary:
	get: return Db.helmets[data.current]
var progress: Dictionary:
	get: return data.progress[data.current]
var level: int:
	get: return progress.level
var equipped: Dictionary:
	get: return data.equipment[data.current]

func attr(id: String) -> int:
	return data.attributes.get(id, 0)

## Pontos gastos mais os que os mascotes somam: é o que vale nas contas.
func attr_total(id: String) -> int: return attr(id) + pet_bonus.get(id, 0)

func gear_sum(k: String) -> float:
	var s := 0.0
	for id in equipped.values():
		s += float(Db.gear[id].stats.get(k, 0))
	return s

static func gear_key_of(eq: Dictionary) -> String:
	var k := ""
	for slot in Db.GEAR_SLOTS:
		var id = eq.get(slot)
		k += Art.TIERS[int(Db.gear[id].tier)] if id is String and Db.gear.has(id) else "0"
	return k

var gear_key: String:
	get: return gear_key_of(equipped)

## Kit completo: as 5 peças do mesmo kit. Retorna o nível do kit ou 0.
var full_kit: int:
	get:
		var k := gear_key
		return Art.TIERS.find(k[0]) if k[0] != "0" and k == k[0].repeat(5) else 0

var max_hp: float:
	get:
		var b: float = helmet.baseHp + helmet.hpPerLevel * (level - 1) + attr_total("vida") * 12 + gear_sum("hp")
		return roundf(b * (1.0 + Db.SET_HP if full_kit else 1.0) * (1.0 + pet_stat("hp") / 100 + pet_bond))
var max_mp: float:
	get: return roundf(helmet.baseMp + helmet.mpPerLevel * (level - 1) + attr_total("mana") * 8 + gear_sum("mp"))
var attack: float:
	get: return roundf(helmet.baseAtk + helmet.atkPerLevel * (level - 1) + gear_sum("atk"))
const FASTEST := 0.2 ## os ataques por segundo param de crescer aqui; a Agilidade que sobra vira dano, até o triplo
var damage_mult: float:
	get: return (1.0 + attr_total("forca") * 0.04) * clampf((1.0 + attr_total("agilidade") * 0.03) * FASTEST, 1, 3) * (1.0 + Db.SET_DAMAGE if full_kit else 1.0) * (1.0 + pet_bond)
var move_speed: float:
	get: return helmet.speed * (1.0 + minf(0.6, attr_total("velocidade") * 0.02) + passive("pes_leves", "speed") + gear_sum("speed"))
var run_speed: float:
	get: return move_speed * (1.25 + minf(0.2, attr_total("velocidade") * 0.01))
var run_cost: float:
	get: return 5.0 + max_mp * 0.06
var mana_regen: float:
	get: return max_mp * (0.002 + attr_total("recuperacao") * 0.0015) * (1.0 + passive("mente_clara", "regen"))
var jump_power: float:
	get: return helmet.jump * (1.0 + minf(0.15, attr_total("velocidade") * 0.005))
var attack_cooldown_mult: float:
	get: return maxf(FASTEST, 1.0 / (1.0 + attr_total("agilidade") * 0.03))
var crit_chance: float:
	get: return minf(0.75, 0.1 + attr_total("agilidade") * 0.005 + passive("olho_aguia", "crit") + gear_sum("crit") + pet_stat("crit") / 100)
var dash_cooldown_mult: float:
	get: return maxf(0.4, 1.0 - attr_total("agilidade") * 0.015 - passive("pes_leves", "dash"))
var damage_taken_mult: float:
	get: return maxf(0.35, 1.0 - passive("pele_ferro", "reduce") - gear_sum("def")) * Db.defense_mult(attr_total("defesa")) * (1.0 - pet_stat("shell") / 100)
var xp_needed: int:
	get: return Db.xp_to_next(level)

# ---------- pontos ----------

var levels_gained: int:
	get:
		var s := 0
		for h in Db.HELMET_ORDER:
			s += data.progress[h].level - 1
		return s
var attr_points: int:
	get:
		var s := levels_gained * Db.POINTS_PER_LEVEL
		for a in data.attributes.values():
			s -= a
		return s
var power_points: int:
	get:
		var s := levels_gained * Db.POINTS_PER_LEVEL
		for id in data.powers:
			s -= power_spent(id)
		return s

func power_level(id: String) -> int:
	return (1 if Db.powers[id].get("base", false) else 0) + int(data.powers.get(id, 0))

func power_spent(id: String) -> int:
	return Db.power_points_between(1 if Db.powers[id].get("base", false) else 0, power_level(id))

func power_next_cost(id: String) -> int:
	return Db.power_level_cost(power_level(id) + 1)

func passive(id: String, stat: String) -> float:
	var def: Dictionary = Db.powers[id]
	if def.helmet != data.current:
		return 0.0
	var l := power_level(id)
	return float(Db.power_stats(id, l).get(stat, 0)) if l > 0 else 0.0

func add_attribute(id: String) -> bool:
	if attr_points <= 0:
		return false
	var h := max_hp
	var m := max_mp
	data.attributes[id] = attr(id) + 1
	hp += max_hp - h
	mp += max_mp - m
	Sfx.play("attr")
	save()
	touch()
	return true

## Quanto cada classe investe em cada atributo no botão "Melhorar tudo" (proporção).
const PLAN := {
	"guerreiro": {"forca": 3, "vida": 3, "defesa": 2, "agilidade": 1, "velocidade": 1},
	"arqueiro": {"forca": 3, "agilidade": 3, "vida": 2, "defesa": 1, "velocidade": 1},
	"mago": {"forca": 3, "mana": 2, "recuperacao": 2, "vida": 2, "agilidade": 1, "defesa": 1},
}

## Pontos a partir dos quais o atributo quase não rende mais: o botão passa a investir nos outros.
const CAP := {"velocidade": 30, "agilidade": 135, "mana": 250, "recuperacao": 200}
## Para o mago a Agilidade rende antes: a bola de fogo já explode em área.
const CAP_MAGE_AGILITY := 40

## Gasta todos os pontos de atributo conforme a classe. Devolve {atributo: pontos dados}.
func spread_points() -> Dictionary:
	var plan: Dictionary = PLAN[data.current]
	var got := {}
	var h := max_hp
	var m := max_mp
	for i in attr_points:
		# o próximo ponto vai para quem está mais atrás na proporção
		var to := ""
		var low := INF
		for id in plan:
			if attr(id) >= (CAP_MAGE_AGILITY if id == "agilidade" and data.current == "mago" else CAP.get(id, INF)): continue
			var k: float = (attr(id) + 1.0) / plan[id]
			if k < low:
				low = k
				to = id
		data.attributes[to] = attr(to) + 1
		got[to] = got.get(to, 0) + 1
	if got.is_empty(): return got
	hp += max_hp - h
	mp += max_mp - m
	Sfx.play("attr")
	save()
	touch()
	return got

## Gasta os pontos de poder: sempre no poder liberado de menor nível. Devolve {poder: níveis ganhos}.
func learn_all() -> Dictionary:
	var got := {}
	while true:
		var to := ""
		for id in Db.powers:
			if Db.powers[id].helmet != data.current or learn_blocker(id) != "": continue
			if to == "" or power_level(id) < power_level(to): to = id
		if to == "": break
		data.powers[to] = int(data.powers.get(to, 0)) + 1
		got[to] = got.get(to, 0) + 1
	if got.is_empty(): return got
	Sfx.play("learn")
	save()
	touch()
	return got

func can_learn() -> bool:
	return Db.powers.keys().any(func(id): return Db.powers[id].helmet == data.current and learn_blocker(id) == "")

func reset_points(powers: bool) -> bool:
	var cost := Db.respec_cost(levels_gained)
	if data.gold < cost:
		return false
	data.gold -= cost
	if powers:
		data.powers = {}
	else:
		for a in data.attributes:
			data.attributes[a] = 0
		hp = minf(hp, max_hp)
		mp = minf(mp, max_mp)
	save()
	touch()
	return true

## Por que o poder não pode ser aprendido agora (vazio se pode).
func learn_blocker(id: String) -> String:
	var def: Dictionary = Db.powers[id]
	var l := power_level(id)
	var hl: int = data.progress[def.helmet].level
	var hn: String = Db.helmets[def.helmet].name
	if l >= def.maxLevel: return t("Nível máximo")
	if not def.helmet in data.owned: return t("Compre o {name}", {"name": hn})
	if hl < def.unlockLevel: return t("Requer {name} Nv {n}", {"name": hn, "n": int(def.unlockLevel)})
	if l >= hl: return t("Requer Nv {n}", {"n": l + 1})
	if power_points < power_next_cost(id): return t("Faltam pontos ({n})", {"n": power_next_cost(id)})
	return ""

func learn_power(id: String) -> bool:
	if learn_blocker(id) != "":
		return false
	data.powers[id] = int(data.powers.get(id, 0)) + 1
	Sfx.play("learn")
	save()
	touch()
	return true

# ---------- equipamento ----------

func gear_block(id: String) -> String:
	var g: Dictionary = Db.gear[id]
	if g.helmet != data.current: return t("Só para {name}.", {"name": Db.helmets[g.helmet].name})
	if level < g.level: return t("Requer nível {n}.", {"n": int(g.level)})
	return ""

func equip_from_bag(i: int) -> String:
	var s = data.inventory[i]
	if s == null or not Db.gear.has(s.id):
		return t("Isso não é um equipamento.")
	var b := gear_block(s.id)
	if b != "":
		return b
	var g: Dictionary = Db.gear[s.id]
	var hr := hp / max_hp
	var mr := mp / max_mp
	var old = equipped.get(g.slot)
	equipped[g.slot] = s.id
	data.inventory[i] = {"id": old, "qty": 1} if old else null
	hp = maxf(1, roundf(max_hp * hr))
	mp = minf(max_mp, max_mp * mr)
	save()
	touch()
	gear_changed.emit()
	Sfx.play("equip")
	if full_kit:
		return t("Kit completo! +{a}% de dano e +{b}% de vida.", {"a": 10, "b": 10})
	return t("Você vestiu {name}.", {"name": g.name})

## Força do herói com um conjunto de peças: dano causado vezes quanto aguenta apanhar.
func _score(eq: Dictionary) -> float:
	var mine: Dictionary = data.equipment[data.current]
	data.equipment[data.current] = eq
	var s := attack * damage_mult * (1 + crit_chance * 0.6) * max_hp / damage_taken_mult * (1 + gear_sum("speed") * 0.2)
	data.equipment[data.current] = mine
	return s

## Espaços da mochila com as peças que deixam o herói mais forte (vazio se já usa as melhores).
## Um kit completo dá bônus: às vezes vale mais que uma peça solta melhor.
func best_gear() -> Array:
	var have := {} # espaço do corpo -> {nível da peça: lugar na mochila, ou -1 se já veste}
	var any := false
	for s in Db.GEAR_SLOTS:
		have[s] = {}
		if equipped.has(s): have[s][int(Db.gear[equipped[s]].tier)] = -1
	for i in data.inventory.size():
		var s = data.inventory[i]
		if s == null or not Db.gear.has(s.id) or gear_block(s.id) != "": continue
		var g: Dictionary = Db.gear[s.id]
		if have[g.slot].has(int(g.tier)): continue
		have[g.slot][int(g.tier)] = i
		any = true
	if not any: return []
	var plans := [{}]
	for s in have: if have[s].size(): plans[0][s] = have[s].keys().max()
	for tier in range(1, Art.TIERS.length()):
		if have.values().all(func(h): return h.has(tier)):
			var kit := {}
			for s in have: kit[s] = tier
			plans.append(kit)
	var best := {}
	var top := _score(equipped) * 1.0001
	for p in plans:
		var eq := {}
		for s in p: eq[s] = "eq_%s_%d_%s" % [data.current, p[s], s]
		var v := _score(eq)
		if v > top:
			top = v
			best = p
	var out := []
	for s in best: if have[s][best[s]] >= 0: out.append(have[s][best[s]])
	return out

func wear_best() -> String:
	var list := best_gear()
	if list.is_empty(): return t("Você já usa as melhores peças que tem.")
	var a := attack * damage_mult
	var h := max_hp
	var hr := hp / max_hp
	var mr := mp / max_mp
	for i in list:
		var id: String = data.inventory[i].id
		var old = equipped.get(Db.gear[id].slot)
		equipped[Db.gear[id].slot] = id
		data.inventory[i] = {"id": old, "qty": 1} if old else null
	hp = maxf(1, roundf(max_hp * hr))
	mp = minf(max_mp, max_mp * mr)
	save()
	touch()
	gear_changed.emit()
	Sfx.play("equip")
	return t("Peças melhores vestidas: {n}. Ataque {a} → {b}, vida {c} → {d}.", {"n": list.size(), "a": roundi(a), "b": roundi(attack * damage_mult), "c": Db.num(h), "d": Db.num(max_hp)})

func unequip(slot: String) -> String:
	var id = equipped.get(slot)
	if id == null: return t("Nada vestido aí.")
	var free: int = data.inventory.find(null)
	if free < 0: return t("Mochila cheia.")
	var hr := hp / max_hp
	equipped.erase(slot)
	data.inventory[free] = {"id": id, "qty": 1}
	hp = maxf(1, roundf(max_hp * hr))
	mp = minf(mp, max_mp)
	save()
	touch()
	gear_changed.emit()
	Sfx.play("unequip")
	return t("{name} foi para a mochila.", {"name": Db.gear[id].name})

func owns_gear(id: String) -> bool:
	for s in data.inventory + data.bank.items:
		if s and s.id == id: return true
	for h in Db.HELMET_ORDER:
		if id in data.equipment[h].values(): return true
	return false

# ---------- mochila ----------

func count_item(id: String) -> int:
	var n := 0
	for s in data.inventory:
		if s and s.id == id: n += s.qty
	return n

func room_for(id: String) -> int:
	var m := int(Db.items[id].stack)
	var n := 0
	for s in data.inventory:
		n += m if s == null else (m - s.qty if s.id == id else 0)
	return n

## Completa pilhas iguais e depois usa espaços vazios. Retorna o que não coube.
func _fill(list: Array, id: String, qty: int) -> int:
	var m := int(Db.items[id].stack)
	var left := qty
	for s in list:
		if left > 0 and s and s.id == id and s.qty < m:
			var a := mini(left, m - s.qty)
			s.qty += a
			left -= a
	for i in list.size():
		if left > 0 and list[i] == null:
			var a := mini(left, m)
			list[i] = {"id": id, "qty": a}
			left -= a
	return left

func _take(list: Array, id: String, qty: int) -> void:
	var left := qty
	for i in range(list.size() - 1, -1, -1):
		var s = list[i]
		if left > 0 and s and s.id == id:
			var a := mini(left, s.qty)
			s.qty -= a
			left -= a
			if s.qty == 0: list[i] = null

func add_item(id: String, qty := 1) -> int:
	var left := _fill(data.inventory, id, qty)
	if left < qty:
		save()
		touch()
	return left

func give_back(id: String, qty: int) -> void:
	var left := _fill(data.inventory, id, qty)
	if left > 0: _fill(data.bank.items, id, left)
	save()
	touch()

func remove_item(id: String, qty := 1) -> bool:
	if count_item(id) < qty:
		return false
	_take(data.inventory, id, qty)
	save()
	touch()
	return true

## O que sobra na mochila: {item: quantidade}. Ficam de fora os materiais pedidos por missões
## aceitas, as poções e as peças melhores que as vestidas (de qualquer elmo).
func leftovers() -> Dictionary:
	var keep := {}
	for id in data.quests.active:
		var q := Db.quest(id)
		if q.kind == "coleta": keep[q.item] = keep.get(q.item, 0) + int(q.goal)
	var out := {}
	var best := best_gear()
	for i in data.inventory.size():
		var s = data.inventory[i]
		if s == null: continue
		var n := int(s.qty)
		if Db.gear.has(s.id):
			var g: Dictionary = Db.gear[s.id]
			var worn = data.equipment.get(g.helmet, {}).get(g.slot)
			if i in best or worn == null or int(Db.gear[worn].tier) < int(g.tier): continue
		elif Db.items[s.id].kind == "material":
			var k := mini(n, keep.get(s.id, 0))
			if k: keep[s.id] -= k
			n -= k
		else: continue
		if n > 0: out[s.id] = out.get(s.id, 0) + n
	return out

func worth(list: Dictionary) -> int:
	var total := 0
	for id in list: total += int(Db.items[id].sell) * int(list[id])
	return total

## Vende a lista de sobras que a pessoa confirmou; se a mochila mudou nesse meio-tempo, não vende.
func sell_leftovers(list: Dictionary) -> int:
	var now := leftovers()
	for id in list: if now.get(id, 0) < list[id]: return 0
	var total := worth(list)
	for id in list: remove_item(id, list[id])
	if total: add_gold(total)
	return total

func take_slot(i: int) -> Variant:
	var s = data.inventory[i]
	data.inventory[i] = null
	save()
	touch()
	return s

func set_quick(slot: int, id: Variant) -> void:
	data.quick[slot] = id
	save()
	touch()

## Move, troca ou junta pilhas entre mochila e cofre.
func place_slot(from_bank: bool, from: int, to_bank: bool, to: int) -> void:
	var src: Array = data.bank.items if from_bank else data.inventory
	var dst: Array = data.bank.items if to_bank else data.inventory
	if from_bank == to_bank and from == to:
		return
	var a = src[from]
	if a == null:
		return
	var b = dst[to]
	if b and b.id == a.id:
		var n := mini(a.qty, int(Db.items[a.id].stack) - b.qty)
		b.qty += n
		a.qty -= n
		if a.qty == 0: src[from] = null
	else:
		dst[to] = a
		src[from] = b
	save()
	touch()

func transfer_slot(i: int, to_bank: bool) -> int:
	var from: Array = data.inventory if to_bank else data.bank.items
	var to: Array = data.bank.items if to_bank else data.inventory
	var s = from[i]
	if s == null:
		return 0
	var left := _fill(to, s.id, s.qty)
	var moved: int = s.qty - left
	if left == 0: from[i] = null
	else: s.qty = left
	if moved > 0:
		save()
		touch()
	return moved

func use_item(id: String) -> Dictionary:
	var d: Dictionary = Db.items[id]
	if d.kind != "consumivel": return {"ok": false, "text": t("{name} não pode ser usado.", {"name": d.name})}
	if count_item(id) <= 0: return {"ok": false, "text": t("Sem {name}.", {"name": d.name})}
	if id == "pocao_pet": return revive_pet()
	var h := float(d.get("heal", 0)) + roundf(float(d.get("healPct", 0)) * max_hp)
	var m := float(d.get("mana", 0)) + roundf(float(d.get("manaPct", 0)) * max_mp)
	if not (h > 0 and hp < max_hp) and not (m > 0 and mp < max_mp):
		return {"ok": false, "text": t("Vida e mana já estão cheias.") if h > 0 and m > 0 else t("Vida já está cheia.") if h > 0 else t("Mana já está cheia.")}
	var parts := []
	if h > 0:
		heal(h)
		parts.append("+%d HP" % h)
	if m > 0:
		restore_mp(m)
		parts.append("+%d MP" % m)
	remove_item(id, 1)
	Sfx.play("drink" if id.begins_with("pocao") else "eat")
	return {"ok": true, "text": " ".join(parts)}

# ---------- banco ----------

func deposit(n: int) -> int:
	var v := clampi(n, 0, data.gold)
	if v:
		data.gold -= v
		data.bank.gold += v
		Sfx.play("coins")
		save()
		touch()
	return v

func withdraw(n: int) -> int:
	var v := clampi(n, 0, data.bank.gold)
	if v:
		data.bank.gold -= v
		data.gold += v
		Sfx.play("coins")
		save()
		touch()
	return v

# ---------- vida, mana, xp ----------

func add_gold(n: int) -> void:
	data.gold = maxi(0, data.gold + n)
	save()
	touch()
	if n > 0:
		_quest_advance(func(q, v): return v + n if q.kind == "ouro" else v)

func damage(n: float) -> void:
	hp = maxf(0, hp - n)
	_vitals_changed()
	touch()

func heal(n: float) -> void:
	if hp < max_hp: _vitals_changed()
	hp = minf(max_hp, hp + n)
	touch()

func use_mp(n: float) -> bool:
	if mp < n:
		return false
	mp -= n
	if n > 0:
		last_mp_spent = _now()
		_vitals_changed()
	touch()
	return true

func restore_mp(n: float) -> void:
	if mp < max_mp: _vitals_changed()
	mp = minf(max_mp, mp + n)
	touch()

func full_restore() -> void:
	hp = max_hp
	mp = max_mp
	_vitals_changed()
	touch()

## Retorna quantos níveis foram ganhos.
func gain_xp(n: int) -> int:
	var p := progress
	_pet_xp(n)
	if p.level >= Db.MAX_LEVEL:
		if character.get("pet") != null:
			save()
			touch()
		return 0
	var ups := 0
	p.xp += n
	while p.level < Db.MAX_LEVEL and p.xp >= Db.xp_to_next(p.level):
		p.xp -= Db.xp_to_next(p.level)
		p.level += 1
		ups += 1
	if p.level >= Db.MAX_LEVEL:
		p.xp = 0
	if ups:
		hp = max_hp
		mp = max_mp
	save()
	touch()
	return ups

func set_zone(z: String) -> void:
	if z != data.zone:
		data.erase("spot")
	data.zone = z
	save()

func set_spot(p: Vector2) -> void:
	if p.y < 0: return # o servidor não aceita posições acima da primeira tela: fica a última mais baixa
	data.spot = {"x": roundi(p.x), "y": roundi(p.y)}

func record_kill(id: String) -> bool:
	var first: bool = not data.kills.has(id)
	data.kills[id] = int(data.kills.get(id, 0)) + 1
	save()
	return first

func discover_portal(phase: int, i: int) -> bool:
	var k := "%d:%d" % [phase, i]
	if k in data.portals:
		return false
	data.portals.append(k)
	save()
	return true

func knows_phase(phase: int) -> bool:
	return "%d:0" % phase in data.portals

func meet(npc: String) -> void:
	if not npc in data.met:
		data.met.append(npc)
		save()

# ---------- missões ----------

func quest_progress(q: Dictionary) -> int:
	if q.kind == "coleta":
		return mini(q.goal, count_item(q.item))
	return int(data.quests.active.get(q.id, 0))

func quest_status(q: Dictionary) -> String:
	if data.quests.active.has(q.id):
		return "pronta" if quest_progress(q) >= q.goal else "ativa"
	return "disponivel" if q.id in data.quests.offers else "encerrada"

func quest_clock(ms: float, phase: int, area: int) -> void:
	if phase <= 0:
		return
	if phase != _quest_place:
		_quest_place = phase
		var has: bool = data.quests.offers.any(func(id): return Db.quest(id).phase == phase)
		_quest_timer = Db.QUEST_OFFER_MS if has else Db.QUEST_FIRST_OFFER_MS
	_quest_timer -= ms
	if _quest_timer > 0:
		return
	_quest_timer = Db.QUEST_OFFER_MS
	var here := []
	for id in data.quests.offers + data.quests.active.keys():
		var o := Db.quest(id)
		if o.phase == phase: here.append(o.kind)
	var q := Db.roll_quest(phase, area, here)
	data.quests.offers.append(q.id)
	if data.quests.offers.size() > Db.MAX_QUEST_OFFERS:
		data.quests.offers.pop_front()
	save()
	quest_offer.emit(q)
	touch()

func accept_quest(q: Dictionary) -> String:
	if quest_status(q) != "disponivel":
		return t("Essa missão não está mais disponível.")
	if data.quests.active.size() >= Db.MAX_ACTIVE_QUESTS:
		return t("Você já tem {n} missões ativas. Entregue ou abandone uma antes.", {"n": Db.MAX_ACTIVE_QUESTS})
	data.quests.offers.erase(q.id)
	var there: bool = q.kind == "jornada" and Db.phase_of(data.zone) == q.phase and Db.area_of(data.zone) == Db.AREAS
	data.quests.active[q.id] = q.goal if there else 0
	Sfx.play("questAccept")
	save()
	touch()
	return t("Missão aceita: {title}.", {"title": q.title})

func drop_quest(q: Dictionary) -> void:
	data.quests.offers.erase(q.id)
	data.quests.active.erase(q.id)
	save()
	touch()

func _quest_advance(grow: Callable) -> void:
	var ch := false
	for id in data.quests.active:
		var q := Db.quest(id)
		var n := int(data.quests.active[id])
		if n >= q.goal:
			continue
		var nx := mini(q.goal, grow.call(q, n))
		if nx != n:
			data.quests.active[id] = nx
			ch = true
	if ch:
		save()
		touch()

func quest_hit() -> void:
	_quest_advance(func(q, n): return 0 if q.kind == "intacto" else n)

func quest_arrive(phase: int, area: int) -> void:
	_quest_advance(func(q, n): return q.goal if q.kind == "jornada" and q.phase == phase and area == Db.AREAS else n)

func quest_kill(id: String) -> void:
	_quest_advance(func(q, n): return n + 1 if Db.quest_counts(q, id) else n)

func claim_quest(q: Dictionary) -> Dictionary:
	if quest_status(q) != "pronta":
		return {"ok": false, "text": t("A missão ainda não foi cumprida."), "levels": 0}
	for it in q.reward.items:
		if room_for(it.id) < it.qty:
			return {"ok": false, "text": t("Abra espaço na mochila para receber a recompensa."), "levels": 0}
	if q.kind == "coleta":
		remove_item(q.item, q.goal)
	data.quests.active.erase(q.id)
	data.quests.count += 1
	Sfx.play("questDone")
	for it in q.reward.items:
		add_item(it.id, it.qty)
	data.gold += q.reward.gold
	var ups := gain_xp(q.reward.xp)
	rewarded.emit(q.reward.gold, q.reward.xp, q.reward.items)
	return {"ok": true, "text": t("Missão concluída: +{a} moedas e +{b} XP.", {"a": q.reward.gold, "b": q.reward.xp}), "levels": ups}

## Números de outro jogador, pelas mesmas contas do herói (só leitura; o save não muda).
func stats_of(p: Dictionary) -> Dictionary:
	var mine := data
	_peek = true
	data = normalize({"current": p.helmet, "owned": [p.helmet], "attributes": p.attributes, "powers": p.powers, "progress": {p.helmet: {"level": p.level, "xp": 0}}, "equipment": {p.helmet: p.equipment}}, p.helmet)
	var r := {"hp": max_hp, "mp": max_mp, "attack": attack * damage_mult, "crit": crit_chance, "taken": damage_taken_mult, "speed": move_speed, "attack_speed": 1 / attack_cooldown_mult - 1, "regen": mana_regen, "full_kit": full_kit, "gear": gear_key}
	data = mine
	_peek = false
	return r
