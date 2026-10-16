extends RefCounted
## Tracer effect: leaves a fading, tinted copy of an animated sprite's current frame behind where it was.
## Used by the Hollow Self's walk and dashes (data "afterimage") and by its echoes.


## Drops one ghost of `sprite`'s current frame. `shift` moves it from where the sprite is now (world units), so a
## fast dash can lay ghosts along the path it just crossed.
static func spawn(
	sprite: AnimatedSprite3D, parent: Node, shift: Vector3, color: Color, life: float, alpha: float
) -> void:
	var tex := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	if tex == null:
		return
	var ghost := Sprite3D.new()
	ghost.texture = tex
	ghost.pixel_size = sprite.pixel_size
	ghost.centered = sprite.centered
	ghost.offset = sprite.offset
	ghost.flip_h = sprite.flip_h
	ghost.shaded = false
	ghost.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	ghost.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ghost.modulate = Color(color.r, color.g, color.b, alpha)
	parent.add_child(ghost)
	var xf := sprite.global_transform
	xf.origin += shift
	ghost.global_transform = xf
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, life)
	tween.tween_callback(ghost.queue_free)
