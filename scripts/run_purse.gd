extends RefCounted
## The coin carried through a run. Coin is at risk until it is banked: the Sanctum sends what you carry home to the
## Manor, and a victory banks the rest. Dying (or quitting) loses whatever is still carried.

var carried := 0
var earned := 0
var banked := 0
var lost := 0


func earn(amount: int) -> void:
	carried += amount
	earned += amount


## Sends the carried coin home; returns how much.
func bank() -> int:
	var amount := carried
	banked += amount
	carried = 0
	return amount


## The run ended without banking: returns how much was lost.
func lose() -> int:
	var amount := carried
	lost += amount
	carried = 0
	return amount
