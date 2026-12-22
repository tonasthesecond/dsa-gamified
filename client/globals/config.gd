extends Node
## Server settings, from data/server_config.tres; on web, the service is on the page's own origin;
## `-- --server <url>` overrides the URL (e.g. to test against another checkout's server).

var settings: ServerConfig = _load()


func _load() -> ServerConfig:
	var loaded: ServerConfig = load("res://data/server_config.tres")
	var args := OS.get_cmdline_user_args()
	var at := args.find("--server")
	if at >= 0 and at + 1 < args.size():
		var given: ServerConfig = loaded.duplicate()
		given.server_url = args[at + 1]
		return given
	if not OS.has_feature("web"):
		return loaded
	var web: ServerConfig = loaded.duplicate()
	web.server_url = str(JavaScriptBridge.eval("location.origin")) + loaded.web_path
	return web
