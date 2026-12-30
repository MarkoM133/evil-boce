extends GutTest


func test_numbers() -> void:
	assert_eq(JsonUtil.as_int(3.0), 3)
	assert_eq(JsonUtil.as_int("7"), 7)
	assert_eq(JsonUtil.as_int("x", 5), 5)
	assert_almost_eq(JsonUtil.as_float(2), 2.0, 0.0001)
	assert_almost_eq(JsonUtil.as_float("1.5"), 1.5, 0.0001)
	assert_almost_eq(JsonUtil.as_float(null, 9.0), 9.0, 0.0001)


func test_packed_arrays_count_as_arrays() -> void:
	# The match setup hands the bot slots over as a PackedInt32Array.
	assert_eq(JsonUtil.as_array(PackedInt32Array([1])), [1])
	assert_eq(JsonUtil.as_array(PackedStringArray(["a"])), ["a"])
	assert_eq(JsonUtil.as_array("x"), [])


func test_hex_and_strings() -> void:
	assert_eq(JsonUtil.as_hex([3.0, -2.0]), Vector2i(3, -2))
	assert_eq(JsonUtil.as_hex([1]), Vector2i.ZERO)
	assert_eq(JsonUtil.as_hex(null, Vector2i(9, 9)), Vector2i(9, 9))
	assert_eq(JsonUtil.as_strings(["a", 2, "c"]), PackedStringArray(["a", "2", "c"]))
	assert_eq(JsonUtil.as_strings(null).size(), 0)


func test_a_file_is_read_whole_or_not_at_all_and_never_stops_the_game() -> void:
	var path: String = "user://gut_json_util.json"
	assert_true(JsonUtil.read_file(path) == null, "no file")
	assert_true(JsonUtil.write_file(path, "{\"a\":1}"))
	assert_true(JsonUtil.write_file(path, "{\"a\":2,\"rng_state\":-8021570417613412345}"), "over the one that is there")
	assert_false(FileAccess.file_exists(path + ".tmp"))
	assert_eq(JsonUtil.as_int(JsonUtil.as_dict(JsonUtil.read_file(path))["a"]), 2)
	assert_eq(str(JsonUtil.as_dict(JsonUtil.read_file(path, true))["rng_state"]), "-8021570417613412345", "a record's number stays whole")
	# Notepad's mark at the start is no mistake; zeros, nothing and half a file are.
	assert_true(JsonUtil.write_file(path, "\ufeff{\"a\":3}"))
	assert_eq(JsonUtil.as_int(JsonUtil.as_dict(JsonUtil.read_file(path))["a"]), 3)
	for bad: PackedByteArray in [PackedByteArray([0, 0, 0, 0]), PackedByteArray(), "{\"a\":".to_utf8_buffer(), "<html>".to_utf8_buffer()]:
		var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
		f.store_buffer(bad)
		f.close()
		assert_true(JsonUtil.read_file(path) == null)
	assert_engine_error(4, "each one names the file")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
