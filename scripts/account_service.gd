extends Node

signal authentication_changed(is_authenticated: bool, username: String)
signal session_initialized

var _session_initialized := false

const SAVE_PATH := "user://block_fusion_account.cfg"
const USERS_COLLECTION := "users"
const PROGRESS_COLLECTION := "player_progress"

var backend_url := ""
var _token := ""
var _user_id := ""
var _username := ""
var _http: HTTPRequest
var _request_busy := false

func _ready() -> void:
	backend_url = str(ProjectSettings.get_setting("block_fusion/backend_url", "")).strip_edges().trim_suffix("/")
	_http = HTTPRequest.new()
	_http.timeout = 15.0
	add_child(_http)
	_load_session()
	if not _token.is_empty():
		await _refresh_session()
	_session_initialized = true
	session_initialized.emit()

func wait_until_initialized() -> void:
	if not _session_initialized:
		await session_initialized

func is_authenticated() -> bool:
	return not _token.is_empty() and not _user_id.is_empty()

func get_username() -> String:
	return _username

func register_user(username: String, password: String) -> Dictionary:
	var clean_name := username.strip_edges().to_lower()
	if clean_name.length() < 3 or clean_name.length() > 20 or not clean_name.is_valid_identifier():
		return {"ok": false, "error": "Логин: 3–20 символов, только латинские буквы, цифры и подчёркивание; первый символ не должен быть цифрой."}
	if password.length() < 8:
		return {"ok": false, "error": "Пароль должен содержать минимум 8 символов."}
	if not _backend_ready():
		return {"ok": false, "error": "Сервер аккаунтов не настроен. Пока можно играть локально."}
	var created := await _request_json("/api/collections/%s/records" % USERS_COLLECTION, HTTPClient.METHOD_POST, {"username": clean_name, "password": password, "passwordConfirm": password})
	if not bool(created.get("ok", false)):
		var err := str(created.get("error", "Не удалось создать аккаунт."))
		var error_data: Dictionary = created.get("data", {})
		var field_errors: Dictionary = error_data.get("data", {})
		if field_errors.has("username") or err.to_lower().contains("username") or err.to_lower().contains("unique"):
			err = "Этот логин уже занят. Придумай другой."
		return {"ok": false, "error": err}
	return await login_user(clean_name, password)

func login_user(username: String, password: String) -> Dictionary:
	if not _backend_ready():
		return {"ok": false, "error": "Сервер аккаунтов не настроен. Пока можно играть локально."}
	var response := await _request_json("/api/collections/%s/auth-with-password" % USERS_COLLECTION, HTTPClient.METHOD_POST, {"identity": username.strip_edges().to_lower(), "password": password})
	if not bool(response.get("ok", false)):
		return {"ok": false, "error": "Неверный логин или пароль."}
	var data: Dictionary = response.get("data", {})
	var record: Dictionary = data.get("record", {})
	_token = str(data.get("token", ""))
	_user_id = str(record.get("id", ""))
	_username = str(record.get("username", username))
	if _token.is_empty() or _user_id.is_empty():
		_clear_session()
		return {"ok": false, "error": "Сервер вернул неполные данные авторизации."}
	_save_session()
	authentication_changed.emit(true, _username)
	return {"ok": true, "username": _username}

func load_progress() -> Dictionary:
	if not is_authenticated():
		return {"ok": false, "error": "Сначала войдите в аккаунт."}
	var response := await _request_json("/api/collections/%s/records?perPage=1" % PROGRESS_COLLECTION, HTTPClient.METHOD_GET, {}, true)
	if not bool(response.get("ok", false)):
		return response
	var data: Dictionary = response.get("data", {})
	var items: Array = data.get("items", [])
	if items.is_empty():
		return {"ok": true, "progress": {}}
	var record: Dictionary = items[0]
	var payload: Variant = record.get("payload", {})
	if payload is String:
		payload = JSON.parse_string(payload)
	if not payload is Dictionary:
		payload = {}
	return {"ok": true, "progress": payload}

func save_progress(progress: Dictionary) -> Dictionary:
	if not is_authenticated():
		return {"ok": false, "error": "Сначала войдите в аккаунт."}
	var query := "/api/collections/%s/records?perPage=1" % PROGRESS_COLLECTION
	var existing := await _request_json(query, HTTPClient.METHOD_GET, {}, true)
	if not bool(existing.get("ok", false)):
		return existing
	var items: Array = existing.get("data", {}).get("items", [])
	var payload := {"owner": _user_id, "payload": progress}
	var response: Dictionary
	if items.is_empty():
		response = await _request_json("/api/collections/%s/records" % PROGRESS_COLLECTION, HTTPClient.METHOD_POST, payload, true)
	else:
		var record_id := str(items[0].get("id", ""))
		response = await _request_json("/api/collections/%s/records/%s" % [PROGRESS_COLLECTION, record_id], HTTPClient.METHOD_PATCH, payload, true)
	return {"ok": bool(response.get("ok", false)), "error": response.get("error", "")}

func logout() -> void:
	_clear_session()
	authentication_changed.emit(false, "")

func _refresh_session() -> void:
	if not _backend_ready():
		_clear_session()
		authentication_changed.emit(false, "")
		return
	var refreshed := await _request_json("/api/collections/%s/auth-refresh" % USERS_COLLECTION, HTTPClient.METHOD_POST, {}, true)
	if not bool(refreshed.get("ok", false)):
		_clear_session()
		return
	var data: Dictionary = refreshed.get("data", {})
	var record: Dictionary = data.get("record", {})
	var new_token := str(data.get("token", ""))
	if new_token.is_empty():
		_clear_session()
		return
	_token = new_token
	_user_id = str(record.get("id", _user_id))
	_username = str(record.get("username", _username))
	_save_session()
	authentication_changed.emit(true, _username)

func _backend_ready() -> bool:
	return not backend_url.is_empty() and backend_url.begins_with("https://")

func _request_json(path: String, method: int, payload: Dictionary = {}, authenticated: bool = false) -> Dictionary:
	if _request_busy:
		return {"ok": false, "error": "Другой сетевой запрос ещё выполняется. Повторите попытку."}
	if not _backend_ready():
		return {"ok": false, "error": "Некорректный адрес сервера. Нужен HTTPS URL."}
	_request_busy = true
	var headers := PackedStringArray(["Content-Type: application/json", "Accept: application/json"])
	if authenticated and not _token.is_empty():
		headers.append("Authorization: %s" % _token)
	var body := "" if payload.is_empty() else JSON.stringify(payload)
	var error := _http.request(backend_url + path, headers, method, body)
	if error != OK:
		_request_busy = false
		return {"ok": false, "error": "Не удалось отправить запрос (код %d)." % error}
	var result: Array = await _http.request_completed
	_request_busy = false
	var response_code: int = int(result[1])
	var response_text := (result[3] as PackedByteArray).get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(response_text)
	var data: Dictionary = parsed if parsed is Dictionary else {}
	if response_code < 200 or response_code >= 300:
		var message := str(data.get("message", "Ошибка сервера HTTP %d." % response_code))
		return {"ok": false, "error": message, "data": data}
	return {"ok": true, "data": data}

func _load_session() -> void:
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) != OK:
		return
	_token = str(config.get_value("account", "token", ""))
	_user_id = str(config.get_value("account", "user_id", ""))
	_username = str(config.get_value("account", "username", ""))

func _save_session() -> void:
	var config := ConfigFile.new()
	config.set_value("account", "token", _token)
	config.set_value("account", "user_id", _user_id)
	config.set_value("account", "username", _username)
	config.save(SAVE_PATH)

func _clear_session() -> void:
	_token = ""
	_user_id = ""
	_username = ""
	var config := ConfigFile.new()
	config.save(SAVE_PATH)
