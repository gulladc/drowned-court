extends Node3D
## Coin lying on the floor. Each piece drifts toward the hero when close, and flies to them once the room is cleared
## (`pull_all`), so nothing is lost in a room you have already won. Emits `collected` with the coin's value.

signal collected(value: int, at: Vector3)

const SpriteFactory := preload("res://scripts/sprite_factory.gd")

const COIN_SIZE_M := 0.45
const MAGNET_RADIUS := 2.8
const MAGNET_SPEED := 9.0
const PULL_SPEED := 14.0
const COLLECT_RADIUS := 0.6

var hero: Node3D

var _coins: Array[Node3D] = []
var _pulling := false
var _texture: Texture2D


func _ready() -> void:
	_texture = load("res://assets/vfx/coin.png") as Texture2D


func spawn(pos: Vector3, value: int) -> void:
	var sprite := Sprite3D.new()
	sprite.texture = _texture
	var visual := SpriteFactory.stand_sprite(sprite, _texture.get_height(), false)
	sprite.pixel_size = COIN_SIZE_M / float(_texture.get_width())
	sprite.position.y = _texture.get_height() * sprite.pixel_size / 2.0
	visual.position.y = 0.25
	var coin := Node3D.new()
	coin.position = Vector3(pos.x, 0.0, pos.z)
	coin.add_child(visual)
	coin.set_meta("value", value)
	coin.set_meta("age", randf() * TAU)
	var hop := Vector3(randf_range(-1.0, 1.0), 0.0, randf_range(-1.0, 1.0)).normalized()
	coin.set_meta("kick", hop * randf_range(1.5, 3.0))
	add_child(coin)
	_coins.append(coin)


## Every coin on the floor flies to the hero (the room is won).
func pull_all() -> void:
	_pulling = true


## Forget every coin on the floor (a new room).
func clear() -> void:
	for coin: Node3D in _coins:
		coin.queue_free()
	_coins.clear()
	_pulling = false


func count() -> int:
	return _coins.size()


func _process(delta: float) -> void:
	if hero == null:
		return
	for coin: Node3D in _coins.duplicate():
		var age := float(coin.get_meta("age")) + delta * 6.0
		coin.set_meta("age", age)
		(coin.get_child(0) as Node3D).position.y = 0.25 + 0.06 * sin(age)
		(coin.get_child(0) as Node3D).scale.x = maxf(absf(cos(age * 0.7)), 0.25)  # a slow spin
		var kick: Vector3 = coin.get_meta("kick")
		if kick.length() > 0.05:  # the little hop away from the corpse
			coin.position += kick * delta
			coin.set_meta("kick", kick.move_toward(Vector3.ZERO, delta * 7.0))
		var to_hero: Vector3 = hero.global_position - coin.global_position
		to_hero.y = 0.0
		var dist: float = to_hero.length()
		if dist < COLLECT_RADIUS:
			_coins.erase(coin)
			collected.emit(int(coin.get_meta("value")), coin.global_position)
			coin.queue_free()
		elif _pulling or dist < MAGNET_RADIUS:
			var speed := PULL_SPEED if _pulling else MAGNET_SPEED
			coin.position += to_hero / dist * minf(speed * delta, dist)
