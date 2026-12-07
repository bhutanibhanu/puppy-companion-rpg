## Discovery animal sheets (world-m2 T6): the five used Frakassets critters are byte-identical to the
## verified art package, imported as 192x256 textures, carry the Idle_South row the sprite reads, and
## each file has a CREDITS.md row. The texture checks need the import step (docs/lanes/art.md).
extends "res://tests/test_case.gd"

const DIR: String = "res://assets/discoveries/"
const CREDITS: String = "res://CREDITS.md"
const SHEET_W: int = 192
const SHEET_H: int = 256
const IDLE_TAG: String = "Idle_South"
const IDLE_FRAMES: int = 8
const IDLE_Y: int = 64

## sha256 of each file, from the package's checksums.sha256 (compared before copying).
const HASHES: Dictionary = {
	"hedgehog-brown_16px_scroller_outline_lit.png": "81497c86be2c8deeb8a8fe12f6935d7395ea8b8c17cc82ada5293b7b9dfaaa0a",
	"hedgehog-brown_16px_scroller_shadow.png": "307c095bbeb11d44dbcc7e89534c72db7b392fdf4a82ca24b1568680d5d5922d",
	"hedgehog-brown_16px_scroller.json": "dc069232d7eb32d8ab99fce82fe0979a90c8cf9cfdfbebe03a7d9e7d0d3c1ec7",
	"cat-orange_16px_scroller_outline_lit.png": "7373de261bb45a82c5e7c39085727029e52149944fe353c4f3958a6f2e59fb5d",
	"cat-orange_16px_scroller_shadow.png": "06a9715a4ff1343aa472d09fd23426f0b28b7133c00745919f6de369a9ac0cf1",
	"cat-orange_16px_scroller.json": "0036f92f34a67edd4a1f02ae5a1a36bc59cbc7f143c4e192b4ccc5cd4b116162",
	"duckling-yellow_16px_scroller_outline_lit.png": "c94e0630ba6e6fc35a801ff9ff1bf5ae1fb6efe9247e8e56bf437097386787e8",
	"duckling-yellow_16px_scroller_shadow.png": "11975e482f2f8c3ab4784a3d210213f657f9f173f10e683a6fd690a70551c4c1",
	"duckling-yellow_16px_scroller.json": "5df267f38d3887f9a6bc35eaf98aee38a7e89e2038ef31193b6f8b6af540b0b4",
	"frog-green_16px_scroller_outline_lit.png": "6c4f93a5cad9b505afa9544ff26be83d7642d8045ec8fa8e7064d4964a7f7305",
	"frog-green_16px_scroller_shadow.png": "9095b20350c35c3f8a17db5e6be79ec9b6d82298939e21a16eab094ec3440c73",
	"frog-green_16px_scroller.json": "6ed859c139d8d621e108c405be8533c6803e8e95cdaa446cfe7c680c2a90ed36",
	"bunny-white_16px_scroller_outline_lit.png": "56a9f9986c3f4217af36d7a7f4e4128a24456254df4527905245ec188f617f67",
	"bunny-white_16px_scroller_shadow.png": "8db6245e5be1b9e7018034ffb1754eec06c3e010371225ec164404ec7e5ddf10",
	"bunny-white_16px_scroller.json": "65f0469d80c7a26c19f250ef43b2d84189b9f110a7368a67bb9a2e0922fc91aa",
}


func _files(suffix: String) -> Array[String]:
	var out: Array[String] = []
	for f in HASHES.keys():
		if String(f).ends_with(suffix):
			out.append(f)
	return out


func test_fifteen_files_pinned() -> void:
	assert_eq(HASHES.size(), 15)
	assert_eq(_files(".png").size(), 10)
	assert_eq(_files(".json").size(), 5)


func test_every_file_matches_its_package_hash() -> void:
	for f in HASHES.keys():
		var path: String = DIR + f
		assert_true(FileAccess.file_exists(path), "missing " + path)
		assert_eq(FileAccess.get_sha256(path), HASHES[f], path)


func test_every_png_loads_as_192x256_texture() -> void:
	for f in _files(".png"):
		var path: String = DIR + f
		var tex: Variant = load(path)
		assert_true(tex is Texture2D, "%s did not load as a Texture2D: run the import step (docs/lanes/art.md)" % path)
		if tex is Texture2D:
			assert_eq(tex.get_width(), SHEET_W, path)
			assert_eq(tex.get_height(), SHEET_H, path)


func test_every_json_has_the_idle_south_row() -> void:
	for f in _files(".json"):
		var path: String = DIR + f
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		assert_true(data is Dictionary, path + " parses to a dictionary")
		if not data is Dictionary or not data.get("frames") is Array:
			failures.append(path + ": no frames array")
			continue
		var idle: Array = []
		for fr in data["frames"]:
			if fr is Dictionary and fr.get("pixor", {}).get("tag", "") == IDLE_TAG:
				idle.append(fr)
		assert_eq(idle.size(), IDLE_FRAMES, path)
		if idle.size() != IDLE_FRAMES:
			continue
		for i in IDLE_FRAMES:
			var rect: Dictionary = idle[i]["frame"]
			assert_eq(int(rect["w"]), 16, "%s frame %d w" % [path, i])
			assert_eq(int(rect["h"]), 16, "%s frame %d h" % [path, i])
		assert_eq(int(idle[0]["frame"]["x"]), 0, path + " first x")
		assert_eq(int(idle[0]["frame"]["y"]), IDLE_Y, path + " first y")
		assert_eq(int(idle[IDLE_FRAMES - 1]["frame"]["x"]), 112, path + " last x")
		assert_eq(int(idle[IDLE_FRAMES - 1]["frame"]["y"]), IDLE_Y, path + " last y")


func test_credits_has_a_row_for_every_file() -> void:
	var text: String = FileAccess.get_file_as_string(CREDITS)
	assert_true(text != "", "CREDITS.md readable")
	var lines: PackedStringArray = text.split("\n")
	for f in HASHES.keys():
		var needle: String = "assets/discoveries/" + f
		var found := false
		for line in lines:
			if needle in line:
				found = true
				break
		assert_true(found, "no CREDITS.md line for " + needle)


func test_folder_holds_only_the_fifteen_files_and_their_imports() -> void:
	var found: Array[String] = []
	for f in DirAccess.get_files_at(DIR):
		if f.ends_with(".import"):
			continue
		found.append(f)
	found.sort()
	var expected: Array[String] = []
	for f in HASHES.keys():
		expected.append(f)
	expected.sort()
	assert_eq(found, expected)
