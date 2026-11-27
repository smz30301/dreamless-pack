extends RefCounted
## Tagged JSON preserves signed 64-bit RNG state, dictionary keys and exact value types.

const MAX_DEPTH: int = 64
const MAX_ITEMS: int = 2000000
var error_message: String = ""
var _items: int = 0


func encode(value: Variant) -> Variant:
	error_message = ""
	_items = 0
	return _encode(value, 0)


func decode(value: Variant) -> Variant:
	error_message = ""
	_items = 0
	return _decode(value, 0)


func _limit(depth: int) -> bool:
	_items += 1
	if depth > MAX_DEPTH or _items > MAX_ITEMS:
		error_message = "存档嵌套深度或数据量超出限制。"
	return error_message.is_empty()


func _encode(value: Variant, depth: int) -> Variant:
	if not _limit(depth): return null
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_STRING: return value
		TYPE_INT: return {"i": str(value)}
		TYPE_FLOAT:
			if not is_finite(value): error_message = "存档不能包含非有限数值。"; return null
			var bytes := PackedByteArray()
			bytes.resize(8)
			bytes.encode_double(0, value)
			return {"f64": bytes.hex_encode()}
		TYPE_VECTOR2I: return {"v": [str(value.x), str(value.y)]}
		TYPE_ARRAY:
			var items: Array = []
			for item: Variant in value: items.append(_encode(item, depth + 1))
			return {"a": items}
		TYPE_DICTIONARY:
			var items: Array = []
			for key: Variant in value:
				if typeof(key) not in [TYPE_STRING, TYPE_INT, TYPE_VECTOR2I]:
					error_message = "存档字典键必须是字符串、整数或格坐标。"; return null
				items.append([_encode(key, depth + 1), _encode(value[key], depth + 1)])
			return {"d": items}
		_:
			error_message = "存档包含不允许的运行时类型：" + type_string(typeof(value))
			return null


func _decode(value: Variant, depth: int) -> Variant:
	if not _limit(depth): return null
	if value == null or value is bool or value is String: return value
	if not value is Dictionary or value.size() != 1:
		error_message = "存档值编码无效。"; return null
	if value.has("i"):
		if not _integer(value.i): error_message = "存档整数编码无效或溢出。"; return null
		return int(value.i)
	if value.has("f64"):
		if not value.f64 is String or value.f64.length() != 16 or not value.f64.is_valid_hex_number():
			error_message = "存档浮点位编码无效。"; return null
		var bytes: PackedByteArray = value.f64.hex_decode()
		var number: float = bytes.decode_double(0)
		if not is_finite(number): error_message = "存档浮点编码必须为有限数值。"; return null
		return number
	if value.has("f"):
		if typeof(value.f) not in [TYPE_FLOAT, TYPE_INT] or not is_finite(float(value.f)):
			error_message = "存档浮点编码无效。"; return null
		return float(value.f)
	if value.has("v"):
		if not value.v is Array or value.v.size() != 2 or not _integer(value.v[0]) or not _integer(value.v[1]):
			error_message = "存档格坐标无效。"; return null
		var x: int = int(value.v[0])
		var y: int = int(value.v[1])
		if x < -2147483648 or x > 2147483647 or y < -2147483648 or y > 2147483647:
			error_message = "存档格坐标溢出。"; return null
		return Vector2i(x, y)
	if value.has("a") and value.a is Array:
		var items: Array = []
		for item: Variant in value.a: items.append(_decode(item, depth + 1))
		return items
	if value.has("d") and value.d is Array:
		var items: Dictionary = {}
		for pair: Variant in value.d:
			if not pair is Array or pair.size() != 2: error_message = "存档字典项无效。"; return null
			var key: Variant = _decode(pair[0], depth + 1)
			if typeof(key) not in [TYPE_STRING, TYPE_INT, TYPE_VECTOR2I] or items.has(key):
				error_message = "存档字典键无效或重复。"; return null
			items[key] = _decode(pair[1], depth + 1)
		return items
	error_message = "存档含未知类型标签。"
	return null


func _integer(value: Variant) -> bool:
	return value is String and value.is_valid_int() and str(int(value)) == value


func validate(value: Variant) -> bool:
	error_message = ""
	_items = 0
	_validate(value, 0)
	return error_message.is_empty()


func _validate(value: Variant, depth: int) -> void:
	if not _limit(depth): return
	match typeof(value):
		TYPE_NIL, TYPE_BOOL, TYPE_STRING, TYPE_INT, TYPE_VECTOR2I:
			return
		TYPE_FLOAT:
			if not is_finite(value): error_message = "存档不能包含非有限数值。"
		TYPE_ARRAY:
			for item: Variant in value: _validate(item, depth + 1)
		TYPE_DICTIONARY:
			for key: Variant in value:
				if typeof(key) not in [TYPE_STRING, TYPE_INT, TYPE_VECTOR2I]:
					error_message = "存档字典键必须是字符串、整数或格坐标。"; return
				_validate(key, depth + 1)
				_validate(value[key], depth + 1)
		_:
			error_message = "存档包含不允许的运行时类型：" + type_string(typeof(value))
