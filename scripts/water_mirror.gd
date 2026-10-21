extends Node3D
## A planar mirror for still water at height `level`: a second camera, the main camera reflected under the surface,
## renders the room into a SubViewport, and the water's shader (still_water.gdshader) shows that image. Lives in the
## run room's root, so it goes when the room is rebuilt. Rendered at `SCALE` of the screen to keep it cheap.

const SCALE := 0.5

var level := 0.0
var _view: SubViewport
var _cam: Camera3D


func _ready() -> void:
	_view = SubViewport.new()
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_view.msaa_3d = Viewport.MSAA_DISABLED
	add_child(_view)
	_cam = Camera3D.new()
	_view.add_child(_cam)
	_cam.current = true
	_follow()


func texture() -> ViewportTexture:
	return _view.get_texture()


func _process(_delta: float) -> void:
	_follow()


## The main camera reflected in the plane y = level: position and view direction mirrored, same lens.
func _follow() -> void:
	var main := get_viewport().get_camera_3d()
	if main == null or main == _cam:
		return
	var size := Vector2i(get_viewport().get_visible_rect().size * SCALE)
	if _view.size != size:
		_view.size = size
	_cam.fov = main.fov
	_cam.near = main.near
	_cam.far = main.far
	var t := main.global_transform
	var flip := Vector3(1.0, -1.0, 1.0)
	var eye := t.origin * flip + Vector3(0.0, 2.0 * level, 0.0)
	var ahead := -t.basis.z * flip
	var up := t.basis.y * flip
	_cam.global_transform = Transform3D(Basis.looking_at(ahead, up), eye)
