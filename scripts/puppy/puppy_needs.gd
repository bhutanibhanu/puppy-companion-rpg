## The pure rules of the puppy's needs (puppy-m2 design §4.1-§4.7): stress and energy levels with
## hysteresis, the walking energy cost, the discovery plan, the kneel relief, the recognition emote
## and the homecoming pose. A RefCounted with static functions only: no node, no GameState, no RNG
## (D-014). Every number comes from a NeedsData (data/puppy/needs.json), passed in as `data`.
## Reference it as `const PuppyNeeds := preload("res://scripts/puppy/puppy_needs.gd")` (D-017).
##
## Stats decide how readily (design §4.4, 08 §3): `discovery_plan().go` depends ONLY on confidence
## and stress, identical for every temperament. Temperament chooses only the style (watch time,
## emotes, hop) and, in homecoming row 3, the emote. The style table and emote names below are
## PRESENTATIONAL and PROVISIONAL (owner-reviewed in the PR). The emote kinds "happy" and "sleepy"
## are added to BehaviorData by T3; names are not validated against it here.
##
## API:
##   update_levels(prev, stress, energy, data) -> {stressed: bool, tired: bool}
##   walk_cost(scene_id, data) -> float
##   discovery_plan(confidence, stressed, temperament_id, data) -> {go, watch_s, watch_emote, go_emote, hop}
##   kneel_relief(bond, data) -> float
##   recognition(level, data) -> String      "happy" | "curious" | ""
##   homecoming(stress, energy, temperament_id, data) -> {pose, place, emote}
extends RefCounted

const Self := preload("res://scripts/puppy/puppy_needs.gd")
const NeedsData := preload("res://scripts/puppy/needs_data.gd")

# Emote strings (presentational, provisional).
const EMOTE_CURIOUS: String = "curious"
const EMOTE_EXCITED: String = "excited"
const EMOTE_UNEASY: String = "uneasy"
const EMOTE_HAPPY: String = "happy"
const EMOTE_SLEEPY: String = "sleepy"

# Pose ids and homecoming places (design §4.7).
const POSE_SIT: String = "sit"
const POSE_LIE_DOWN: String = "lie_down"
const PLACE_PLAYER: String = "player"
const PLACE_BED: String = "bed"

## Recognition familiarity levels (NpcMemory) this lane reacts to, and no others.
const LEVEL_COMFORTABLE: String = "comfortable"
const LEVEL_MET: String = "met"

## The style used for an unknown or empty temperament id.
const DEFAULT_STYLE: String = "curious"

## Discovery style per temperament (provisional, presentational). watch_s is NOT here: it is read
## from NeedsData by the style's id.
const DISCOVERY_STYLES: Dictionary = {
	"curious": {"watch_emote": EMOTE_CURIOUS, "go_emote": EMOTE_CURIOUS, "hop": false},
	"playful": {"watch_emote": EMOTE_EXCITED, "go_emote": EMOTE_EXCITED, "hop": true},
	"cautious": {"watch_emote": EMOTE_UNEASY, "go_emote": EMOTE_CURIOUS, "hop": false},
}


## The next {stressed, tired} from the `prev` levels (a dictionary with those Bool keys, missing
## keys count as false). Hysteresis: stressed turns on at stress >= stress_high and off at
## stress <= stress_clear, tired turns on at energy <= energy_low and off at energy >= energy_clear.
## A value strictly between the lines holds the previous level.
static func update_levels(prev: Dictionary, stress: float, energy: float, data: NeedsData) -> Dictionary:
	var stressed: bool = bool(prev.get("stressed", false))
	var tired: bool = bool(prev.get("tired", false))
	if stress >= data.get_threshold("stress_high"):
		stressed = true
	elif stress <= data.get_threshold("stress_clear"):
		stressed = false
	if energy <= data.get_threshold("energy_low"):
		tired = true
	elif energy >= data.get_threshold("energy_clear"):
		tired = false
	return {"stressed": stressed, "tired": tired}


## The Energy cost of one step in `scene_id`: walk_cost_per_step outdoors, else 0.
static func walk_cost(scene_id: String, data: NeedsData) -> float:
	if scene_id in data.get_outdoor_scenes():
		return data.get_energy("walk_cost_per_step")
	return 0.0


## How the puppy reacts to a discovery. `go` is true exactly when confidence >= go_confidence_min
## and not stressed, the same for every temperament. An unknown or empty temperament uses the
## curious style, with a warning.
static func discovery_plan(
	confidence: float, stressed: bool, temperament_id: String, data: NeedsData
) -> Dictionary:
	var style_id: String = _style_id(temperament_id)
	var style: Dictionary = DISCOVERY_STYLES[style_id]
	var watch_s: float = data.get_watch_s(style_id) if data.has_watch_s(style_id) else 0.0
	return {
		"go": confidence >= data.get_discovery("go_confidence_min") and not stressed,
		"watch_s": watch_s,
		"watch_emote": style["watch_emote"],
		"go_emote": style["go_emote"],
		"hop": style["hop"],
	}


## Stress relief of one kneel: stress_relief * (1 + bond / 100 * bond_scale).
static func kneel_relief(bond: float, data: NeedsData) -> float:
	var scale: float = float(data.get_kneel("bond_scale"))
	return float(data.get_kneel("stress_relief")) * (1.0 + bond / 100.0 * scale)


## The emote for a familiarity `level`: "happy" for comfortable, "curious" for met, else "". No
## other row (design §4.6).
static func recognition(level: String, _data: NeedsData) -> String:
	match level:
		LEVEL_COMFORTABLE:
			return EMOTE_HAPPY
		LEVEL_MET:
			return EMOTE_CURIOUS
	return ""


## The homecoming choice {pose, place, emote} in the design §4.7 order, with the plain thresholds
## (no hysteresis): stress >= stress_high lies down by the player, else energy <= energy_low lies
## down at the bed (sleepy), else curious sits by the player (curious), else any other temperament
## sits by the player (happy). An empty emote means none.
static func homecoming(stress: float, energy: float, temperament_id: String, data: NeedsData) -> Dictionary:
	if stress >= data.get_threshold("stress_high"):
		return {"pose": POSE_LIE_DOWN, "place": PLACE_PLAYER, "emote": ""}
	if energy <= data.get_threshold("energy_low"):
		return {"pose": POSE_LIE_DOWN, "place": PLACE_BED, "emote": EMOTE_SLEEPY}
	if temperament_id == "curious":
		return {"pose": POSE_SIT, "place": PLACE_PLAYER, "emote": EMOTE_CURIOUS}
	return {"pose": POSE_SIT, "place": PLACE_PLAYER, "emote": EMOTE_HAPPY}


## The style id for `temperament_id`, falling back (with a warning) to DEFAULT_STYLE.
static func _style_id(temperament_id: String) -> String:
	if DISCOVERY_STYLES.has(temperament_id):
		return temperament_id
	push_warning("PuppyNeeds: unknown temperament \"%s\"; using the %s style" % [temperament_id, DEFAULT_STYLE])
	return DEFAULT_STYLE
