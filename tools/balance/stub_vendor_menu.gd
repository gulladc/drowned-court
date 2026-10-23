extends CanvasLayer
## Stand-in for the butler's shop panel in bot runs: shops by policy, then walks on at once.
## policy: "bank" (buy nothing, send it all home: the old Sanctum), "buy" (a draught when hurt, a candle when the mind
## is slipping, the tonic whenever it is stocked, then bank the rest), "keep" (buy nothing, bank nothing).

signal closed

var policy := "bank"


func is_open() -> bool:
	return false


func open(shop: Node) -> void:
	if policy == "buy":
		var hero: Node3D = shop.slice.hero
		if hero.health < hero.max_health * 0.6:
			shop.buy("draught")
		if shop.slice.sanity.value < 60.0:
			shop.buy("votive")
		shop.buy("tonic")
	if policy != "keep":
		shop.bank()
	closed.emit.call_deferred()
