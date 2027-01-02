class_name CharacterPanel extends Modal
## Janela do personagem: o herói no centro, com um botão grande para cada parte.

signal show_map
signal drop(slot: int)

var _sel := -1
var _slot := "arma"
var _phase := 0

const PAGES := {"atributos": "Atributos", "poderes": "Poderes", "equipamento": "Equipamento", "inventario": "Mochila", "bestiario": "Bestiário"}

func _init(t_ := "heroi") -> void:
	tab = t_
	home = "heroi"

func signature() -> int:
	return super() if tab != "bestiario" else 0

func extras() -> Array:
	return [Ui.label("%s · %s" % [State.helmet.name, t("Nv {n}", {"n": State.level})], 15, Ui.MUTED), Ui.price(State.data.gold)]

func build() -> Control:
	match tab:
		"atributos": return _attributes()
		"poderes": return _powers()
		"equipamento": return _equipment()
		"inventario": return _bag()
		"bestiario": return _bestiary()
	return _hero()

func render() -> void:
	heading = t(PAGES[tab]) if PAGES.has(tab) else State.character.name
	icon = Art.icon(tab) if PAGES.has(tab) else null
	await super()

# ---------- o herói ----------

func _hero() -> Control:
	var eq := State.equipped
	var side := func(list: Array): return Ui.col(list.map(func(s):
		var id = eq.get(s)
		return Ui.slot({"id": id} if id else null, func():
			_slot = s
			_go("equipamento"), 66, false, false, Art.item_icon("eq_%s_1_%s" % [State.data.current, s]))), 10, false)
	var hero := HeroPreview.new(State.data.current, State.character.appearance, State.gear_key, 3.7, 190)
	hero.size_flags_horizontal = SIZE_EXPAND_FILL
	var view := TextureRect.new()
	view.texture = MapPanel.image(maxi(1, Db.phase_of(State.data.zone)))
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.mouse_filter = MOUSE_FILTER_IGNORE
	var pad := MarginContainer.new()
	for m in ["left", "right", "top", "bottom"]: pad.add_theme_constant_override("margin_" + m, 10)
	pad.add_child(Ui.row([side.call(["elmo", "peitoral", "shorts"]), hero, side.call(["arma", "bota"])], 4))
	var stage := PanelContainer.new()
	stage.add_theme_stylebox_override("panel", Ui.box(Ui.WOOD3, Ui.BORDER, 3, 8, 3))
	stage.clip_contents = true
	stage.size_flags_vertical = SIZE_EXPAND_FILL
	stage.add_child(view)
	stage.add_child(pad)
	var chips := []
	for x in [["forca", Db.num(State.attack * State.damage_mult), t("Ataque")], ["vida", Db.num(State.max_hp), t("Vida")], ["defesa", ("-" if State.damage_taken_mult < 1 else "") + Ui.pct(1 - State.damage_taken_mult), t("Dano recebido")]]:
		chips.append(Ui.card(Ui.row([Ui.image(Art.icon(x[0]), 26, Ui.FOCUS), Ui.col([Ui.label(x[1], 17, Ui.TEXT, false, true), Ui.label(x[2], 12, Ui.MUTED)], -3)], 6), Ui.WOOD3, Ui.WOOD2, 5))
	var better := State.attr_points > 0 or State.can_learn() or State.best_gear().size() > 0
	var all := Ui.btn(t("Melhorar tudo") if better else t("Tudo em dia!"), "ouro", _upgrade_all, 20)
	all.disabled = not better
	all.custom_minimum_size.y = 54
	var xp := 1.0 if State.level >= Db.MAX_LEVEL else float(State.progress.xp) / State.xp_needed
	var left := Ui.col([stage, Ui.row([Ui.label(t("Nv {n}", {"n": State.level}), 17, Ui.GOLD, false, true), Ui.bar(xp, Ui.GOLD, 12)], 10), Ui.row(chips, 6), all], 8)
	left.size_flags_stretch_ratio = 1.05
	var used: int = State.data.inventory.filter(func(s): return s != null).size()
	var seen: int = State.data.kills.values().filter(func(n): return n > 0).size()
	var worn: int = eq.size()
	var tiles := [
		_tile("inventario", t("Mochila"), "%d/%d" % [used, State.data.inventory.size()], 0), _tile("equipamento", t("Equipamento"), "%d/5" % worn, State.best_gear().size()),
		_tile("atributos", t("Atributos"), "", State.attr_points), _tile("poderes", t("Poderes"), "", State.power_points if State.can_learn() else 0),
		_tile("bestiario", t("Bestiário"), "%d/%d" % [seen, Db.monsters.size()], 0), _tile("mapa", t("Mapa"), "", 0)]
	var g := Ui.grid(2, tiles, 10)
	g.size_flags_horizontal = SIZE_EXPAND_FILL
	g.size_flags_vertical = SIZE_EXPAND_FILL
	var r := Ui.row([left, g], 14)
	r.set_meta("fixo", true)
	return r

func _tile(id: String, name_: String, sub: String, n: int) -> Button:
	var b := Ui.btn("", "madeira", func(): if id == "mapa": show_map.emit() else: _go(id))
	b.tooltip_text = name_
	b.size_flags_horizontal = SIZE_EXPAND_FILL
	b.size_flags_vertical = SIZE_EXPAND_FILL
	var c := Ui.col([Ui.image(Art.icon(id), 46, Ui.FOCUS), Ui.label(name_, 17, Color.WHITE, false, true), Ui.label(sub, 13, Ui.MUTED) if sub else null], 0)
	for l in c.get_children(): if l is Label: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c.alignment = BoxContainer.ALIGNMENT_CENTER
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	b.add_child(c)
	if n:
		var k := badge(n)
		b.add_child(k)
		k.position = Vector2(-34, 6)
	return b

## Um toque: gasta os pontos e veste as melhores peças.
func _upgrade_all() -> void:
	var a := State.attack * State.damage_mult
	var h := State.max_hp
	if State.best_gear().size(): State.wear_best()
	State.spread_points()
	State.learn_all()
	say(t("Mais forte! Ataque {a} → {b}, vida {c} → {d}.", {"a": roundi(a), "b": roundi(State.attack * State.damage_mult), "c": Db.num(h), "d": Db.num(State.max_hp)}))

# ---------- partes ----------

func _points(n: int, text: String, powers: bool) -> Control:
	var cost := Db.respec_cost(State.levels_gained)
	var all := Ui.btn(t("Melhorar tudo"), "verde", func():
		var got := State.learn_all() if powers else State.spread_points()
		var names := {}
		for a in Db.attributes: names[a.id] = a.name
		say(" · ".join(got.keys().map(func(id): return "%s +%d" % [Db.powers[id].name if powers else names[id], got[id]]))))
	all.disabled = not State.can_learn() if powers else n <= 0
	return Ui.row([
		Ui.label("★ %d" % n, 20, Ui.GOLD if n else Ui.MUTED, false, true),
		Ui.hint((t("ponto livre") if n == 1 else t("pontos livres")) + " · " + text), all,
		Ui.btn(t("Redistribuir (● {cost})", {"cost": Db.num(cost)}), "madeira", func():
			var kind := t("Poderes").to_lower() if powers else t("Atributos").to_lower()
			if await Ui.ask(t("Devolver todos os pontos de {kind} por {cost} moedas?", {"kind": kind, "cost": Db.num(cost)}), t("Redistribuir"), "roxo"):
				if State.reset_points(powers): say(t("Pontos devolvidos. Distribua de novo."))
				else: say(t("Você precisa de {cost} moedas.", {"cost": Db.num(cost)}), true)
			, 14)])

func _attributes() -> Control:
	var free := State.attr_points
	var rows := []
	for a in Db.attributes:
		var id: String = a.id
		var now := ""
		match id:
			"vida": now = "%s HP" % Db.num(State.max_hp)
			"mana": now = "%s MP" % Db.num(State.max_mp)
			"recuperacao": now = "%.1f MP/s" % State.mana_regen
			"velocidade": now = t("{v} px/s · correndo {v2}", {"v": roundi(State.move_speed), "v2": roundi(State.run_speed)})
			"agilidade": now = t("ataques +{v} · crítico {v2}", {"v": Ui.pct(1 / State.attack_cooldown_mult - 1), "v2": Ui.pct(State.crit_chance)})
			"forca": now = t("dano +{v}", {"v": Ui.pct(State.damage_mult - 1)})
			"defesa": now = t("dano recebido {v}", {"v": Ui.pct(State.damage_taken_mult)})
		var plus := Ui.btn("+", "verde", func(): State.add_attribute(id), 22)
		plus.custom_minimum_size = Vector2(56, 50)
		plus.disabled = free <= 0
		plus.size_flags_vertical = SIZE_SHRINK_CENTER
		var pets: int = State.pet_bonus.get(id, 0)
		var extra := Ui.label("pets +%d" % pets, 13, Ui.OK) if pets else null
		var points := Ui.col([Ui.label(str(State.attr(id)), 24, Ui.GOLD, false, true), extra], 0, false)
		points.custom_minimum_size.x = 56
		for l in points.get_children(): l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rows.append(Ui.card(Ui.row([
			Ui.image(Art.icon(id), 34, Ui.FOCUS),
			Ui.col([Ui.row([Ui.label(a.name, 17, Ui.TEXT, false, true), Ui.label(now, 14, Ui.SKY)], 10), Ui.hint(a.effect, 13)], 0),
			points, plus], 12)))
	return Ui.col([_points(free, t("{pointsPerLevel} por nível", {"pointsPerLevel": Db.POINTS_PER_LEVEL}), false)] + rows + [
		Ui.card(Ui.flow([
			Ui.label(t("Ataque {attack}", {"attack": roundi(State.attack * State.damage_mult)}), 15),
			Ui.label("· " + t("Dano recebido {v}", {"v": Ui.pct(State.damage_taken_mult)}), 15),
			Ui.label("· " + t("Crítico {v}", {"v": Ui.pct(State.crit_chance)}), 15)], 8))])

func _powers() -> Control:
	var rows := [_points(State.power_points, t("do Nv 1 ao 5 custa 1 ponto; depois, +3 a cada 5 níveis"), true)]
	for id in Db.powers:
		var p: Dictionary = Db.powers[id]
		if p.helmet != State.data.current: continue
		var l := State.power_level(id)
		var block := State.learn_blocker(id)
		var cost := State.power_next_cost(id)
		var maxed: bool = l >= p.maxLevel
		var c := Art.rgb(int(p.color))
		var medal := PanelContainer.new()
		medal.add_theme_stylebox_override("panel", Ui.box(c.darkened(0.25) if l else Color("#3a332c"), c.lightened(0.3) if l else Ui.WOOD3, 2, 14, 9))
		medal.add_child(Ui.image(Art.icon(id), 38))
		medal.size_flags_vertical = SIZE_SHRINK_CENTER
		var b := Ui.btn(t("Máximo") if maxed else block if block != "" else (t("Aprender · {cost} pt", {"cost": cost}) if l == 0 else t("Nv {n}", {"n": l + 1}) + " · %d pt" % cost),
			"verde", func(): if State.learn_power(id): say(t("{name}: nível {v}.", {"name": p.name, "v": State.power_level(id)})), 14)
		b.disabled = block != ""
		b.custom_minimum_size = Vector2(170, 46)
		b.size_flags_vertical = SIZE_SHRINK_CENTER
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var what: String = t("Ativo") if p.kind == "ativo" or p.get("key") else t("Passivo")
		var kids := [Ui.row([Ui.label(p.name, 17, Ui.TEXT, false, true), Ui.label(what, 13, c.lightened(0.4)), Ui.label(t("Nv {n}", {"n": l}) + "/%d" % p.maxLevel, 14, Ui.GOLD if l else Ui.MUTED)], 10),
			Ui.hint(Db.power_desc(id, maxi(1, l)), 14, Ui.TEXT)]
		if l and not maxed: kids.append(Ui.hint(t("Nv {n}", {"n": l + 1}) + ": " + Db.power_desc(id, l + 1), 13))
		rows.append(Ui.card(Ui.row([medal, Ui.col(kids, 2), b], 12)))
	return Ui.col(rows)

func _equipment() -> Control:
	var eq := State.equipped
	var hero := HeroPreview.new(State.data.current, State.character.appearance, State.gear_key, 2.6, 190)
	var slots := []
	for s in Db.GEAR_SLOTS:
		var id = eq.get(s)
		slots.append(Ui.slot({"id": id} if id else null, func(): _slot = s; refresh(), 62, s == _slot, false, Art.item_icon("eq_%s_1_%s" % [State.data.current, s])))
	var sum := {}
	for k in ["atk", "hp", "mp", "def", "speed", "crit"]: sum[k] = State.gear_sum(k)
	var total := Ui.gear_stats(sum)
	var left := Ui.col([hero, Ui.row(slots, 6), _best_btn(true), Ui.hint(total if total else t("Sem bônus de equipamento."), 14, Ui.OK if total else Ui.MUTED)], 8, false)
	left.custom_minimum_size.x = 340
	var list := []
	var worn = eq.get(_slot)
	list.append(Ui.title(Db.slot_label[_slot]))
	if worn:
		var g: Dictionary = Db.gear[worn]
		list.append(_piece(worn, g.kit, Ui.btn(t("Tirar"), "madeira", func(): say(State.unequip(_slot)), 14), Ui.GOLD))
	else:
		list.append(Ui.hint(t("Nada vestido aqui.")))
	var any := false
	for i in State.data.inventory.size():
		var s = State.data.inventory[i]
		if not s or not Db.gear.has(s.id): continue
		var g: Dictionary = Db.gear[s.id]
		if g.slot != _slot or g.helmet != State.data.current: continue
		if not any: list.append(Ui.hint(t("Na mochila:")))
		any = true
		var bl := State.gear_block(s.id)
		var b := Ui.btn(t("Vestir") if bl == "" else t("Nv {n}", {"n": int(g.level)}), "verde", func(): say(State.equip_from_bag(i)), 14)
		b.disabled = bl != ""
		list.append(_piece(s.id, bl if bl else g.kit, b))
	if not any: list.append(Ui.hint(t("Nenhuma peça para este slot na mochila. Compre no mercadinho das fases.")))
	list.append(Ui.title(t("Kits do {v}", {"v": State.helmet.name}), 16))
	list.append(Ui.hint(t("Kit completo ({v}): +{v2}% de dano e +{v3}% de vida", {"v": Db.kits[State.data.current][State.full_kit - 1].name, "v2": 10, "v3": 10}) if State.full_kit
		else t("Vista as 5 peças do mesmo kit: +{v}% de dano e +{v2}% de vida.", {"v": 10, "v2": 10}), 14, Ui.OK if State.full_kit else Ui.MUTED))
	for i in Db.kits[State.data.current].size():
		var tier: int = i + 1
		var kit := []
		for s in Db.GEAR_SLOTS:
			var id := "eq_%s_%d_%s" % [State.data.current, tier, s]
			kit.append(Ui.slot({"id": id}, func():
				var g: Dictionary = Db.gear[id]
				say("%s · %s · %s · %s" % [g.name, Db.phase_name(int(g.phase)), t("{n} moedas", {"n": Db.num(g.price)}), g.bonus])
				, 44, false, not State.owns_gear(id)))
		var k: Dictionary = Db.kits[State.data.current][i]
		list.append(Ui.card(Ui.row([Ui.col([Ui.label(k.name, 15, Ui.TEXT, false, true), Ui.hint(t("Nv {n}", {"n": Db.kit_levels(State.data.current, tier)}), 13)], 0), Ui.row(kit, 4)], 8), Ui.WOOD3, Ui.WOOD2, 7))
	var r := Ui.row([left, Ui.scroll(Ui.col(list))], 16)
	r.set_meta("fixo", true)
	return r

## Botão "Equipar melhor"; sem nada melhor na mochila, some (ou fica apagado, com always).
func _best_btn(always := false) -> Control:
	var n := State.best_gear().size()
	if n == 0 and not always: return null
	var b := Ui.btn(t("Equipar melhor") if n else t("Você já usa as melhores peças"), "verde", func():
		_sel = -1
		say(State.wear_best()))
	b.disabled = n == 0
	return b

func _sell_btn() -> Control:
	var list := State.leftovers()
	if list.is_empty(): return null
	var total := State.worth(list)
	return Ui.btn(t("Vender sobras por {n}", {"n": Db.num(total)}), "roxo", func():
		var names := ", ".join(list.keys().map(func(k): return "%d× %s" % [list[k], Db.items[k].name]))
		if not await Ui.ask(t("Vender {itens} por {n} moedas? Suas melhores peças, as poções e o que as missões pedem ficam.", {"itens": names, "n": Db.num(total)}), t("Vender"), "roxo"): return
		_sel = -1
		var got := State.sell_leftovers(list)
		if got: Sfx.play("coins")
		say(t("Vendeu as sobras por {n} moedas.", {"n": Db.num(got)}) if got else t("A mochila mudou. Confira e tente de novo."), got == 0))

func _piece(id: String, sub: String, b: Control, border := Ui.WOOD3) -> Control:
	var g: Dictionary = Db.gear[id]
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	return Ui.card(Ui.row([Ui.image(Art.item_icon(id), 44), Ui.col([Ui.label(g.name, 16, Ui.TEXT, true, true), Ui.hint(sub, 13), Ui.hint(g.bonus, 14, Ui.OK)], 0), b], 10), border)

func _bag() -> Control:
	var inv: Array = State.data.inventory
	var cells := []
	var best := State.best_gear()
	for i in inv.size():
		var c := Ui.slot(inv[i], func(): _tap(i), 58, i == _sel)
		if i in best:
			var up := Ui.stroke(Ui.label("▲", 17, Ui.OK, false, true), 6)
			up.position = Vector2(3, -2)
			c.add_child(up)
		cells.append(c)
	var used := inv.filter(func(s): return s != null).size()
	var quick := []
	for q in 2:
		var id = State.data.quick[q]
		var have: int = State.count_item(id) if id else 0
		quick.append(Ui.col([Ui.label(t("Atalho {v}", {"v": q + 1}), 12, Ui.MUTED), Ui.slot({"id": id, "qty": have} if id else null, func():
			var s = inv[_sel] if _sel >= 0 else null
			if s and Db.items[s.id].kind == "consumivel":
				State.set_quick(q, s.id)
				say(t("{v} no atalho {v2}.", {"v": Db.items[s.id].name, "v2": q + 1}))
			elif id: State.set_quick(q, null)
			else: say(t("Só consumíveis podem ir para o atalho."), true)
			, 58, false, have == 0)], 2, false))
	var left := Ui.col([Ui.grid(6 if cells.size() <= 24 else 9, cells), Ui.row([Ui.hint(t("● {gold} · {used}/{bagSize} slots", {"gold": Db.num(State.data.gold), "used": used, "bagSize": State.data.inventory.size()}))] + quick, 10)], 10, false)
	left.custom_minimum_size.x = 380
	var r := Ui.row([left, Ui.scroll(_item_info())], 18)
	r.set_meta("fixo", true)
	return r

func _tap(i: int) -> void:
	var inv: Array = State.data.inventory
	# com uma pilha escolhida, tocar num espaço vazio ou no mesmo item move ou junta
	if _sel >= 0 and _sel != i and inv[_sel] and (inv[i] == null or inv[i].id == inv[_sel].id):
		var from := _sel
		_sel = i
		State.place_slot(false, from, false, i)
	else:
		_sel = -1 if inv[i] == null or _sel == i else i
	note = ""
	refresh()

func _item_info() -> Control:
	var s = State.data.inventory[_sel] if _sel >= 0 else null
	if s == null: return Ui.col([_best_btn(), _sell_btn(), Ui.hint(t("Toque num item para ver os detalhes. Depois, toque num espaço vazio para mover."))], 12)
	var d: Dictionary = Db.items[s.id]
	var kids := [Ui.row([Ui.image(Art.item_icon(s.id), 64), Ui.col([Ui.label(d.name, 19, Ui.rarity(s.id).lightened(0.35) if Db.gear.has(s.id) else Ui.GOLD, true, true),
		Ui.hint({"consumivel": t("Consumível"), "equipamento": t("Equipamento"), "material": t("Material")}.get(d.kind, "") + (" ×%d" % s.qty if s.qty > 1 else ""))], 0)], 12),
		Ui.hint(d.description, 15, Ui.TEXT), Ui.hint(t("O mercador paga ● {sell} cada.", {"sell": Db.num(d.sell)}))]
	var acts := []
	if Db.gear.has(s.id):
		var bl := State.gear_block(s.id)
		var b := Ui.btn(t("Vestir") if bl == "" else bl, "verde", func(): say(State.equip_from_bag(_sel)))
		b.disabled = bl != ""
		acts.append(b)
	elif d.kind == "consumivel":
		acts.append(Ui.btn(t("Usar"), "verde", func():
			var r := State.use_item(s.id)
			say(r.text, not r.ok)))
		for q in 2:
			acts.append(Ui.btn(t("Atalho {v}", {"v": q + 1}), "azul", func():
				State.set_quick(q, s.id)
				say(t("{name} no atalho {v}.", {"name": d.name, "v": q + 1})), 14))
	if Net.online:
		acts.append(Ui.btn(t("Largar no chão"), "madeira", func():
			drop.emit(_sel)
			_sel = -1, 14))
	acts.append(Ui.btn(t("Descartar"), "vermelho", func():
		if await Ui.ask(t("Jogar fora {qty}× {name}?", {"qty": s.qty, "name": d.name}), t("Descartar")):
			State.take_slot(_sel)
			_sel = -1, 14))
	kids.append(Ui.flow(acts, 8))
	return Ui.col(kids, 10)

func _bestiary() -> Control:
	var kills: Dictionary = State.data.kills
	var seen := 0
	var total := 0
	for k in kills:
		if kills[k] > 0:
			seen += 1
			total += int(kills[k])
	if _phase == 0: _phase = maxi(1, Db.phase_of(State.data.zone))
	var rows := [Ui.flow([Ui.label("%d/%d" % [seen, Db.monsters.size()], 17, Ui.GOLD, false, true), Ui.label(t(" espécies descobertas").strip_edges(), 15, Ui.MUTED),
		Ui.label("· " + Db.num(total), 17, Ui.GOLD, false, true), Ui.label(t(" monstros derrotados").strip_edges(), 15, Ui.MUTED)], 6)]
	for p in range(1, Db.PHASES + 1):
		var ids := []
		for m in Db.monsters.values(): if int(m.phase) == p: ids.append(m.id)
		var open := p == _phase
		var got := ids.filter(func(i): return kills.get(i, 0) > 0).size()
		var known := State.knows_phase(p) or p == Db.phase_of(State.data.zone) or got > 0
		rows.append(Ui.btn("%s  %s   %d/%d" % ["▾" if open else "▸", Db.phase_name(p) if known else "%d · ???" % p, got, ids.size()], "ouro" if open else "madeira", func():
			_phase = -1 if open else p
			refresh(), 15))
		if not open: continue
		var cards := []
		for id in ids:
			var m: Dictionary = Db.monsters[id]
			var n := int(kills.get(id, 0))
			var info := [Ui.label(m.name if n else (t("Chefe ???") if m.boss else "???"), 15, Ui.DANGER if m.boss else Ui.TEXT, true, true)]
			if n:
				info.append(Ui.hint("%s · %s HP · %s XP" % [t("Nv {n}", {"n": int(m.level)}), Db.big(m.hp), Db.num(m.xp)], 13))
				var common: Array = m.drops.filter(func(d): return not d.item.begins_with("eq_")).map(func(d): return "%s %s" % [Db.items[d.item].name, Db.chance(d.chance)])
				info.append(Ui.hint("%s×  %s" % [Db.num(n), t("Solta: {v}", {"v": ", ".join(common)})], 13, Ui.OK))
				var rare: Array = m.drops.filter(func(d): return d.item.begins_with("eq_")).map(func(d): return d.chance)
				var lo := Db.chance(rare.min()) if rare else ""
				var hi := Db.chance(rare.max()) if rare else ""
				if rare: info.append(Ui.hint(t("Raro: {n} peças de kits antigos ({a} cada)", {"n": rare.size(), "a": lo}) if lo == hi else t("Raro: {n} peças de kits antigos ({a} a {b} cada)", {"n": rare.size(), "a": lo, "b": hi}), 13, Ui.GOLD))
			var c := Ui.card(Ui.row([Ui.monster(id, 50, n > 0), Ui.col(info, 0)], 8))
			c.custom_minimum_size.x = 300
			cards.append(c)
		rows.append(Ui.flow(cards, 8))
	return Ui.col(rows)
