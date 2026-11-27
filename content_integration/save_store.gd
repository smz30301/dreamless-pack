extends RefCounted

const Codec = preload("res://run/run_save_value_codec.gd")
const Fields = preload("res://run/run_save_fields.gd")
const DIRECTORY := "user://content_integration_v1"
const MAX_BYTES := 67_108_864

var directory: String
var generation: int = 0
var error: String = ""


func _init(path: String = DIRECTORY) -> void:
	var normalized := path.replace("\\", "/").simplify_path()
	if normalized == DIRECTORY or normalized.begins_with(DIRECTORY + "/"):
		directory = ProjectSettings.globalize_path(normalized)
	else:
		error = "整合存档必须位于独立目录。"


func read_latest() -> Dictionary:
	if directory.is_empty(): return {}
	var files := _files()
	generation = int(files[0].get_basename()) if not files.is_empty() else 0
	error = ""
	if generation == 0: return {}
	var record := _read(directory.path_join(files[0]))
	if record.get("generation") != generation:
		error = "整合存档校验失败，原文件保留。"
		return {}
	return record.profile


func commit(profile: Dictionary) -> bool:
	if directory.is_empty(): return false
	if error == "整合存档校验失败，原文件保留。": return false
	var files := _files()
	var disk_generation := int(files[0].get_basename()) if not files.is_empty() else 0
	if disk_generation != generation:
		error = "此测试档已由另一个窗口更新，请重新打开。"
		return false
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		error = "无法创建独立存档目录。"
		return false
	var record := {"generation": generation + 1, "profile": profile}
	var codec := Codec.new()
	var payload := JSON.stringify(codec.encode(record))
	if not codec.error_message.is_empty():
		error = codec.error_message
		return false
	var text := JSON.stringify({"version": 1, "payload": payload, "sha256": payload.sha256_text()})
	var bytes := text.to_utf8_buffer()
	if bytes.size() > MAX_BYTES:
		error = "测试存档超出容量。"
		return false
	var target := directory.path_join("%020d.json" % (generation + 1))
	var temporary := target + ".tmp-" + Crypto.new().generate_random_bytes(8).hex_encode()
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		error = "无法写入临时测试档。"
		return false
	file.store_buffer(bytes)
	file.flush()
	var written := file.get_error()
	file.close()
	if written != OK or FileAccess.get_sha256(temporary) != text.sha256_text():
		error = "临时测试档回读不一致。"
		return false
	if FileAccess.file_exists(target) or DirAccess.rename_absolute(temporary, target) != OK:
		error = "测试档未提交，上一代保留。"
		return false
	generation += 1
	error = ""
	for index: int in range(2, files.size()): DirAccess.remove_absolute(directory.path_join(files[index]))
	return true


func _files() -> PackedStringArray:
	var files := PackedStringArray()
	if not DirAccess.dir_exists_absolute(directory): return files
	for file: String in DirAccess.get_files_at(directory):
		var id := file.get_basename()
		if file.get_extension() == "json" and id.length() == 20 and id.is_valid_int() and id.to_int() > 0 and id == "%020d" % id.to_int():
			files.append(file)
	files.sort()
	files.reverse()
	return files


func _read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 1 or file.get_length() > MAX_BYTES: return {}
	var reader := JSON.new()
	var parsed := reader.parse(file.get_as_text())
	file.close()
	if parsed != OK: return {}
	var envelope: Variant = reader.data
	if not envelope is Dictionary or envelope.get("version") != 1 or not envelope.get("payload") is String or not envelope.get("sha256") is String:
		return {}
	if envelope.payload.sha256_text() != envelope.sha256: return {}
	if reader.parse(envelope.payload) != OK: return {}
	var codec := Codec.new()
	var result: Variant = codec.decode(reader.data)
	if not codec.error_message.is_empty() or not Fields.shape(result, {"generation": TYPE_INT, "profile": TYPE_DICTIONARY}, "测试档").is_empty():
		return {}
	return result
