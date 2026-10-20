extends Node3D
## The Training Yard's Blood Basin: stand by it and press interact to choose the two abilities you carry into the
## cellar (loadout_menu.gd). Always there, whatever the Yard's tier. Placeholder 3D primitives like the stations.

const ROOM_ID := "loadout"  # manor.gd tells it apart from the restorable stations by this id

var room_id := ROOM_ID
var title := "The Blood Basin"
var radius := 0.8  # how far the hero is kept away from its centre


func _ready() -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.42, 0.4, 0.46)
	stone.roughness = 0.9
	_add(_box_mesh(Vector3(0.6, 0.9, 0.6)), stone, Vector3(0.0, 0.45, 0.0))
	_add(_box_mesh(Vector3(1.0, 0.15, 1.0)), stone, Vector3(0.0, 0.07, 0.0))
	var bowl := CylinderMesh.new()
	bowl.top_radius = 0.75
	bowl.bottom_radius = 0.45
	bowl.height = 0.3
	_add(bowl, stone, Vector3(0.0, 1.05, 0.0))
	var pool := CylinderMesh.new()
	pool.top_radius = 0.64
	pool.bottom_radius = 0.64
	pool.height = 0.02
	var blood := StandardMaterial3D.new()
	blood.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blood.albedo_color = Color(0.55, 0.03, 0.08)
	_add(pool, blood, Vector3(0.0, 1.19, 0.0))
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 1.6, 0.5)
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


func _box_mesh(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


func _add(mesh: Mesh, mat: Material, at: Vector3) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.position = at
	add_child(node)
