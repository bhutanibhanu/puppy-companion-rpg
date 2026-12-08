## T21: the creation previews are the ACTUAL player and puppy sprites (art's PlayerVisual with the chosen clothing
## tints, art's fur sheets), for every preset and every breed and fur. The swatch is only the no-art fallback.
## These tests need the import step (D-060): without it they fail with one message that says so.
extends "res://tests/test_case.gd"

const Preview := preload("res://scripts/menus/preview.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")
const Visual := preload("res://assets/actors/visual.gd")


func _preview() -> Preview:
	var holder := Control.new()
	var preview := Preview.new()
	holder.add_child(preview)
	(Engine.get_main_loop() as SceneTree).root.add_child(holder)
	return preview


func _free(preview: Preview) -> void:
	preview.get_parent().queue_free()
	await (Engine.get_main_loop() as SceneTree).process_frame


func test_every_preset_draws_its_own_sprites_with_the_chosen_clothing_tints() -> void:
	var db: ContentDB = ContentDB.load_default()
	var preview: Preview = _preview()
	var palette: Array[Dictionary] = db.get_clothing_palette()
	for preset: Dictionary in db.list_presets():
		var top: String = palette[4]["color"]
		var bottom: String = palette[6]["color"]
		preview.show_character(preset["id"], top, bottom, preset["skin_color"])
		var shown: Dictionary = preview.get_shown()
		assert_eq(shown["source"], "sprite", "%s: the real sprite (art imported)" % preset["id"])
		var visual: Node2D = preview.get_visual()
		assert_true(visual != null, "%s: an art visual is on screen" % preset["id"])
		var ids: Array = visual.call("get_layer_ids")
		assert_true(ids.size() >= 4, "%s: layered sheets %s" % [preset["id"], ids])
		var top_sprite: Sprite2D = visual.call("get_layer", "top")
		var bottom_sprite: Sprite2D = visual.call("get_layer", "bottom")
		assert_eq(top_sprite.modulate, Color.from_string(top, Color.WHITE), "%s: the top tint is the chosen color" % preset["id"])
		assert_eq(bottom_sprite.modulate, Color.from_string(bottom, Color.WHITE), "%s: the bottom tint" % preset["id"])
		assert_true(top_sprite.texture != null and top_sprite.texture.get_height() >= 32, "%s: a real 16x32-frame sheet" % preset["id"])
	await _free(preview)


func test_a_new_clothing_color_changes_the_tint_without_rebuilding_the_picture() -> void:
	var db: ContentDB = ContentDB.load_default()
	var preview: Preview = _preview()
	var preset: Dictionary = db.list_presets()[0]
	preview.show_character(preset["id"], "#c0504d", "#3a3a48", preset["skin_color"])
	preview.show_character(preset["id"], "#4f8a4b", "#3a3a48", preset["skin_color"])
	var visual: Node2D = preview.get_visual()
	assert_eq((visual.call("get_layer", "top") as Sprite2D).modulate, Color.from_string("#4f8a4b", Color.WHITE))
	assert_eq(preview.get_shown()["top"], "#4f8a4b")
	await _free(preview)


func test_every_breed_and_fur_draws_its_sheet() -> void:
	var db: ContentDB = ContentDB.load_default()
	var preview: Preview = _preview()
	var seen: int = 0
	for breed: Dictionary in db.list_breeds():
		for fur: Dictionary in breed["furs"]:
			preview.show_puppy(fur["id"], fur["color"])
			assert_eq(preview.get_shown()["source"], "sprite", "%s: the real sprite" % fur["id"])
			var visual: Node2D = preview.get_visual()
			assert_true(visual != null, "%s: an art visual" % fur["id"])
			var sprite: Sprite2D = visual.call("get_layer", "dog")
			assert_true(sprite != null and sprite.texture != null, "%s: a texture" % fur["id"])
			assert_eq(visual.get("frame_size"), Vector2i(16, 16), "the dog's 16x16 frame")
			seen += 1
	assert_eq(seen, 6, "three breeds, two furs each")
	await _free(preview)


func test_the_swatch_fallback_works_when_the_art_is_not_available() -> void:
	var db: ContentDB = ContentDB.load_default()
	var preview: Preview = _preview()
	preview.art_available = false
	var preset: Dictionary = db.list_presets()[0]
	preview.show_character(preset["id"], "#c0504d", "#3a3a48", preset["skin_color"])
	assert_eq(preview.get_shown()["source"], "swatch", "no art: the labelled swatch fallback")
	assert_true(preview.get_visual() == null)
	preview.show_puppy("retriever_golden", "#d9a441")
	assert_eq(preview.get_shown()["source"], "swatch")
	assert_eq(preview.get_shown()["fur"], "#d9a441")
	preview.art_available = true
	preview.show_puppy("retriever_golden", "#d9a441")
	assert_eq(preview.get_shown()["source"], "sprite", "and the real sprite is back with the art")
	await _free(preview)


func test_an_unknown_preset_still_draws_arts_own_fallback_sprite() -> void:
	var preview: Preview = _preview()
	preview.show_character("no_such_preset_xyz", "#c0504d", "#3a3a48", "#f1c9a5")
	# An unknown preset still draws the art lane's fallback preset, so it is a sprite, never a crash.
	assert_eq(preview.get_shown()["source"], "sprite", "unknown preset -> art's own fallback sprite")
	await _free(preview)


func test_nothing_in_the_preview_forces_linear_filtering() -> void:
	var db: ContentDB = ContentDB.load_default()
	var preview: Preview = _preview()
	preview.show_character(db.list_presets()[0]["id"], "#c0504d", "#3a3a48")
	var visual: Node2D = preview.get_visual()
	for id: String in visual.call("get_layer_ids"):
		assert_true((visual.call("get_layer", id) as Sprite2D).texture_filter != CanvasItem.TEXTURE_FILTER_LINEAR, "layer %s" % id)
	var code: String = FileAccess.get_file_as_string("res://scripts/menus/preview.gd")
	assert_false("TEXTURE_FILTER_LINEAR" in code, "no Linear filter in the preview script")
	await _free(preview)
