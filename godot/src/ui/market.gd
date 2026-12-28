class_name MarketPanel extends Modal
## Banca dos jogadores no Mercadão: comprar, anunciar e retirar.

const MAX := 10
const MAX_PRICE := 100000000

var _all := []
var _mine := []
var _loaded := false
var _filter := ""
var _sel := ""
var _busy := false
var _list: VBoxContainer
var _qty := "1"
var _price := ""

func _init() -> void:
	heading = t("Banca dos Jogadores")
	icon = Art.tex("feirante_0")
	tab = "comprar"

func _ready() -> void:
	super()
	var tm := Timer.new()
	tm.wait_time = 15
	tm.autostart = true
	tm.timeout.connect(load_all)
	add_child(tm)
	Net.market_tx.connect(func(_x): load_all())
	load_all()

func extras() -> Array:
	return [Ui.price(State.data.gold, 20)]

func load_all() -> void:
	var r := await Api.request(Api.GET, "/characters/%s/market" % State.character.id)
	if not is_inside_tree(): return
	if r.ok:
		_loaded = true
		if [r.data.listings, r.data.mine].hash() == [_all, _mine].hash() and _all.size(): return
		_all = r.data.listings
		_mine = r.data.mine
	else:
		note = r.error
		note_bad = true
	if not get_viewport().gui_get_focus_owner() is LineEdit: refresh()

static func left(at: float) -> String:
	var m := maxi(0, floori((at - Time.get_unix_time_from_system() * 1000) / 60000))
	if m >= 2880: return Db.t("{n} dias", {"n": ceili(m / 1440.0)})
	return "%d h" % (m / 60) if m >= 120 else "%d min" % m

static func about(id: String) -> String:
	if Db.gear.has(id):
		var g: Dictionary = Db.gear[id]
		return "%s · %s · %s · %s" % [Db.slot_label[g.slot], g.kit, Db.t("Nv {n}", {"n": int(g.level)}), g.bonus]
	return Db.items[id].description

## Grava o save, pede ao servidor, aplica a transferência devolvida e recarrega.
func _act(method: int, path: String, body: Variant, done: String) -> void:
	if _busy: return
	_busy = true
	await State.flush()
	var r := await Api.request(method, "/characters/%s/market%s" % [State.character.id, path], body)
	if r.ok:
		Sfx.play("coins")
		await State.settle_transfer(r.data.tx)
	_busy = false
	if not is_inside_tree(): return
	say(done if r.ok else r.error, not r.ok)
	load_all()

func _row(id: String, name_: String, detail: String, acts: Array) -> Control:
	return Ui.card(Ui.row([Ui.image(Art.item_icon(id), 46), Ui.col([Ui.label(name_, 16, Ui.TEXT, true, true), Ui.hint(detail, 13)], 0)] + acts, 10))

func build() -> Control:
	tabs = [{"id": "comprar", "text": t("Comprar")}, {"id": "vender", "text": t("Vender")}, {"id": "minhas", "text": t("Minhas vendas ({a}/{b})", {"a": _mine.size(), "b": MAX})}]
	match tab:
		"vender": return _sell_tab()
		"minhas": return _mine_tab()
	var f := Ui.field(t("Buscar item ou vendedor"), _filter)
	f.text_changed.connect(func(v):
		_filter = v
		_fill())
	_list = Ui.col([])
	_fill()
	return Ui.col([f, _list])

func render() -> void:
	if tabs.is_empty(): tabs = [{"id": "comprar", "text": t("Comprar")}, {"id": "vender", "text": t("Vender")}, {"id": "minhas", "text": t("Minhas vendas ({a}/{b})", {"a": 0, "b": MAX})}]
	tabs[2].text = t("Minhas vendas ({a}/{b})", {"a": _mine.size(), "b": MAX})
	await super()

func _fill() -> void:
	for k in _list.get_children(): k.queue_free()
	var w := _filter.to_lower().strip_edges()
	var l := _all.filter(func(x): return Db.items.has(x.item) and (w == "" or w in (Db.items[x.item].name + " " + x.seller).to_lower()))
	if l.is_empty(): _list.add_child(Ui.hint(t("Carregando...") if not _loaded else t("Nada com esse nome.") if w else t("A banca está vazia. Que tal ser o primeiro a vender?"), 16))
	for x in l:
		var q: LineEdit = Ui.num_field("1", 70) if x.qty > 1 else null
		var name_: String = Db.items[x.item].name
		var b := Ui.btn("● " + t("{n} cada", {"n": Db.num(x.price)}), "verde", func():
			var n := Ui.int_of(q) if q else 1
			var total := n * int(x.price)
			if n < 1 or n > x.qty: say(t("Escolha de 1 a {n}.", {"n": int(x.qty)}), true)
			elif State.data.gold < total: say(t("Moedas insuficientes."), true)
			elif not State.can_receive([], [{"id": x.item, "qty": n}]): say(t("Abra espaço na mochila para comprar."), true)
			elif await Ui.ask(t("Comprar {n}× {name} de {seller} por {total} moedas?", {"n": n, "name": name_, "seller": x.seller, "total": Db.num(total)}), t("Comprar"), "verde"):
				_act(Api.POST, "/%s/buy" % x.id, {"qty": n}, t("Você comprou {n}× {name}.", {"n": n, "name": name_}))
			, 14)
		_list.add_child(_row(x.item, name_ + (" ×%d" % x.qty if x.qty > 1 else ""), t("{seller} · sai em {time} · {info}", {"seller": x.seller, "time": left(x.expiresAt), "info": about(x.item)}), [q, b]))

func _sell_tab() -> Control:
	var have := {}
	for s in State.data.inventory: if s: have[s.id] = have.get(s.id, 0) + int(s.qty)
	if have.is_empty(): return Ui.hint(t("Sua mochila está vazia. Peças vestidas precisam ser tiradas antes de vender."), 16)
	var cells := []
	for id in have:
		cells.append(Ui.slot({"id": id, "qty": have[id]}, func():
			_sel = id
			_qty = "1"
			_price = str(maxi(1, int(Db.items[id].sell) * 2))
			refresh(), 56, id == _sel))
	var kids := [Ui.flow(cells)]
	if not have.has(_sel):
		kids.append(Ui.hint(t("Escolha um item da mochila para anunciar.")))
	else:
		var name_: String = Db.items[_sel].name
		var q := Ui.num_field(_qty, 100)
		var p := Ui.num_field(_price, 140)
		q.text_changed.connect(func(v): _qty = v)
		p.text_changed.connect(func(v): _price = v)
		kids.append(Ui.card(Ui.col([Ui.row([Ui.image(Art.item_icon(_sel), 48), Ui.col([Ui.label(name_, 17, Ui.TEXT, false, true), Ui.hint(t("{info} O Mercador Bento paga {n}.", {"info": about(_sel), "n": Db.num(Db.items[_sel].sell)}), 13)], 0)], 10),
			Ui.row([Ui.label(t("Estoque")), q, Ui.label(t("Preço por unidade")), p, Ui.spacer(), Ui.btn(t("Pôr à venda por 7 dias"), "verde", func():
				var n := Ui.int_of(q)
				var v := Ui.int_of(p)
				if n < 1 or n > have[_sel]: say(t("Estoque: escolha de 1 a {n}.", {"n": have[_sel]}), true)
				elif v < 1 or v > MAX_PRICE: say(t("Preço: de 1 a {n} moedas.", {"n": Db.num(MAX_PRICE)}), true)
				elif _mine.size() >= MAX: say(t("Limite de {n} anúncios.", {"n": MAX}), true)
				else: _act(Api.POST, "", {"item": _sel, "qty": n, "price": v}, t("{name} à venda por 7 dias.", {"name": name_})))], 10)], 10), Ui.BORDER))
	return Ui.col(kids, 12)

func _mine_tab() -> Control:
	if _mine.is_empty(): return Ui.hint(t("Você não tem nada à venda agora.") if _loaded else t("Carregando..."), 16)
	return Ui.col(_mine.filter(func(x): return Db.items.has(x.item)).map(func(x):
		var name_: String = Db.items[x.item].name
		return _row(x.item, "%s ×%d" % [name_, x.qty], t("{n} moedas cada · sai em {time}", {"n": Db.num(x.price), "time": left(x.expiresAt)}), [Ui.btn(t("Retirar"), "madeira", func():
			if not State.can_receive([], [{"id": x.item, "qty": x.qty}]): say(t("Abra espaço na mochila para retirar."), true)
			else: _act(Api.DEL, "/" + x.id, null, t("{name} voltou para você.", {"name": name_})))])))
