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
	return [Ui.image(Art.icon("elmoney"), 26), Ui.label(Db.num(_i.get("elmoney", 0)), 20, Ui.SKY, false, true)]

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

func build() -> Control:
	if _i.is_empty(): return Ui.hint(t("Carregando..."), 16)
	var cost := int(_i.perks.teleporte.price)
	var miss := maxi(0, cost - int(_i.elmoney))
	var end: Control
	if "teleporte" in _i.owned: end = Ui.label(t("Comprado: use no Mapa"), 15, Ui.OK)
	else:
		var b := Ui.btn(Db.num(cost), "verde", func():
			var r := await _run("/shop/perk", {"perk": "teleporte"})
			if not is_inside_tree(): return
			say(t("Teleporte liberado para sempre! Use no Mapa.") if r.ok else r.error, not r.ok)
			load_all(), 18)
		b.icon = Art.icon("elmoney")
		b.add_theme_constant_override("icon_max_width", 24)
		b.disabled = miss > 0
		end = Ui.col([b, Ui.label(t("Faltam {n} elmoneys", {"n": Db.num(miss)}), 13, Ui.MUTED) if miss else null], 2, false)
	end.size_flags_vertical = SIZE_SHRINK_CENTER
	var k := [Ui.title(t("Vantagens permanentes")), Ui.card(Ui.row([Ui.image(Art.icon("shop-teleporte"), 84), Ui.col([Ui.label(t("Para sempre"), 13, Ui.GOLD), Ui.label(t("Teleporte permanente"), 18, Ui.TEXT, false, true), Ui.hint(t("Viaje na hora para o acampamento de qualquer lugar que você já explorou. Vale para sempre, em todos os personagens da conta."))], 0), end], 14), Ui.BORDER), Ui.title(t("Comprar elmoneys"))]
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
