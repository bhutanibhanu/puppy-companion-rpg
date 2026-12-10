## HomeDriver (home-actions T4, design 4.1): the real driver of a HomeSequence. RefCounted, deterministic, no RNG, no clock: time
## only enters through `step_running(step, dt)`.
##
## It moves the actors with REAL collision-respecting steps only: walking is `GridMover.try_step` along a `DogPath.shortest_path` computed
## against live occupancy (re-planned once on a refused step, then BLOCKED). It never calls `GridMover.place` to a different cell; a
## same-cell `place(cell, dir)` is a facing change only. Everything it shows is held by the puppy's hold lease (`token`): the action pose,
## the hop and bob, the leash preview. Props (bowl, hook, ball, bone) go through HomeProps. Nothing here is a SceneTreeTimer or an unbound
## tween, so a paused tree freezes it (the owner stops ticking).
##
## Ops (the data schema is HomeSequences'): pose, react, hop, bob, jiggle, bubble, preview, prop, face, walk, sprite. `wait` and `mark`
## belong to the runner. Every op answers HomeSequence.RUNNING / DONE / BLOCKED.
##
## Injected before use (all set by HomeActions): dog (DogController), player (PlayerController), world (WorldMap), props (HomeProps),
## ui, token (the dog's lease token).
## Reference it as `const HomeDriver := preload("res://scripts/menus/home_driver.gd")` (D-017).
extends RefCounted

const HomeSequence := preload("res://scripts/menus/home_sequence.gd")
const HomeProps := preload("res://scripts/menus/home_props.gd")
const DogController := preload("res://scripts/puppy/dog_controller.gd")
const DogPath := preload("res://scripts/puppy/dog_path.gd")
const WorldGrid := preload("res://scripts/core/world_grid.gd")

const RUNNING: int = HomeSequence.RUNNING
const DONE: int = HomeSequence.DONE
const BLOCKED: int = HomeSequence.BLOCKED

## Seconds one facing of a `turn_around` is held.
const TURN_S: float = 0.15
## The four facings of a `turn_around`, clockwise from up.
const TURN_ORDER: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const BED_MARKER: String = "object:bed"
## Cells of a ball's roll, at least, and at most.
const ROLL_MIN: int = 3
const ROLL_MAX: int = 4

var dog: Node = null
var player: Node = null
var world: Node = null
var props: HomeProps = null
var ui: Node = null
var token: int = 0

var _walk: Dictionary = {}
## Where an actor stood before its `step_back` (who -> cell): the `origin` target and the puppy's own goals (`bowl_side`) respect it.
var _origin: Dictionary = {}
var _turn: Dictionary = {}
var _glide: Dictionary = {}
## The sprite a running `tug` nudges ("" when none).
var _tugging: String = ""
var _roll_start: Vector2i = Vector2i(-1, -1)
var _roll_dir: Vector2i = Vector2i.ZERO
var _roll_len: int = 0


func start_step(step: Dictionary) -> int:
	match str(step.get("op", "")):
		"pose":
			return _pose(str(step.get("pose", "stand")))
		"react":
			dog.call("react", str(step.get("kind", "curious")))
			return DONE
		"hop":
			return RUNNING if bool(dog.call("play_hop", token)) else BLOCKED
		"bob":
			return RUNNING if bool(dog.call("play_bob", token, int(step.get("count", 1)), float(step.get("px", 2)))) else BLOCKED
		"jiggle":
			return RUNNING if bool(dog.call("play_bob", token, int(step.get("count", 1)), 1.0)) else BLOCKED
		"bubble":
			return _bubble(str(step.get("text", "")))
		"preview":
			return DONE if bool(dog.call("set_leash_preview", token, bool(step.get("on", false)))) else BLOCKED
		"prop":
			return _prop(str(step.get("name", "")), str(step.get("state", "")))
		"face":
			return _begin_face(str(step.get("who", "dog")), str(step.get("toward", "player")))
		"walk":
			return _begin_walk(str(step.get("who", "dog")), str(step.get("to", "player_side")))
		"sprite":
			return _sprite(step)
	return BLOCKED


func step_running(step: Dictionary, dt: float) -> int:
	match str(step.get("op", "")):
		"hop", "bob", "jiggle":
			return RUNNING if bool(dog.call("is_lease_motion_running")) else DONE
		"face":
			return _run_face(dt)
		"walk":
			return _advance_walk()
		"sprite":
			return _run_glide()
	return DONE


# --- Small ops -----------------------------------------------------------------------------------

func _pose(pose: String) -> int:
	if pose == "stand":
		dog.call("clear_action_pose", token)
		return DONE
	return DONE if bool(dog.call("set_action_pose", pose, token)) else BLOCKED


func _bubble(text: String) -> int:
	var speaker: Node = player
	if is_instance_valid(ui) and is_instance_valid(speaker):
		ui.call("bubble", speaker, text.replace("{puppy}", str(dog.get("dog_name"))), 2.0)
	return DONE


func _prop(name: String, state: String) -> int:
	if props == null:
		return DONE
	match name:
		"bowl":
			props.set_bowl_full(state == "full")
		"hook":
			props.set_hook_taken(state == "taken")
	return DONE


# --- Facing --------------------------------------------------------------------------------------

func _begin_face(who: String, toward: String) -> int:
	_turn = {}
	if toward == "turn_around":
		_turn = {"who": who, "i": -1, "t": TURN_S}
		return RUNNING
	var dir: Vector2i = _facing_dir(who, toward)
	if dir == Vector2i.ZERO:
		return BLOCKED
	_turn = {"who": who, "dir": dir}
	return _run_face(0.0)


func _run_face(dt: float) -> int:
	if _turn.is_empty():
		return DONE
	var mover: Object = _mover(str(_turn["who"]))
	if mover == null:
		_turn = {}
		return BLOCKED
	if bool(mover.call("is_moving")):
		return RUNNING  # a same-cell facing change waits for a step in progress to end
	if _turn.has("dir"):
		mover.call("place", mover.get("cell"), _turn["dir"])
		_turn = {}
		return DONE
	_turn["t"] = float(_turn["t"]) + dt
	if float(_turn["t"]) < TURN_S:
		return RUNNING
	_turn["t"] = 0.0
	_turn["i"] = int(_turn["i"]) + 1
	if int(_turn["i"]) >= TURN_ORDER.size():
		_turn = {}
		return DONE
	var start: int = TURN_ORDER.find(mover.get("facing"))
	mover.call("place", mover.get("cell"), TURN_ORDER[(maxi(start, 0) + 1 + int(_turn["i"])) % TURN_ORDER.size()])
	return RUNNING


func _facing_dir(who: String, toward: String) -> Vector2i:
	var mover: Object = _mover(who)
	if mover == null:
		return Vector2i.ZERO
	var from: Vector2i = mover.get("cell")
	match toward:
		"up":
			return Vector2i.UP
		"down":
			return Vector2i.DOWN
		"left":
			return Vector2i.LEFT
		"right":
			return Vector2i.RIGHT
		"player", "dog":
			var other: Object = _mover("player" if who == "dog" else "dog")
			return DogController.facing_toward(from, other.get("cell")) if other != null else Vector2i.ZERO
		"away_from_player":
			var p: Object = _mover("player")
			return -DogController.facing_toward(from, p.get("cell")) if p != null else Vector2i.ZERO
		"away_from_dog":
			var d: Object = _mover("dog")
			return -DogController.facing_toward(from, d.get("cell")) if d != null else Vector2i.ZERO
		"bowl":
			return DogController.facing_toward(from, props.get_bowl_cell()) if props != null and props.is_bound() else Vector2i.ZERO
		"hook":
			return DogController.facing_toward(from, props.get_hook_cell()) if props != null and props.is_bound() else Vector2i.ZERO
		"bed":
			var bed: Vector2i = _bed_cell()
			return DogController.facing_toward(from, bed) if bed != Vector2i(-1, -1) else Vector2i.ZERO
		"ball", "bone":
			var kind: String = toward
			return DogController.facing_toward(from, props.get_sprite_cell(kind)) if props != null and props.has_sprite(kind) else Vector2i.ZERO
	return Vector2i.ZERO


# --- Walking -------------------------------------------------------------------------------------

func _begin_walk(who: String, to: String) -> int:
	_walk = {}
	var mover: Object = _mover(who)
	if mover == null or _grid() == null:
		return BLOCKED
	var goals: Array[Vector2i] = _goals(who, to)
	if goals.is_empty():
		return BLOCKED
	_walk = {"who": who, "goals": goals, "path": [], "replans": 0}
	if mover.get("cell") in goals and not bool(mover.call("is_moving")):
		_walk = {}
		return DONE
	if not _plan():
		_walk = {}
		return BLOCKED
	return _advance_walk()


func _advance_walk() -> int:
	if _walk.is_empty():
		return DONE
	var mover: Object = _mover(str(_walk["who"]))
	if mover == null:
		_walk = {}
		return BLOCKED
	if bool(mover.call("is_moving")):
		return RUNNING
	if mover.get("cell") in (_walk["goals"] as Array[Vector2i]):
		_walk = {}
		return DONE
	var path: Array = _walk["path"]
	if path.is_empty():
		return _replan_or_block()
	var dir: Vector2i = (path[0] as Vector2i) - (mover.get("cell") as Vector2i)
	if bool(mover.call("try_step", dir)):
		path.pop_front()
		return RUNNING
	return _replan_or_block()  # a refused step: one re-plan against the live occupancy, then BLOCKED


func _replan_or_block() -> int:
	if int(_walk["replans"]) >= 1 or not _plan():
		_walk = {}
		return BLOCKED
	_walk["replans"] = int(_walk["replans"]) + 1
	return RUNNING


func _plan() -> bool:
	var who: String = str(_walk["who"])
	var mover: Object = _mover(who)
	var path: Array[Vector2i] = DogPath.shortest_path(_grid(), mover.get("cell"), _walk["goals"], _actor(who), _avoid(who))
	if not path.is_empty() and path[0] == mover.get("cell"):
		path.pop_front()  # DogPath returns the start cell first; the walk's steps begin after it
	if path.is_empty():
		return false
	_walk["path"] = path
	return true


## Goal cells of a walk target (see HomeSequences), best first. Empty = no target can be reached or named.
func _goals(who: String, to: String) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var actor: Object = _actor(who)
	match to:
		"player_side":
			var p: Object = _mover("player")
			if p != null:
				out = _free_neighbors(p.get("cell"), actor, p.get("facing"))
		"bowl_side":
			if props != null and props.is_bound():
				out = _without_origins(_free_neighbors(props.get_bowl_cell(), actor))
		"step_back":
			out = _step_back_goals(who, actor)
		"make_room":
			out = _step_back_goals(who, actor, true)
		"origin":
			out = _origin_goals(who, actor)
		"hook_side":
			if props != null and props.is_bound():
				out = _free_neighbors(props.get_hook_cell(), actor)
		"bed_side":
			var bed: Vector2i = _bed_cell()
			if bed != Vector2i(-1, -1):
				out = _free_neighbors(bed, actor)
		"far_side":
			var far: Vector2i = _far_cell(who)
			if far != Vector2i(-1, -1):
				out.append(far)
		"ball":
			if props != null and props.has_sprite("ball"):
				out.append(props.get_sprite_cell("ball"))
		"bone_spot":
			if props != null and props.has_sprite("bone"):
				var bone: Vector2i = props.get_sprite_cell("bone")
				out = _free_neighbors(bone, actor)
				# The bone sits BETWEEN the two: the cell on the far side from the player is the goal when the puppy can stand there.
				var pm: Object = _mover("player")
				if pm != null:
					var opposite: Vector2i = bone + (bone - (pm.get("cell") as Vector2i))
					if opposite in out:
						out = [opposite] as Array[Vector2i]
		_:
			if to.begins_with("toward_player:"):
				out = _toward_player(who, int(to.get_slice(":", 1)))
			elif to.begins_with("away_from_player:"):
				out = _away_from_player(who, int(to.get_slice(":", 1)))
			elif to.begins_with("back_off:"):
				out = _back_off_goals(who, actor, int(to.get_slice(":", 1)))
	return out


## The cell up to `n` steps straight away from the other actor (the farthest free one), or the actor's own cell when the first step is not free.
func _back_off_goals(who: String, actor: Object, n: int) -> Array[Vector2i]:
	var mover: Object = _mover(who)
	var other: Object = _mover("player" if who == "dog" else "dog")
	var here: Vector2i = mover.get("cell")
	var out: Array[Vector2i] = [here]
	if other == null:
		return out
	var away: Vector2i = -DogController.facing_toward(here, other.get("cell"))
	if away == Vector2i.ZERO:
		return out
	var grid: WorldGrid = _grid()
	var doors: Array[Vector2i] = DogController.door_cells(world)
	var best: Vector2i = here
	for k: int in range(1, clampi(n, 1, 8) + 1):
		var c: Vector2i = here + away * k
		if not grid.in_bounds(c) or grid.is_blocked(c, actor) or c in doors:
			break
		best = c
	return [best] as Array[Vector2i]


## The player's one step away from what it faces (its cell is remembered as the origin), or its own cell when that step is not free.
func _step_back_goals(who: String, actor: Object, sideways: bool = false) -> Array[Vector2i]:
	var mover: Object = _mover(who)
	var here: Vector2i = mover.get("cell")
	var facing: Vector2i = mover.get("facing")
	var grid: WorldGrid = _grid()
	var candidates: Array[Vector2i] = [here - facing]
	if sideways:  # `make_room`: when the cell behind is taken, either side will do
		candidates.append(here + Vector2i(facing.y, facing.x))
		candidates.append(here - Vector2i(facing.y, facing.x))
	for back: Vector2i in candidates:
		if back != here and grid.in_bounds(back) and not grid.is_blocked(back, actor) and not back in DogController.door_cells(world):
			if not _origin.has(who):
				_origin[who] = here
			return [back] as Array[Vector2i]
	return [here] as Array[Vector2i]


## The remembered origin when it is free (or already the actor's cell), else the actor's own cell: the walk home never blocks a run.
func _origin_goals(who: String, actor: Object) -> Array[Vector2i]:
	var mover: Object = _mover(who)
	var here: Vector2i = mover.get("cell")
	if _origin.has(who) and not _cell_blocked(_origin[who], actor):
		return [_origin[who]] as Array[Vector2i]
	return [here] as Array[Vector2i]


func _cell_blocked(cell: Vector2i, actor: Object) -> bool:
	var grid: WorldGrid = _grid()
	return grid == null or grid.is_blocked(cell, actor)


## `goals` without the cells an actor stepped back from (kept when nothing else is left).
func _without_origins(goals: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in goals:
		if not c in _origin.values():
			out.append(c)
	return out if not out.is_empty() else goals


## The free orthogonal neighbours of `cell` for `actor`, the one in `first` direction first, then up, down, left, right.
func _free_neighbors(cell: Vector2i, actor: Object, first: Vector2i = Vector2i.ZERO) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var dirs: Array[Vector2i] = []
	if first != Vector2i.ZERO:
		dirs.append(first)
	for d: Vector2i in WorldGrid.DIRECTIONS_4:
		if d != first:
			dirs.append(d)
	var grid: WorldGrid = _grid()
	var doors: Array[Vector2i] = DogController.door_cells(world)
	for d: Vector2i in dirs:
		var c: Vector2i = cell + d
		if grid.in_bounds(c) and not grid.is_blocked(c, actor) and not c in doors:
			out.append(c)
	return out


## Every cell the actor can reach within `limit` steps, with its step count (breadth first, deterministic row-major tie order).
func _reach(who: String, limit: int) -> Dictionary:
	var grid: WorldGrid = _grid()
	var actor: Object = _actor(who)
	var start: Vector2i = _mover(who).get("cell")
	var avoid: Array[Vector2i] = _avoid(who)
	var dist: Dictionary = {start: 0}
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		if int(dist[c]) >= limit:
			continue
		for d: Vector2i in WorldGrid.DIRECTIONS_4:
			var n: Vector2i = c + d
			if dist.has(n) or n in avoid or not grid.in_bounds(n) or grid.is_blocked(n, actor):
				continue
			dist[n] = int(dist[c]) + 1
			queue.append(n)
	return dist


func _far_cell(who: String) -> Vector2i:
	var p: Object = _mover("player")
	if p == null:
		return Vector2i(-1, -1)
	return _farthest_from(_reach(who, 12), p.get("cell"))


func _away_from_player(who: String, steps: int) -> Array[Vector2i]:
	var p: Object = _mover("player")
	var out: Array[Vector2i] = []
	if p == null:
		return out
	var cell: Vector2i = _farthest_from(_reach(who, clampi(steps, 1, 8)), p.get("cell"))
	if cell != Vector2i(-1, -1) and cell != _mover(who).get("cell"):
		out.append(cell)
	return out


## The cell `steps` steps along the route to the player's side (the whole route when it is shorter).
func _toward_player(who: String, steps: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var goals: Array[Vector2i] = _goals(who, "player_side")
	if goals.is_empty():
		return out
	var path: Array[Vector2i] = DogPath.shortest_path(_grid(), _mover(who).get("cell"), goals, _actor(who), _avoid(who))
	if path.is_empty():
		return out
	out.append(path[mini(maxi(steps, 1), path.size()) - 1])
	return out


## Of `dist`'s cells, the one farthest (Manhattan) from `from`; ties go to the fewer steps, then the first row-major.
func _farthest_from(dist: Dictionary, from: Vector2i) -> Vector2i:
	var best: Vector2i = Vector2i(-1, -1)
	var best_score: int = -1
	var best_steps: int = 0
	var cells: Array = dist.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	for c: Vector2i in cells:
		var score: int = WorldGrid.manhattan(c, from)
		var steps: int = int(dist[c])
		if score > best_score or (score == best_score and steps < best_steps):
			best = c
			best_score = score
			best_steps = steps
	return best


func _avoid(_who: String) -> Array[Vector2i]:
	return DogController.door_cells(world)


# --- Sprites -------------------------------------------------------------------------------------

func _sprite(step: Dictionary) -> int:
	if props == null:
		return BLOCKED
	var name: String = str(step.get("name", ""))
	match str(step.get("action", "")):
		"free":
			props.free_sprite(name)
			return DONE
		"spawn":
			return _spawn_sprite(name, str(step.get("at", "player_side")))
		"move":
			return _begin_sprite_move(name, str(step.get("to", "")))
		"tug":
			_glide = {}
			var count: int = int(step.get("count", 1))
			if not props.nudge_sprite(name, count):
				return BLOCKED
			_tugging = name
			return RUNNING if bool(dog.call("play_bob", token, count, 1.0)) else BLOCKED
	return BLOCKED


func _spawn_sprite(name: String, at: String) -> int:
	var p: Object = _mover("player")
	if p == null or _grid() == null:
		return BLOCKED
	var player_cell: Vector2i = p.get("cell")
	var facing: Vector2i = p.get("facing")
	var cells: Array[Vector2i] = _free_neighbors(player_cell, _actor("dog"), facing if at == "player_front" else Vector2i.ZERO)
	var dog_mover: Object = _mover("dog")
	if dog_mover != null:
		cells.erase(dog_mover.get("cell") as Vector2i)  # the puppy's own cell is free to it, but a toy never appears under it
	cells = _visible_first(cells, player_cell, facing if at == "player_front" else Vector2i.ZERO)
	if name == "ball":
		for c: Vector2i in cells:
			if _roll_line(c) and props.show_sprite("ball", c):
				return DONE
		return BLOCKED  # no free line of at least ROLL_MIN cells: retryable, nothing written
	if cells.is_empty():
		return BLOCKED
	return DONE if props.show_sprite(name, cells[0]) else BLOCKED


## The player's sprite stands tall: a toy on the cell north of it would be hidden behind it. Order: the cell in front (when `front` is not north), the
## two sides, south, north last. Nothing is dropped, only reordered.
func _visible_first(cells: Array[Vector2i], from: Vector2i, front: Vector2i) -> Array[Vector2i]:
	var order: Array[Vector2i] = []
	if front != Vector2i.ZERO and front != Vector2i.UP:
		order.append(front)
	for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.UP]:
		if not d in order:
			order.append(d)
	var out: Array[Vector2i] = []
	for d: Vector2i in order:
		if from + d in cells:
			out.append(from + d)
	return out


## Finds the first direction (east, north, west, south) with ROLL_MIN free cells beyond `start` and records the roll.
func _roll_line(start: Vector2i) -> bool:
	var grid: WorldGrid = _grid()
	for dir: Vector2i in [Vector2i.RIGHT, Vector2i.UP, Vector2i.LEFT, Vector2i.DOWN]:
		var n: int = 0
		while n < ROLL_MAX and grid.in_bounds(start + dir * (n + 1)) and not grid.is_blocked(start + dir * (n + 1)) \
				and not (start + dir * (n + 1)) in DogController.door_cells(world):
			n += 1
		if n >= ROLL_MIN:
			_roll_start = start
			_roll_dir = dir
			_roll_len = n
			return true
	return false


func _begin_sprite_move(name: String, to: String) -> int:
	_glide = {}
	if not props.has_sprite(name):
		return BLOCKED
	var cells: Array[Vector2i] = []
	var here: Vector2i = props.get_sprite_cell(name)
	var target: Vector2i = here
	match to:
		"ball_end":
			target = _roll_start + _roll_dir * _roll_len
		"ball_back":
			target = _roll_start + _roll_dir * maxi(_roll_len - 2, 0)
		"bone_spot":
			var d: Object = _mover("dog")
			var p: Object = _mover("player")
			if d == null or p == null:
				return BLOCKED
			target = here
		_:
			return BLOCKED
	var at: Vector2i = here
	while at != target and cells.size() < 16:
		at += Vector2i(signi(target.x - at.x), 0) if target.x != at.x else Vector2i(0, signi(target.y - at.y))
		cells.append(at)
	_glide = {"name": name, "cells": cells}
	return _run_glide()


func _run_glide() -> int:
	if _tugging != "":
		if props != null and props.is_nudging(_tugging) or bool(dog.call("is_lease_motion_running")):
			return RUNNING
		_tugging = ""
		return DONE
	if _glide.is_empty():
		return DONE
	var name: String = str(_glide["name"])
	if props.is_gliding(name):
		return RUNNING
	var cells: Array = _glide["cells"]
	if cells.is_empty():
		_glide = {}
		return DONE
	if not props.move_sprite(name, cells[0]):
		_glide = {}
		return BLOCKED
	cells.pop_front()
	return RUNNING


# --- Helpers -------------------------------------------------------------------------------------

func _mover(who: String) -> Object:
	var node: Node = dog if who == "dog" else player
	if not is_instance_valid(node):
		return null
	return node.call("get_mover")


## The object the grid knows the actor by (its mover's parent node).
func _actor(who: String) -> Object:
	var mover: Object = _mover(who)
	return (mover as Node).get_parent() if mover != null else null


func _grid() -> WorldGrid:
	if is_instance_valid(world) and world.has_method("get_grid"):
		return world.call("get_grid") as WorldGrid
	return null


func _bed_cell() -> Vector2i:
	if not is_instance_valid(world):
		return Vector2i(-1, -1)
	var cells: Array = world.call("get_marker_cells", BED_MARKER)
	return cells[0] if not cells.is_empty() else Vector2i(-1, -1)
