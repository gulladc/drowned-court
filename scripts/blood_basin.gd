extends Node3D
## The Training Yard's Blood Basin: stand by it and press interact to choose the two abilities you carry into the
## cellar (loadout_menu.gd). Always there, whatever the Yard's tier.

const SpriteFactory := preload("res://scripts/sprite_factory.gd")

const ART := "res://assets/props/manor/blood_basin.png"
const ROOM_ID := "loadout"  # manor.gd tells it apart from the restorable stations by this id

var room_id := ROOM_ID
var title := "The Blood Basin"
var radius := 0.8  # how far the hero is kept away from its centre


func _ready() -> void:
	add_child(SpriteFactory.upright(load(ART) as Texture2D, 1.0))
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 1.8, 0.6)
	light.light_color = Color(1.0, 0.2, 0.22)
	light.light_energy = 1.6
	light.omni_range = 3.5
	add_child(light)
	var label := Label3D.new()
	label.text = "THE BLOOD BASIN\nchoose your abilities"
	label.font_size = 36
	label.pixel_size = 0.01
	label.outline_size = 12
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = Color(1.0, 0.6, 0.6)
	label.position = Vector3(0.0, 3.0, -0.2)  # above the bowl, not over it
	add_child(label)
