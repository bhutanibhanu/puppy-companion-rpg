"""Turn docs/workflow/export_play_probe.gd (a SceneTree script) into a Node harness for a SCRATCH play-test build (exports-e1, E-8 layer 3).

Why: an exported binary ignores `-s`, so scripted input cannot be injected into it. Instead a scratch COPY of the project gets a main scene that
runs the same route, and that copy is exported with the real macOS template. Only the scratch copy changes; nothing in the repo does.

usage: python3 -I docs/workflow/export_play_build.py <scratch project dir>
Writes <dir>/play_main.gd and <dir>/play_main.tscn and points run/main_scene at it (in the SCRATCH copy only).
"""
import re
import sys
from pathlib import Path

proj = Path(sys.argv[1])
src = (proj / "docs/workflow/export_play_probe.gd").read_text()

src = src.replace("extends SceneTree", "extends Node", 1)
src = src.replace("func _initialize() -> void:", "func _ready() -> void:", 1)
src = src.replace("root.add_child(_main)", "get_tree().root.add_child(_main)")
src = src.replace('root.get_node_or_null("UI")', 'get_tree().root.get_node_or_null("UI")')
src = re.sub(r"(?<![\w.])create_timer\(", "get_tree().create_timer(", src)
src = re.sub(r"(?<![\w.])quit\(", "get_tree().quit(", src)

(proj / "play_main.gd").write_text(src)
(proj / "play_main.tscn").write_text(
    '[gd_scene load_steps=2 format=3]\n\n'
    '[ext_resource type="Script" path="res://play_main.gd" id="1"]\n\n'
    '[node name="PlayMain" type="Node"]\nscript = ExtResource("1")\n'
)

settings = proj / "project.godot"
text = settings.read_text()
text, n = re.subn(r'run/main_scene="[^"]*"', 'run/main_scene="res://play_main.tscn"', text)
assert n == 1, "run/main_scene not found"
settings.write_text(text)
print("play build prepared in", proj)
