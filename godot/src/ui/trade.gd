class_name TradePanel extends Modal
## Troca entre dois jogadores no mesmo lugar.

const MAX := 8

var partner := ""
var _items := []
var _gold := 0
var _view := {"mine": {"gold": 0, "items": []}, "theirs": {"gold": 0, "items": []}, "okMine": false, "okTheirs": false}
var _send_at := 0.0
var _wait := false

func _init(who: String) -> void:
	partner = who
	heading = t("Troca") + " " + t("com {name}", {"name": who})
	icon = Art.icon("amigos")
	watch = false

func _ready() -> void:
	super()
	Net.trade_state.connect(func(v):
		_view = v
		_wait = false
		refresh())

func _process(_d: float) -> void:
	if _send_at and Time.get_ticks_msec() > _send_at:
		_send_at = 0
		Net.send({"t": "trade-offer", "gold": _gold, "items": _items})

func _changed_offer() -> void:
	note = ""
	_send_at = Time.get_ticks_msec() + 250
	refresh()

func _of(id: String) -> int:
	for x in _items: if x.id == id: return x.qty
	return 0

func _put(id: String, n: int) -> void:
	n = mini(n, State.count_item(id) - _of(id))
	if n <= 0: return
	for x in _items:
		if x.id == id:
			x.qty += n
			_changed_offer()
			return
	if _items.size() >= MAX:
		say(t("No máximo {n} tipos de item por troca.", {"n": MAX}), true)
		return
	_items.append({"id": id, "qty": n})
	_changed_offer()

func _take(id: String) -> void:
	_items = _items.filter(func(x): return x.id != id)
	_changed_offer()

func _list(o: Dictionary, mine: bool) -> Control:
	var k := [Ui.price(t("{n} moedas", {"n": Db.num(o.gold)}))]
	if o.items.is_empty(): k.append(Ui.hint(t("Toque nos itens da mochila para oferecer.") if mine else t("Nada ainda.")))
	for x in o.items:
		k.append(Ui.row([Ui.image(Art.item_icon(x.id), 34) if Db.items.has(x.id) else null, Ui.label(Db.items[x.id].name if Db.items.has(x.id) else x.id, 15, Ui.TEXT, true), Ui.label("×%d" % x.qty, 15, Ui.GOLD), Ui.btn("✕", "link", _take.bind(x.id), 14) if mine else null], 8))
	return Ui.col(k, 4)

func build() -> Control:
	var g := Ui.num_field(str(_gold), 130)
	var set_gold := func(_x = null):
		var v := clampi(Ui.int_of(g), 0, State.data.gold)
		if v != _gold:
			_gold = v
			_changed_offer()
	g.text_submitted.connect(set_gold)
	g.focus_exited.connect(set_gold)
	var cells := []
	for s in State.data.inventory:
		if s: cells.append(Ui.slot({"id": s.id, "qty": s.qty}, _put.bind(s.id, int(s.qty)), 50, false, State.count_item(s.id) <= _of(s.id)))
	var head := func(x, ok): return Ui.row([Ui.title(x, 17), Ui.label(t("✓ confirmado"), 14, Ui.OK) if ok else null], 10)
	var mine := Ui.card(Ui.col([head.call(t("Você oferece"), _view.okMine), Ui.row([Ui.label(t("Moedas")), g, Ui.label(t("de {n}", {"n": Db.num(State.data.gold)}), 14, Ui.MUTED)]), _list({"gold": _gold, "items": _items}, true), Ui.label(t("Sua mochila"), 15, Ui.FOCUS), Ui.flow(cells, 4)], 8), Ui.OK if _view.okMine else Ui.WOOD3)
	var theirs := Ui.card(Ui.col([head.call(t("{name} oferece", {"name": partner}), _view.okTheirs), _list(_view.theirs, false)], 8), Ui.OK if _view.okTheirs else Ui.WOOD3)
	var ok := Ui.btn(t("Esperando o outro...") if _view.okMine else t("Confirmar troca"), "verde", _confirm)
	ok.disabled = _view.okMine or _wait or _send_at > 0
	return Ui.col([Ui.row([mine, theirs], 12), Ui.row([Ui.hint(t("Mudou a oferta, as confirmações caem. A troca fecha quando os dois confirmam."), 13), Ui.btn(t("Cancelar"), "vermelho", close_it), ok], 10)], 10)

func _confirm() -> void:
	if not State.can_receive(_items, _view.theirs.items):
		say(t("Sem espaço na mochila para o que vai chegar."), true)
		return
	_wait = true
	refresh()
	# o servidor confere o save gravado: manda o mais recente antes de confirmar
	await State.flush()
	Net.send({"t": "trade-ok"})
