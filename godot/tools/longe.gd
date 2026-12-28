extends "res://tools/tela.gd"
## Regiões distantes: vila, loja, herói, bestiário e mapa com um herói acima do nível 100. Uso: -- prefixo telas
func telas() -> void:
	await start("mago", 500, "fase_33_1", 12.0)
	State.data.gold = 987654321
	for x in [["eq_mago_14_arma", 1], ["eq_mago_15_elmo", 1], ["eq_guerreiro_19_arma", 1], ["eq_arqueiro_11_bota", 1]]: State.add_item(x[0], x[1])
	State.data.kills = {"chefe_33": 1, "chefe_30": 4, "gosma_33": 60}
	State.data.zone = "fase_33_1"
	await wait(40)
	await shot("vila")
	var g: Game = m._game
	g._panel("npc", "bento")
	await wait(20)
	await tap("Pular")
	await wait(6)
	await shot("loja")
	await shot("loja")
	g.close()
	for x in ["equipamento", "inventario", "atributos"]:
		g.open(x)
		await shot(x)
	await tap("✕")
	g.open("heroi")
	await tap(Db.t("Bestiário"))
	await shot("bestiario")
	await tap("✕")
	g.open("mapa")
	await wait(20)
	await shot("mapa")
	g.close()

	g.open("missoes")
	await shot("missoes")
