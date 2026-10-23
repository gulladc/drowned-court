extends CanvasLayer
## Stand-in for the pact menu in bot runs: picks a pact by policy and applies it at once.
## policy: "none" (take no pact), "random" (a random offered pact the mind can bear), or a pact id (forced: taken from
## the whole pool whatever was offered, so every pact can be benchmarked on its own).

var policy := "random"
var slice: Node3D
var taken := ""


func offer(pacts: Array, sanity: RefCounted, can_unmoor := false, _reroll := {}) -> void:
	var pick: Dictionary = {}
	if policy == "random":
		var options: Array = []
		for p: Dictionary in pacts:
			if sanity.effective_loss(float(p["sanity_cost"])) < sanity.value or can_unmoor:
				options.append(p)
		if not options.is_empty():
			pick = options[randi() % options.size()]
	elif policy != "none":
		for p: Dictionary in slice.pact_pool:
			if str(p["id"]) == policy:
				pick = p
	taken = str(pick.get("id", "none"))
	slice._on_pact_chosen.call_deferred(pick)
