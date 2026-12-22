class_name FriendsPanel extends Modal
## Amigos: pedidos, quem está online e quem está por perto.

signal trade(name: String)

var _l := []
var _loaded := false
var _typed := ""

func _init() -> void:
	heading = t("Amigos")
	icon = Art.icon("amigos")
	watch = false

func _ready() -> void:
	super()
	var tm := Timer.new()
	tm.wait_time = 15
	tm.autostart = true
	tm.timeout.connect(load_all)
	add_child(tm)
	Net.social.connect(func(_k, _n): load_all())
	Net.joined.connect(func(_p): refresh())
	Net.left.connect(func(_p): refresh())
	load_all()

func _path(x := "") -> String:
	return "/characters/%s/friends%s" % [State.character.id, x]

func load_all() -> void:
	var r := await Api.request(Api.GET, _path())
	if not is_inside_tree(): return
	if r.ok:
		_l = r.data
		_loaded = true
	else:
		note = r.error
		note_bad = true
	if not get_viewport().gui_get_focus_owner() is LineEdit: refresh()

func _do(method: int, path: String, body: Variant, done: String) -> void:
	var r := await Api.request(method, _path(path), body)
	if not is_inside_tree(): return
	say(done if r.ok else r.error, not r.ok)
	load_all()

static func add_friend(who: String) -> Dictionary:
	var r := await Api.request(Api.POST, "/characters/%s/friends" % State.character.id, {"name": who})
	if not r.ok: return {"ok": false, "text": r.error}
	return {"ok": true, "text": Db.t("Agora você e {name} são amigos!", {"name": r.data.name}) if r.data.accepted else Db.t("Pedido de amizade enviado para {name}.", {"name": r.data.name})}

func _add(who: String) -> void:
	if who.strip_edges() == "": return
	_typed = ""
	var r := await add_friend(who.strip_edges())
	if not is_inside_tree(): return
	say(r.text, not r.ok)
	load_all()

static func same_place(a: Variant, b: String) -> bool:
	if not a: return false
	var pa := Db.phase_of(a)
	var pb := Db.phase_of(b)
	return pa == pb if pa or pb else a == b

func _ago(ms: Variant) -> String:
	if not ms: return t("nunca entrou")
	var m := floori((Time.get_unix_time_from_system() * 1000 - ms) / 60000)
	if m < 2: return t("visto agora há pouco")
	if m < 60: return t("visto há {n} min", {"n": m})
	if m < 1440: return t("visto há {n} h", {"n": m / 60})
	return t("visto há 1 dia") if m < 2880 else t("visto há {n} dias", {"n": m / 1440})

func _line(f: Dictionary, where: String, acts: Array) -> Control:
	var on: bool = f.get("online", true)
	return Ui.card(Ui.row([Ui.label("●", 18, Ui.OK if on else Color("#77706a")), Ui.col([Ui.row([Ui.label(f.name, 16, Ui.TEXT, false, true), Ui.label(Db.helmets[f.get("helmet", f.get("h", "guerreiro"))].name + (" · " + t("Nv {n}", {"n": int(f.level)}) if f.has("level") else ""), 13, Ui.MUTED)], 10), Ui.hint(where, 13) if where else null], 0)] + acts, 8), Ui.WOOD3, Ui.WOOD2, 7)

func build() -> Control:
	var f := Ui.field(t("nome do personagem"), _typed, 14)
	f.text_changed.connect(func(v): _typed = v)
	f.text_submitted.connect(_add)
	var kids := [Ui.row([f, Ui.btn(t("Adicionar"), "verde", func(): _add(f.text))])]
	var got := _l.filter(func(x): return x.status == "pending" and x.incoming)
	var sent := _l.filter(func(x): return x.status == "pending" and not x.incoming)
	var ok := _l.filter(func(x): return x.status == "ok")
	if got.size():
		kids.append(Ui.title(t("Pedidos recebidos")))
		for x in got: kids.append(_line(x, "", [Ui.btn(t("Aceitar"), "verde", _do.bind(Api.POST, "/%s/accept" % x.id, {}, t("Agora você e {name} são amigos!", {"name": x.name})), 14), Ui.btn(t("Recusar"), "madeira", _do.bind(Api.DEL, "/" + x.id, null, ""), 14)]))
	kids.append(Ui.title(t("Seus amigos") + "  " + t("{n} online", {"n": ok.filter(func(x): return x.online).size()})))
	if ok.is_empty(): kids.append(Ui.hint(t("Nenhum amigo ainda. Adicione alguém pelo nome do personagem.") if _loaded else t("Carregando...")))
	for x in ok:
		var a := []
		if x.online and same_place(x.zone, State.data.zone): a.append(Ui.btn(t("Trocar item"), "azul", func(): trade.emit(x.name), 14))
		a.append(Ui.btn(t("Remover"), "link", func():
			if await Ui.ask(t("Desfazer a amizade com {name}?", {"name": x.name}), t("Remover")): _do(Api.DEL, "/" + x.id, null, "")
			, 14))
		kids.append(_line(x, t("jogando em {place}", {"place": Db.zone_name(x.zone) if x.zone else "..."}) if x.online else _ago(x.lastSeen), a))
	if sent.size():
		kids.append(Ui.title(t("Pedidos enviados")))
		for x in sent: kids.append(_line(x, t("esperando resposta"), [Ui.btn(t("Cancelar"), "link", _do.bind(Api.DEL, "/" + x.id, null, ""), 14)]))
	kids.append(Ui.title(t("Aqui por perto")))
	var near := Net.roster.values().filter(func(p): return int(p.id) != Net.my_id)
	if near.is_empty(): kids.append(Ui.hint(t("Ninguém mais aqui agora.") if Net.online else t("Sem conexão com o servidor de jogo.")))
	for p in near:
		var a := []
		if not _l.any(func(x): return x.name == p.name): a.append(Ui.btn(t("Adicionar"), "verde", _add.bind(p.name), 14))
		a.append(Ui.btn(t("Trocar item"), "azul", func(): trade.emit(p.name), 14))
		kids.append(_line(p, "", a))
	return Ui.col(kids)
