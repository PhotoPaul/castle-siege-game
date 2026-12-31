class_name AssetSync
extends Node

# Smart asset pack sync for Android:
# Fetches manifest.json from GitHub Pages, compares sha256 against
# user://asset_cache/manifest.json, downloads ONLY new/changed .pck packs,
# and mounts them via ProjectSettings.load_resource_pack().

signal status_message(title: String, body: String)
signal pack_ready(pack_name: String)
signal sync_finished()

const MANIFEST_URL := "https://raw.githubusercontent.com/PhotoPaul/castle-siege-game/gh-pages/packs/manifest.json"
const CACHE_DIR := "user://asset_cache"
const LOCAL_MANIFEST := "user://asset_cache/manifest.json"

var _http: HTTPRequest
var _queue: Array = []
var _remote_manifest: Dictionary = {}
var _local_manifest: Dictionary = {}
var _current_pack: Dictionary = {}
var _total_to_download := 0
var _downloaded_count := 0
var _downloading := false
var _last_pct := -1

func _ready() -> void:
	if OS.get_name() != "Android":
		emit_signal("sync_finished")
		return
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	_load_local_manifest()
	_mount_cached_packs()

	_http = HTTPRequest.new()
	_http.download_chunk_size = 1048576
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)
	_http.request(MANIFEST_URL, ["User-Agent: CastleSiege-Godot"])

func _process(_delta: float) -> void:
	if not _downloading or _http == null:
		return
	var total := _http.get_body_size()
	var got := _http.get_downloaded_bytes()
	if total > 0:
		var pct := int(clamp(float(got) * 100.0 / float(total), 0.0, 100.0))
		if pct != _last_pct and (pct % 5 == 0 or pct == 100):
			_last_pct = pct
			emit_signal("status_message", "Downloading assets (%d/%d)" % [_downloaded_count + 1, _total_to_download], "%s — %d%%" % [str(_current_pack.get("name", "")), pct])

func _load_local_manifest() -> void:
	if not FileAccess.file_exists(LOCAL_MANIFEST):
		return
	var f := FileAccess.open(LOCAL_MANIFEST, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		_local_manifest = parsed

func _save_local_manifest() -> void:
	var f := FileAccess.open(LOCAL_MANIFEST, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(_local_manifest, "\t"))
	f.close()

func _mount_cached_packs() -> void:
	var packs: Dictionary = _local_manifest.get("packs", {})
	for name in packs:
		var p := "%s/%s" % [CACHE_DIR, name]
		if FileAccess.file_exists(p):
			ProjectSettings.load_resource_pack(p, true)

func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if not _downloading:
		if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
			emit_signal("status_message", "Asset check failed", "HTTP %d (result %d)" % [response_code, result])
			emit_signal("sync_finished")
			return
		var txt := body.get_string_from_utf8().trim_prefix("\ufeff")
		var parsed = JSON.parse_string(txt)
		if not (parsed is Dictionary):
			emit_signal("status_message", "Asset check failed", "Invalid manifest")
			emit_signal("sync_finished")
			return
		_remote_manifest = parsed
		_queue_missing_or_updated()
		_download_next()
		return

	_downloading = false
	var pname := str(_current_pack.get("name", ""))
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		var out_path := "%s/%s" % [CACHE_DIR, pname]
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		if f != null:
			f.store_buffer(body)
			f.close()
			if not _local_manifest.has("packs"):
				_local_manifest["packs"] = {}
			_local_manifest["packs"][pname] = _current_pack
			_save_local_manifest()
			ProjectSettings.load_resource_pack(out_path, true)
			_downloaded_count += 1
			emit_signal("pack_ready", pname)
			emit_signal("status_message", "Asset updated (%d/%d)" % [_downloaded_count, _total_to_download], pname)
	_download_next()

func _queue_missing_or_updated() -> void:
	_queue.clear()
	_downloaded_count = 0
	var remote_packs: Dictionary = _remote_manifest.get("packs", {})
	var local_packs: Dictionary = _local_manifest.get("packs", {})
	for pname in remote_packs:
		var r: Dictionary = remote_packs[pname]
		var l: Dictionary = local_packs.get(pname, {})
		var p := "%s/%s" % [CACHE_DIR, pname]
		if not FileAccess.file_exists(p) or str(r.get("sha256", "")) != str(l.get("sha256", "")):
			var item := r.duplicate()
			item["name"] = pname
			_queue.append(item)
	_total_to_download = _queue.size()
	if _total_to_download > 0:
		emit_signal("status_message", "New assets found!", "Downloading %d pack(s)..." % _total_to_download)

func _download_next() -> void:
	if _queue.is_empty():
		emit_signal("sync_finished")
		return
	_current_pack = _queue.pop_front()
	_downloading = true
	_last_pct = -1
	var url := str(_current_pack.get("url", ""))
	emit_signal("status_message", "Downloading asset", str(_current_pack.get("name", "")))
	_http.request(url, ["User-Agent: CastleSiege-Godot"])
