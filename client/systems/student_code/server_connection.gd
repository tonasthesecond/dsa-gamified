class_name ServerConnection
extends RefCounted
## Blocking HTTP to the compile service, for worker threads (~2 ms a call vs ~35 ms with HTTPRequest).

## Godot's web HTTPClient (4.7) reads the status before the reply state, so a reply that lands between the
## two reads comes back as code 0 with a good body. The service always answers 200, so on web a 0 whose
## body is a JSON object is taken as that 200.
const WEB_UNKNOWN_CODE := 0

## How long to wait before each retry while the service answers "busy" (~15 s in all).
const BUSY_WAITS_MS: Array[int] = [500, 1000, 2000, 3000, 4000, 5000]
## Shown after "Could not reach the server: " when it stays busy.
const STILL_BUSY := "it is busy with other students' code; try again in a minute."

## Called on the worker thread with the ms waited so far, before each wait on a busy server.
var on_busy: Callable

## Between polls: on web a request only moves when the browser hands it on, so spinning only burns the core.
var _wait_usec := 1000 if OS.has_feature("web") else 50
var _client := HTTPClient.new()
var _host: String
var _port: int
var _tls: bool
## Put before every path, e.g. "/api" behind the web host's proxy.
var _prefix: String = ""


func _init(server_url: String) -> void:
	var rest := server_url.strip_edges().trim_suffix("/")
	_tls = rest.begins_with("https://")
	rest = rest.trim_prefix("https://").trim_prefix("http://")
	var slash := rest.find("/")
	if slash >= 0:
		_prefix = rest.substr(slash)
		rest = rest.substr(0, slash)
	var colon := rest.rfind(":")
	if colon >= 0:
		_host = rest.substr(0, colon)
		_port = int(rest.substr(colon + 1))
	else:
		_host = rest
		_port = 443 if _tls else 80


## POSTs and returns the JSON reply, or {"transport": reason}.
func post(path: String, body: String, timeout_ms: int) -> Dictionary:
	var deadline := Time.get_ticks_msec() + timeout_ms
	var failure := _connect(deadline)
	if not failure.is_empty():
		return {"transport": failure}
	var err := _client.request(HTTPClient.METHOD_POST, _prefix + path,
		["Content-Type: text/plain; charset=utf-8"], body)
	if err != OK:
		return {"transport": "could not send to %s: %s" % [_where(path), error_string(err)]}
	while _client.get_status() == HTTPClient.STATUS_REQUESTING:
		_client.poll()
		if Time.get_ticks_msec() > deadline:
			_client.close()
			return {"transport": "no answer within %d ms from %s" % [timeout_ms, _where(path)]}
		OS.delay_usec(_wait_usec)
	if not _client.has_response():
		_client.close()
		return {"transport": "no response from %s" % _where(path)}
	var code := _client.get_response_code()
	var bytes := PackedByteArray()
	while _client.get_status() == HTTPClient.STATUS_BODY:
		_client.poll()
		bytes.append_array(_client.read_response_body_chunk())
		if Time.get_ticks_msec() > deadline:
			_client.close()
			return {"transport": "answer from %s did not finish in time" % _where(path)}
		if _client.get_status() == HTTPClient.STATUS_BODY:
			OS.delay_usec(_wait_usec)
	if code == WEB_UNKNOWN_CODE and OS.has_feature("web"):
		var reply: Variant = JSON.parse_string(bytes.get_string_from_utf8())
		if reply is Dictionary:
			return reply
	if code != 200:
		return {"transport": "%s answered HTTP %d" % [_where(path), code]}
	var parsed: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	if not parsed is Dictionary:
		return {"transport": "%s did not answer with a JSON object" % _where(path)}
	return parsed


## Like post, but retries while the service answers "busy"; still busy at the end is {"transport": STILL_BUSY}.
func post_when_free(path: String, body: String, timeout_ms: int) -> Dictionary:
	var reply := post(path, body, timeout_ms)
	var waited := 0
	for wait_ms in BUSY_WAITS_MS:
		if reply.get("status") != "busy":
			return reply
		if on_busy.is_valid():
			on_busy.call(waited)
		OS.delay_msec(wait_ms)  # a worker thread, so waiting blocks nothing on screen
		waited += wait_ms
		reply = post(path, body, timeout_ms)
	return {"transport": STILL_BUSY} if reply.get("status") == "busy" else reply


## Closes the connection.
func close() -> void:
	_client.close()


func _connect(deadline: int) -> String:
	if _client.get_status() == HTTPClient.STATUS_CONNECTED:
		return ""
	_client.close()
	var err := _client.connect_to_host(_host, _port, TLSOptions.client() if _tls else null)
	if err != OK:
		return "could not connect to %s:%d: %s" % [_host, _port, error_string(err)]
	while _client.get_status() in [HTTPClient.STATUS_RESOLVING, HTTPClient.STATUS_CONNECTING]:
		_client.poll()
		if Time.get_ticks_msec() > deadline:
			_client.close()
			return "no server at %s:%d" % [_host, _port]
		OS.delay_usec(_wait_usec)
	if _client.get_status() != HTTPClient.STATUS_CONNECTED:
		return "no server at %s:%d" % [_host, _port]
	return ""


func _where(path: String) -> String:
	return "%s://%s:%d%s%s" % ["https" if _tls else "http", _host, _port, _prefix, path.get_slice("?", 0)]
