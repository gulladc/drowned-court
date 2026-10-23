extends RefCounted
## The coin carried through a run. Coin is at risk until it is banked: at the Sanctum you choose to send what you carry
## home to the Manor (or spend it at the butler's shop, or keep it), and a victory banks the rest. Dying (or quitting)
## loses whatever is still carried.

var carried := 0
var earned := 0
var banked := 0
var spent := 0
var lost := 0


func earn(amount: int) -> void:
	carried += amount
	earned += amount


## Pays `amount` from the carried coin; false (and nothing paid) when there is not enough.
func spend(amount: int) -> bool:
	if amount > carried:
		return false
	carried -= amount
	spent += amount
	return true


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
