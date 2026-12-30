class_name JsonUtil
extends RefCounted
## Typed reads from parsed JSON (numbers come back as float, anything may be missing).


## JSON text with a 64-bit number kept whole: JSON.parse_string makes every number a float, and the last digits of the
## random state were lost, so a match loaded from its record drew other cards than the one played.
static func parse_record(text: String) -> Dictionary:
	return as_dict(JSON.parse_string(_whole(text)))


static func _whole(text: String) -> String:
	return RegEx.create_from_string("\"rng_state\":\\s*(-?\\d+)").sub(text, "\"rng_state\":\"$1\"", true)


## What a JSON file holds, null when there is none or it cannot be read. The log then names the file: the engine's own
## "Parse JSON failed" does not (2026-12-30: it stood in every log of one player and nobody could tell what it was about).
static func read_file(path: String, record: bool = false) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	# A write the computer went down in leaves a file of zeros; asked first, as text they are an error each.
	if bytes.is_empty() or bytes[0] == 0:
		push_warning("%s cannot be read: %s" % [path, "it is empty" if bytes.is_empty() else "%d bytes that start with a zero" % bytes.size()])
		return null
	var text: String = bytes.get_string_from_utf8().trim_prefix("\ufeff")
	var json := JSON.new()
	if json.parse(_whole(text) if record else text) != OK:
		push_warning("%s cannot be read: line %d of %d bytes, %s" % [path, json.get_error_line(), bytes.size(), json.get_error_message()])
		return null
	return json.data


## Writes a file so that it is the old one or the new one, never half of it: beside it first, then in its place.
static func write_file(path: String, text: String) -> bool:
	var beside: String = path + ".tmp"
	var f: FileAccess = FileAccess.open(beside, FileAccess.WRITE)
	if f == null:
		return false
	var whole: bool = f.store_string(text)
	f.close()
	if not whole:
		return false
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(beside), ProjectSettings.globalize_path(path)) == OK


static func as_int(v: Variant, fallback: int = 0) -> int:
	if v is int:
		var i: int = v
		return i
	if v is float:
		var f: float = v
		return roundi(f)
	if v is String:
		var s: String = v
		return s.to_int() if s.is_valid_int() else fallback
	return fallback


static func as_float(v: Variant, fallback: float = 0.0) -> float:
	if v is float:
		var f: float = v
		return f
	if v is int:
		var i: int = v
		return float(i)
	if v is String:
		var s: String = v
		return s.to_float() if s.is_valid_float() else fallback
	return fallback


## What `d` holds for a seat or team: its key is a number in the engine's own dictionaries and a word once it came
## through JSON. Asking a typed dictionary for the other kind is an error in the log, so the keys are gone through.
static func by_slot(d: Dictionary, slot: int, fallback: Variant = null) -> Variant:
	for k: Variant in d:
		if str(k) == str(slot):
			return d[k]
	return fallback


## A hex written as [q, r].
static func as_hex(v: Variant, fallback: Vector2i = Vector2i.ZERO) -> Vector2i:
	var a: Array = as_array(v)
	if a.size() != 2:
		return fallback
	return Vector2i(as_int(a[0]), as_int(a[1]))


static func as_strings(v: Variant) -> PackedStringArray:
	if v is PackedStringArray:
		var packed: PackedStringArray = v
		return packed.duplicate()
	var out := PackedStringArray()
	for s: Variant in as_array(v):
		out.append(str(s))
	return out


static func as_bool(v: Variant, fallback: bool = false) -> bool:
	if v is bool:
		var b: bool = v
		return b
	if v is int or v is float:
		return as_int(v) != 0
	return fallback


static func as_dict(v: Variant) -> Dictionary:
	if v is Dictionary:
		var d: Dictionary = v
		return d
	return {}


## Arrays, and packed arrays (they come from code, not from JSON) as a plain Array.
static func as_array(v: Variant) -> Array:
	if v is Array:
		var a: Array = v
		return a
	var out: Array = []
	if v is PackedInt32Array or v is PackedInt64Array or v is PackedStringArray or v is PackedFloat32Array \
			or v is PackedFloat64Array or v is PackedVector2Array:
		for x: Variant in v:
			out.append(x)
	return out
