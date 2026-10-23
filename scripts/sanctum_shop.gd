extends Node
## The butler's ghost in the Sanctum: a shop for the coin carried this run (data/vendor.json, docs/MANOR.md). The
## stock, the prices and what each item does live here; vendor_menu.gd only draws it. The restored Servants' Quarters
## tiers (meta.vendor_perks) unlock items, add stock and cut prices. The same panel sends the coin you carry home;
## coin you keep stays at risk until a victory banks it or death loses it. The pact reroll is sold in the pact panel.

const SpriteFactory := preload("res://scripts/sprite_factory.gd")
const VendorMenu := preload("res://scripts/vendor_menu.gd")

const DATA := "res://data/vendor.json"
const REROLL := "reroll"

var slice: Node3D
var menu: CanvasLayer  # vendor_menu.gd (the balance bot swaps in a stub with the same open())
var data: Dictionary = {}
var bought: Array[String] = []  # item ids, in the order bought, for the run log

var _items: Dictionary = {}  # id -> item
var _stock: Dictionary = {}  # id -> how many are left (only unlocked items)
var _price_mult := 1.0
var _buffs: Array[Dictionary] = []  # {name, effects, rooms}: rooms left to enter before it wears off


func setup(p_slice: Node3D, perks: Dictionary) -> void:
	slice = p_slice
	data = SpriteFactory.load_json(DATA)
	_price_mult = float(perks.get("price", 1.0))
	var unlock: Array = perks.get("unlock", [])
	for item: Dictionary in data["items"]:
		var id := str(item["id"])
		_items[id] = item
		if not bool(item.get("locked", false)) or unlock.has(id):
			_stock[id] = int(item["stock"]) + int(perks.get("stock", 0))
	menu = VendorMenu.new()
	add_child(menu)


## Opens the shop and returns once the player walks on to the altar.
func visit() -> void:
	menu.open(self)
	await menu.closed


## The items shown in the shop panel, locked ones included (the reroll is sold in the pact panel instead).
func shelf() -> Array[String]:
	var out: Array[String] = []
	for item: Dictionary in data["items"]:
		if not bool(item.get(REROLL, false)):
			out.append(str(item["id"]))
	return out


func item(id: String) -> Dictionary:
	return _items.get(id, {})


func price(id: String) -> int:
	return maxi(roundi(float(item(id).get("price", 0)) * _price_mult), 1)


func is_locked(id: String) -> bool:
	return not _stock.has(id)


func left(id: String) -> int:
	return int(_stock.get(id, 0))


func can_buy(id: String) -> bool:
	return left(id) > 0 and slice.purse.carried >= price(id)


## Pays for one `id` and gives its effect at once; false if it is locked, sold out or too dear.
func buy(id: String) -> bool:
	if not can_buy(id) or not slice.purse.spend(price(id)):
		return false
	_stock[id] = left(id) - 1
	bought.append(id)
	var it := item(id)
	if it.has("heal"):
		slice.hero.heal(slice.hero.max_health * float(it["heal"]))
	if it.has("sanity"):
		slice.sanity.restore(float(it["sanity"]))
	if it.has("effects"):
		slice._apply_effects(it["effects"])
		slice.apply_mods()
		var rooms := int(it.get("rooms", 1)) + 1  # +1: entering the next room counts down from the Sanctum
		_buffs.append({"name": it["name"], "effects": it["effects"], "rooms": rooms})
	return true


## Sends everything carried home to the Manor; returns how much.
func bank() -> int:
	var sent: int = slice.purse.bank()
	slice.meta.add_coin(sent)
	return sent


## The pact panel's reroll button: {} when the butler does not offer one (locked or used up), else its text and
## whether it can be paid for.
func reroll_offer() -> Dictionary:
	if left(REROLL) <= 0:
		return {}
	return {"text": "%s    %d coin" % [str(item(REROLL)["name"]), price(REROLL)], "ok": can_buy(REROLL)}


## Called as each room is entered: a bought buff lasts its rooms, then its mods are taken back off.
func room_entered() -> void:
	for buff in _buffs.duplicate():
		buff["rooms"] = int(buff["rooms"]) - 1
		if int(buff["rooms"]) > 0:
			continue
		_buffs.erase(buff)
		var undo := {}
		var fx: Dictionary = buff["effects"]
		for key: String in fx:
			undo[key] = -float(fx[key]) if slice.ADDITIVE_MODS.has(key) else 1.0 / float(fx[key])
		slice._apply_effects(undo)
		slice.apply_mods()


## Names of the bought buffs still working, for the HUD.
func active_buffs() -> Array[String]:
	var out: Array[String] = []
	for buff in _buffs:
		out.append(str(buff["name"]))
	return out
