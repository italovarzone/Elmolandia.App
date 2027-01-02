extends "res://tools/tela.gd"
## Mercador Bento: preços novos e venda de poções, com toques de verdade. Uso: -- prefixo telas
func check_(what: String, ok: bool) -> void:
	print("ok " if ok else "ERRO: ", what)
## Toca num botão do cartão dessa poção, rolando a lista até ele.
func sell(id: String, text: String) -> void:
	var sc: ScrollContainer = m._game._modal._sc
	for c in sc.find_children("*", "PanelContainer", true, false):
		if c.is_queued_for_deletion() or not c.find_children("*", "Label", true, false).any(func(l): return l.text.begins_with(Db.items[id].name + " (")): continue
		for b in c.find_children("*", "Button", true, false):
			if b.text != text: continue
			sc.ensure_control_visible(c)
			await wait(5)
			await touch(b.get_global_rect().get_center())
			await wait(8)
			return
	print("ERRO: botao ausente: ", id, " ", text)
func telas() -> void:
	await start("mago", 60, "fase_10_1", 12.0)
	await wait(30)
	var g: Game = m._game
	State.data.inventory.fill(null)
	State.data.gold = 1000
	for x in [["pocao_vida", 12], ["pocao_mana", 1], ["pocao_grande", 4], ["pocao_pet", 2], ["gel_gosma", 9], ["eq_mago_5_elmo", 1]]: State.add_item(x[0], x[1])
	g._panel("npc", "bento")
	await wait(20)
	await shot("equip")
	await tap("Poções")
	await shot("pocoes")
	await tap("Vender")
	await shot("vender")
	await sell("pocao_vida", "Vender 1")
	check_("vende uma", State.count_item("pocao_vida") == 11 and State.data.gold == 1005)
	await sell("pocao_vida", "Vender as 11")
	await shot("pergunta")
	check_("so vende depois de confirmar", State.count_item("pocao_vida") == 11)
	await tap("Vender")
	await wait(5)
	check_("vende a pilha", State.count_item("pocao_vida") == 0 and State.data.gold == 1060)
	await sell("pocao_mana", "Vender 1")
	check_("a unica mana", State.count_item("pocao_mana") == 0 and State.data.gold == 1065)
	await sell("pocao_grande", "Vender as 4")
	await tap("Vender")
	await wait(5)
	await sell("pocao_pet", "Vender as 2")
	await tap("Vender")
	await wait(5)
	check_("elixir e pet", State.count_item("pocao_grande") == 0 and State.count_item("pocao_pet") == 0 and State.data.gold == 1625)
	check_("nao mexe no resto", State.count_item("gel_gosma") == 9 and State.count_item("eq_mago_5_elmo") == 1)
	await shot("vendeu")
