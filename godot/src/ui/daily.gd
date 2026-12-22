class_name DailyPanel extends Modal
## Prêmio do dia (7 dias seguidos) e as 3 missões rápidas.

var daily: Daily
var _wait := false

func _init(d: Daily) -> void:
	daily = d
	heading = t("Prêmio diário")
	icon = Art.icon("presente")
	daily.changed.connect(refresh)

func signature() -> int:
	return [daily.info, State.data.kills, State.data.quests.count].hash()

func extras() -> Array:
	var s := daily.left()
	return [Ui.label(t("Novos em {h}h {m}min", {"h": s / 3600, "m": s / 60 % 60}), 15, Ui.MUTED)]

func build() -> Control:
	if not daily.on:
		return Ui.col([Ui.gap(0, 90), Ui.hint(t("O prêmio diário não está disponível agora."), 18)])
	var days := []
	for i in 7: days.append(_day(i))
	var i_ := daily.info
	var b := Ui.btn(t("Volte amanhã para o próximo!") if i_.claimed else t("Abrir o baú"), "ouro", _claim.bind(-1), 20)
	b.disabled = i_.claimed or _wait
	b.custom_minimum_size.y = 52
	var row := Ui.row(range(3).map(_quick), 10)
	row.size_flags_vertical = SIZE_EXPAND_FILL
	var c := Ui.col([Ui.row(days, 7), b, Ui.title(t("Missões rápidas de hoje")), row], 8)
	c.set_meta("fixo", true)
	return c

func _claim(i: int) -> void:
	if _wait: return
	_wait = true
	refresh()
	var err: String = await daily.claim(i)
	_wait = false
	if not is_inside_tree(): return
	if err: say(err, true)
	else:
		note = ""
		refresh()

func _day(i: int) -> Control:
	var g: Dictionary = daily.info.gifts[i]
	var today: int = daily.info.today
	var got: bool = i < today or (i == today and daily.info.claimed)
	var now: bool = i == today and not got
	var pic: Control
	if i == 6:
		var a := AtlasTexture.new()
		a.atlas = Party._box
		a.region = Rect2(192, 0, 192, 180)
		pic = Ui.image(a, 50)
	elif g.items.size(): pic = Ui.image(Art.item_icon(g.items[0].id), 50)
	else: pic = Ui.image(Art.tex("moeda"), 50)
	pic.size_flags_horizontal = SIZE_SHRINK_CENTER
	var what := Db.num(g.gold) if g.gold else "×%d" % int(g.items[0].qty)
	var l := [Ui.label(t("Hoje") if i == today else t("Dia {n}", {"n": i + 1}), 14, Ui.GOLD if now else Ui.MUTED, false, true), pic, Ui.label("✓" if got else what, 17, Ui.OK if got else Ui.TEXT, false, true)]
	for k in [0, 2]: l[k].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var c := Ui.card(Ui.col(l, 2), Ui.GOLD if now else Ui.OK.darkened(0.4) if got else Ui.WOOD3, Ui.WOOD3 if now else Ui.WOOD2, 6)
	c.size_flags_horizontal = SIZE_EXPAND_FILL
	if got: pic.modulate.a = 0.35
	return c

func _quick(i: int) -> Control:
	var q: Dictionary = daily.info.quick[i]
	var n := mini(daily.count(q.kind), int(q.goal))
	var ok := daily.done(i)
	var pic: Control
	match q.kind:
		"entregas": pic = Ui.image(Art.icon("missoes"), 62, Ui.FOCUS)
		"especies": pic = Ui.image(Art.icon("bestiario"), 62, Ui.FOCUS)
		"chefe": pic = Ui.image(Art.tex("chefe_5_0"), 62)
		_: pic = Ui.image(Art.tex("gosma_1_0"), 62)
	var act: Control
	if q.got: act = Ui.label(t("✓ Recebida"), 16, Ui.OK, false, true)
	elif ok:
		act = Ui.btn(t("Receber"), "verde", _claim.bind(i), 17)
		act.disabled = _wait
	else: act = Ui.row([Ui.bar(float(n) / q.goal, Ui.GOLD, 14), Ui.label("%d/%d" % [n, int(q.goal)], 15, Ui.TEXT, false, true)], 8)
	act.custom_minimum_size.y = 44
	if act is Label: act.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var c := Ui.card(Ui.col([Ui.spacer_y(), Ui.row([pic, Ui.col([Ui.label(Daily.text(q), 18, Ui.TEXT, true, true), Ui.price(q.gold, 18)], 4)], 12), Ui.spacer_y(), act], 6), Ui.GOLD if ok else Ui.OK.darkened(0.4) if q.got else Ui.WOOD3, Ui.WOOD2, 10)
	c.size_flags_vertical = SIZE_EXPAND_FILL
	return Ui.grow(c)
