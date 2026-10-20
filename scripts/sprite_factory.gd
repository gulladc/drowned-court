extends RefCounted
## Shared helpers for building sprites from sheet PNG + JSON pairs and standing them on the floor.
## Use as: const SpriteFactory := preload("res://scripts/sprite_factory.gd")

const PIXELS_PER_METER := 32.0
# Sprites lean back slightly so they face the tilted camera instead of looking squashed.
const SPRITE_LEAN_DEG := 18.0


static func load_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		return parsed
	push_error("could not read JSON: %s" % path)
	return {}


## Stands a sprite on the floor and returns the root node whose origin is its feet.
## The sprite stays centered (no offset math) and is raised by half its height inside a
## "lean" pivot at the feet, so the lean tilts it about its feet and shadows start there.
static func stand_sprite(sprite: SpriteBase3D, height_px: int, shaded: bool) -> Node3D:
	sprite.pixel_size = 1.0 / PIXELS_PER_METER
	sprite.centered = true
	sprite.shaded = shaded
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD  # hard pixel edges, and shadows follow the silhouette
	sprite.position = Vector3(0.0, height_px / PIXELS_PER_METER / 2.0, 0.0)
	var lean := Node3D.new()
	lean.rotation_degrees.x = -SPRITE_LEAN_DEG
	lean.add_child(sprite)
	var root := Node3D.new()
	root.add_child(lean)
	return root


## A still sprite standing on the floor at `scale` times the usual pixel size (32 px per metre), lit by the scene.
static func upright(tex: Texture2D, scale := 1.0) -> Node3D:
	var s := Sprite3D.new()
	s.texture = tex
	var root := stand_sprite(s, tex.get_height(), true)
	s.pixel_size *= scale
	s.position.y *= scale
	return root


## A still sprite lying flat on the floor (rugs, dust, papers), its top edge to the north. `lift` keeps stacked
## pieces from flickering into each other.
static func flat(tex: Texture2D, scale := 1.0, lift := 0.01) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = scale / PIXELS_PER_METER
	s.shaded = true
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.rotation_degrees.x = -90.0
	s.position.y = lift
	return s


static func make_animated(sheet_name: String) -> AnimatedSprite3D:
	var meta := load_json("res://assets/sprites/%s.json" % sheet_name)
	var tex := load("res://assets/sprites/%s" % meta["image"]) as Texture2D
	var s := AnimatedSprite3D.new()
	s.sprite_frames = build_frames(tex, meta)
	s.set_meta("frame_h", int(meta["frame_h"]))
	var first: StringName = s.sprite_frames.get_animation_names()[0]
	s.play(&"idle_e" if s.sprite_frames.has_animation(&"idle_e") else first)
	return s


static func build_frames(tex: Texture2D, meta: Dictionary) -> SpriteFrames:
	var frames := SpriteFrames.new()
	frames.remove_animation("default")
	var fw := int(meta["frame_w"])
	var fh := int(meta["frame_h"])
	var anims: Dictionary = meta["animations"]
	for anim_name in anims:
		var a: Dictionary = anims[anim_name]
		frames.add_animation(anim_name)
		frames.set_animation_speed(anim_name, float(a["fps"]))
		frames.set_animation_loop(anim_name, bool(a["loop"]))
		for i in range(int(a["frames"])):
			var atlas := AtlasTexture.new()
			atlas.atlas = tex
			atlas.region = Rect2(i * fw, int(a["row"]) * fh, fw, fh)
			frames.add_frame(anim_name, atlas)
	return frames


## Seconds one play-through of an animation takes.
static func anim_duration(sprite: AnimatedSprite3D, anim: StringName) -> float:
	var frames := sprite.sprite_frames
	return frames.get_frame_count(anim) / maxf(frames.get_animation_speed(anim), 0.001)
