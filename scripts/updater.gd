class_name AppUpdater
extends Node

# Checks GitHub Releases on Android startup. If a newer tag exists,
# downloads the APK automatically and opens the Android installer prompt.
# (Android OS does not allow apps to silently install APKs with zero user tap.)

const APP_VERSION := "v0.1.8"
const API_URL := "https://api.github.com/repos/PhotoPaul/castle-siege-game/releases/latest"
const APK_SAVE_PATH := "user://update.apk"

var _http: HTTPRequest
var _downloading := false

func _ready() -> void:
	if OS.get_name() != "Android":
		return
	_http = HTTPRequest.new()
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)
	_http.request(API_URL, ["User-Agent: CastleSiege-Godot"])

func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		return
	if not _downloading:
		var data = JSON.parse_string(body.get_string_from_utf8())
		if typeof(data) != TYPE_DICTIONARY:
			return
		var tag: String = str(data.get("tag_name", ""))
		if tag == "" or tag == APP_VERSION:
			return
		if not _is_newer_version(tag, APP_VERSION):
			return
		var assets: Array = data.get("assets", [])
		for a in assets:
			var aname: String = str(a.get("name", ""))
			if aname.ends_with(".apk"):
				var url: String = str(a.get("browser_download_url", ""))
				if url != "":
					_downloading = true
					_http.download_file = APK_SAVE_PATH
					_http.request(url, ["User-Agent: CastleSiege-Godot"])
					return
	else:
		_downloading = false
		_http.download_file = ""
		OS.shell_open(ProjectSettings.globalize_path(APK_SAVE_PATH))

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
