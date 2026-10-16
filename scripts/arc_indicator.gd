extends RefCounted
## Builds a floor wedge (see assets/shaders/arc.gdshader) for swing arcs and enemy cone telegraphs.


## Returns a MeshInstance3D at the origin whose local +X is the facing direction. Its material
## is a ShaderMaterial: set "progress", "flash" and "edge_alpha" on it as needed.
static func make(
		reach: float, arc_degrees: float, tint: Color, fill_strength: float, edge_alpha: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * reach * 2.0
	quad.orientation = PlaneMesh.FACE_Y
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/arc.gdshader") as Shader
	mat.set_shader_parameter("reach", reach)
	mat.set_shader_parameter("half_arc", deg_to_rad(arc_degrees / 2.0))
	mat.set_shader_parameter("tint", tint)
	mat.set_shader_parameter("fill_strength", fill_strength)
	mat.set_shader_parameter("edge_alpha", edge_alpha)
	var mesh := MeshInstance3D.new()
	mesh.mesh = quad
	mesh.material_override = mat
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.position = Vector3(0.0, 0.04, 0.0)
	return mesh

