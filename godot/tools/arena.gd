extends Node
## Valida o combate jogando de verdade, sem tela. Rodar com --fixed-fps 60.
## Uso: -- luta classe níveis(5,20,...) segundos | poderes classe | bichos parte total
var w: World
var hits := 0
var dealt := 0.0
var bad := 0

func check_(what: String, ok: bool) -> void:
	if not ok: bad += 1
	print("ok " if ok else "ERRO: ", what)

func hero(cls: String, lv: int) -> void:
	State.data = State.fresh(cls)
	State.data.progress[cls].level = lv
	State.character = {"id": "", "name": "Elmo", "helmet": cls, "appearance": State.default_look()}
	for s in Db.GEAR_SLOTS:
		var top := {}
		for g in Db.gear.values():
			if g.helmet == cls and g.slot == s and int(g.level) <= lv and (top.is_empty() or int(g.tier) > int(top.tier)): top = g
		if top: State.data.equipment[cls][s] = top.id
	State.spread_points()
	State.learn_all()
	State.full_restore()

func open(zone: String, col := 20.0) -> void:
	if w:
		w.queue_free()
		await get_tree().process_frame
	w = World.new()
	add_child(w)
	w.setup(zone, {"col": col})
	await get_tree().physics_frame

func tick() -> void:
	await get_tree().physics_frame
	w._touched = w.now

var _mp_was := 0.0
var _spent := -1e9
## A mana volta depois de 3 s sem gastar, pelo relógio de verdade; aqui o tempo corre mais depressa.
func clock() -> void:
	if State.last_mp_spent > Time.get_ticks_msec() - 1 or State.mp < _mp_was - 0.01: _spent = w.now
	_mp_was = State.mp
	State.last_mp_spent = Time.get_ticks_msec() - (w.now - _spent)

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	match a[0]:
		"luta": for lv in a[2].split(","): await fight(a[1], int(lv), float(a[3]))
		"poderes": await powers(a[1])
		"duelo": for lv in a[2].split(","): await duel(a[1], int(lv), a.size() > 3)
		"dano": for lv in a[2].split(","): await dps(a[1], int(lv))
		"bichos": await mobs(int(a[1]), int(a[2]))
	print("fim ", " ".join(a), " ruins ", bad)
	get_tree().quit()

# ---------- lutar ----------

func fight(cls: String, lv: int, secs: float) -> void:
	# a fase em que um herói deste nível costuma estar
	var zone := ""
	var gap := 1e9
	for p in range(1, Db.PHASES + 1):
		for n in [2, 3, 5]:
			var z: Dictionary = Db.zones["fase_%d_%d" % [p, n]]
			var m := 0.0
			for s in z.spawns: m += Db.monsters[s.monster].level
			m /= maxf(1, z.spawns.size())
			if absf(m - lv) < gap:
				gap = absf(m - lv)
				zone = z.id
	hero(cls, lv)
	await open(zone, 6)
	var deaths := [0]
	var kills := 0
	var taken := 0.0
	var pots := 0
	var oom := 0
	var casts := {}
	var xp := 0
	var alive := {}
	for e in w.enemies: alive[e] = true
	var last := State.hp
	var stuck := 0
	var spot := Vector2.ZERO
	var busy := 0
	for f in int(secs * 60):
		await tick()
		clock()
		if State.hp < last: taken += last - State.hp
		last = State.hp
		for e in w.enemies:
			if alive[e] and not e.alive:
				kills += 1
				xp += e.def.xp
			alive[e] = e.alive
		if w.leaving:
			deaths[0] += 1
			hero(cls, lv)
			await open(zone, 6)
			alive = {}
			for e in w.enemies: alive[e] = true
			last = State.hp
			continue
		var p := w.player
		var best: Enemy = null
		var bd := 1e9
		for e in w.enemies:
			if not e.alive: continue
			var d := absf(e.px - p.px) + absf(e.py - p.py) * 2.5
			if d < bd:
				bd = d
				best = e
		var i := w.input
		i.left = false
		i.right = false
		i.jump = false
		i.attack = false
		if best == null: continue
		var dx := best.px - p.px
		var dy := best.py - p.py
		var want := 44.0 if cls == "guerreiro" else 190.0
		var far := absf(dx) > want
		var close := cls != "guerreiro" and absf(dx) < 90 and absf(dy) < 60
		if far or close:
			var dir := signf(dx) if far else -signf(dx)
			# não se encurrala na parede nem pula no buraco ao recuar
			if close and w.phys.ground_below(p.px + dir * 60, p.py, INF) == INF: dir = 0
			i.right = dir > 0
			i.left = dir < 0
			var ahead := w.phys.ground_below(p.px + dir * 40, p.py, INF)
			if dir and p.b.down and (ahead == INF or ahead > p.py + 200 or (p.b.left if dir < 0 else p.b.right)): i.jump = true
		if dy < -40 and absf(dx) < 120 and p.b.down: i.jump = true
		if dy > 40 and absf(dx) < 160 and p.b.down and not best.def.flying:
			i.down = true
			i.jump = f % 20 == 0
		else: i.down = false
		if not p.b.down and p.b.vy < 0: i.jump = true
		if best.def.boss: i.jump = i.jump or (best._airborne and best.b.vy > 200)
		if absf(dx) < (70 if cls == "guerreiro" else 420) and absf(dy) < (60 if cls == "guerreiro" else 200):
			i.attack = true
			busy += 1
			if State.mp < 6 and cls == "mago": oom += 1
			for k in ["F", "R", "K"]:
				var d := Db.active_power(cls, k)
				var pl := State.power_level(d.id)
				if pl > 0 and w.now >= w.cd_until.get(d.id, 0) and State.mp > Db.power_stats(d.id, pl).mp * 1.15:
					w.taps[k] = true
					casts[d.id] = casts.get(d.id, 0) + 1
					break
		if State.hp < State.max_hp * 0.4 and w.now > w.next_item:
			State.add_item("pocao_grande")
			if State.use_item("pocao_grande").ok:
				w.next_item = w.now + 800
				pots += 1
			last = State.hp
		if f % 120 == 0:
			if spot.distance_to(p.position) < 8 and not i.attack: stuck += 1
			spot = p.position
	var ms: float = w.zone.spawns.map(func(s): return Db.monsters[s.monster].hp).max()
	print("luta %s nv %d %s | abates/min %.1f xp/min %.0f | tomou %.1f vidas/min, elixires/min %.1f, mortes %d | golpe %.0f de %.0f, vida %.0f | sem mana %d%% | poderes/min %s | parado %d" % [cls, lv, w.zone.id, kills / secs * 60, xp / secs * 60, taken / State.max_hp / secs * 60, pots / secs * 60, deaths[0], State.attack * State.damage_mult, ms, State.max_hp, oom * 100 / maxi(1, busy), casts, stuck])

# ---------- poderes ----------

func powers(cls: String) -> void:
	hero(cls, 90)
	await open("fase_18_1", 30)
	# uma arena lisa: só um alvo, que não morre nem anda
	var z: Dictionary = {}
	for lv in [1, 20, 100]:
		for side in [1, -1]:
			for k in ["K", "R", "F"]:
				hero(cls, 1000)
				await open("fase_9_1", 40)
				w.manual = true
				var e: Enemy = null
				for q in w.enemies:
					if e == null and not q.def.boss and not q.def.flying: e = q
					else: q._place(Vector2(-900, 300))
				if e == null:
					e = w.enemies[0]
				var d := Db.active_power(cls, k)
				State.data.powers[d.id] = lv
				State.full_restore()
				var st := Db.power_stats(d.id, State.power_level(d.id))
				var flat := 0.0
				for g in w.zone.platforms: if not g.get("oneWay", false) and g.w >= 20: flat = (g.x + g.w / 2.0) * 32
				w.player.put(Vector2(flat, w.phys.ground_below(flat, 100) - 2))
				w.player.facing = side
				for f in 20: await tick()
				var at := Vector2(w.player.px + side * (90 if cls == "guerreiro" else 120), w.player.py)
				e._place(at)
				e.hp = 1e12
				e._stun_until = 1e12
				e.b.vx = 0
				w.player.inv_until = 1e12
				for f in 3: await tick()
				var mp: float = State.mp
				var hp0: float = e.hp
				var tries := 1
				w.taps[k] = true
				await tick()
				await tick()
				var cost: float = mp - State.mp
				var cd: float = w.cd_until.get(d.id, 0) - w.now
				w.taps[k] = true ## na recarga não sai de novo
				for f in 4: await tick()
				var again: bool = mp - cost - State.mp > st.mp * 0.5
				for f in 260: await tick()
				var hit: float = (hp0 - e.hp) / (State.attack * State.damage_mult)
				var name_ := "%s nv %d lado %d" % [d.id, lv, side]
				var right: bool = cost > 0 and absf(cost - roundi(st.mp * (1 - State.passive("mente_clara", "cost")))) < 1.1 and cd > 0 and cd <= st.cooldown and not again
				if d.id == "grito": check_("%s: bonus %.2f por %.1fs, mana %d" % [name_, w._buff.bonus, st.duration / 1000, cost], right and is_equal_approx(w._buff.bonus, st.bonus))
				else: check_("%s: %.1fx o ataque (um golpe vale %.1fx), mana %d, recarga %.1fs" % [name_, hit, st.mult, cost, st.cooldown / 1000], right and hit >= st.mult * 0.8)

# ---------- monstros ----------

func mobs(part: int, total: int) -> void:
	var ids := Db.monsters.keys()
	for n in range(part, ids.size(), total):
		var m: Dictionary = Db.monsters[ids[n]]
		var zone := ""
		for z in Db.zones.values(): if zone == "" and int(z.phase) == int(m.phase) and z.spawns.any(func(s): return s.monster == m.id): zone = z.id
		if zone == "":
			check_("%s aparece em alguma area" % m.id, false)
			continue
		hero(Db.HELMET_ORDER[n % 3], clampi(int(m.level), 1, 1000))
		await open(zone, 20)
		w.manual = true
		var e: Enemy = null
		for q in w.enemies:
			if e == null and q.def.id == m.id: e = q
			else: q._place(Vector2(-900, 300))
		# o herói chega a pé, perto dele, e espera o ataque
		var near := e.px - 110
		var y: float = w.phys.ground_below(near, e.py - 60)
		if y == INF or absf(y - e.py) > 200:
			near = e.px
			y = w.phys.ground_below(near, e.py - 60)
		w.player.put(Vector2(near, y - 2))
		State.hp = State.max_hp
		var blows := 0
		var acts := {}
		var was: float = State.hp
		var worst := 0.0
		for f in 600:
			await tick()
			acts[e.act] = true
			if State.hp < was:
				blows += 1
				worst = maxf(worst, (was - State.hp) / State.max_hp)
			State.hp = State.max_hp
			was = State.hp
			if absf(e.b.y) > 3000 or is_nan(e.b.x): break
		var inside: bool = e.py < 700 and e.py > -700 and e.px > 0 and e.px < w.zone.widthTiles * 32
		var gold := 0
		var purse: int = State.data.gold
		var xp0: int = State.progress.xp + State.level * 1000000000
		for q in w.enemies: if q != e: q.alive = false
		State.character.id = "arena"
		w._damage(e, 1e12, 1)
		var drops := 0
		for f in 50:
			await tick()
			drops = maxi(drops, w._picks.size())
		drops += int(State.data.gold > purse)
		var xp: bool = State.progress.xp + State.level * 1000000000 > xp0
		var back := false
		for f in int(m.respawnMs / 1000 * 60 * 1.6) + 120:
			await tick()
			State.hp = State.max_hp
			if e.alive and e.hp == m.hp:
				back = true
				break
		if blows == 0: print("  longe: heroi ", w.player.position, " monstro ", e.position, " modo ", e._mode, " seguro ", w._in_safe(), " area ", e.chase_min, "..", e.chase_max, " casa ", e.home)
		check_("%s (%s nv %d) em %s: acertou %d vezes em 10 s, golpe de %.0f%% da vida, acoes %s, soltou %d, xp %s, voltou %s" % [m.id, m.name, m.level, zone, blows, worst * 100, ",".join(acts.keys()), drops, xp, back], blows > 0 and worst < 0.6 and inside and drops > 0 and xp and back)

# ---------- duelos: terreno plano, um monstro por vez ----------

func duel(cls: String, lv: int, boss: bool) -> void:
	var pick: Dictionary = {}
	for m in Db.monsters.values():
		if m.boss == boss and (pick.is_empty() or absi(int(m.level) - lv) < absi(int(pick.level) - lv)): pick = m
	var zone := ""
	for z in Db.zones.values(): if zone == "" and z.spawns.any(func(s): return s.monster == pick.id): zone = z.id
	hero(cls, lv)
	await open(zone, 12)
	var e: Enemy = null
	for q in w.enemies:
		if e == null and q.def.id == pick.id: e = q
		else: q.alive = false
	var flat := e.px
	if not boss:
		for g in w.zone.platforms: if not g.get("oneWay", false) and g.w >= 24: flat = (g.x + g.w / 2.0) * 32
	var fights := 6 if boss else 14
	var time := 0
	var lost := 0.0
	var dry := 0
	var won := 0
	var died := 0
	for n in fights:
		if e.alive == false: e.respawn()
		if boss:
			e._place(Vector2(flat, e.py))
			State.full_restore()
		w.player.put(Vector2(flat - 170, w.phys.ground_below(flat - 170, 300) - 2))
		w.player.facing = 1
		if not boss: e._place(Vector2(flat + 60, w.phys.ground_below(flat + 60, 300) - (60 if pick.flying else 0)))
		e.hp = pick.hp
		if State.hp < State.max_hp * 0.6: State.hp = State.max_hp
		var last := State.hp
		for f in (3600 if boss else 1800):
			await tick()
			clock()
			time += 1
			if State.hp < last: lost += last - State.hp
			State.hp = maxf(State.hp, State.max_hp * 0.3)
			if w.leaving: died += 1; break
			last = State.hp
			if not e.alive: won += 1; break
			_drive(e, cls, f)
			if f > 900 and f % 180 == 0 and not boss: print("  demora ", f, " heroi ", w.player.position.round(), " monstro ", e.position.round(), " hp ", e.hp, " mana ", State.mp, " seca ", w._dry, " ataque ", w.input.attack)
			if State.mp < 6 and cls == "mago": dry += 1
		for f in 30:
			await tick()
			clock()
			w.input.attack = false
			w.input.left = false
			w.input.right = false
			w.input.jump = false
	print("duelo %s nv %d x %s nv %d | venceu %d de %d, %.1f s cada, perdeu %.0f%% da vida em cada, sem mana %d%%, caiu %d" % [cls, lv, pick.id, pick.level, won, fights, time / 60.0 / maxi(1, won), lost / State.max_hp * 100 / fights, dry * 100 / maxi(1, time), died])

func _drive(e: Enemy, cls: String, f: int) -> void:
	var p := w.player
	var i := w.input
	var dx := e.px - p.px
	var dy := e.py - p.py
	var want := 44.0 if cls == "guerreiro" else 190.0
	var close := cls != "guerreiro" and absf(dx) < 80
	var dir := 0.0
	if absf(dx) > want: dir = signf(dx)
	elif close: dir = -signf(dx)
	if dir and w.phys.ground_below(p.px + dir * 60, p.py, INF) == INF: dir = 0.0
	i.right = dir > 0
	i.left = dir < 0
	i.jump = (close and f % 50 < 12) or (dy < -50 and absf(dx) < 90) or (not p.b.down and p.b.vy < 0)
	i.attack = absf(dx) < (70 if cls == "guerreiro" else 420)
	if i.attack:
		for k in ["F", "R", "K"]:
			var d := Db.active_power(cls, k)
			var pl := State.power_level(d.id)
			if pl > 0 and w.now >= w.cd_until.get(d.id, 0) and State.mp > Db.power_stats(d.id, pl).mp * 1.15:
				w.taps[k] = true
				break

# ---------- dano por segundo num alvo parado, 30 s com tudo ----------

func dps(cls: String, lv: int) -> void:
	hero(cls, lv)
	await open("fase_9_1", 20)
	var e: Enemy = w.enemies.filter(func(q): return not q.def.flying)[0]
	for q in w.enemies: if q != e: q.alive = false
	e.def = e.def.duplicate()
	e.def.damage = 0
	var flat := e.px
	for g in w.zone.platforms: if not g.get("oneWay", false) and g.w >= 24: flat = (g.x + g.w / 2.0) * 32
	w.player.put(Vector2(flat, w.phys.ground_below(flat, 300) - 2))
	var got := {}
	var tot := 0.0
	w.player.inv_until = 1e12
	var was := 0.0
	var kinds := {}
	for f in 1800:
		e.hp = 1e13
		e._stun_until = 1e12
		e._place(Vector2(w.player.px + (50 if cls == "guerreiro" else 120), 480))
		w.player.facing = 1
		await tick()
		clock()
		tot += 1e13 - e.hp
		if State.mp < 6: was += 1
		var used := ""
		for k in ["F", "R", "K"]:
			var d := Db.active_power(cls, k)
			var pl := State.power_level(d.id)
			if pl > 0 and w.now >= w.cd_until.get(d.id, 0) and State.mp > Db.power_stats(d.id, pl).mp * 1.15:
				w.taps[k] = true
				got[d.id] = got.get(d.id, 0) + 1
				used = d.id
				break
		w.input.attack = true
	var base := State.attack * State.damage_mult
	print("dano %s nv %d | %.1f ataques por s (%.0f dano/s; ataque %.0f) | sem mana %d%% | usou %s | poderes nv %s | velocidade %.2f critico %.2f" % [cls, lv, tot / 30 / base, tot / 30, base, was / 18, got, State.data.powers.values(), State.attack_cooldown_mult, State.crit_chance])
