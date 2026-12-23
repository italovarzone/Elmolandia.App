class_name ElmoneyPanel extends Modal
## Loja de elmoneys: pacotes (pagos na LivePix, no navegador) e vantagens permanentes.

signal loaded(info: Dictionary)
signal paying ## abriu o pagamento no navegador

var _i := {}
var _ok := false
var _busy := false

func _init() -> void:
	heading = t("Loja")
	icon = Art.icon("elmoney")
	watch = false

func _ready() -> void:
	super()
	var tm := Timer.new()
	tm.wait_time = 8
	tm.autostart = true
	tm.timeout.connect(load_all)
	add_child(tm)
	load_all()

func extras() -> Array:
	var more := Ui.btn(t("Comprar elmoneys"), "ouro", _to_packs, 15)
	more.disabled = _i.is_empty()
	return [more, Ui.image(Art.icon("elmoney"), 26), Ui.label(Db.num(_i.get("elmoney", 0)), 20, Ui.SKY, false, true)]

## Os pacotes ficam no fim da lista: o botão do topo leva direto até eles.
func _to_packs() -> void:
	create_tween().tween_property(_sc, "scroll_vertical", int(_sc.get_v_scroll_bar().max_value), 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)

func load_all() -> void:
	var r := await Api.request(Api.GET, "/shop")
	if not is_inside_tree(): return
	if r.ok:
		if r.data == _i: return
		take(r.data)
		loaded.emit(_i)
	else: say(r.error, true)

func take(info: Dictionary) -> void:
	if info == _i: return
	_i = info
	refresh()

func _run(path: String, body: Dictionary) -> Dictionary:
	if _busy: return {"ok": false, "error": ""}
	_busy = true
	var r := await Api.request(Api.POST, path, body, 15)
	_busy = false
	return r

## Preço, quanto falta e a compra, sempre com confirmação.
func _price(id: String, name_: String, done: String) -> Control:
	var cost := int(_i.perks[id].price)
	var miss := maxi(0, cost - int(_i.elmoney))
	var b := Ui.btn(Db.num(cost), "verde", func(): _buy(id, name_, done), 18)
	b.icon = Art.icon("elmoney")
	b.add_theme_constant_override("icon_max_width", 24)
	b.disabled = miss > 0
	var l := Ui.label(t("Faltam {n} elmoneys", {"n": Db.num(miss)}), 13, Ui.MUTED) if miss else null
	if l: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return Ui.col([b, l], 2, false)

func _buy(id: String, name_: String, done: String) -> void:
	if not await Ui.ask(t("Comprar {name} por {n} elmoneys?", {"name": name_, "n": Db.num(int(_i.perks[id].price))}), t("Comprar"), "verde"): return
	if not is_inside_tree(): return
	var r := await _run("/shop/perk", {"perk": id})
	if not is_inside_tree(): return
	say(done if r.ok else r.error, not r.ok)
	# comprou, já leva: o mascote novo aparece do lado do herói
	if r.ok and id.begins_with("pet_"): await _choose(id.trim_prefix("pet_"))
	if is_inside_tree(): load_all()

## Leva o mascote com este personagem; null deixa em casa.
func _choose(pet: Variant, away := false) -> void:
	if _busy: return
	_busy = true
	var e := await State.choose_pet(pet, away)
	_busy = false
	if not is_inside_tree(): return
	if e: say(e, true)
	refresh()

func _perk(id: String, name_: String, text: String, owned: String, done: String) -> Control:
	var end: Control = Ui.label(owned, 15, Ui.OK) if id in _i.owned else _price(id, name_, done)
	end.size_flags_vertical = SIZE_SHRINK_CENTER
	return Ui.card(Ui.row([Ui.image(Art.icon("shop-" + id), 84), Ui.col([Ui.label(t("Para sempre"), 13, Ui.GOLD), Ui.label(name_, 18, Ui.TEXT, false, true), Ui.hint(text)], 0), end], 14), Ui.BORDER)

func _pet(row: int) -> Control:
	var p: Array = Pet.LIST[row]
	var out: bool = State.character.get("pet") == p[0]
	var away: bool = out and State.character.get("petAway") == true
	var owned: bool = "pet_" + p[0] in _i.owned
	var me := State.pet_of(p[0])
	var who := Ui.col([Pet.Face.new(row, 80, out and not away), Ui.label(t(p[1]), 17, Ui.GOLD if out else Ui.TEXT, false, true)], 3)
	if owned: who.add_child(Pet.Bar.new(me.level, me.xp, State.pet_life_of(p[0])))
	who.custom_minimum_size.x = 116
	who.size_flags_horizontal = SIZE_FILL
	for l in who.get_children():
		if l is Label: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var info := Ui.col([Ui.hint(t(p[2]), 13)], 3)
	var top_hp := Pet.max_hp(p[0], me.level)
	info.add_child(Ui.label("%s %s/%s · %s" % [t("Vida"), Db.num(me.hp), Db.num(top_hp), t("luta bem até monstros Nv {n}", {"n": Pet.match_level(me.level)})] if owned else "%s %s" % [t("Vida"), t("{a} a {b}", {"a": Pet.max_hp(p[0], 1), "b": Db.num(Pet.max_hp(p[0], Pet.MAX_LEVEL))})], 14, Color("#ff9f8a") if owned and me.hp <= 0 else Ui.TEXT, true))
	for x in Pet.PASSIVES[p[0]]:
		info.add_child(Ui.label(t(x[1]), 15, Ui.GOLD, false, true))
		info.add_child(Ui.label(Pet.passive_text(x, me.level if owned else 0), 14, Ui.TEXT, true))
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	info.size_flags_vertical = SIZE_EXPAND_FILL
	var end: Control
	if owned:
		var k := [Ui.btn(t("Acompanhar"), "ouro" if out and not away else "madeira", func(): if not out or away: _choose(p[0]), 15), Ui.btn(t("Guardar"), "ouro" if away else "madeira", func(): if not away: _choose(p[0], true), 15)]
		if out and me.hp <= 0: k = [Ui.btn(t("Reanimar"), "verde", func():
			var r := State.revive_pet()
			say(r.text, not r.ok)
			refresh(), 15)]
		if out: k.append(Ui.btn(t("Deixar em casa"), "madeira", func(): _choose(null), 15))
		for b in k: b.size_flags_horizontal = SIZE_EXPAND_FILL
		end = Ui.row(k, 6)
	else: end = _price("pet_" + p[0], t(p[1]), t("{name} agora é seu!", {"name": t(p[1])}))
	var top := Ui.row([who, info], 10)
	top.size_flags_vertical = SIZE_EXPAND_FILL
	var card := Ui.card(Ui.col([top, end], 6), Ui.GOLD if out else Ui.WOOD3)
	card.size_flags_horizontal = SIZE_EXPAND_FILL
	return card

func build() -> Control:
	if _i.is_empty(): return Ui.hint(t("Carregando..."), 16)
	var cost := int(_i.perks.teleporte.price)
	var k := [Ui.title(t("Vantagens permanentes"))]
	if _i.perks.has("mochila"): k.append(_perk("mochila", t("Mochila maior"), t("Mais 12 espaços na mochila, de 24 para 36. Vale para sempre, em todos os personagens da conta."), t("Comprada: 36 espaços"), t("Mochila maior liberada: agora são 36 espaços!")))
	k.append(_perk("teleporte", t("Teleporte permanente"), t("Viaje na hora para o acampamento de qualquer lugar que você já explorou. Vale para sempre, em todos os personagens da conta."), t("Comprado: use no Mapa"), t("Teleporte liberado para sempre! Use no Mapa.")))
	var pets := []
	for r in Pet.LIST.size():
		if _i.perks.has("pet_" + Pet.LIST[r][0]): pets.append(_pet(r))
	if pets.size():
		k.append(Ui.title(t("Mascotes")))
		k.append(Ui.hint(t("Acompanhando, o mascote morde quem você ataca, busca o que cai no chão, usa as passivas e aprende toda a experiência que você ganha. Guardado, vira uma essência em volta do herói e aprende só 20%. O nível vai até 50, separado em cada personagem, e nada disso tira experiência de você.")))
		k.append(Ui.hint(t("Os monstros revidam. Quase sem vida, ele recua e se recupera; se desmaiar, só volta com a Poção Pet, do Mercador Bento.")))
		var g := Ui.grid(2, pets, 10)
		g.size_flags_horizontal = SIZE_EXPAND_FILL
		k.append(g)
	k.append(Ui.title(t("Comprar elmoneys")))
	k.append(Ui.row([Ui.btn("✓" if _ok else "  ", "verde" if _ok else "madeira", func():
		_ok = not _ok
		refresh()), Ui.hint(t("Li e concordo: elmoneys são itens digitais, entregues logo após a confirmação do pagamento, e só valem dentro do jogo. Esta compra não tem reembolso, exceto nos casos previstos em lei. Menores de idade precisam da autorização dos responsáveis."), 13)], 10))
	var packs := []
	for id in _i.packs:
		var p: Dictionary = _i.packs[id]
		var b := Ui.btn("R$ %s" % str(p.cents / 100.0).trim_suffix(".0").replace(".", ","), "azul", func():
			var r := await _run("/shop/checkout", {"pack": id, "accepted": true})
			if not is_inside_tree(): return
			if r.ok and str(r.data.url).begins_with("https://"):
				paying.emit()
				OS.shell_open(r.data.url)
			say(t("Pague na aba da LivePix. Os elmoneys aparecem aqui assim que o pagamento for confirmado.") if r.ok else r.error, not r.ok))
		b.disabled = not _ok
		var c := Ui.card(Ui.col([Ui.label(t("Paga o teleporte") if p.elmoney == cost else " ", 12, Ui.GOLD), Ui.image(Art.icon("elmoney"), 48), Ui.label(Db.num(p.elmoney), 20, Ui.SKY, false, true), b], 4), Ui.BORDER if p.elmoney == cost else Ui.WOOD3)
		for l in c.get_child(0).get_children():
			if l is Label: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		packs.append(c)
	k.append(Ui.row(packs))
	k.append(Ui.hint(t("O pagamento é feito na LivePix, em outra aba. Elmoneys ficam na sua conta e só valem dentro do jogo.")))
	if _i.get("contact"): k.append(Ui.hint(t("Problema com uma compra? Fale com {email}", {"email": _i.contact})))
	return Ui.col(k, 8)
