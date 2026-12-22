class_name ProfilePanel extends Modal
## Perfil de outro jogador.

signal trade(name: String)

var _p := {}
var _err := ""

func _init(who: String) -> void:
	heading = who
	icon = Art.icon("amigos")
	watch = false

func _ready() -> void:
	super()
	var r := await Api.request(Api.GET, "/players/" + heading.uri_encode())
	if not is_inside_tree(): return
	if r.ok: _p = r.data
	else: _err = r.error
	refresh()

func build() -> Control:
	if _p.is_empty(): return Ui.hint(_err if _err else t("Carregando..."), 16)
	var s := State.stats_of(_p)
	var cells := []
	for x in [[t("Vida"), Db.num(s.hp)], [t("Mana"), Db.num(s.mp)], [t("Ataque"), Db.num(s.attack)], [t("Crítico"), Ui.pct(s.crit)], [t("Dano recebido"), Ui.pct(s.taken)], [t("Velocidade"), Db.num(s.speed)], [t("Ataques"), "+" + Ui.pct(s.attack_speed)], [t("Mana por segundo"), "%.1f" % s.regen], [t("Monstros derrotados"), Db.num(_p.kills)], [t("Missões concluídas"), Db.num(_p.quests)]]:
		var r := Ui.row([Ui.label(x[0], 14, Ui.MUTED), Ui.spacer(), Ui.label(x[1], 15, Ui.TEXT, false, true)])
		r.custom_minimum_size.x = 270
		cells.append(r)
	var gear := []
	for sl in Db.GEAR_SLOTS:
		var g = Db.gear.get(_p.equipment.get(sl, ""))
		var c := Ui.card(Ui.row([Ui.image(Art.item_icon(g.id), 40) if g else null, Ui.col([Ui.label(g.name if g else t("Nada vestido"), 15, Ui.TEXT, true, true), Ui.hint(Db.slot_label[sl] + (" · " + g.bonus if g else ""), 13)], 0)], 8), Ui.WOOD3, Ui.WOOD2, 7)
		c.custom_minimum_size.x = 380
		gear.append(c)
	var pw := []
	for id in Db.powers: if Db.powers[id].helmet == _p.helmet and (Db.powers[id].get("base") or _p.powers.get(id, 0) > 0): pw.append(Db.powers[id].name)
	var acts := Ui.row([Ui.btn(t("Adicionar amigo"), "verde", func():
			var r := await FriendsPanel.add_friend(_p.name)
			if is_inside_tree(): say(r.text, not r.ok)), Ui.btn(t("Trocar item"), "azul", func(): trade.emit(_p.name))])
	return Ui.col([Ui.row([HeroPreview.new(_p.helmet, State.clamp_look(_p.appearance), s.gear, 2.6, 170), Ui.col([Ui.label("%s · %s" % [Db.helmets[_p.helmet].name, t("Nv {n}", {"n": int(_p.level)})], 18, Ui.GOLD, false, true), Ui.grid(2, cells, 14), acts], 6)], 20),
		Ui.title(t("Equipamento (kit completo)") if s.full_kit else t("Equipamento")), Ui.flow(gear), Ui.title(t("Poderes")), Ui.hint(" · ".join(pw), 15, Ui.TEXT)])
