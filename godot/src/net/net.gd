extends Node
## Tempo real com o servidor (/ws): mesmo protocolo da versão web.

signal status(on: bool)
signal room(players: Array)
signal joined(p: Dictionary)
signal left(id: int)
signal moved(list: Array)
signal chatted(id: int, name: String, text: String)
signal failed(text: String)
signal host_changed
signal mob_hit_by(i: int, hp: int, by: int, d: int, s: int, k: int)
signal mob_died(i: int, by: int, assists: Array)
signal mob_back(i: int)
signal mob_moved(list: Array)
signal mob_effect(kind: String, i: int)
signal pet_changed(id: int, view: Dictionary)
signal acted(id: int, a: Dictionary)
signal ground_changed
signal drop_refused
signal got(item: String, qty: int)
signal social(kind: String, name: String)
signal trade_open(partner: String)
signal trade_state(s: Dictionary)
signal trade_done(tx: Dictionary)
signal trade_closed(reason: String)
signal market_tx(tx: Dictionary)
signal info(text: String)
signal dropped(why: String) ## o servidor encerrou de vez: não adianta tentar de novo

var my_id := 0
var online := false
const TAKEN := "Sua conta entrou em outro aparelho."
var stopped := "" ## motivo do encerramento definitivo
var roster := {}
var roster_zone := ""
var host_id := 0
var ground := {}
var mobs: Variant = null
var _ws: WebSocketPeer
var _char := ""
var _zone := ""
var _want := false
var _retries := 0
var _retry_at := 0.0
var _joined := false

var is_host: bool:
	get: return online and host_id == my_id

func start(character: String, zone: String) -> void:
	_char = character
	_zone = zone
	_want = true
	stopped = ""
	_retries = 0
	if _ws and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		send({"t": "join", "character": _char, "zone": _zone, "v": Api.VERSION})
	else:
		_open()

func stop() -> void:
	_want = false
	if _ws:
		_ws.close(1000)
		_ws = null
	_offline()

func _open() -> void:
	_retry_at = 0
	if Api.token == "":
		return
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 20
	_ws.heartbeat_interval = 5 # percebe a rede caída mesmo sem aviso de fechamento
	_ws.supported_protocols = PackedStringArray(["elmos", Api.token])
	_joined = false
	if _ws.connect_to_url(Api.ws_url()) != OK:
		_ws = null
		_again()

func _again() -> void:
	_retry_at = Time.get_ticks_msec() + minf(6000, 1000 * pow(2, mini(_retries, 5)))
	_retries += 1

func _offline() -> void:
	var was := online
	online = false
	roster.clear()
	roster_zone = ""
	host_id = 0
	mobs = null
	ground.clear()
	if was:
		status.emit(false)

func set_zone(z: String) -> void:
	if z == _zone:
		return
	_zone = z
	send({"t": "zone", "zone": z})

func send(m: Dictionary) -> void:
	if _ws and _ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws.send_text(JSON.stringify(m))

func act(a: Dictionary) -> void:
	var m := a.duplicate()
	m.t = "act"
	send(m)

func _process(_d: float) -> void:
	if _want and _ws == null and _retry_at > 0 and Time.get_ticks_msec() > _retry_at:
		_open()
	if _ws == null:
		return
	_ws.poll()
	match _ws.get_ready_state():
		WebSocketPeer.STATE_OPEN:
			if not _joined:
				_joined = true
				_retries = 0
				send({"t": "join", "character": _char, "zone": _zone, "v": Api.VERSION})
			while _ws and _ws.get_available_packet_count() > 0:
				var m = JSON.parse_string(_ws.get_packet().get_string_from_utf8())
				if m is Dictionary:
					_on(m)
		WebSocketPeer.STATE_CLOSED:
			var code := _ws.get_close_code()
			_ws = null
			_offline()
			if not _want: return
			match code:
				4000:
					_want = false
					stopped = TAKEN
					Api.taken_over()
				4426: _drop(Db.t("Saiu uma versão nova do jogo. Atualize o aplicativo para continuar jogando."))
				_: _again()

func _drop(why: String) -> void:
	_want = false
	stopped = why
	dropped.emit(why)

func _notification(what: int) -> void:
	# de volta do segundo plano: reconecta na hora em vez de esperar a próxima tentativa
	if what == NOTIFICATION_APPLICATION_RESUMED and _want and _ws == null:
		_retries = 0
		_retry_at = Time.get_ticks_msec()

func _on(m: Dictionary) -> void:
	match m.t:
		"welcome": my_id = int(m.id)
		"room":
			online = true
			roster.clear()
			for p in m.players: roster[int(p.id)] = p
			roster_zone = m.zone
			host_id = int(m.get("host", 0))
			mobs = m.get("mobs")
			ground.clear()
			for g in m.get("ground", []): ground[g.gid] = g
			status.emit(true)
			room.emit(m.players)
			ground_changed.emit()
		"join":
			roster[int(m.player.id)] = m.player
			joined.emit(m.player)
		"leave":
			roster.erase(int(m.id))
			left.emit(int(m.id))
		"s":
			for s in m.p:
				var r = roster.get(int(s[0]))
				if r: r.merge({"x": s[1], "y": s[2], "f": s[3], "fr": s[4], "arm": s[5], "h": s[6], "g": s[7]}, true)
			moved.emit(m.p)
		"chat": chatted.emit(int(m.id), m.name, m.text)
		"host":
			host_id = int(m.id)
			host_changed.emit()
		"mh": mob_hit_by.emit(int(m.i), int(m.hp), int(m.by), int(m.get("d", 0)), int(m.get("s", 0)), int(m.get("k", 0)))
		"md": mob_died.emit(int(m.i), int(m.by), m.get("a", []))
		"mr": mob_back.emit(int(m.i))
		"mp": mob_moved.emit(m.p)
		"fx": mob_effect.emit(m.k, int(m.i))
		"pet":
			var view := {"pet": m.pet, "pl": int(m.get("pl", 1)), "pg": m.get("pg") == true, "pd": m.get("pd") == true, "po": m.get("po")}
			if roster.has(int(m.id)): roster[int(m.id)].merge(view, true)
			pet_changed.emit(int(m.id), view)
		"act": acted.emit(int(m.id), m)
		"error":
			if str(m.error).begins_with("Chão cheio"): drop_refused.emit()
			failed.emit(Db.server_text(m.error))
		"gi":
			ground[m.g.gid] = m.g
			ground_changed.emit()
		"gr":
			ground.erase(m.gid)
			ground_changed.emit()
		"got": got.emit(m.item, int(m.qty))
		"friend-on", "friend-req", "friend-ok", "trade-invite": social.emit(m.t, m.get("name", m.get("from", "")))
		"trade-open": trade_open.emit(m.partner)
		"trade-state": trade_state.emit(m)
		"trade-done": trade_done.emit(m.tx)
		"trade-closed": trade_closed.emit(Db.server_text(m.reason) if m.get("reason") else "")
		"market-tx": market_tx.emit(m.tx)
		"info": info.emit(Db.server_text(m.text))
