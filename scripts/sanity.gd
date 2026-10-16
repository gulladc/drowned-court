extends RefCounted
## The sanity rules, kept free of scene code so the numbers live in data/sanity.json.
##
## Losing sanity is a slippery slope: every loss is multiplied by 1 + loss_accel * madness, where madness is how
## empty the meter already is, so the lower you are the faster you fall. Gains are never scaled. The state
## (Lucid, Uneasy, Fraying, Broken) comes from the thresholds in the data file and carries the power bonuses.
## There is deliberately no passive drain: sanity only moves on events (pacts, Witness gaze, shrines, the Sanctum).

signal state_changed(state: Dictionary)
signal emptied

const SpriteFactory := preload("res://scripts/sprite_factory.gd")

var value := 100.0
var maximum := 100.0
var loss_mult := 1.0  # extra multiplier from pacts ("sanity_loss")
var state: Dictionary = {}
var cfg: Dictionary = {}
var _states: Array = []
var _emptied := false


func _init(p_max: float) -> void:
	cfg = SpriteFactory.load_json("res://data/sanity.json")
	_states = cfg.get("states", [])
	maximum = p_max
	value = p_max
	state = state_for(value)


func fraction() -> float:
	return clampf(value / maximum, 0.0, 1.0)


## 0 when full, 1 when empty.
func madness() -> float:
	return 1.0 - fraction()


## How much harder the next point of sanity lost will hit at the current level.
func accel() -> float:
	return 1.0 + float(cfg.get("loss_accel", 1.5)) * madness()


## What `base` points of loss would really cost right now (used for the pact card previews).
func effective_loss(base: float) -> float:
	return base * accel() * loss_mult


func state_for(v: float) -> Dictionary:
	for s: Dictionary in _states:
		if v >= float(s["min"]):
			return s
	return _states[_states.size() - 1]


## Loses `base` points (scaled by effective_loss). Returns what was actually lost.
func lose(base: float) -> float:
	if base <= 0.0 or _emptied:
		return 0.0
	var lost := minf(effective_loss(base), value)
	value -= lost
	_refresh()
	return lost


## Loses exactly `points` (already scaled by the caller), e.g. a pact cost that was previewed on its card.
func lose_exact(points: float) -> float:
	if points <= 0.0 or _emptied:
		return 0.0
	var lost := minf(points, value)
	value -= lost
	_refresh()
	return lost


func restore(amount: float) -> void:
	if amount <= 0.0:
		return
	value = minf(value + amount, maximum)
	_emptied = false
	_refresh()


func damage_mult() -> float:
	return float(state.get("damage", 1.0))


func move_mult() -> float:
	return float(state.get("move_speed", 1.0))


func witness_mult() -> float:
	return float(state.get("witness_drain", 1.0))


func has_flag(key: String) -> bool:
	return bool(state.get(key, false))


func _refresh() -> void:
	var now := state_for(value)
	if now != state:
		state = now
		state_changed.emit(state)
	if value <= 0.0 and not _emptied:
		_emptied = true
		emptied.emit()
