extends Node
## Contas e saves: o servidor do jogo ou, sem ele, o próprio aparelho (offline).
## Toda chamada devolve {ok, status, error, data}.

signal unauthorized
signal outdated

const VERSION := "0.29.0"
const LOCAL := "user://personagens.json"

var username := ""
var token := ""
var local := true

func ok(data: Variant = null) -> Dictionary:
	return {"ok": true, "status": 200, "error": "", "data": data}

func fail(status: int, msg: String) -> Dictionary:
	return {"ok": false, "status": status, "error": msg, "data": null}

func base() -> String:
	var s := Settings.server.strip_edges().trim_suffix("/")
	if s == "" or s.begins_with("http://") or s.begins_with("https://"):
		return s
	# endereço da rede de casa (ou com porta) costuma ser sem certificado
	var host := s.split("/")[0]
	var plain := host.contains(":") or host.is_valid_ip_address() or host == "localhost"
	return ("http://" if plain else "https://") + s

func has_server() -> bool:
	return base() != ""

func ws_url() -> String:
	return base().replace("https://", "wss://").replace("http://", "ws://") + "/ws"

func request(method: int, path: String, body: Variant = null, timeout := 8.0) -> Dictionary:
	if not has_server():
		return fail(0, Db.t("Servidor indisponível."))
	var h := HTTPRequest.new()
	h.timeout = timeout
	add_child(h)
	var heads := ["X-Client-Version: " + VERSION]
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
	if code == 401 and token != "" and path != "/auth/login":
		token = ""
		unauthorized.emit()
	var msg: String = data.error if data is Dictionary and data.has("error") else Db.t("Servidor indisponível.") if code >= 500 else Db.t("Erro {n}.", {"n": code})
	return fail(code, Db.server_text(msg))

const GET := HTTPClient.METHOD_GET
const POST := HTTPClient.METHOD_POST
const PUT := HTTPClient.METHOD_PUT
const DEL := HTTPClient.METHOD_DELETE

func play_offline() -> void:
	local = true
	token = ""
	username = ""

func sign(register: bool, user: String, password: String) -> Dictionary:
	var r := await request(POST, "/auth/register" if register else "/auth/login", {"username": user, "password": password})
	if r.ok:
		token = r.data.token
		username = r.data.username
		local = false
	return r

func health() -> Dictionary:
	var r := await request(GET, "/health", null, 5.0)
	return {"ok": r.ok and r.data is Dictionary and r.data.get("ok", false), "online": int(r.data.get("online", 0)) if r.ok and r.data is Dictionary else 0}

func logout() -> void:
	if not local and token != "":
		await request(POST, "/auth/logout")
	token = ""
	username = ""
	local = true

func list_characters() -> Dictionary:
	if not local:
		return await request(GET, "/characters")
	return ok(_load().map(_summary))

func create_character(name_: String, helmet: String, look: Dictionary) -> Dictionary:
	if not local:
		return await request(POST, "/characters", {"name": name_, "helmet": helmet, "appearance": look})
	if RegEx.create_from_string("^[\\p{L}0-9]{3,14}$").search(name_) == null:
		return fail(400, Db.t("O nome deve ter de 3 a 14 letras ou números, sem espaços."))
	var all := _load()
	for c in all:
		if c.name.to_lower() == name_.to_lower():
			return fail(409, Db.t("Já existe um personagem com esse nome."))
	if all.size() >= 6:
		return fail(400, Db.t("Limite de {n} personagens por conta.", {"n": 6}))
	var c := {"id": "local-%d-%d" % [Time.get_unix_time_from_system(), randi() % 10000], "name": name_, "helmet": helmet, "appearance": look, "save": null}
	all.append(c)
	_store(all)
	return ok(_summary(c))

func delete_character(id: String) -> Dictionary:
	if not local:
		return await request(DEL, "/characters/" + id)
	_store(_load().filter(func(c): return c.id != id))
	return ok()

func get_character(id: String) -> Dictionary:
	if not local:
		return await request(GET, "/characters/" + id)
	for c in _load():
		if c.id == id:
			return ok(c)
	return fail(404, Db.t("Personagem não encontrado."))

func put_save(id: String, save: Dictionary) -> Dictionary:
	if not local:
		return await request(PUT, "/characters/%s/save" % id, save, 6.0)
	var all := _load()
	for c in all:
		if c.id == id:
			c.save = save
	_store(all)
	return ok()

func _load() -> Array:
	if not FileAccess.file_exists(LOCAL):
		return []
	var v = JSON.parse_string(FileAccess.get_file_as_string(LOCAL))
	if v is Array:
		return v
	# arquivo cortado (o aparelho desligou no meio da gravação): usa a cópia anterior
	v = JSON.parse_string(FileAccess.get_file_as_string(LOCAL + ".bak")) if FileAccess.file_exists(LOCAL + ".bak") else null
	return v if v is Array else []

func _store(all: Array) -> void:
	var tmp := LOCAL + ".novo"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(all))
	f.close()
	var d := DirAccess.open("user://")
	if d.file_exists(LOCAL):
		d.rename(LOCAL, LOCAL + ".bak")
	d.rename(tmp, LOCAL)

func _summary(c: Dictionary) -> Dictionary:
	var s = c.get("save")
	var out := {"id": c.id, "name": c.name, "helmet": c.helmet, "appearance": c.appearance, "level": 1, "current": c.helmet, "owned": [c.helmet], "gear": {}, "zone": "tutorial", "gold": 20}
	if s is Dictionary:
		out.current = s.get("current", c.helmet)
		out.owned = s.get("owned", [c.helmet])
		out.level = int(s.progress[out.current].level)
		out.zone = s.get("zone", "tutorial")
		out.gold = s.get("gold", 0)
		for h in Db.HELMET_ORDER:
			out.gear[h] = State.gear_key_of(s.get("equipment", {}).get(h, {}))
	return out
