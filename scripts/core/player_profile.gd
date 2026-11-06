## The player's cosmetic profile (foundation design data model): name, preset, clothing colors.
## Cosmetic only, no gameplay effect. Preset content (ids, palette) belongs to ContentDB (T5).
## Colors are "#rrggbb" hex strings so the save shape stays plain data.
## Reference it as `const PlayerProfile := preload("res://scripts/core/player_profile.gd")`,
## not by a class_name (DECISIONS D-017).
extends RefCounted

## Placeholder clothing color used until a preset or the opening lane sets one.
const DEFAULT_COLOR: String = "#808080"

var name: String = ""
var preset_id: String = ""
var top_color: String = DEFAULT_COLOR
var bottom_color: String = DEFAULT_COLOR


## Save shape: {name, preset_id, top_color, bottom_color}, all strings.
func to_dict() -> Dictionary:
	return {
		"name": name,
		"preset_id": preset_id,
		"top_color": top_color,
		"bottom_color": bottom_color,
	}


## Restores from a to_dict() dictionary. Starts from defaults, so missing keys keep them.
## Wrong-typed values and invalid color hex log a warning and keep the default.
func from_dict(data: Dictionary) -> void:
	name = _read_string(data, "name", "")
	preset_id = _read_string(data, "preset_id", "")
	top_color = _read_color(data, "top_color")
	bottom_color = _read_color(data, "bottom_color")


func _read_string(data: Dictionary, key: String, default: String) -> String:
	var value: Variant = data.get(key, default)
	if value is String:
		return value
	push_warning("PlayerProfile.from_dict: \"%s\" is not a string, using \"%s\"" % [key, default])
	return default


func _read_color(data: Dictionary, key: String) -> String:
	var value: String = _read_string(data, key, DEFAULT_COLOR)
	if Color.html_is_valid(value):
		return value
	push_warning("PlayerProfile.from_dict: \"%s\" = \"%s\" is not a color hex, using %s" % [key, value, DEFAULT_COLOR])
	return DEFAULT_COLOR
