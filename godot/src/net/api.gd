extends Node
## Contas e saves, sempre no servidor do jogo.
## Toda chamada devolve {ok, status, error, data}.

signal unauthorized
signal replaced ## a conta entrou em outro aparelho
signal outdated

const VERSION := "0.50.0" ## versão das regras (a mesma do servidor), não a do aplicativo

var username := ""
var token := ""

func ok(data: Variant = null) -> Dictionary:
	return {"ok": true, "status": 200, "error": "", "data": data}

func fail(status: int, msg: String) -> Dictionary:
	return {"ok": false, "status": status, "error": msg, "data": null}

## Endereço fixo do servidor. Só os testes (versão de desenvolvimento) podem trocar, pela variável ELMO_SERVIDOR.
const SERVER := "https://elmoslendario.retrovers.com.br"

func base() -> String:
	var other := OS.get_environment("ELMO_SERVIDOR") if OS.is_debug_build() else ""
	return other if other != "" else SERVER

func ws_url() -> String:
	return base().replace("https://", "wss://").replace("http://", "ws://") + "/ws"

func request(method: int, path: String, body: Variant = null, timeout := 8.0) -> Dictionary:
	var h := HTTPRequest.new()
	h.timeout = timeout
	add_child(h)
	var heads := ["X-Client-Version: " + VERSION, "X-Device: " + Settings.device]
	var sent := token
	if body != null:
		heads.append("Content-Type: application/json")
	if token != "":
		heads.append("Authorization: Bearer " + token)
	var err := h.request(base() + "/api" + path, heads, method, JSON.stringify(body) if body != null else "")
	if err != OK:
		h.queue_free()
		return fail(0, Db.t("Servidor indisponível."))
	var r: Array = await h.request_completed
	h.queue_free()
	if r[0] != HTTPRequest.RESULT_SUCCESS:
		return fail(0, Db.t("Servidor indisponível."))
	var code: int = r[1]
	var data: Variant = null
	var text: String = r[3].get_string_from_utf8()
	if text != "":
		data = JSON.parse_string(text)
	if code >= 200 and code < 300:
		return ok(data)
	if code == 426:
		outdated.emit()
	# a resposta pode chegar depois de um novo login: só vale para a sessão que fez o pedido
	if code == 401 and token != "" and token == sent and path != "/auth/login":
		if data is Dictionary and data.get("code") == "replaced": taken_over()
		else:
			token = ""
			unauthorized.emit()
	var msg: String = data.error if data is Dictionary and data.has("error") else Db.t("Servidor indisponível.") if code >= 500 else Db.t("Erro {n}.", {"n": code})
	return fail(code, Db.server_text(msg))

const GET := HTTPClient.METHOD_GET
const POST := HTTPClient.METHOD_POST
const PUT := HTTPClient.METHOD_PUT
const DEL := HTTPClient.METHOD_DELETE

func sign(register: bool, user: String, password: String) -> Dictionary:
	var r := await request(POST, "/auth/register" if register else "/auth/login", {"username": user, "password": password})
	if r.ok:
		token = r.data.token
		username = r.data.username
	return r

## Outro aparelho assumiu a conta: a sessão daqui acabou.
func taken_over() -> void:
	if token == "": return
	token = ""
	State.freeze()
	replaced.emit()

func health() -> Dictionary:
	var r := await request(GET, "/health", null, 5.0)
	return {"ok": r.ok and r.data is Dictionary and r.data.get("ok", false), "online": int(r.data.get("online", 0)) if r.ok and r.data is Dictionary else 0}

func logout() -> void:
	if token != "":
		await request(POST, "/auth/logout")
	token = ""
	username = ""

func list_characters() -> Dictionary:
	return await request(GET, "/characters")

func create_character(name_: String, helmet: String, look: Dictionary) -> Dictionary:
	return await request(POST, "/characters", {"name": name_, "helmet": helmet, "appearance": look})

func delete_character(id: String) -> Dictionary:
	return await request(DEL, "/characters/" + id)

func get_character(id: String) -> Dictionary:
	return await request(GET, "/characters/" + id)

func put_save(id: String, save: Dictionary) -> Dictionary:
	return await request(PUT, "/characters/%s/save" % id, save, 6.0)
