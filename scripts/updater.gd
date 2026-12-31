class_name AppUpdater
extends Node

# Checks GitHub Releases on Android startup. If a newer tag exists,
# downloads the APK directly into app storage (user://update.apk) with live
# progress updates and launches Android's native Package Installer via ApkInstaller.

signal status_message(title: String, body: String)

const APP_VERSION := "v0.1.62"
const API_URL := "https://api.github.com/repos/PhotoPaul/castle-siege-game/releases/latest"
const APK_SAVE_PATH := "user://update.apk"

var _http: HTTPRequest
var _downloading := false
var _download_url := ""
var _latest_tag := ""
var _last_pct := -1

func _ready() -> void:
	if OS.get_name() != "Android":
		return
	_http = HTTPRequest.new()
	_http.download_chunk_size = 1048576
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)
	emit_signal("status_message", "Checking for app update...", "Current version: %s" % APP_VERSION)
	_http.request(API_URL, ["User-Agent: CastleSiege-Godot"])

func _process(_delta: float) -> void:
	if not _downloading or _http == null:
		return
	var total := _http.get_body_size()
	var got := _http.get_downloaded_bytes()
	if total > 0:
		var pct := int(clamp(float(got) * 100.0 / float(total), 0.0, 100.0))
		if pct != _last_pct and (pct % 5 == 0 or pct == 100):
			_last_pct = pct
			emit_signal("status_message", "Downloading %s" % _latest_tag, "%d%%" % pct)

func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		if _downloading and _download_url != "":
			_downloading = false
			emit_signal("status_message", "Update", "Opening browser download for %s..." % _latest_tag)
			OS.shell_open(_download_url)
		else:
			emit_signal("status_message", "Update Check", "Could not reach GitHub (%d)." % response_code)
		return

	if not _downloading:
		var data = JSON.parse_string(body.get_string_from_utf8())
		if typeof(data) != TYPE_DICTIONARY:
			return
		var tag: String = str(data.get("tag_name", ""))
		if tag == "" or not _is_newer_version(tag, APP_VERSION):
			emit_signal("status_message", "App Update", "Up to date (%s)." % APP_VERSION)
			return
		var assets: Array = data.get("assets", [])
		for a in assets:
			var aname: String = str(a.get("name", ""))
			if aname.ends_with(".apk"):
				var url: String = str(a.get("browser_download_url", ""))
				if url != "":
					_latest_tag = tag
					_download_url = url
					_downloading = true
					_last_pct = -1
					emit_signal("status_message", "Update Available", "Downloading %s..." % tag)
					_http.download_file = APK_SAVE_PATH
					_http.request(url, ["User-Agent: CastleSiege-Godot"])
					return
	else:
		_downloading = false
		_http.download_file = ""
		var abs_path := ProjectSettings.globalize_path(APK_SAVE_PATH)
		if Engine.has_singleton("ApkInstaller"):
			var err: String = str(Engine.get_singleton("ApkInstaller").call("installApk", abs_path))
			if err != "":
				emit_signal("status_message", "Install Error", err)
			else:
				emit_signal("status_message", "Update Ready", "Launching installer for %s..." % _latest_tag)
		else:
			emit_signal("status_message", "Update", "Opening browser download for %s..." % _latest_tag)
			OS.shell_open(_download_url)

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
