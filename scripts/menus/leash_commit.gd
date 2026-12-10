## LeashCommit (home-actions T4, design 3.1): the one guarded, non-yielding commit of "the leash is clipped on the puppy".
## RefCounted, static, deterministic. The opening owns the caller (`OpeningFlow.commit_leash_clip`); QUICK mode (no OpeningFlow)
## calls the same helper, so there is one implementation.
##
## `commit_clip(state)` (all or nothing, no yield):
##   1. already attached: false, nothing written (there is nothing new to commit, and a pre-existing leash is never touched);
##   2. set `day1.has_leash` Bool true (only if it is not already);
##   3. `Leash.attach()` (the only writer of the attached flag), then verify the attached state and the collected flag;
##   4. write `home.leash.result = "clipped"` and read it back.
## Any failure undoes ONLY what this call did: a newly attached leash goes back through `Leash.detach()`, the collected flag and the
## fact are restored to the values captured before (or erased if they were absent), and the answer is false.
## `state` is any object with get_flag/set_flag (and, to erase an absent flag, a `flags` Dictionary): GameState when null.
## Reference it as `const LeashCommit := preload("res://scripts/menus/leash_commit.gd")` (D-017).
extends RefCounted

const Leash := preload("res://scripts/puppy/leash.gd")

const FACT_KEY: String = "home.leash.result"
const FACT_VALUE: String = "clipped"


static func commit_clip(state: Object = null) -> bool:
	var s: Object = state if state != null else GameState
	if Leash.is_attached(s):
		return false
	var old_collected: Variant = s.call("get_flag", Leash.COLLECTED_FLAG, null)
	var old_fact: Variant = s.call("get_flag", FACT_KEY, null)
	var collected_before: bool = typeof(old_collected) == TYPE_BOOL and old_collected
	if not collected_before:
		s.call("set_flag", Leash.COLLECTED_FLAG, true)
	var attached_here: bool = Leash.attach(s)
	var ok: bool = attached_here and Leash.is_attached(s) and _is_true(s.call("get_flag", Leash.COLLECTED_FLAG, false))
	if ok:
		s.call("set_flag", FACT_KEY, FACT_VALUE)
		ok = s.call("get_flag", FACT_KEY, null) == FACT_VALUE
	if ok:
		return true
	if attached_here:
		Leash.detach(s)
	if not collected_before:
		_restore(s, Leash.COLLECTED_FLAG, old_collected)
	_restore(s, FACT_KEY, old_fact)
	return false


static func _restore(s: Object, key: String, old: Variant) -> void:
	if old != null:
		s.call("set_flag", key, old)
		return
	var flags: Variant = s.get("flags")
	if flags is Dictionary:
		(flags as Dictionary).erase(key)
	else:
		s.call("set_flag", key, null)


static func _is_true(value: Variant) -> bool:
	return typeof(value) == TYPE_BOOL and value == true
