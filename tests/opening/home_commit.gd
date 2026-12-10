## Test helper (not a test): applies the COMPLETION effects of a home sequence to a game state, exactly as `HomeActions`' commit block does (round 3: the result dialogue
## is text only, so the done flag, the stat deltas and the published facts come from `data/opening/home_actions.json` through `HomeSequences.effects_for` and
## `DialogueRules`). Content tests use it to keep asserting the same flag, the same A-009 / A-011 numbers and the same facts as before.
## Reference it as `const HomeCommit := preload("res://tests/opening/home_commit.gd")`.
extends RefCounted

const HomeSequences := preload("res://scripts/menus/home_sequences.gd")
const DialogueRules := preload("res://scripts/dialogue/dialogue_rules.gd")


## Applies sequence `seq_id`'s effects for the state's puppy temperament. Returns false when the data does not load or the sequence is unknown.
static func apply(state: Object, seq_id: String) -> bool:
	var seqs: HomeSequences = HomeSequences.new()
	if not seqs.load_file() or not seqs.has_sequence(seq_id):
		return false
	var temperament: String = str(state.puppy.temperament_id) if state.puppy != null else ""
	var variant: Dictionary = seqs.variant_for(seq_id, temperament)
	var rules := DialogueRules.new()
	for effect: Variant in seqs.effects_for(seq_id, variant):
		rules.apply(effect, state)
	return true
