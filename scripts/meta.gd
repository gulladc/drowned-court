extends RefCounted
## The Manor's saved state: coin, which room tiers are restored, the ability loadout, and run totals. Reads the room
## list from data/manor.json and the abilities from data/abilities.json.
## Saved to user://meta.json (Windows: %APPDATA%\Godot\app_userdata\The Drowned Court\meta.json).
##
## Headless runs (the balance bot, the sims) never read or write the real save. To test with a save, set the Engine
## metadata `meta_path` to another file before creating one; to test perks without a file, set `meta_tiers` to a
## {room id: tier} dictionary (and `meta_loadout` to an [id, id] array for the abilities).

const SpriteFactory := preload("res://scripts/sprite_factory.gd")

const SAVE_VERSION := 1
const MANOR_DATA := "res://data/manor.json"
const ABILITY_DATA := "res://data/abilities.json"
const DEFAULT_PATH := "user://meta.json"

var coin := 0
var tiers: Dictionary = {}  # room id -> restored tier, 0 (ruined) up to the room's tier count
var runs := 0
var wins := 0
var best_room := 0
var persist := true
var data: Dictionary = {}
var abilities: Dictionary = {}  # data/abilities.json
var loadout: Array[String] = []  # the two equipped ability ids (slot 0 = ability_1), chosen at the Training Yard

var _path := DEFAULT_PATH


func _init() -> void:
	data = SpriteFactory.load_json(MANOR_DATA)
	abilities = SpriteFactory.load_json(ABILITY_DATA)
	_set_loadout_or_default(abilities.get("loadout", []))
	if Engine.has_meta(&"meta_path"):
		_path = str(Engine.get_meta(&"meta_path"))
	elif DisplayServer.get_name() == "headless":
		persist = false
	if Engine.has_meta(&"meta_tiers"):
		tiers = (Engine.get_meta(&"meta_tiers") as Dictionary).duplicate()
		persist = false
	if Engine.has_meta(&"meta_loadout"):
		_set_loadout_or_default(Engine.get_meta(&"meta_loadout"))
		persist = false
	elif persist:
		load_save()


func rooms() -> Array:
	return data["rooms"]


func room_def(id: String) -> Dictionary:
	for room: Dictionary in rooms():
		if str(room["id"]) == id:
			return room
	return {}


func tier_of(id: String) -> int:
	return int(tiers.get(id, 0))


func max_tier(id: String) -> int:
	return (room_def(id).get("tiers", []) as Array).size()


## The next tier to restore in a room, or an empty dictionary when it is fully restored.
func next_tier(id: String) -> Dictionary:
	var list: Array = room_def(id).get("tiers", [])
	var t := tier_of(id)
	return list[t] if t < list.size() else {}


func can_restore(id: String) -> bool:
	var nxt := next_tier(id)
	return not nxt.is_empty() and coin >= int(nxt["cost"]) and tier_ready(id)


## False while the next tier teaches an ability that is not built yet ("planned" in abilities.json): it cannot be
## bought, so no one pays coin for nothing.
func tier_ready(id: String) -> bool:
	for ability_id in next_tier(id).get("unlock_abilities", []):
		if not _built(str(ability_id)):
			return false
	return true


## Spends the coin and restores the next tier. Returns false when it is maxed out or too expensive.
func restore(id: String) -> bool:
	if not can_restore(id):
		return false
	coin -= int(next_tier(id)["cost"])
	tiers[id] = tier_of(id) + 1
	save()
	return true


func add_coin(amount: int) -> void:
	if amount <= 0:
		return
	coin += amount
	save()


## Records a finished run (victory, death, unmoored, abandoned).
func record_run(outcome: String, room_number: int) -> void:
	runs += 1
	if outcome == "victory":
		wins += 1
	best_room = maxi(best_room, room_number)
	save()


## The effect dictionaries of every restored tier, in order. They use the same keys as pact effects.
func active_effects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for room: Dictionary in rooms():
		var list: Array = room["tiers"]
		for i in mini(tier_of(str(room["id"])), list.size()):
			var fx: Dictionary = (list[i] as Dictionary).get("effects", {})
			if not fx.is_empty():
				out.append(fx)
	return out


## What the restored tiers (the Servants' Quarters) do to the Sanctum's shop, from their "vendor" entries: unlock (item
## ids in data/vendor.json), stock (extra of every item), price (a multiplier).
func vendor_perks() -> Dictionary:
	var unlock: Array[String] = []
	var stock := 0
	var price := 1.0
	for room: Dictionary in rooms():
		var list: Array = room["tiers"]
		for i in mini(tier_of(str(room["id"])), list.size()):
			var v: Dictionary = (list[i] as Dictionary).get("vendor", {})
			for id in v.get("unlock", []):
				unlock.append(str(id))
			stock += int(v.get("stock", 0))
			price *= float(v.get("price", 1.0))
	return {"unlock": unlock, "stock": stock, "price": price}


## Abilities that can be equipped: the starters plus every built ability a restored Training Yard tier teaches.
func unlocked_ability_ids() -> Array[String]:
	var out: Array[String] = []
	for id in abilities.get("starters", []):
		out.append(str(id))
	for room: Dictionary in rooms():
		var list: Array = room["tiers"]
		for i in mini(tier_of(str(room["id"])), list.size()):
			for id in (list[i] as Dictionary).get("unlock_abilities", []):
				if _built(str(id)) and not out.has(str(id)):
					out.append(str(id))
	return out


## An ability's entry in abilities.json, built or planned (planned ones have only an id, name and description).
func ability_info(id: String) -> Dictionary:
	for key in ["abilities", "planned"]:
		for def: Dictionary in abilities.get(key, []):
			if str(def["id"]) == id:
				return def
	return {}


## Equips two different unlocked abilities and saves. Returns false (and changes nothing) for anything else.
func set_loadout(ids: Array) -> bool:
	if not _valid_loadout(ids):
		return false
	loadout.assign(ids.map(func(v: Variant) -> String: return str(v)))
	save()
	return true


## Pacts the Library has unlocked so far.
func unlocked_pact_ids() -> Array[String]:
	return _pact_ids(true)


## Pacts that exist but are still locked; the Sanctum never offers these.
func locked_pact_ids() -> Array[String]:
	return _pact_ids(false)


func save() -> void:
	if not persist:
		return
	var payload := {
		"version": SAVE_VERSION, "coin": coin, "tiers": tiers, "runs": runs, "wins": wins, "best_room": best_room,
		"loadout": loadout}
	var tmp := _path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		push_warning("manor save: could not write %s" % tmp)
		return
	file.store_string(JSON.stringify(payload))
	file.close()
	DirAccess.rename_absolute(tmp, _path)  # replaces the old save in one step, so a crash cannot half-write it


func load_save() -> void:
	if not FileAccess.file_exists(_path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
	if not parsed is Dictionary:
		push_warning("manor save: %s is unreadable, starting fresh (the bad file is kept as .bad)" % _path)
		DirAccess.rename_absolute(_path, _path + ".bad")
		return
	var d: Dictionary = parsed
	coin = int(d.get("coin", 0))
	runs = int(d.get("runs", 0))
	wins = int(d.get("wins", 0))
	best_room = int(d.get("best_room", 0))
	var saved: Dictionary = d.get("tiers", {})
	for room: Dictionary in rooms():  # ignore rooms or tiers that no longer exist
		var id := str(room["id"])
		tiers[id] = clampi(int(saved.get(id, 0)), 0, (room["tiers"] as Array).size())
	_set_loadout_or_default(d.get("loadout", []))  # after the tiers, which decide what is unlocked


func _built(ability_id: String) -> bool:
	for def: Dictionary in abilities.get("abilities", []):
		if str(def["id"]) == ability_id:
			return true
	return false


func _valid_loadout(ids: Variant) -> bool:
	if not ids is Array or (ids as Array).size() != 2 or str(ids[0]) == str(ids[1]):
		return false
	var open := unlocked_ability_ids()
	return open.has(str(ids[0])) and open.has(str(ids[1]))


## A saved loadout that no longer fits (an ability renamed or removed) falls back to the default in abilities.json.
func _set_loadout_or_default(ids: Variant) -> void:
	var pick: Variant = ids if _valid_loadout(ids) else abilities.get("loadout", [])
	loadout.assign((pick as Array).map(func(v: Variant) -> String: return str(v)))


func _pact_ids(unlocked: bool) -> Array[String]:
	var out: Array[String] = []
	for room: Dictionary in rooms():
		var list: Array = room["tiers"]
		for i in list.size():
			var open: bool = i < tier_of(str(room["id"]))
			if open == unlocked:
				for id in (list[i] as Dictionary).get("unlock_pacts", []):
					out.append(str(id))
	return out
