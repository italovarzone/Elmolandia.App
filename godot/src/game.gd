class_name Game extends Node
## A partida: o mundo da zona atual, a interface por cima, as janelas e a passagem entre zonas.

signal exited
signal arrived ## o mundo está montado e desenhado

var world: World
var pace := Pace.new()
var hud := Hud.new()
var daily := Daily.new()
var party := Party.new()
var _quick := {} ## missão rápida pronta -> aviso
var _gift_toast: Control
var _hud_layer := CanvasLayer.new()
var _win_layer := CanvasLayer.new()
var _fade_layer := CanvasLayer.new()
var _fade := ColorRect.new()
var _modal: Control
var _trade: TradePanel
var _chat: Control
var _going := false
var _perks := []
var _ready_quests := {} ## missão pronta -> aviso
var _offers := {} ## missão oferecida -> aviso
var _leaving := false
var _level_toast: Control
var _down := 0.0 ## segundos sem servidor
var _lost: Control
var _shop_timer := Timer.new()
var _shop_ask := 0
var _shop_got := 0
var _pay_at := 0.0 ## quando abriu o pagamento no navegador (0: nenhum esperando)
var _pay_fast := 0.0 ## até quando conferir a cada poucos segundos
var _lost_text: Label

func t(s: String, v: Dictionary = {}) -> String:
	return Db.t(s, v)

func _ready() -> void:
	add_child(pace)
	pace.reduced.connect(func(): State.say(t("Gráficos reduzidos para o jogo ficar mais fluido. Mude em Opções."), "#9fe0ff"))
	_hud_layer.layer = 10
	_win_layer.layer = 20
	_fade_layer.layer = 30
	for l in [_hud_layer, _win_layer, _fade_layer]: add_child(l)
	_hud_layer.add_child(hud)
	_fade.color = Color(0.03, 0.02, 0.06)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_layer.add_child(_fade)
	# as festas ficam por cima das janelas
	var party_layer := CanvasLayer.new()
	party_layer.layer = 25
	add_child(party_layer)
	party_layer.add_child(party)
	party.windowed = busy
	State.rewarded.connect(party.chest)
	daily.won.connect(func(g, items): party.chest(g, 0, items))
	daily.changed.connect(_daily)
	daily.finished.connect(_quick_done)
	hud.daily = daily
	hud.open.connect(open)
	hud.claim.connect(_claim)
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
	Net.dropped.connect(_kicked)
	for id in State.data.quests.active:
		if State.quest_status(Db.quest(id)) == "pronta": _ready_quests[id] = null
	Net.start(State.character.id, Db.normalize_zone(State.data.zone))
	var spot = State.data.get("spot")
	var o := {}
	if spot is Dictionary and spot.has("x"): o = {"spot": Vector2(spot.x, spot.y)}
	_enter(State.data.zone, o)
	_shop_timer.one_shot = true
	_shop_timer.timeout.connect(_check_shop)
	add_child(_shop_timer)
	_check_shop()
	add_child(daily)
	if not Settings.auto_seen and not _learning():
		hud.toast(t("Seu herói agora ataca quem está perto e usa a poção do atalho quando a vida baixa. Você pode desligar em Opções."), t("Ajuda automática"), [[t("Entendi"), "verde", _auto_ok], [t("Opções"), "madeira", func():
			_auto_ok()
			open("opcoes")]], 0)

func _learning() -> bool:
	return Coach.enabled and State.data.zone == "tutorial"

## Fim do tutorial: um aviso só, e o prêmio do dia vem depois dele.
func _taught() -> void:
	Sfx.play("questDone")
	var end := func():
		_auto_ok()
		_wait_gift = false
		_daily()
	_wait_gift = true
	hud.toast(t("Procure a Capitã Iara, aqui no acampamento, para pegar missões. Seu herói também ataca sozinho quem estiver perto; dá para desligar em Opções."), t("Tutorial completo!"), [[t("Entendi"), "verde", end], [t("Opções"), "madeira", func():
		end.call()
		open("opcoes")]], 0)

func _auto_ok() -> void:
	Settings.auto_seen = true
	Settings.save()

func _enter(id: String, o: Dictionary) -> void:
	hud.touch.release()
	if is_instance_valid(world):
		world.queue_free()
		world = null
		await get_tree().process_frame
	world = World.new()
	pace.view.add_child(world)
	world.setup(id, o)
	world.travel.connect(travel)
	world.level_up.connect(_level_up)
	world.coin.connect(func(at): party.coins(at, 1))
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
	arrived.emit()
	hud.banner(Db.zone_name(world.zone.id))
	var was := hud.learning
	hud.teach(world.zone.id == "tutorial" and Coach.enabled)
	if hud.learning:
		hud.coach.skip.connect(func(): if not _going: travel("fase_1_1", {"portal": -1}))
	elif was: _taught()
	_going = false
	if is_instance_valid(_lost):
		world.ui_open = true
		world.process_mode = Node.PROCESS_MODE_DISABLED

func travel(id: String, o: Dictionary) -> void:
	if _going: return
	_going = true
	close()
	hud.touch.release()
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.2)
	await tw.finished
	_enter(id, o)

func _process(d: float) -> void:
	pace.hold = _going or busy() or not is_instance_valid(world) or is_instance_valid(_lost)
	_link(d)
	party.purse = hud._card.position + Vector2(84, 82)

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
	if _going or is_instance_valid(_lost) or not is_instance_valid(world): return
	match what:
		"heroi", "atributos", "poderes", "inventario", "equipamento":
			var p := CharacterPanel.new(what)
			p.drop.connect(world.drop_slot)
			p.show_map.connect(open.bind("mapa"))
			_show(p)
		"mapa": _map()
		"diario":
			hud.dismiss(_gift_toast)
			_show(DailyPanel.new(daily))
		"missoes":
			var p := QuestPanel.new()
			p.levels.connect(world.celebrate)
			p.show_map.connect(_map)
			_show(p, "questOpen")
		"amigos":
			var p := FriendsPanel.new()
			p.trade.connect(_ask_trade)
			_show(p)
		"pets":
			var p := PetsPanel.new(hud.shop_on)
			p.shop.connect(func():
				p.close_it()
				open.call_deferred("loja"))
			_show(p)
		"loja":
			var p := ElmoneyPanel.new()
			p.see_pets.connect(func():
				p.close_it()
				open.call_deferred("pets"))
			p.loaded.connect(_wallet)
			p.paying.connect(_paying)
			_show(p, "shopOpen")
		"chat": _open_chat()
		"opcoes":
			var p := OptionsPanel.new()
			p.leave.connect(leave)
			p.language.connect(leave)
			_show(p)

func _map(phase := 0) -> void:
	var p := MapPanel.new(phase)
	p.perks = _perks
	p.shop_on = hud.shop_on
	p.teleport.connect(world.travel_to_camp)
	_show(p)

func _panel(kind: String, arg: Variant) -> void:
	if busy() or _going or is_instance_valid(_lost): return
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
			_show(MarketPanel.new(), "shopOpen")
		_: _show(ShopPanel.new("acougue" if id == "joaquim" else "bento", maxi(1, Db.phase_of(world.zone.id))), "shopOpen")

## Saldo da Loja: conferido de tempos em tempos e, depois de uma compra, a cada poucos segundos.
## A confirmação da LivePix pode chegar bem depois de a pessoa voltar do navegador.
func _check_shop() -> void:
	_shop_ask += 1
	var n := _shop_ask
	_shop_timer.start(3.0 if Time.get_unix_time_from_system() < _pay_fast else 30.0 if hud.shop_on else 15.0)
	var r := await Api.request(Api.GET, "/shop")
	# na volta do navegador, uma resposta antiga pode chegar depois da nova
	if not is_inside_tree() or not r.ok or n < _shop_got: return
	_shop_got = n
	_wallet(r.data)
	if _modal is ElmoneyPanel: _modal.take(r.data)

func _paying() -> void:
	_pay_at = Time.get_unix_time_from_system()
	_pay_fast = _pay_at + 60
	_shop_timer.start(3)

func _wallet(info: Dictionary) -> void:
	_perks = info.owned
	State.set_perks(_perks)
	var got: int = int(info.elmoney) - hud._card.elmoney
	var paid: bool = _pay_at > 0 and hud._card.elmoney >= 0 and got > 0
	hud.wallet(info)
	if not paid: return
	_pay_at = 0
	_pay_fast = 0
	Sfx.play("coins")
	var text := t("Pagamento confirmado: +{n} elmoneys!", {"n": Db.num(got)})
	if _modal is ElmoneyPanel: _modal.say(text)
	else: hud.toast(text, t("Loja"), [], 8, Ui.image(Art.icon("elmoney"), 40))

## Voltou do navegador, onde se paga: confere na hora e continua conferindo por uns minutos.
func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_RESUMED or not is_node_ready(): return
	var now := Time.get_unix_time_from_system()
	if _pay_at > 0 and now - _pay_at < 7200: _pay_fast = now + 180
	_check_shop()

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

# ---------- nível ----------

func _level_up() -> void:
	party.level(State.level)
	hud.dismiss(_level_toast)
	if State.attr_points <= 0 and not State.can_learn(): return
	_level_toast = hud.toast(t("Você tem pontos para gastar em atributos e poderes."), t("NÍVEL {n}!", {"n": State.level}), [[t("Melhorar tudo"), "verde", func():
		State.spread_points()
		State.learn_all()
		State.say(t("Pontos distribuídos para {name}. Ataque {a}, vida {b}.", {"name": State.helmet.name, "a": roundi(State.attack * State.damage_mult), "b": Db.num(State.max_hp)}), "#c6f5c2")], [t("Depois"), "madeira", Callable()]], 12)

# ---------- missões ----------

func _offer(q: Dictionary) -> void:
	Sfx.play("questOpen")
	_offers[q.id] = hud.toast("%s\n%s" % [q.title, q.text], t("Nova missão"), [[t("Aceitar"), "verde", _accept.bind(q)], [t("Dispensar"), "madeira", func(): State.drop_quest(q)]], 15)

func _accept(q: Dictionary) -> bool:
	var text := State.accept_quest(q)
	var ok: bool = State.data.quests.active.has(q.id)
	State.say(text, "#c6f5c2" if ok else "#ff9f8a")
	return ok

func _claim(q: Dictionary) -> bool:
	var r := State.claim_quest(q)
	State.say(r.text, "#ffcf5a" if r.ok else "#ff9f8a")
	if r.levels > 0 and is_instance_valid(world): world.celebrate()
	return r.ok

## Os avisos seguem o estado da missão: somem se ela foi aceita, entregue ou abandonada pela janela.
func _quests() -> void:
	for id in _offers.keys():
		if State.quest_status(Db.quest(id)) != "disponivel" or not is_instance_valid(_offers[id]):
			hud.dismiss(_offers[id])
			_offers.erase(id)
	for id in State.data.quests.active:
		if _ready_quests.has(id): continue
		var q := Db.quest(id)
		if State.quest_status(q) != "pronta": continue
		Sfx.play("questDone")
		_ready_quests[id] = hud.toast(q.title, t("Missão completa!"), [[t("Receber recompensa"), "ouro", _claim.bind(q)], [t("Depois"), "madeira", Callable()]], 20)
	for id in _ready_quests.keys():
		if State.quest_status(Db.quest(id)) == "pronta": continue
		hud.dismiss(_ready_quests[id])
		_ready_quests.erase(id)

# ---------- prêmio diário ----------

var _gift_day := -1
var _wait_gift := false
func _daily() -> void:
	hud.badges()
	if not daily.on or _wait_gift or _learning(): return
	for i in _quick.keys():
		if not daily.done(i):
			hud.dismiss(_quick[i])
			_quick.erase(i)
	if daily.info.claimed:
		hud.dismiss(_gift_toast)
		return
	# um aviso por dia, não a cada consulta
	var day := int((Time.get_unix_time_from_system() + daily.left()) / 86400)
	if day == _gift_day: return
	_gift_day = day
	hud.dismiss(_gift_toast)
	_gift_toast = hud.toast(t("Seu baú de hoje está esperando."), t("Prêmio diário"), [[t("Abrir o baú"), "ouro", func(): _get_daily(-1)], [t("Depois"), "madeira", Callable()]], 20)

func _get_daily(i: int) -> void:
	var err := await daily.claim(i)
	if err: State.say(err, "#ff9f8a")

func _quick_done(i: int) -> void:
	if busy() and _modal is DailyPanel: return
	Sfx.play("questDone")
	_quick[i] = hud.toast(Daily.text(daily.info.quick[i]), t("Missão rápida completa!"), [[t("Receber"), "ouro", func(): _get_daily(i)], [t("Depois"), "madeira", Callable()]], 20)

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
	if busy() or _going or is_instance_valid(_lost):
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
	_block(t("Saiu uma versão nova do jogo. Atualize o aplicativo para continuar jogando."), true)

# ---------- conexão ----------

## O jogo só roda com o servidor: sem ele por alguns segundos, a partida para até a conexão voltar.
func _link(d: float) -> void:
	if _leaving or Net.stopped != "":
		return
	if Net.online:
		_down = 0
		if is_instance_valid(_lost): _resume()
		return
	_down += minf(d, 0.5)
	if _down < GRACE or is_instance_valid(_lost): return
	_block(t("Sua sessão terminou. Entre de novo para continuar.") if Api.token == "" else t("Sem conexão com o servidor. Tentando de novo..."), Api.token == "")

const GRACE := 6.0

func _block(text: String, final := false) -> void:
	if _leaving: return
	if is_instance_valid(_lost):
		_lost_text.text = text
		return
	close()
	_close_chat()
	hud.touch.release()
	_lost = Control.new()
	_lost.theme = Ui.theme()
	_lost.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.02, 0.05, 0.7)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lost.add_child(bg)
	var mid := CenterContainer.new()
	mid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lost.add_child(mid)
	_lost_text = Ui.label(text, 18, Ui.TEXT, true)
	_lost_text.custom_minimum_size.x = 420
	_lost_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mid.add_child(Ui.card(Ui.col([_lost_text, Ui.gap(0, 6), Ui.btn(t("Voltar ao login") if final else t("Sair"), "madeira", leave)], 8), Ui.BORDER, Ui.WOOD, 20))
	_fade_layer.add_child(_lost)
	if is_instance_valid(world):
		world.ui_open = true
		world.process_mode = Node.PROCESS_MODE_DISABLED

func _resume() -> void:
	_lost.queue_free()
	_lost = null
	if is_instance_valid(world):
		world.process_mode = Node.PROCESS_MODE_INHERIT
		world.ui_open = false

func _kicked(why: String) -> void:
	_block(why, true)

# ---------- sair ----------

func leave() -> void:
	if _leaving: return
	_leaving = true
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
	if is_instance_valid(_lost): leave()
	elif is_instance_valid(_chat): _close_chat()
	elif busy():
		if not (_modal is Modal and _modal.step_back()): close()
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
