class_name Daily extends Node
## Prêmio do dia e as 3 missões rápidas. Quem manda é o servidor: aqui só se mostra e se pede.
## Num servidor que ainda não tem isso, `on` fica falso e nada aparece.

signal changed
signal won(gold: int, items: Array)
signal finished(i: int) ## missão rápida cumprida, falta receber

var on := false
var info := {}
var _reset := 0.0 ## hora (unix) em que o dia vira
var _retry := 0.0
var _busy := false
var _told := {}

func _ready() -> void:
	State.changed.connect(_check)
	fetch()

func _process(_d: float) -> void:
	if _retry > 0 and Time.get_unix_time_from_system() >= _retry: fetch()

func _path() -> String:
	return "/characters/%s/daily" % State.character.id

func fetch() -> void:
	_retry = 0
	if State.character.id == "" or _busy: return
	_busy = true
	var id: String = State.character.id
	# o servidor marca o começo do dia pelo save guardado: ele precisa estar em dia
	await State.flush()
	var r := await Api.request(Api.GET, _path())
	_busy = false
	if State.character.id != id: return
	if r.ok and r.data is Dictionary: _take_in(r.data)
	elif r.status == 404: on = false # servidor sem o prêmio diário
	else: _retry = Time.get_unix_time_from_system() + 30
	changed.emit()

func _take_in(d: Dictionary) -> void:
	info = d
	on = true
	_reset = Time.get_unix_time_from_system() + float(d.resetIn) / 1000
	_retry = _reset + 2
	_check()

func left() -> int:
	return maxi(0, int(_reset - Time.get_unix_time_from_system()))

## Quanto já foi feito hoje: o que o save tem agora menos o que tinha quando o dia começou.
func count(kind: String) -> int:
	var base: Dictionary = info.base
	if kind == "entregas": return maxi(0, int(State.data.quests.count) - int(base.quests))
	var n := 0
	for id in State.data.kills:
		var grew := int(State.data.kills[id]) - int(base.kills.get(id, 0))
		if grew <= 0 or (kind == "chefe" and not id.begins_with("chefe_")): continue
		n += 1 if kind == "especies" else grew
	return n

func done(i: int) -> bool:
	var q: Dictionary = info.quick[i]
	return not q.got and count(q.kind) >= int(q.goal)

## Quantas coisas há para receber.
func ready_count() -> int:
	if not on: return 0
	return (0 if info.claimed else 1) + range(info.quick.size()).filter(done).size()

func _check() -> void:
	if not on: return
	for i in info.quick.size():
		if done(i):
			if not _told.has(i):
				_told[i] = true
				finished.emit(i)
		else: _told.erase(i)

static func text(q: Dictionary) -> String:
	match q.kind:
		"abates": return Db.t("Derrote {n} monstros", {"n": int(q.goal)})
		"entregas": return Db.t("Entregue {n} missões", {"n": int(q.goal)}) if q.goal > 1 else Db.t("Entregue 1 missão")
		"especies": return Db.t("Derrote {n} tipos de monstro", {"n": int(q.goal)})
	return Db.t("Vença um chefe")

## Recebe o prêmio do dia (i = -1) ou uma missão rápida. Devolve o erro, ou "" se deu certo.
func claim(i := -1) -> String:
	if _busy or not on: return ""
	if i < 0:
		for it in info.gifts[int(info.today)].items:
			if State.room_for(it.id) < int(it.qty): return Db.t("Abra espaço na mochila para receber a recompensa.")
	_busy = true
	var id: String = State.character.id
	if i >= 0: await State.flush()
	var r := await Api.request(Api.POST, _path() + "/" + ("gift" if i < 0 else str(i)), {})
	_busy = false
	# saiu do personagem enquanto a resposta vinha: a entrega fica guardada e chega na próxima entrada
	if State.character.id != id: return ""
	if not r.ok:
		_retry = 1
		return r.error
	_take_in(r.data.daily)
	State.settle_transfer(r.data.tx)
	won.emit(int(r.data.tx.gold), r.data.tx.items)
	changed.emit()
	return ""
