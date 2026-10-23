extends SceneTree
## Headless checks of the butler's shop in the Sanctum (scripts/sanctum_shop.gd, data/vendor.json):
##   godot --headless --path . --fixed-fps 60 -s tools/shop_sim.gd
## Buying pays from the carried coin and heals / restores sanity, locked items need the Servants' Quarters, the tonic
## lasts one room past the Sanctum, banking sends the rest home, kept coin stays carried, and the pact reroll replaces
## the cards. Prints PASS / FAIL per check.

const Shop := preload("res://scripts/sanctum_shop.gd")

var _fails := 0


func _init() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool) -> void:
	print("%s  %s" % ["PASS" if ok else "FAIL", label])
	if not ok:
		_fails += 1


func _slice(tiers: Dictionary) -> Node3D:
	Engine.set_meta(&"meta_tiers", tiers)
	var slice: Node3D = (load("res://scenes/slice.tscn") as PackedScene).instantiate()
	slice.force_shape = "hall"
	root.add_child(slice)
	await create_timer(0.3).timeout
	slice._wave_timer = 9999.0
	return slice


func _run() -> void:
	var slice := await _slice({})
	var shop: Node = slice.shop
	_check("fresh Manor: tonic and reroll locked", shop.is_locked("tonic") and shop.is_locked("reroll"))
	_check("fresh Manor: no reroll button", shop.reroll_offer().is_empty())
	_check("no coin: cannot buy", not shop.buy("draught"))
	slice.purse.earn(60)
	slice.hero.health = 20.0
	var hp: float = slice.hero.health
	_check("draught bought for 25", shop.buy("draught") and slice.purse.carried == 35 and slice.purse.spent == 25)
	_check("draught heals 35%", is_equal_approx(slice.hero.health, hp + slice.hero.max_health * 0.35))
	_check("one draught per visit", not shop.buy("draught"))
	slice.sanity.value = 50.0
	_check("votive bought", shop.buy("votive") and slice.purse.carried == 15)
	_check("votive restores 25 sanity", is_equal_approx(slice.sanity.value, 75.0))
	_check("locked tonic cannot be bought", not shop.buy("tonic"))
	var manor_before: int = slice.meta.coin
	_check("bank sends 15 home", shop.bank() == 15 and slice.purse.carried == 0 and slice.purse.banked == 15)
	_check("banked coin reaches the Manor", slice.meta.coin == manor_before + 15)
	slice.queue_free()
	await process_frame

	slice = await _slice({"servants": 3})
	shop = slice.shop
	_check("tier 3: tonic and reroll unlocked", not shop.is_locked("tonic") and not shop.is_locked("reroll"))
	_check("tier 3: two of each", shop.left("draught") == 2 and shop.left("reroll") == 2)
	_check("tier 3: a quarter off (25 -> 19)", shop.price("draught") == 19)
	slice.purse.earn(100)
	var dmg: float = slice.mods["damage"]
	_check("tonic bought", shop.buy("tonic"))
	_check("tonic: +25% damage", is_equal_approx(slice.mods["damage"], dmg * 1.25))
	var sanctum: int = slice.run_order.find("sanctum")
	slice._enter_room(sanctum + 1)
	_check("tonic still on in the next room", is_equal_approx(slice.mods["damage"], dmg * 1.25))
	shop.room_entered()  # as if one more room were entered
	_check("tonic wears off after it", is_equal_approx(slice.mods["damage"], dmg))
	var carried: int = slice.purse.carried
	var none: Array[String] = []
	slice._offer_pacts(none)
	var first: Array = slice._offered.duplicate()
	slice._on_pact_reroll()
	var same := 0
	for p in slice._offered:
		if first.has(p):
			same += 1
	_check("reroll paid", slice.purse.carried == carried - shop.price("reroll"))
	_check("reroll replaces the cards (%d kept)" % same, same == 0 or slice.pact_pool.size() < 6)
	_check("kept coin stays carried", slice.purse.carried > 0 and slice.purse.banked == 0)
	slice.get_tree().paused = false
	print("shop_sim: %d failed" % _fails)
	quit()
