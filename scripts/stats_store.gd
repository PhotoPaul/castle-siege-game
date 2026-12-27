class_name StatsStore
extends RefCounted

const SAVE_PATH := "user://stats.json"

static func load_stats() -> Dictionary:
	var defaults := {
		"wins": 0,
		"losses": 0,
		"fastest_win": 0,
		"attacker_wins": 0,
		"defender_wins": 0,
	}
	if not FileAccess.file_exists(SAVE_PATH):
		return defaults
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return defaults
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return defaults
	for k in defaults:
		if parsed.has(k):
			defaults[k] = parsed[k]
	return defaults

static func record_result(won: bool, role: String, turns: int) -> Dictionary:
	var st := load_stats()
	if won:
		st.wins += 1
		if role == "attacker":
			st.attacker_wins += 1
		else:
			st.defender_wins += 1
		if st.fastest_win == 0 or turns < st.fastest_win:
			st.fastest_win = turns
	else:
		st.losses += 1
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(st, "\t"))
		f.close()
	return st
