extends RefCounted
## Blood, the ability resource. Hitting and killing enemies fills it; abilities spend it. It always drains a little
## (`drain_per_second`, so holding Blood costs you even mid-fight), and out of combat (no hit dealt or taken for
## `decay_delay` seconds) it drains fast (`decay_per_second`), so it cannot be banked between fights.
## Tuning: data/abilities.json.

var value := 0.0
var maximum := 100.0
var gain_mult := 1.0  # pact and Manor mods, set by the run
var _cfg: Dictionary
var _calm := 0.0  # seconds since the last hit dealt or taken


func setup(cfg: Dictionary) -> void:
	_cfg = cfg
	maximum = float(cfg["max"])
	value = clampf(float(cfg.get("start", 0.0)), 0.0, maximum)


func tick(delta: float) -> void:
	_calm += delta
	var rate := float(_cfg["drain_per_second"])
	if _calm >= float(_cfg["decay_delay"]):
		rate = float(_cfg["decay_per_second"])
	value = maxf(value - rate * delta, 0.0)


## A basic attack connected with one enemy.
func on_hit() -> void:
	_gain(float(_cfg["per_hit"]))


func on_kill() -> void:
	_gain(float(_cfg["per_kill"]))


## Taking a hit counts as combat too: it holds off the decay but gives no blood.
func on_hurt() -> void:
	_calm = 0.0


func can_spend(amount: float) -> bool:
	return value >= amount


## Spends `amount` if there is enough; returns whether it did.
func spend(amount: float) -> bool:
	if value < amount:
		return false
	value -= amount
	_calm = 0.0
	return true


func fraction() -> float:
	return value / maxf(maximum, 0.01)


func _gain(amount: float) -> void:
	value = minf(value + amount * gain_mult, maximum)
	_calm = 0.0
