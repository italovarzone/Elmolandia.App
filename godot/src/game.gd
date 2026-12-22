class_name Game extends Node
## A partida: o mundo da zona atual, a interface por cima, as janelas e a passagem entre zonas.

signal exited

var world: World
var hud := Hud.new()
var _hud_layer := CanvasLayer.new()
var _win_layer := CanvasLayer.new()
var _fade_layer := CanvasLayer.new()
var _fade := ColorRect.new()
var _modal: Control
var _trade: TradePanel
var _chat: Control
var _going := false
var _perks := []
var _slow := 0.0
var _ready_quests := {}

func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)

func _ready() -> void:
	_hud_layer.layer = 10
	_win_layer.layer = 20
	_fade_layer.layer = 30
	for l in [_hud_layer, _win_layer, _fade_layer]: add_child(l)
	_hud_layer.add_child(hud)
	_fade.color = Color(0.03, 0.02, 0.06)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade)
	hud.open.connect(open)
	State.quest_offer.connect(_offer)
	State.changed.connect(_quests)
	Net.social.connect(_social)
	Net.trade_open.connect(_trade_open)
	Net.trade_done.connect(_trade_done)
	Net.trade_closed.connect(_trade_closed)
	Net.market_tx.connect(_market_tx)
	Net.info.connect(func(s): State.say(s, "#9fe0ff"))
	Net.failed.connect(func(s): State.say(s, "#ff9f8a"))
	Net.chatted.connect(func(_i, n, s): hud.say("%s: %s" % [n, s], Color("#ffffff")))
	Api.outdated.connect(_outdated)
	for id in State.data.quests.active:
		if State.quest_status(Db.quest(id)) == "pronta": _ready_quests[id] = true
	Net.start(State.character.id, Db.normalize_zone(State.data.zone))
	var spot = State.data.get("spot")
	var o := {}
	if spot is Dictionary and spot.has("x"): o = {"spot": Vector2(spot.x, spot.y)}
	_enter(State.data.zone, o)
	_check_shop()

func _enter(id: String, o: Dictionary) -> void:
	hud.touch.release()
	if is_instance_valid(world):
		world.queue_free()
		world = null
		await get_tree().process_frame
	world = World.new()
	add_child(world)
	move_child(world, 0)
	world.setup(id, o)
	world.travel.connect(travel)
	world.panel.connect(_panel)
	world.hint_changed.connect(hud.touch.set_hint)
	hud.world = world
	hud.touch.world = world
	hud.touch.set_hint("")
	Net.set_zone(world.zone.id)
	# dois quadros para as texturas da zona subirem antes de abrir a cortina
	await get_tree().process_frame
	await get_tree().process_frame
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 0.0, 0.3)
	hud.banner(Db.zone_name(world.zone.id))
	_going = false

func travel(id: String, o: Dictionary) -> void:
	if _going: return
	_going = true
	close()
	hud.touch.release()
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.2)
	await tw.finished
	_enter(id, o)

## Se o aparelho passar uns segundos abaixo de 45 quadros, baixa um nível dos gráficos.
func _process(d: float) -> void:
	if not Settings.auto_quality or Settings.quality == "baixo" or _going or busy() or d > 0.5: return
	_slow = _slow + d if Engine.get_frames_per_second() < 45 else maxf(0, _slow - d)
	if _slow < 6: return
	_slow = 0
	Settings.quality = "medio" if Settings.quality == "alto" else "baixo"
	Settings.save()
	State.say(t("Gráficos reduzidos para o jogo ficar mais fluido. Mude em Opções."), "#9fe0ff")

# ---------- janelas ----------

func busy() -> bool:
	return is_instance_valid(_modal) and not _modal.is_queued_for_deletion()

func _show(m: Control, sound := "open") -> void:
	close()
	_close_chat()
	_modal = m
	hud.touch.release()
	if is_instance_valid(world): world.ui_open = true
	if sound: Sfx.play(sound)
	if m is Modal: m.closed.connect(_closed.bind(sound))
	_win_layer.add_child(m)

func _closed(sound: String) -> void:
	_modal = null
	if is_instance_valid(world): world.ui_open = false
	Sfx.play("bankClose" if sound == "bankOpen" else "close")

func close() -> void:
	if busy():
		if _modal is Modal: _modal.close_it()
		else:
			_modal.queue_free()
			_modal = null
			if is_instance_valid(world): world.ui_open = false

func open(what: String) -> void:
	if _going or not is_instance_valid(world): return
	match what:
		"atributos", "poderes", "inventario", "equipamento":
			var p := CharacterPanel.new(what)
			p.perks = _perks
			p.shop_on = hud.shop_on
			p.drop.connect(world.drop_slot)
			p.teleport.connect(world.travel_to_camp)
			_show(p)
		"missoes":
			var p := QuestPanel.new()
			p.levels.connect(world.celebrate)
			_show(p, "questOpen")
		"amigos":
			var p := FriendsPanel.new()
			p.trade.connect(_ask_trade)
			_show(p)
		"loja":
			var p := ElmoneyPanel.new()
			p.loaded.connect(func(i): _perks = i.owned)
			_show(p, "shopOpen")
		"chat": _open_chat()
		"opcoes":
			var p := OptionsPanel.new()
			p.leave.connect(leave)
			p.language.connect(leave)
			_show(p)

func _panel(kind: String, arg: Variant) -> void:
	if busy(): return
	if kind == "perfil":
		var p := ProfilePanel.new(arg)
		p.trade.connect(_ask_trade)
		_show(p)
		return
	if arg in State.data.met:
		_npc(arg)
		return
	var d := Dialogue.new(arg)
	d.finished.connect(func(ok):
		_modal = null
		if is_instance_valid(world): world.ui_open = false
		State.meet(arg)
		if ok: _npc.call_deferred(arg))
	_show(d)

func _npc(id: String) -> void:
	match id:
		"iara": open("missoes")
		"aurelia": _show(BankPanel.new(), "bankOpen")
		"zefa":
			if Api.local: State.say(t("A banca dos jogadores precisa do servidor: entre com uma conta online."), "#ff9f8a")
			else: _show(MarketPanel.new(), "shopOpen")
		_: _show(ShopPanel.new("acougue" if id == "joaquim" else "bento", maxi(1, Db.phase_of(world.zone.id))), "shopOpen")

func _check_shop() -> void:
	if Api.local: return
	var r := await Api.request(Api.GET, "/shop")
	if r.ok and is_inside_tree():
		hud.shop_on = r.data.enabled
		_perks = r.data.owned
		hud.badges()

func _open_chat() -> void:
	if is_instance_valid(_chat):
		_close_chat()
		return
	if not Net.online:
		State.say(t("Chat indisponível: multijogador desconectado."), "#aaaaaa")
		return
	var f := Ui.field(t("Mensagem para quem está nesta fase"), "", 120)
	var send := func(_s = ""):
		var s := f.text.strip_edges()
		if s: Net.send({"t": "chat", "text": s})
		_close_chat()
	f.text_submitted.connect(send)
	_chat = Ui.card(Ui.row([f, Ui.btn(t("Enviar"), "verde", send), Ui.btn("✕", "madeira", _close_chat)]), Ui.BORDER, Color(Ui.WOOD, 0.95), 8)
	_chat.theme = Ui.theme()
	_win_layer.add_child(_chat)
	_chat.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_chat.offset_left = 200
	_chat.offset_right = -200
	_chat.offset_top = 66
	hud.touch.release()
	world.ui_open = true
	f.grab_focus()

func _close_chat() -> void:
	if is_instance_valid(_chat):
		_chat.queue_free()
		_chat = null
		if is_instance_valid(world) and not busy(): world.ui_open = false

# ---------- missões ----------

func _offer(q: Dictionary) -> void:
	Sfx.play("questOpen")
	hud.toast("%s\n%s" % [q.title, q.text], t("Nova missão"), [[t("Aceitar"), "verde", func(): State.say(State.accept_quest(q), "#c6f5c2")], [t("Dispensar"), "madeira", func(): State.drop_quest(q)]], 12)

func _quests() -> void:
	for id in State.data.quests.active:
		var q := Db.quest(id)
		var ok := State.quest_status(q) == "pronta"
		if ok and not _ready_quests.has(id):
			_ready_quests[id] = true
			Sfx.play("questDone")
			hud.toast(q.title, t("Missão completa!"), [[t("Receber recompensa"), "ouro", func():
				var r := State.claim_quest(q)
				State.say(r.text, "#ffcf5a" if r.ok else "#ff9f8a")
				if r.levels > 0 and is_instance_valid(world): world.celebrate()]], 12)
		elif not ok: _ready_quests.erase(id)

# ---------- social ----------

func _ask_trade(who: String) -> void:
	close()
	Net.send({"t": "trade-req", "name": who})
	State.say(t("Convite de troca enviado para {name}.", {"name": who}), "#9fe0ff")

func _social(kind: String, who: String) -> void:
	match kind:
		"friend-on": hud.toast(t("{name} entrou no jogo.", {"name": who}), t("Amigo online"), [[t("Ver amigos"), "azul", open.bind("amigos")]], 8)
		"friend-ok": hud.toast(t("Você e {name} agora são amigos!", {"name": who}), t("Amizade"), [], 5)
		"friend-req": hud.toast(t("{name} quer ser seu amigo.", {"name": who}), t("Pedido de amizade"), [[t("Ver"), "azul", open.bind("amigos")]], 10)
		"trade-invite":
			var ans := func(yes): Net.send({"t": "trade-answer", "from": who, "yes": yes})
			hud.toast(t("{name} quer trocar com você.", {"name": who}), t("Convite de troca"), [[t("Aceitar"), "verde", func():
				if busy(): State.say(t("Feche a janela aberta antes de aceitar a troca."), "#ff9f8a")
				ans.call(not busy())], [t("Recusar"), "madeira", ans.bind(false)]], 15)

func _trade_open(who: String) -> void:
	if busy() or _going:
		Net.send({"t": "trade-cancel"})
		State.say(t("Feche a janela aberta para poder trocar."), "#ff9f8a")
		return
	_trade = TradePanel.new(who)
	_trade.set_meta("viva", true)
	_trade.closed.connect(func():
		if _trade and _trade.has_meta("viva"): Net.send({"t": "trade-cancel"})
		_trade = null)
	_show(_trade)

func _trade_end() -> void:
	if is_instance_valid(_trade):
		_trade.remove_meta("viva")
		_trade.close_it()

func _trade_done(tx: Dictionary) -> void:
	_trade_end()
	Sfx.play("coins")
	var got: int = tx.items.filter(func(x): return x.qty > 0).size()
	var s := t("Troca com {name} concluída!", {"name": tx.partner})
	if tx.gold: s += t(" Moedas: {n}.", {"n": ("+" if tx.gold > 0 else "") + str(int(tx.gold))})
	if got: s += t(" {n} item(ns) recebido(s).", {"n": got})
	State.say(s, "#ffcf5a")
	State.settle_transfer(tx)

func _trade_closed(why: String) -> void:
	_trade_end()
	State.say(t("Troca cancelada: {reason}", {"reason": why}) if why else t("Troca cancelada."), "#ff9f8a")

func _market_tx(tx: Dictionary) -> void:
	if tx.get("note"): hud.toast(Db.server_text(tx.note), t("Mercadão"), [], 9)
	Sfx.play("coins")
	State.settle_transfer(tx)

func _outdated() -> void:
	hud.toast(t("Saiu uma versão nova do jogo. Atualize o aplicativo para continuar jogando online."), t("Atualização"), [["OK", "verde", Callable()]], 30)

# ---------- sair ----------

func leave() -> void:
	if is_instance_valid(world) and world.player: State.set_spot(world.player.position)
	hud.touch.release()
	State.save()
	await State.flush()
	Net.stop()
	Sfx.ambience("")
	Sfx.music("")
	State.character.id = ""
	exited.emit()

## Botão voltar do Android (ou Esc): fecha o que estiver aberto; sem nada aberto, abre as opções.
func back() -> void:
	if is_instance_valid(_chat): _close_chat()
	elif busy(): close()
	else: open("opcoes")

func _unhandled_key_input(e: InputEvent) -> void:
	if not e is InputEventKey or e.echo or not is_instance_valid(world): return
	var k: int = e.physical_keycode
	if e.pressed and k == KEY_ESCAPE:
		back()
		return
	if world.ui_open: return
	var inp := world.input
	match k:
		KEY_A, KEY_LEFT: inp.left = e.pressed
		KEY_D, KEY_RIGHT: inp.right = e.pressed
		KEY_S, KEY_DOWN: inp.down = e.pressed
		KEY_W, KEY_UP: inp.up = e.pressed
		KEY_J, KEY_Z: inp.attack = e.pressed
		KEY_SPACE: inp.jump = e.pressed
	if not e.pressed: return
	match k:
		KEY_E: world.taps["interact"] = true
		KEY_L, KEY_SHIFT: world.taps["dash"] = true
		KEY_C, KEY_K: world.taps["K"] = true
		KEY_R: world.taps["R"] = true
		KEY_F: world.taps["F"] = true
		KEY_1: world.taps["q0"] = true
		KEY_2: world.taps["q1"] = true
		KEY_I: open("inventario")
		KEY_ENTER: _open_chat()
