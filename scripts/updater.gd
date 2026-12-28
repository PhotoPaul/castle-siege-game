class_name AppUpdater
extends Node

# Checks GitHub Releases on Android startup. If a newer tag exists,
# shows a status banner and opens the direct APK download URL so Android's
# system downloader fetches it and offers the Install/Update prompt reliably.

signal status_message(title: String, body: String)

const APP_VERSION := "v0.1.16"
const API_URL := "https://api.github.com/repos/PhotoPaul/castle-siege-game/releases/latest"

var _http: HTTPRequest

func _ready() -> void:
	if OS.get_name() != "Android":
		return
	_http = HTTPRequest.new()
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)
	_http.request(API_URL, ["User-Agent: CastleSiege-Godot"])

func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		emit_signal("status_message", "Update Check", "Could not reach GitHub (%d)." % response_code)
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if typeof(data) != TYPE_DICTIONARY:
		return
	var tag: String = str(data.get("tag_name", ""))
	if tag == "" or not _is_newer_version(tag, APP_VERSION):
		return
	var assets: Array = data.get("assets", [])
	for a in assets:
		var aname: String = str(a.get("name", ""))
		if aname.ends_with(".apk"):
			var url: String = str(a.get("browser_download_url", ""))
			if url != "":
				emit_signal("status_message", "Update Available", "Downloading %s..." % tag)
				OS.shell_open(url)
				return

func _is_newer_version(remote: String, local: String) -> bool:
	var r := remote.trim_prefix("v").split(".")
	var l := local.trim_prefix("v").split(".")
	var n: int = max(r.size(), l.size())
	for i in range(n):
		var rv: int = int(r[i]) if i < r.size() else 0
		var lv: int = int(l[i]) if i < l.size() else 0
		if rv > lv:
			return true
		if rv < lv:
			return false
	return false
