## The six emote balloons are a hand-drawn 12x12 set (art-completion T7, OQ-D24; they were 16x16, about 1.3 times the dog's
## width). Ids, file names and the `EmoteIcon` interface stay (test_dog_visual.gd); this pins what the set looks like:
## the size, the tail pointing down at the middle of the bottom row, a dark outline, a glyph of its own colour, and the
## place above the dog's head.
extends "res://tests/test_case.gd"

const EmoteIcon := preload("res://assets/actors/emote_icon.gd")

const NAMES: Array[String] = ["question", "exclamation", "dots3", "heart", "sleep", "music"]
const SIZE: int = 12


func _image(name: String) -> Image:
	var path: String = "res://assets/emotes/emote_%s.png" % name
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty():
		failures.append("not readable: " + path)
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


func _opaque(img: Image, x: int, y: int) -> bool:
	return img.get_pixel(x, y).a > 0.5


func test_every_balloon_is_12_by_12_with_a_rounded_body_and_a_tail_pointing_down() -> void:
	for name in NAMES:
		var img: Image = _image(name)
		if img == null:
			continue
		assert_eq(img.get_size(), Vector2i(SIZE, SIZE), name)
		for corner in [Vector2i(0, 0), Vector2i(SIZE - 1, 0), Vector2i(0, SIZE - 1), Vector2i(SIZE - 1, SIZE - 1)]:
			assert_false(_opaque(img, corner.x, corner.y), "%s: the corner %s is empty" % [name, corner])
		assert_true(_opaque(img, 5, SIZE - 1) and _opaque(img, 6, SIZE - 1), name + ": the tail tip is at the middle of the bottom row")
		for x in [0, 1, 2, 3, 4, 7, 8, 9, 10, 11]:
			assert_false(_opaque(img, x, SIZE - 1), "%s: nothing beside the tail tip at x=%d" % [name, x])
		for y in range(2, 8):
			assert_true(_opaque(img, 0, y) and _opaque(img, SIZE - 1, y), "%s: the body is the full width on row %d" % [name, y])


func test_each_balloon_has_a_dark_outline_a_white_body_and_a_glyph_in_its_own_colour() -> void:
	var seen: Dictionary = {}
	for name in NAMES:
		var img: Image = _image(name)
		if img == null:
			continue
		var outline: Color = img.get_pixel(5, 0)
		assert_true(outline.get_luminance() < 0.3, name + ": a dark outline on the top row")
		assert_true(img.get_pixel(1, 4).is_equal_approx(Color.WHITE), name + ": a white body")
		var glyph: int = 0
		for y in range(1, 9):
			for x in range(2, 10):
				var c: Color = img.get_pixel(x, y)
				if c.a > 0.5 and not c.is_equal_approx(Color.WHITE) and not c.is_equal_approx(Color(230.0 / 255.0, 230.0 / 255.0, 230.0 / 255.0)):
					glyph += 1
		assert_true(glyph >= 6, "%s: a glyph of at least 6 pixels inside the body (%d)" % [name, glyph])
		for other: String in seen:
			assert_true(img.get_data() != (seen[other] as PackedByteArray), "%s differs from %s" % [name, other])
		seen[name] = img.get_data()


func test_the_balloon_is_centred_above_the_dogs_head_with_its_tail_where_the_old_tail_was() -> void:
	assert_eq(EmoteIcon.BALLOON_POS.x, -SIZE / 2.0, "centred on the actor")
	assert_eq(EmoteIcon.BALLOON_POS.y + SIZE, -6.0, "the tail tip is 6 px above the actor origin, as before")
