extends SceneTree
## A bot plays one whole run headlessly and prints one "RESULT {json}" line.
##   godot --headless --path . --fixed-fps 60 -s tools/balance/bot.gd -- seed=1 pact=none skill=0.7 max=1200
## Args: seed (int), pact (none | random | pact id), skill (0..1: chance it dodges each telegraphed attack),
## max (game seconds before the run is called a timeout), start (room id to begin in, e.g. boss), hp (start health x),
## tiers (Manor rooms restored, e.g. library:3,crypt:2; default library:3 = every pact, no perks; none = a fresh Manor;
## full = every room fully restored), abilities (on | off: off fights with the sword and dash only, as before 0.6),
## blood (override Blood tuning for this run, e.g. per_hit:5,drain_per_second:0), label (copied into the result so
## report.py can group runs by it), loadout (two ability ids, e.g. feral_thirst,blood_price; restores the Training
## Yard so they can be equipped), shop (the Sanctum's shop: bank | buy | keep, see stub_vendor_menu.gd; default bank).
## The bot has perfect information (it reads enemy state) so treat results as relative, not as human win rates.

const StubMenus := preload("res://tools/balance/stub_menus.gd")
const StubPactMenu := preload("res://tools/balance/stub_pact_menu.gd")
const StubVendorMenu := preload("res://tools/balance/stub_vendor_menu.gd")

var slice: Node3D
var menus: CanvasLayer
var pact_menu: CanvasLayer
var args := {
	"seed": "1", "pact": "none", "skill": "0.7", "max": "1200", "start": "", "hp": "1.0", "tiers": "library:3",
	"abilities": "on", "blood": "", "label": "", "loadout": "", "shop": "bank",
}

var _t := 0.0
var _hold: Dictionary = {}  # action -> frames left to hold
var _rolled := {}  # instance id -> true/false: does the bot react to this attack or hazard
var _last_hp := 0.0
var _dmg_room := {}
var _room_time := {}
var _min_sanity := 100.0
var _stuck_t := 0.0
var _stuck_pos := Vector3.ZERO
var _unstick := 0.0
var _unstick_dir := Vector2.ZERO
var _kills := 0
var _seen := {}
var _done := false
var _fight_t := 0.0  # seconds with living enemies in the room
var _blood_sum := 0.0  # Blood x seconds over those
var _flush_t := 0.0  # of those, seconds with enough Blood for the dearest ability


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	_run.call_deferred()


func _run() -> void:
	seed(int(args["seed"]))
	var tiers := _parse_tiers(str(args["tiers"]))
	if str(args["loadout"]) != "":  # e.g. loadout=blood_plague,hemorrhage: the Yard is restored so all can be equipped
		tiers["training_yard"] = 3
		Engine.set_meta(&"meta_loadout", Array(str(args["loadout"]).split(",", false)))
	Engine.set_meta(&"meta_tiers", tiers)
	slice = (load("res://scenes/slice.tscn") as PackedScene).instantiate()
	if str(args["start"]) != "":
		slice.set("_start_room", str(args["start"]))
	root.add_child(slice)
	slice.menus.queue_free()
	slice.pact_menu.queue_free()
	menus = StubMenus.new()
	pact_menu = StubPactMenu.new()
	pact_menu.slice = slice
	pact_menu.policy = str(args["pact"])
	slice.add_child(menus)
	slice.add_child(pact_menu)
	slice.menus = menus
	slice.pact_menu = pact_menu
	slice.shop.menu.queue_free()
	var vendor := StubVendorMenu.new()
	vendor.policy = str(args["shop"])
	slice.shop.add_child(vendor)
	slice.shop.menu = vendor
	slice.run_log.enabled = false  # never write the bot's runs into a real log
	for part in str(args["blood"]).split(",", false):  # Blood tuning overrides, e.g. per_hit:5
		var kv := part.split(":")
		if kv.size() == 2:
			slice.abilities.blood.get("_cfg")[kv[0]] = float(kv[1])
	slice.hero.set_process_priority(0)
	_last_hp = slice.hero.health
	if float(args["hp"]) != 1.0:
		slice.hero.set_max_health(slice.hero.max_health * float(args["hp"]))
		slice.hero.health = slice.hero.max_health
	slice.hero.set("_mouse_aiming", false)
	await create_timer(0.2).timeout
	slice.hero.set("_mouse_aiming", false)
	var node := Node.new()
	node.name = "Bot"
	node.process_priority = -100  # act before the hero reads input, so "just pressed" lands this frame
	node.set_script(load("res://tools/balance/bot_brain.gd"))
	node.set("bot", self)
	root.add_child(node)


func _parse_tiers(text: String) -> Dictionary:
	if text == "full":
		return {"library": 3, "chapel": 3, "crypt": 3}
	var tiers := {}
	for part in text.split(",", false):
		var kv := part.split(":")
		if kv.size() == 2:
			tiers[kv[0]] = int(kv[1])
	return tiers


func skill() -> float:
	return float(args["skill"])


func abilities_on() -> bool:
	return str(args["abilities"]) != "off"


func finish(outcome: String) -> void:
	if _done:
		return
	_done = true
	var hero: Node3D = slice.hero
	var fs = slice.director.final_stand
	var out := {
		"seed": int(args["seed"]), "pact": pact_menu.taken if pact_menu.taken != "" else "none",
		"policy": str(args["pact"]), "skill": skill(), "outcome": outcome, "room": slice.room_index + 1,
		"time": snappedf(_t, 0.1), "hp_end": snappedf(hero.health, 0.1), "sanity_end": snappedf(slice.sanity.value, 0.1),
		"sanity_min": snappedf(_min_sanity, 0.1), "stand": fs.used, "kills": _kills,
		"dmg_by_room": _round_all(_dmg_room), "time_by_room": _round_all(_room_time), "source": "bot",
		"tiers": str(args["tiers"]), "coin_earned": slice.purse.earned, "coin_banked": slice.purse.banked,
		"coin_lost": slice.purse.lost, "coin_spent": slice.purse.spent, "bought": slice.shop.bought,
		"shop": str(args["shop"]), "abilities": str(args["abilities"]), "blood": str(args["blood"]),
		"label": str(args["label"]), "blood_avg": snappedf(_blood_sum / maxf(_fight_t, 0.01), 0.1),
		"blood_flush_pct": snappedf(_flush_t / maxf(_fight_t, 0.01) * 100.0, 0.1),
	}
	slice.run_log.finish(outcome, hero.health, hero.max_health, slice.sanity.value)
	for key in [
		"sanity_before_pact", "sanity_at_room_start", "hp_pct_at_room_start", "potions", "stand_won", "max_hp",
		"abilities_used", "shapes",
	]:
		out[key] = slice.run_log.data.get(key)
	if outcome == "timeout":  # where everyone was, to find what got stuck
		var at: Array = [[snappedf(hero.global_position.x, 0.1), snappedf(hero.global_position.z, 0.1)]]
		for e: Node3D in slice.enemies:
			at.append([str(e.data["id"]), snappedf(e.global_position.x, 0.1), snappedf(e.global_position.z, 0.1), e.state])
		out["stuck"] = at
	print("RESULT ", JSON.stringify(out))
	quit()


func _round_all(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[k] = snappedf(float(d[k]), 0.1)
	return out


func tick(delta: float) -> void:
	_t += delta
	var hero: Node3D = slice.hero
	if hero.health < _last_hp:
		var room := str(slice.room_index + 1)
		_dmg_room[room] = float(_dmg_room.get(room, 0.0)) + (_last_hp - hero.health)
	_last_hp = hero.health
	_min_sanity = minf(_min_sanity, slice.sanity.value)
	if not slice.enemies.is_empty():
		var blood = slice.abilities.blood
		var dearest := 0.0
		for slot in slice.abilities.loadout.size():
			dearest = maxf(dearest, float(slice.abilities.slot_def(slot)["cost"]))
		_fight_t += delta
		_blood_sum += float(blood.value) * delta
		if float(blood.value) >= dearest:
			_flush_t += delta
	var rkey := str(slice.room_index + 1)
	_room_time[rkey] = float(_room_time.get(rkey, 0.0)) + delta
	for e in slice.enemies:
		if is_instance_valid(e) and e.state != 4:
			_seen[e.get_instance_id()] = true
	for id in _seen.keys():
		if not is_instance_valid(instance_from_id(id)) or (instance_from_id(id) as Node).get("state") == 4:
			_seen.erase(id)
			_kills += 1
	if not menus.result.is_empty():
		var title: String = menus.result["title"]
		finish("victory" if title == "VICTORY" else ("unmoored" if title == "UNMOORED" else "death"))
	elif _t >= float(args["max"]):
		finish("timeout")
