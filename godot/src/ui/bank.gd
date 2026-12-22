class_name BankPanel extends Modal
## Cofre da Dona Aurélia: moedas e itens que não se perdem ao desmaiar.

var _amount := "100"

func _init() -> void:
	heading = t("Banco do Elmo · Dona Aurélia")
	icon = Art.tex("banqueira_0")

func _move(dep: bool, all := false) -> void:
	var want: int = (State.data.gold if dep else State.data.bank.gold) if all else int(_amount)
	if want <= 0 and not all:
		say(t("Digite uma quantia maior que zero."), true)
		return
	var n := State.deposit(want) if dep else State.withdraw(want)
	if n == 0: say(t("Você não tem moedas na mochila.") if dep else t("O cofre está vazio."), true)
	else: say(t("Depositou ● {done}.", {"done": Db.num(n)}) if dep else t("Sacou ● {done}.", {"done": Db.num(n)}))

func _grid(list: Array, to_bank: bool, cols: int) -> Control:
	var cells := []
	for i in list.size():
		cells.append(Ui.slot(list[i], func():
			var s = list[i]
			if s == null: return
			var name_: String = Db.items[s.id].name
			var n := State.transfer_slot(i, to_bank)
			if n == 0: say(t("O cofre está cheio.") if to_bank else t("A mochila está cheia."), true)
			else:
				Sfx.play("pickup")
				say("%s %d× %s." % [t("Guardou") if to_bank else t("Pegou"), n, name_])
			, 51))
	return Ui.grid(cols, cells, 5)

func build() -> Control:
	var inv: Array = State.data.inventory
	var bank: Array = State.data.bank.items
	var used := func(l): return l.filter(func(s): return s != null).size()
	var f := Ui.num_field(_amount, 130)
	f.text_changed.connect(func(v): _amount = v)
	var gold := Ui.card(Ui.row([
		Ui.col([Ui.label(t("Na mochila  ● {gold}", {"gold": Db.num(State.data.gold)}), 16, Ui.GOLD), Ui.label(t("No cofre  ● {bankGold}", {"bankGold": Db.num(State.data.bank.gold)}), 16, Ui.OK)], 0),
		f, Ui.btn(t("Depositar"), "verde", _move.bind(true), 15), Ui.btn(t("Sacar"), "azul", _move.bind(false), 15),
		Ui.btn(t("Depositar tudo"), "madeira", _move.bind(true, true), 14), Ui.btn(t("Sacar tudo"), "madeira", _move.bind(false, true), 14)], 8))
	return Ui.col([gold, Ui.row([
		Ui.col([Ui.label(t("Mochila ({usedBag}/{length})", {"usedBag": used.call(inv), "length": inv.size()}), 16, Ui.TEXT, false, true), _grid(inv, true, 8)], 6),
		Ui.col([Ui.label(t("Cofre ({usedBank}/{bankSize})", {"usedBank": used.call(bank), "bankSize": bank.size()}), 16, Ui.TEXT, false, true), _grid(bank, false, 8)], 6)], 16),
		Ui.hint(t("Toque num item para passar a pilha para o outro lado."))], 10)
