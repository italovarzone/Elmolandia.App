class_name ShopPanel extends Modal
## Mercado do Bento e açougue do Joaquim: comprar e vender.

const POTIONS := ["pocao_vida", "pocao_mana", "pocao_grande", "pocao_pet"]

var vendor := "bento"
var phase := 1

func _init(v: String, p: int) -> void:
	vendor = v
	phase = p
	heading = Db.vendors[v].name
	icon = Art.tex(Db.vendors[v].portrait)
	if v == "bento":
		tabs = [{"id": "equipamento", "text": t("Equipamentos"), "icon": "equipamento"}, {"id": "pocoes", "text": t("Poções")}, {"id": "vender", "text": t("Vender")}]
		tab = "equipamento" if _gear().size() else "pocoes"

func extras() -> Array:
	return [Ui.price(State.data.gold, 20)]

func _gear() -> Array:
	var l := Db.gear.values().filter(func(g): return int(g.phase) == phase and g.helmet == State.data.current)
	return l + Db.gear.values().filter(func(g): return int(g.phase) == phase and g.helmet != State.data.current)

func _row(id: String, name_: String, detail: String, b: Control, mine := false) -> Control:
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	b.custom_minimum_size.x = 120
	return Ui.card(Ui.row([Ui.image(Art.item_icon(id), 46), Ui.col([Ui.label(name_, 16, Ui.TEXT, true, true), Ui.hint(detail)], 0), b], 12), Ui.BORDER if mine else Ui.WOOD3)

func _buy_btn(id: String, cost: int, done: String) -> Button:
	var b := Ui.btn(Db.num(cost), "verde" if State.data.gold >= cost else "madeira", func():
		if State.data.gold < cost:
			say(t("Moedas insuficientes."), true)
			return
		if State.room_for(id) <= 0:
			say(t("Inventário cheio."), true)
			return
		State.add_item(id, 1)
		State.add_gold(-cost)
		Sfx.play("coins")
		say(done))
	b.icon = Art.tex("moeda")
	b.add_theme_constant_override("icon_max_width", 20)
	return b

func _item(id: String) -> Control:
	var d: Dictionary = Db.items[id]
	return _row(id, t("{name} (tem {n})", {"name": d.name, "n": State.count_item(id)}), d.description, _buy_btn(id, Db.shop_price(id, phase), t("Comprou {name}.", {"name": d.name})))

func build() -> Control:
	var rows := [Ui.hint(Db.vendors[vendor].quote)]
	if vendor == "bento" and tab != "vender": rows.append(Ui.hint(t("O equipamento desta fase só se compra aqui: dos monstros caem materiais, poções e peças de kits antigos."), 13, Ui.OK))
	if vendor == "acougue":
		for id in Db.items: if Db.items[id].get("food"): rows.append(_item(id))
	elif tab == "pocoes":
		for id in POTIONS: rows.append(_item(id))
	elif tab == "vender":
		rows.append(_sell(false))
		rows.append(_sell(true))
		for id in POTIONS: if State.count_item(id) > 0: rows.append(_sell_potion(id))
	else:
		var list := _gear()
		if list.is_empty(): rows.append(Ui.hint(t("Nada por enquanto."), 16))
		for g in list:
			var own: bool = g.helmet == State.data.current
			var cls: String = Db.helmets[g.helmet].name
			var lock := t(" · você é Nv {n}", {"n": State.level}) if own and State.level < g.level else ""
			var done := t("Comprou {name}. É do {cls}: guarde no banco ou use com essa classe.", {"name": g.name, "cls": cls}) if not own else t("Comprou {name}! Vista pelo botão Equipamento.", {"name": g.name}) if State.level >= g.level else t("Comprou {name}. Dá para vestir no nível {n}.", {"name": g.name, "n": int(g.level)})
			rows.append(_row(g.id, t("{name} (já tem)", {"name": g.name}) if State.owns_gear(g.id) else g.name, "%s · %s · %s%s · %s" % [cls, Db.slot_label[g.slot], t("Nv {n}", {"n": int(g.level)}), lock, g.bonus], _buy_btn(g.id, int(g.price), done), own))
	return Ui.col(rows)

## Uma linha por poção que a pessoa tem: vende uma ou todas, sem misturar com o resto.
func _sell_potion(id: String) -> Control:
	var d: Dictionary = Db.items[id]
	var have := State.count_item(id)
	var words := func(n: int) -> Dictionary: return {"n": n, "name": d.name, "total": Db.num(n * int(d.sell))}
	var give := func(n: int) -> void:
		# a mochila pode ter mudado enquanto a pergunta estava aberta
		if State.count_item(id) < n:
			say(t("Você não tem mais essa quantidade."), true)
			return
		State.remove_item(id, n)
		State.add_gold(n * int(d.sell))
		Sfx.play("coins")
		say(t("Vendeu {n}× {name} por {total} moedas.", words.call(n)))
	var kids := [Ui.btn(t("Vender 1"), "roxo", func(): give.call(1))]
	if have > 1: kids.append(Ui.btn(t("Vender as {n}", {"n": have}), "roxo", func():
		if await Ui.ask(t("Vender {n}× {name} por {total} moedas?", words.call(have)), t("Vender"), "roxo"): give.call(have)))
	var end := Ui.row(kids, 8)
	end.alignment = BoxContainer.ALIGNMENT_END
	return _row(id, t("{name} (tem {n})", {"name": d.name, "n": have}), t("O mercador paga ● {sell} cada.", {"sell": Db.num(d.sell)}), end)

func _sell(gear: bool) -> Control:
	var total := 0
	var names := {}
	for s in State.data.inventory:
		if s and (Db.gear.has(s.id) if gear else Db.items[s.id].kind == "material"):
			total += int(Db.items[s.id].sell) * int(s.qty)
			names[s.id] = names.get(s.id, 0) + int(s.qty)
	var text := ", ".join(names.keys().map(func(k): return "%d× %s" % [names[k], Db.items[k].name]))
	var b := Ui.btn(t("Vender por {n}", {"n": Db.num(total)}), "roxo", func():
		if total == 0:
			say(t("Nenhuma peça na mochila para vender.") if gear else t("Você não tem materiais para vender."), true)
			return
		if gear and not await Ui.ask(t("Vender {a} peça(s) por {b} moedas? As que você veste ficam.", {"a": names.values().reduce(func(x, y): return x + y, 0), "b": Db.num(total)}), t("Vender"), "roxo"): return
		for id in names: State.remove_item(id, names[id])
		State.add_gold(total)
		Sfx.play("coins")
		say(t("Vendeu as peças por {n} moedas.", {"n": Db.num(total)}) if gear else t("Vendeu tudo por {n} moedas.", {"n": Db.num(total)})))
	if gear: return _row("eq_guerreiro_1_peitoral", t("Equipamentos da mochila"), text if text else t("Nenhuma peça na mochila. As que você veste nunca são vendidas."), b)
	return _row("gel_gosma", t("Materiais da mochila"), text if text else t("Nenhum material na mochila."), b)
