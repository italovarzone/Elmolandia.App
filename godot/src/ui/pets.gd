class_name PetsPanel extends Modal
## Meus pets: os mascotes da conta, com nome, modo, vida, nível e passivas.

signal shop

const NAME_RE := "^[\\p{L}\\p{N}]([\\p{L}\\p{N} '-]{0,12}[\\p{L}\\p{N}])?$" ## o mesmo que o servidor aceita

var _owned: Variant = null ## null = ainda carregando
var _shop_on := false
var _busy := false

func _init(shop_on: bool) -> void:
	_shop_on = shop_on
	heading = t("Meus pets")
	icon = Art.icon("pets")

func _ready() -> void:
	super()
	var r := await Api.request(Api.GET, "/shop")
	if not is_inside_tree(): return
	if r.ok:
		_owned = r.data.owned
		refresh()
	else: say(r.error, true)

## Só o que muda os botões: a vida que volta aos poucos não refaz a janela debaixo do dedo.
func signature() -> int:
	return [State.character.get("pet"), State.character.get("petAway"), Pet.LIST.map(func(p):
		var me := State.pet_of(p[0])
		return [me.level, me.get("name"), me.hp > 0])].hash()

## Só um acompanha: quem estava com você vira essência.
func _choose(pet: String, away: bool) -> void:
	if _busy: return
	_busy = true
	var e := await State.choose_pet(pet, away)
	_busy = false
	if is_inside_tree(): say(e, e != "")

## Pergunta o nome do mascote e grava.
static func ask_name(id: String, bought := false) -> void:
	var species := Ui.t(Pet.LIST[Pet.row_of(id)][1])
	var old: String = State.data.pets.get(id, {}).get("name", "")
	var re := RegEx.create_from_string(NAME_RE)
	var v: Variant = await Ui.ask_text(
		Ui.t("{name} agora é seu! Que nome você quer dar? Dá para mudar quando quiser, em Meus pets." if bought else "Até 14 letras ou números. Deixe vazio para voltar a {name}.", {"name": species}),
		old, species, 14, Ui.t("Salvar"), Ui.t("Depois" if bought else "Voltar"),
		func(x: String): return "" if x == "" or re.search(x) else Ui.t("Use só letras, números, espaços, hífen ou apóstrofo."))
	if v != null and v != old: State.rename_pet(id, v)

static func who(row: int, name_: String, on: bool) -> VBoxContainer:
	var c := Ui.col([Pet.Face.new(row, 80, on), Ui.label(name_, 17, Ui.GOLD if on else Ui.TEXT, false, true)], 3)
	c.custom_minimum_size.x = 116
	c.size_flags_horizontal = SIZE_FILL
	for l in c.get_children():
		if l is Label: l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return c

## Descrição, vida e passivas; sem o mascote (`me` vazio), mostra do primeiro ao último nível.
static func info(row: int, me := {}, away := false) -> VBoxContainer:
	var p: Array = Pet.LIST[row]
	var c := Ui.col([Ui.hint(Ui.t(p[2]), 13)], 3)
	var life := Ui.t("{a} a {b}", {"a": Pet.max_hp(p[0], 1), "b": Db.num(Pet.max_hp(p[0], Pet.MAX_LEVEL))})
	if me: life = "%s/%s · %s" % [Db.num(me.hp), Db.num(Pet.max_hp(p[0], me.level)), Ui.t("luta bem até monstros Nv {n}", {"n": Pet.match_level(me.level)})]
	c.add_child(Ui.label("%s %s" % [Ui.t("Vida"), life], 14, Color("#ff9f8a") if me and me.hp <= 0 else Ui.TEXT, true))
	c.add_child(Ui.label("%s %s" % [Ui.t("Dá a você"), _gives(p[0], me, away)], 14, Color("#ffe58a"), true))
	for x in Pet.PASSIVES[p[0]]:
		c.add_child(Ui.label(Ui.t(x[1]), 15, Ui.GOLD, false, true))
		c.add_child(Ui.label(Pet.passive_text(x, me.get("level", 0)), 14, Ui.TEXT, true))
	c.size_flags_horizontal = SIZE_EXPAND_FILL
	c.size_flags_vertical = SIZE_EXPAND_FILL
	return c

## Os atributos que ele dá agora e no outro modo; sem o mascote, os do nível máximo.
static func _gives(id: String, me: Dictionary, away: bool) -> String:
	if me.is_empty(): return Ui.t("{list} no nível {n}", {"list": _list(id, Pet.MAX_LEVEL, false), "n": Pet.MAX_LEVEL})
	if me.hp <= 0: return Ui.t("nada enquanto estiver desmaiado")
	return "%s (%s)" % [_list(id, me.level, away), Ui.t("acompanhando: {list}" if away else "guardado: {list}", {"list": _list(id, me.level, not away)})]

static func _list(id: String, level: int, away: bool) -> String:
	var l := Pet.attr_text(Pet.attrs(id, level, away))
	return l if away else l + ", " + Pet.bond_text(level)

static func card(left: Control, right: Control, end: Control, on: bool) -> Control:
	var top := Ui.row([left, right], 10)
	top.size_flags_vertical = SIZE_EXPAND_FILL
	var c := Ui.card(Ui.col([top, end], 6), Ui.GOLD if on else Ui.WOOD3)
	c.size_flags_horizontal = SIZE_EXPAND_FILL
	return c

func _card(row: int) -> Control:
	var p: Array = Pet.LIST[row]
	var id: String = p[0]
	var out: bool = State.pet_out == id
	var me := State.pet_of(id)
	var down: bool = me.hp <= 0
	var mode := t("Desmaiado") if down else t("Acompanhando") if out else t("Guardado")
	var left := who(row, mode, out)
	left.add_child(Pet.Bar.new(me.level, me.xp, State.pet_life_of(id)))
	var right := info(row, me, not out)
	var named := Ui.label(State.pet_name(id), 19, Ui.TEXT, false, true)
	named.size_flags_horizontal = SIZE_EXPAND_FILL
	named.clip_text = true
	var head := Ui.row([named, Ui.btn(t("Mudar nome"), "madeira", ask_name.bind(id), 14)], 6)
	right.add_child(head)
	right.move_child(head, 0)
	if State.pet_name(id) != t(p[1]):
		var kind := Ui.hint(t(p[1]), 13)
		right.add_child(kind)
		right.move_child(kind, 1)
	var end: Button
	if down: end = Ui.btn(t("Reanimar"), "verde", func():
		var r := State.revive_pet(id)
		say(r.text, not r.ok), 15)
	elif out: end = Ui.btn(t("Guardar"), "madeira", _choose.bind(id, true), 15)
	else: end = Ui.btn(t("Acompanhar"), "ouro", _choose.bind(id, false), 15)
	return card(left, right, end, out)

func build() -> Control:
	if _owned == null: return Ui.hint("" if note_bad else t("Carregando..."), 16)
	var cards := []
	for row in Pet.LIST.size(): if "pet_" + Pet.LIST[row][0] in _owned: cards.append(_card(row))
	var k := [Ui.hint(t("Só um acompanha por vez: ele luta, busca o que cai no chão, usa as passivas e aprende toda a experiência. Cada guardado vira uma essência em volta do herói e aprende 20%. Todos deixam o herói mais forte, e mais ainda conforme sobem de nível: quem acompanha dá até 40 pontos de atributo e aumenta o dano e a vida; cada guardado dá até 12 pontos. O nome e o nível são separados em cada personagem.") if cards.size() else t("Você ainda não tem nenhum pet. Escolha o seu na Loja: ele luta do seu lado, busca as moedas e sobe de nível com você."), 15)]
	if cards.size():
		var sum := Ui.row([Ui.label(t("{n} de {max} pets", {"n": cards.size(), "max": Pet.MAX_PETS}), 16, Ui.GOLD, false, true), Ui.label("%s %s" % [t("Bônus de todos juntos:"), ", ".join([Pet.attr_text(State.pet_bonus)] + ([Pet.bond_text(State.pet_of(State.pet_out).level)] if State.pet_out != null else []))], 15, Ui.OK, true)], 14)
		sum.get_child(1).size_flags_horizontal = SIZE_EXPAND_FILL
		k.append(Ui.card(sum))
		var g := Ui.grid(2, cards, 10)
		g.size_flags_horizontal = SIZE_EXPAND_FILL
		k.append(g)
	if _shop_on and cards.size() < Pet.MAX_PETS: k.append(Ui.row([Ui.spacer(), Ui.btn(t("Ver pets na Loja"), "madeira" if cards.size() else "ouro", shop.emit, 16), Ui.spacer()]))
	return Ui.col(k, 10)
