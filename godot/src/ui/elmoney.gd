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
func _choose(pet: Variant) -> void:
	var r := await _run("/characters/%s/pet" % State.character.id, {"pet": pet})
	if r.ok: State.set_pet(r.data.pet)
	elif is_inside_tree() and r.error: say(r.error, true)
	if is_inside_tree(): refresh()

func _perk(id: String, name_: String, text: String, owned: String, done: String) -> Control:
	var end: Control = Ui.label(owned, 15, Ui.OK) if id in _i.owned else _price(id, name_, done)
	end.size_flags_vertical = SIZE_SHRINK_CENTER
	return Ui.card(Ui.row([Ui.image(Art.icon("shop-" + id), 84), Ui.col([Ui.label(t("Para sempre"), 13, Ui.GOLD), Ui.label(name_, 18, Ui.TEXT, false, true), Ui.hint(text)], 0), end], 14), Ui.BORDER)

func _pet(row: int) -> Control:
	var p: Array = Pet.LIST[row]
	var out: bool = State.character.get("pet") == p[0]
	var end: Control
	if "pet_" + p[0] in _i.owned: end = Ui.btn(t("Deixar em casa") if out else t("Levar junto"), "madeira" if out else "azul", func(): _choose(null if out else p[0]))
	else: end = _price("pet_" + p[0], t(p[1]), t("{name} agora é seu!", {"name": t(p[1])}))
	var text := Ui.hint(t(p[2]), 13)
	text.size_flags_vertical = SIZE_EXPAND_FILL
	var c := Ui.col([Pet.Face.new(row, 80, out), Ui.label(t(p[1]), 17, Ui.GOLD if out else Ui.TEXT, false, true), text, end], 4)
	for l in c.get_children():
		if l is Label: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var card := Ui.card(c, Ui.GOLD if out else Ui.WOOD3)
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
		k.append(Ui.hint(t("Seguem o herói e buscam as moedas e os itens que caem por perto. Todos fazem o mesmo: escolha pela cara. Os outros jogadores também veem.")))
		var g := Ui.grid(4, pets, 10)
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
