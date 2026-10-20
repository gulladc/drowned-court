extends RefCounted
## Writes one JSON line per finished run to user://run_log.jsonl.
## Windows: %APPDATA%\Godot\app_userdata\The Drowned Court\run_log.jsonl
## Same fields the balance bot reports (see docs/BALANCE.md), so human and bot runs can be compared with
## tools/balance/report.py. slice.gd feeds it; nothing here touches gameplay.

const PATH := "user://run_log.jsonl"

var enabled := true  # the bot turns this off so it never writes to a real log
var data := {}

var _t := 0.0
var _dmg := {}
var _room_time := {}
var _hp_at_start := {}
var _sanity_at_start := {}
var _shapes := {}  # room number -> the floor shape it took (data/room_shapes.json)
var _min_sanity := 100.0
var _kills := 0
var _potions := 0
var _abilities := {}  # ability id -> times used
var _pact := "none"
var _sanity_before_pact := -1.0
var _stand := false
var _stand_won := false
var _room := 1
var _finished := false


func tick(delta: float, sanity_value: float) -> void:
	if _finished:
		return
	var step := delta / maxf(Engine.time_scale, 0.001)  # unscaled, so hit-stop and slow-motion do not stretch it
	_t += step
	var key := str(_room)
	_room_time[key] = float(_room_time.get(key, 0.0)) + step
	_min_sanity = minf(_min_sanity, sanity_value)


func room_entered(room_number: int, hp: float, max_hp: float, sanity_value: float) -> void:
	_room = room_number
	_hp_at_start[str(room_number)] = snappedf(hp / max_hp * 100.0, 0.1)
	_sanity_at_start[str(room_number)] = snappedf(sanity_value, 0.1)


func room_shaped(shape_id: String) -> void:
	_shapes[str(_room)] = shape_id


func hurt(amount: float) -> void:
	var key := str(_room)
	_dmg[key] = float(_dmg.get(key, 0.0)) + amount


func killed() -> void:
	_kills += 1


func potion() -> void:
	_potions += 1


func ability_used(id: String) -> void:
	_abilities[id] = int(_abilities.get(id, 0)) + 1


func pact_taken(id: String, sanity_before: float) -> void:
	_pact = id if id != "" else "none"
	_sanity_before_pact = sanity_before


func stand_started() -> void:
	_stand = true


func stand_won() -> void:
	_stand_won = true


## Ends the run (outcome: victory, death, unmoored, abandoned) and appends the line.
func finish(outcome: String, hp: float, max_hp: float, sanity_value: float, extra := {}) -> void:
	if _finished:
		return
	_finished = true
	data = {
		"source": "human", "build": str(ProjectSettings.get_setting("application/config/version", "dev")),
		"when": Time.get_datetime_string_from_system(true), "outcome": outcome, "policy": _pact, "pact": _pact,
		"room": _room, "time": snappedf(_t, 0.1), "hp_end": snappedf(hp, 0.1), "max_hp": snappedf(max_hp, 0.1),
		"sanity_end": snappedf(sanity_value, 0.1), "sanity_min": snappedf(_min_sanity, 0.1),
		"sanity_before_pact": snappedf(_sanity_before_pact, 0.1), "stand": _stand, "stand_won": _stand_won,
		"kills": _kills, "potions": _potions, "abilities_used": _abilities,
		"dmg_by_room": _round(_dmg), "time_by_room": _round(_room_time), "shapes": _shapes,
		"hp_pct_at_room_start": _hp_at_start, "sanity_at_room_start": _sanity_at_start,
	}
	data.merge(extra)  # coin earned / banked / lost, from the run purse
	if not enabled:
		return
	var file := FileAccess.open(PATH, FileAccess.READ_WRITE if FileAccess.file_exists(PATH) else FileAccess.WRITE)
	if file == null:
		push_warning("run log: could not open %s" % PATH)
		return
	file.seek_end()
	file.store_line(JSON.stringify(data))


func _round(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[k] = snappedf(float(d[k]), 0.1)
	return out
