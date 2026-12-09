class_name OpenUIHTTPTransport
extends OpenUILLMTransport

var _client: HTTPClient = HTTPClient.new()
var _active := false
var _request_sent := false
var _response_started := false
var _path := "/"
var _headers := PackedStringArray()
var _body := PackedByteArray()


func start(url: String, headers: PackedStringArray, body: PackedByteArray) -> void:
	cancel()
	var target := _parse_url(url)
	if target.is_empty():
		failed.emit("Invalid LLM endpoint")
		return
	_client = HTTPClient.new()
	_path = str(target.path)
	_headers = headers
	_body = body
	_active = true
	var tls: TLSOptions = TLSOptions.client() if bool(target.secure) else null
	var error := _client.connect_to_host(str(target.host), int(target.port), tls)
	if error != OK: _fail("Could not connect to LLM endpoint")


func poll() -> void:
	if not _active: return
	var error := _client.poll()
	if error != OK:
		_fail("LLM connection failed")
		return
	match _client.get_status():
		HTTPClient.STATUS_CONNECTED:
			if not _request_sent:
				_request_sent = true
				error = _client.request_raw(HTTPClient.METHOD_POST, _path, _headers, _body)
				if error != OK: _fail("Could not send LLM request")
			elif _client.has_response():
				_begin_response()
				_finish()
			elif _response_started:
				_finish()
		HTTPClient.STATUS_BODY:
			_begin_response()
			if not _active: return
			var bytes := _client.read_response_body_chunk()
			if not bytes.is_empty(): data.emit(bytes)
		HTTPClient.STATUS_CANT_RESOLVE:
			_fail("Could not resolve LLM endpoint")
		HTTPClient.STATUS_CANT_CONNECT:
			_fail("Could not connect to LLM endpoint")
		HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
			_fail("LLM TLS handshake failed")
		HTTPClient.STATUS_CONNECTION_ERROR:
			_fail("LLM connection failed")


func cancel() -> void:
	_active = false
	_client.close()


func is_active() -> bool:
	return _active


func _begin_response() -> void:
	if _response_started: return
	_response_started = true
	response.emit(_client.get_response_code(), _client.get_response_headers())


func _finish() -> void:
	if not _active: return
	_active = false
	_client.close()
	completed.emit()


func _fail(message: String) -> void:
	if not _active: return
	_active = false
	_client.close()
	failed.emit(message)


func _parse_url(url: String) -> Dictionary:
	var separator := url.find("://")
	if separator < 1: return {}
	var scheme := url.substr(0, separator).to_lower()
	if scheme != "http" and scheme != "https": return {}
	var rest := url.substr(separator + 3)
	var slash := rest.find("/")
	var authority := rest if slash < 0 else rest.substr(0, slash)
	var path := "/" if slash < 0 else rest.substr(slash)
	var host := authority
	var port := 443 if scheme == "https" else 80
	if authority.begins_with("["):
		var bracket := authority.find("]")
		if bracket < 0: return {}
		host = authority.substr(1, bracket - 1)
		if bracket + 1 < authority.length() and authority[bracket + 1] == ":": port = int(authority.substr(bracket + 2))
	else:
		var colon := authority.rfind(":")
		if colon > 0:
			host = authority.substr(0, colon)
			port = int(authority.substr(colon + 1))
	if host.is_empty() or port <= 0: return {}
	return {"secure": scheme == "https", "host": host, "port": port, "path": path}
