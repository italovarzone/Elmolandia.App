class_name QuestPanel extends Modal
## Missões ativas e disponíveis.

signal levels

const COLORS := {"caca": Color("#ff9f8a"), "dupla": Color("#ffb14a"), "limpeza": Color("#9be59a"), "coleta": Color("#c9a0ff"), "chefe": Color("#ff6a5a"), "ouro": Color("#ffd34d"), "intacto": Color("#9fe0ff"), "jornada": Color("#7fd0c0")}

func _init() -> void:
	heading = t("Missões")
	icon = Art.icon("missoes")

static func kind(k: String) -> String:
	return Db.t({"caca": "Caçada", "dupla": "Caçada dupla", "limpeza": "Limpeza", "coleta": "Coleta", "chefe": "Chefe", "ouro": "Moedas", "intacto": "Desafio", "jornada": "Jornada"}[k])

func extras() -> Array:
	var n: int = State.data.quests.count
	return [Ui.label(t("1 concluída") if n == 1 else t("{n} concluídas", {"n": n}), 15, Ui.MUTED)]

func build() -> Control:
	var act: Array = State.data.quests.active.keys()
	var off: Array = State.data.quests.offers
	var l := [Ui.title(t("Ativas ({a}/{b})", {"a": act.size(), "b": Db.MAX_ACTIVE_QUESTS}))]
	if act.is_empty(): l.append(Ui.hint(t("Nenhuma missão ativa. Aceite uma abaixo.")))
	for id in act: l.append(_card(Db.quest(id)))
	l.append(Ui.title(t("Disponíveis")))
	if off.is_empty(): l.append(Ui.hint(t("Nada por enquanto. Fique por aqui: novas missões aparecem com o tempo.")))
	for id in off: l.append(_card(Db.quest(id)))
	return Ui.col(l, 8)

static func reward(q: Dictionary) -> HBoxContainer:
	var k := [Ui.price(q.reward.gold), Ui.label("%s XP" % Db.num(q.reward.xp), 15, Ui.SKY)]
	for it in q.reward.items: k.append(Ui.row([Ui.image(Art.item_icon(it.id), 26), Ui.label("×%d" % it.qty, 15)], 2))
	return Ui.row(k, 12)

func _targets(q: Dictionary) -> Control:
	var one := func(im, name_, sub): return Ui.row([im, Ui.col([Ui.label(name_, 14), Ui.label(sub, 12, Ui.MUTED)], -2, false)], 6)
	var l := []
	match q.kind:
		"jornada", "ouro": return null
		"coleta":
			l.append(one.call(Ui.image(Art.item_icon(q.item), 34), Db.items[q.item].name, t("Junte {n}", {"n": q.goal})))
			if q.source: l.append(one.call(Ui.monster(q.source, 38), Db.monsters[q.source].name, t("Solta esse item")))
		_:
			var ids: Array = q.monsters if q.monsters.size() else Db.species_of(q.phase).map(func(m): return m.id)
			var sub := t("Chefe") if q.kind == "chefe" else t("Derrote {n}", {"n": q.goal}) if q.monsters.size() == 1 else t("Conta para a missão")
			for id in ids: l.append(one.call(Ui.monster(id, 38), Db.monsters[id].name, sub))
	return Ui.flow(l, 16)

func _card(q: Dictionary) -> Control:
	var st := State.quest_status(q)
	var n := State.quest_progress(q)
	var on := st != "disponivel"
	var ready := st == "pronta"
	var acts := []
	if not on:
		acts = [Ui.btn(t("Dispensar"), "link", func(): State.drop_quest(q), 14), Ui.btn(t("Aceitar"), "verde", func(): say(State.accept_quest(q)))]
	else:
		acts.append(Ui.btn(t("Abandonar"), "link", func():
			if await Ui.ask(t("Abandonar \"{title}\"? O progresso dela volta a zero.", {"title": q.title}), t("Abandonar")): State.drop_quest(q)
			, 14))
		if ready:
			acts.append(Ui.btn(t("Entregar"), "ouro", func():
				var r := State.claim_quest(q)
				if r.levels > 0: levels.emit()
				say(r.text, not r.ok)))
	var tag: Color = COLORS[q.kind]
	var k := [Ui.row([Ui.label(q.title, 17, Ui.TEXT, false, true), Ui.spacer(), Ui.label(kind(q.kind) + " · " + Db.phase_name(q.phase), 13, tag)]), Ui.hint(q.text, 14, Ui.TEXT), _targets(q)]
	if on: k.append(Ui.row([Ui.bar(float(n) / q.goal, Ui.OK if ready else Ui.GOLD), Ui.label("%s/%s" % [Db.num(n), Db.num(q.goal)], 14, Ui.OK if ready else Ui.MUTED)], 10))
	k.append(Ui.row([reward(q), Ui.spacer()] + acts, 8))
	return Ui.card(Ui.col(k, 6), Ui.GOLD if ready else Ui.WOOD3)
