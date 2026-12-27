extends RefCounted
# Only the two official Windows packages, never enumerate or load other autoloads.
const IDS := ["FixedSetter", "VolleyPractice"]
const LIMIT := 512 * 1024
const BACKUP := "user://VolleyMods/override.cfg.bak"
const CHANGED := "配置已变化，请重新打开 Mod 设置。"
const NO_WRITE := "无法写入游戏配置。请检查文件权限后重试。"
var base := OS.get_executable_path().get_base_dir()
var cfg := base.path_join("override.cfg")
var original := PackedByteArray()
var rows := {}
var warning := ""

func _link(path: String) -> bool:
	var dir := DirAccess.open(path.get_base_dir())
	return not dir or dir.is_link(path.get_file())

func _package(id: String) -> String:
	var folder := base.path_join(id)
	var path := folder.path_join("installed.json")
	if not FileAccess.file_exists(path): return ""
	if _link(folder) or _link(path): return "?"
	var f := FileAccess.open(path, FileAccess.READ)
	if not f or f.get_length() > 16384: return "?"
	var info = JSON.parse_string(f.get_as_text())
	if not info is Dictionary or info.get("id") != "JV" + id: return "?"
	var hashes = info.get("hashes")
	var version = info.get("version")
	if not hashes is Dictionary or not hashes.has("bootstrap.gd") or not version is String: return "?"
	if version.length() > 18 or version.count(".") != 2: return "?"
	for part in version.split("."):
		if not part.is_valid_int(): return "?"
	for script in hashes:
		if not script is String or not script.is_valid_filename() or not script.ends_with(".gd"): return "?"
		var file := folder.path_join(script)
		if not hashes[script] is String or not FileAccess.file_exists(file) or _link(file): return "?"
		if FileAccess.get_sha256(file).to_upper() != hashes[script].to_upper(): return "?"
	return version

func _entry(id: String) -> String:
	return 'JV%s="*%s"' % [id, base.path_join(id).path_join("bootstrap.gd")]

# Pausing replaces the first J by a Godot comment marker. This preserves all
# offsets, even across mixed CRLF/LF, a BOM, non-ASCII paths and later mods.
# A stock package update may have registered a fresh active line since then.
func _parse(raw: PackedByteArray) -> bool:
	var start := 3 if raw.slice(0,3) == PackedByteArray([239,187,191]) else 0
	var body := raw.slice(start)
	var text := body.get_string_from_utf8()
	if body != text.to_utf8_buffer(): return false
	var autoload := false
	var seen := false
	var self_count := 0
	var offset := start
	for line in text.split("\n"):
		var s := line.strip_edges()
		if s.begins_with("["):
			autoload = s.get_slice(";",0).strip_edges() == "[autoload]"
			if autoload and seen: return false
			if autoload: seen = true
		elif autoload and "=" in s:
			var key := s.get_slice("=",0).strip_edges().trim_prefix('"').trim_suffix('"')
			if key == "JVVolleyMods":
				if s.nocasecmp_to(_entry("VolleyMods")) != 0: return false
				self_count += 1
			for id in IDS:
				var row: Dictionary = rows[id]
				var expected := _entry(id)
				var on: bool = key == "JV" + id
				var parked := s.nocasecmp_to(";" + expected.substr(1)) == 0
				if not on and not parked: continue
				if on and (row.enabled or s.nocasecmp_to(expected) != 0 or not s.begins_with("JV"+id+"=")):
					row.conflict = true
				if on or not row.enabled:
					row.enabled = on
					row.pos = offset + line.left(line.find(s)).to_utf8_buffer().size()
		offset += line.to_utf8_buffer().size() + 1
	return seen and self_count == 1

func scan(root: Node) -> void:
	rows.clear()
	warning = ""
	original = PackedByteArray()
	for id in IDS:
		var node := root.get_node_or_null("JV" + id)
		var version := _package(id)
		var valid := version not in ["", "?"]
		var present := node != null and node.get_script() != null
		var loaded := false
		if present and node.get_script().resource_path.nocasecmp_to(base.path_join(id+"/bootstrap.gd")) == 0:
			loaded = is_instance_valid(node.get("selector" if id == "FixedSetter" else "panel"))
			if str(node.get("VERSION")) != version: valid = false
		rows[id] = {"version":version, "valid":valid, "loaded":loaded, "present":present,
			"pos":-1, "enabled":false, "conflict":false, "editable":false}
	if not _link(cfg):
		var f := FileAccess.open(cfg,FileAccess.READ)
		if f and f.get_length() <= LIMIT: original = f.get_buffer(f.get_length())
	if original.is_empty() or not _parse(original):
		warning = "无法核对配置，已暂停修改。"
	for row in rows.values():
		row.editable = warning.is_empty() and row.valid and not row.conflict and row.pos >= 0

func pending() -> bool:
	for row in rows.values():
		if row.editable and row.enabled != row.present: return true
	return false

func _read(f: FileAccess) -> PackedByteArray:
	if not f or f.get_length() != original.size(): return PackedByteArray()
	f.seek(0)
	return f.get_buffer(original.size())

func _backup() -> bool:
	if DirAccess.make_dir_recursive_absolute(BACKUP.get_base_dir()) != OK: return false
	if _link(BACKUP.get_base_dir()) or _link(BACKUP): return false
	var copy := FileAccess.open(BACKUP, FileAccess.WRITE)
	if not copy: return false
	copy.store_buffer(original)
	copy.close()
	return FileAccess.get_file_as_bytes(BACKUP) == original

func _write(f: FileAccess, pos: int, value: int) -> void:
	f.seek(pos)
	if f.get_position() == pos: f.store_8(value)

func save(choices: Dictionary) -> String:
	if not warning.is_empty() or original.is_empty() or _link(cfg): return CHANGED
	var after := original.duplicate()
	var changed := []
	for id in IDS:
		var row: Dictionary = rows[id]
		if choices[id] == row.enabled: continue
		if not row.editable or _package(id) != row.version: return CHANGED
		var pos: int = row.pos
		if original[pos] != (74 if row.enabled else 59): return CHANGED
		after[pos] = 74 if choices[id] else 59
		changed.append(pos)
	if changed.is_empty(): return ""
	# Never open the live config in a truncating mode. Keep the same handle
	# through comparison, two single-byte writes at most, and verification.
	var f := FileAccess.open(cfg, FileAccess.READ_WRITE)
	if not f: return NO_WRITE
	if _read(f) != original: return CHANGED
	if not _backup(): return "未能备份配置，本次没有修改。"
	if _read(f) != original: return CHANGED
	for pos in changed: _write(f, pos, after[pos])
	f.flush()
	if _read(f) != after:
		for pos in changed:
			f.seek(pos)
			if f.get_8() == after[pos]: _write(f, pos, original[pos])
		f.flush()
		if _read(f) != original: return "写入异常，退出游戏后请检查配置备份。"
		return NO_WRITE
	return ""
