## Art-quality T2 (D-200, R9c condition 2): the creation preview keeps every picture inside its frame.
## The preview is laid out the way the creation screens lay it out (inside an HBoxContainer in the tree, layout
## resolved), and for every preset, every column of the sheet the preview animates and every layer, the ACTUAL
## non-transparent pixel extents (the opaque pixels of each sprite's region, through its global transform) must lie
## inside the panel's laid-out content rect (the PanelContainer's global rect less its stylebox margins). The same for
## every breed and fur, and for the no-art swatch fallback. The whole frame rect must fit too, and the character stands
## on the content area's bottom edge (the baseline). Needs the import step (D-060).
extends "res://tests/test_case.gd"

const Preview := preload("res://scripts/menus/preview.gd")
const ContentDB := preload("res://scripts/core/content_db.gd")

var _row: HBoxContainer = null


func _preview() -> Preview:
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 12)
	var preview := Preview.new()
	_row.add_child(preview)
	(Engine.get_main_loop() as SceneTree).root.add_child(_row)
	return preview


func _layout() -> void:
	for i: int in 3:
		await (Engine.get_main_loop() as SceneTree).process_frame


func _free() -> void:
	_row.queue_free()
	_row = null
	await (Engine.get_main_loop() as SceneTree).process_frame


## The panel's content rect in global coordinates, from the laid-out PanelContainer and its own stylebox.
func _content_rect(preview: Preview) -> Rect2:
	var panel: PanelContainer = null
	for child: Node in preview.get_children():
		if child is PanelContainer:
			panel = child
	assert_true(panel != null, "the preview has its frame")
	var box: StyleBox = panel.get_theme_stylebox("panel")
	var rect: Rect2 = panel.get_global_rect()
	return rect.grow_individual(-box.get_margin(SIDE_LEFT), -box.get_margin(SIDE_TOP),
		-box.get_margin(SIDE_RIGHT), -box.get_margin(SIDE_BOTTOM))


## The union of the opaque pixels of every layer, over every column of the row the preview shows, in global
## coordinates; and the union of the whole frame rects. {"opaque": Rect2, "frame": Rect2, "empty": bool}.
func _extents(visual: Node2D) -> Dictionary:
	var opaque := Rect2()
	var frame := Rect2()
	var have_opaque: bool = false
	var have_frame: bool = false
	for id: String in visual.call("get_layer_ids"):
		var sprite: Sprite2D = visual.call("get_layer", id)
		if sprite == null or sprite.texture == null:
			continue
		var image: Image = sprite.texture.get_image()
		var cell: Vector2 = sprite.region_rect.size
		var row_y: float = sprite.region_rect.position.y
		var columns: int = int(image.get_width() / cell.x)
		var xform: Transform2D = sprite.get_global_transform()
		for col: int in columns:
			var region := Rect2i(int(col * cell.x), int(row_y), int(cell.x), int(cell.y))
			var whole: Rect2 = xform * Rect2(Vector2.ZERO, cell)
			frame = whole if not have_frame else frame.merge(whole)
			have_frame = true
			var used: Rect2i = image.get_region(region).get_used_rect()
			if used.size.x <= 0 or used.size.y <= 0:
				continue
			var global_used: Rect2 = xform * Rect2(used)
			opaque = global_used if not have_opaque else opaque.merge(global_used)
			have_opaque = true
	return {"opaque": opaque, "frame": frame, "empty": not have_opaque}


func _assert_inside(inner: Rect2, outer: Rect2, what: String) -> void:
	assert_true(outer.encloses(inner), "%s: %s lies inside the content rect %s" % [what, inner, outer])


func test_every_preset_and_idle_frame_stays_inside_the_frame_content() -> void:
	var db: ContentDB = ContentDB.load_default()
	var preview: Preview = _preview()
	var palette: Array[Dictionary] = db.get_clothing_palette()
	await _layout()
	var content: Rect2 = _content_rect(preview)
	assert_eq(content.size, Preview.CONTENT, "the laid-out content area is the one the preview places pictures in")
	var checked: int = 0
	for preset: Dictionary in db.list_presets():
		preview.show_character(preset["id"], palette[4]["color"], palette[6]["color"], preset["skin_color"])
		await _layout()
		assert_eq(preview.get_shown()["source"], "sprite", "%s: the real sprite (art imported)" % preset["id"])
		var visual: Node2D = preview.get_visual()
		assert_eq((visual.call("get_layer_ids") as Array).size(), 5, "%s: all five layers" % preset["id"])
		var ext: Dictionary = _extents(visual)
		assert_true(not ext["empty"], "%s: opaque pixels found" % preset["id"])
		_assert_inside(ext["opaque"], content, "%s opaque pixels" % preset["id"])
		_assert_inside(ext["frame"], content, "%s whole frame" % preset["id"])
		assert_eq((ext["frame"] as Rect2).end.y, content.end.y, "%s: the frame stands on the content bottom (baseline)" % preset["id"])
		assert_eq((ext["frame"] as Rect2).get_center().x, content.get_center().x, "%s: centred across the content" % preset["id"])
		checked += 1
	assert_eq(checked, db.list_presets().size())
	await _free()


func test_every_breed_and_fur_stays_inside_the_frame_content() -> void:
	var db: ContentDB = ContentDB.load_default()
	var preview: Preview = _preview()
	await _layout()
	var content: Rect2 = _content_rect(preview)
	var seen: int = 0
	for breed: Dictionary in db.list_breeds():
		for fur: Dictionary in breed["furs"]:
			preview.show_puppy(fur["id"], fur["color"])
			await _layout()
			assert_eq(preview.get_shown()["source"], "sprite", "%s: the real sprite" % fur["id"])
			var ext: Dictionary = _extents(preview.get_visual())
			assert_true(not ext["empty"], "%s: opaque pixels found" % fur["id"])
			_assert_inside(ext["opaque"], content, "%s opaque pixels" % fur["id"])
			_assert_inside(ext["frame"], content, "%s whole frame" % fur["id"])
			assert_eq((ext["frame"] as Rect2).get_center().x, content.get_center().x, "%s: centred across the content" % fur["id"])
			seen += 1
	assert_eq(seen, 6, "three breeds, two furs each")
	await _free()


func test_the_swatch_fallback_stays_inside_the_frame_content() -> void:
	var db: ContentDB = ContentDB.load_default()
	var preview: Preview = _preview()
	preview.art_available = false
	await _layout()
	var content: Rect2 = _content_rect(preview)
	var preset: Dictionary = db.list_presets()[0]
	var fur: Dictionary = db.list_breeds()[0]["furs"][0]
	for kind: String in ["character", "puppy"]:
		if kind == "character":
			preview.show_character(preset["id"], "#c0504d", "#3a3a48", preset["skin_color"])
		else:
			preview.show_puppy(fur["id"], fur["color"])
		await _layout()
		assert_eq(preview.get_shown()["source"], "swatch", "%s: the fallback" % kind)
		var rects: int = 0
		for rect: ColorRect in preview.find_children("*", "ColorRect", true, false):
			if rect.is_queued_for_deletion():
				continue
			_assert_inside(rect.get_global_rect(), content, "%s swatch" % kind)
			rects += 1
		assert_eq(rects, 3, "%s: three swatch rects" % kind)
	await _free()
