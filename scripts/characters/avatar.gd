class_name Avatar
extends Node3D
## A real, rigged human built with MPFB (MakeHuman) in Blender: male or female body with
## body-type sliders (Muscle, Slim, Heavy, Huge), a costume painted by body region in the
## costume shader, and Mixamo animations retargeted onto it. Heroes, the gang and the city's
## residents all use this.

const REGIONS := ["face", "scalp", "neck", "torso", "hips", "upperarm", "forearm", "hands", "thighs", "shins", "feet", "mask", "eyes"]
const BODY_SHAPES := ["Muscle", "Slim", "Heavy", "Huge"]
const SKIN_TONES := [Color(0.98, 0.84, 0.72), Color(0.93, 0.74, 0.6), Color(0.8, 0.58, 0.42), Color(0.62, 0.42, 0.28), Color(0.45, 0.3, 0.2), Color(0.32, 0.2, 0.13)]
const HAIR := [Color(0.08, 0.06, 0.05), Color(0.25, 0.15, 0.08), Color(0.55, 0.35, 0.15), Color(0.85, 0.7, 0.4), Color(0.6, 0.15, 0.08), Color(0.75, 0.75, 0.78)]

## Each animation file becomes a library; its first clip plays under this short name.
const ANIMS := {
	"idle": "idle", "idle_alt": "idle_alt", "idle_fight": "idle_fight", "walk": "walk", "run": "run",
	"strafe_left": "strafe_left", "strafe_right": "strafe_right", "jump": "jump", "fall": "fall",
	"knock_down": "knock_down", "get_up": "get_up", "stand_up": "stand_up", "ground_slam": "ground_slam",
	"backflip": "backflip", "wall_flip": "wall_flip", "sprint_roll": "sprint_roll", "cheer": "cheer_fist_pump",
	"thumbs_up": "thumbs_up", "clap": "clap", "rescue": "rescue_cpr", "shake_off": "shake_off",
	"crouch_down": "crouch_down", "crouch_up": "crouch_up", "limp": "limp_walk",
}

static var _shader: Shader
static var _outline: Shader
static var _scenes := {}
static var _libraries := {}

const HAIR_STYLES := ["none", "crop", "mohawk", "afro", "long", "ponytail", "bun"]
const PIECES := ["boots", "gloves", "belt", "shoulders", "cape"]

var gender := "male"
var look: Dictionary = {}
var mesh: MeshInstance3D
var attachments := {}
var skeleton: Skeleton3D
var player: AnimationPlayer
var current := ""
var aim_right: ArmAim
var aim_left: ArmAim
var _model: Node3D
var _mat: ShaderMaterial
var _clip := {}
var _hands := {}
var _frozen := false


## look keys: body (Dictionary shape -> 0..1), height (scale), skin, hair, costume
## (region -> Color), patterns (region -> int), accent, emblem (bool), emblem_color, glow_color.
func build(g: String, l: Dictionary) -> void:
	gender = g
	look = l
	var path := "res://assets/characters/hero_%s.glb" % g
	if not _scenes.has(path):
		_scenes[path] = load(path)
	_model = (_scenes[path] as PackedScene).instantiate()
	add_child(_model)
	_find(_model)
	var h := float(look.get("height", 1.0))
	_model.scale = Vector3.ONE * h
	_apply_material()
	apply_body(look.get("body", {}))
	_setup_animation()
	if skeleton:
		aim_right = ArmAim.new()
		aim_right.side = "Right"
		skeleton.add_child(aim_right)
		aim_left = ArmAim.new()
		aim_left.side = "Left"
		skeleton.add_child(aim_left)


## A node that follows a bone ("RightHand", "Head", ...), for glows, muzzles and props.
func bone_node(bone: String) -> Node3D:
	if _hands.has(bone):
		return _hands[bone]
	var ba := BoneAttachment3D.new()
	ba.bone_name = bone
	skeleton.add_child(ba)
	_hands[bone] = ba
	return ba


## Points an arm at a world direction; amount 0 hands it back to the animation.
func aim_arm(right: bool, dir: Vector3, amount: float) -> void:
	var a := aim_right if right else aim_left
	if a == null:
		return
	a.target_dir = dir
	a.amount = amount


## Freezes the pose in place (ice, stuns).
func freeze(on: bool) -> void:
	if player == null or _frozen == on:
		return
	_frozen = on
	player.speed_scale = 0.0 if on else 1.0


func _find(n: Node) -> void:
	if n is MeshInstance3D:
		var nm := String(n.name)
		var at := nm.find("att_")
		if at >= 0:
			# att_male_hair_mohawk -> hair_mohawk
			attachments[nm.substr(at + 4).split("_", true, 1)[1]] = n
		elif mesh == null:
			mesh = n
	if n is Skeleton3D and skeleton == null:
		skeleton = n
	for c in n.get_children():
		_find(c)


func apply_body(body: Dictionary) -> void:
	var meshes: Array = [mesh]
	meshes.append_array(attachments.values())
	for m in meshes:
		var mi := m as MeshInstance3D
		for s in BODY_SHAPES:
			var idx := mi.find_blend_shape_by_name(s)
			if idx >= 0:
				mi.set_blend_shape_value(idx, float(body.get(s, 0.0)))


func _apply_material() -> void:
	if _shader == null:
		_shader = load("res://assets/shaders/costume.gdshader")
		_outline = Shader.new()
		_outline.code = Comic.OUTLINE_SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	var o := ShaderMaterial.new()
	o.shader = _outline
	o.set_shader_parameter("thickness", 0.011)
	o.set_shader_parameter("box_mode", false)
	_mat.next_pass = o
	mesh.material_override = _mat
	apply_costume()


## Pushes look["costume"] and friends into the shader. Unset regions fall back to skin/hair.
func apply_costume() -> void:
	var skin: Color = look.get("skin", SKIN_TONES[1])
	var hair: Color = look.get("hair", HAIR[0])
	var costume: Dictionary = look.get("costume", {})
	var pats: Dictionary = look.get("patterns", {})
	var colors: Array[Color] = []
	var patterns: Array[float] = []
	for r in REGIONS:
		var c: Color = skin
		if r == "scalp":
			c = hair
		elif r == "eyes":
			c = Color(0.3, 0.45, 0.25)
		elif r == "mask":
			c = costume.get("mask", skin)
		if costume.has(r):
			c = costume[r]
		colors.append(c)
		patterns.append(float(pats.get(r, 0)))
	_mat.set_shader_parameter("colors", colors)
	_mat.set_shader_parameter("patterns", patterns)
	_mat.set_shader_parameter("accent", look.get("accent", Color(1.0, 0.8, 0.1)))
	_mat.set_shader_parameter("emblem", 1.0 if look.get("emblem", false) else 0.0)
	_mat.set_shader_parameter("emblem_color", look.get("emblem_color", Color(1.0, 0.8, 0.1)))
	_mat.set_shader_parameter("glow_color", look.get("glow_color", Color(1.0, 0.5, 0.1)))
	_mat.set_shader_parameter("glow", float(look.get("glow", 0.0)))
	_apply_attachments()


## Hair style and costume pieces: look["hair_style"] picks a style, look["pieces"] maps
## boots / gloves / belt / shoulders / cape to a color (missing = not worn).
func _apply_attachments() -> void:
	var style: String = look.get("hair_style", "crop")
	var pieces: Dictionary = look.get("pieces", {})
	var hair: Color = look.get("hair", HAIR[0])
	for key in attachments:
		var mi: MeshInstance3D = attachments[key]
		var on := false
		var color := hair
		if String(key).begins_with("hair_"):
			on = key == "hair_" + style
		elif pieces.has(key):
			on = true
			color = pieces[key]
		mi.visible = on
		if on:
			mi.material_override = Comic.material(color, true, false, 0.009)


func set_flash(on: bool, color := Color(0.9, 0.2, 0.2)) -> void:
	_mat.set_shader_parameter("flash", color if on else Color.BLACK)


## A steady glow over the whole body (boss rage, ice) on top of flashes.
func set_glow(amount: float, color: Color) -> void:
	_mat.set_shader_parameter("glow_color", color)
	_mat.set_shader_parameter("glow", amount)


func _setup_animation() -> void:
	player = AnimationPlayer.new()
	player.name = "AvatarAnimations"
	_model.add_child(player)
	player.root_node = NodePath("..")
	for key in ANIMS:
		var file: String = ANIMS[key]
		var lib := _library(file)
		if lib == null:
			continue
		if not player.has_animation_library(file):
			player.add_animation_library(file, lib)
		var names := lib.get_animation_list()
		if not names.is_empty():
			_clip[key] = "%s/%s" % [file, names[0]]
	play("idle", 0.0)


static func _library(file: String) -> AnimationLibrary:
	if _libraries.has(file):
		return _libraries[file]
	var path := "res://assets/animations/%s.fbx" % file
	var lib: AnimationLibrary = null
	if ResourceLoader.exists(path):
		lib = load(path) as AnimationLibrary
	if lib:
		# Mixamo toe curls come out pointing up on these feet; the rest pose is flat, so drop them.
		for an in lib.get_animation_list():
			var a := lib.get_animation(an)
			for t in range(a.get_track_count() - 1, -1, -1):
				var tp := String(a.track_get_path(t))
				if tp.ends_with(":LeftToes") or tp.ends_with(":RightToes"):
					a.remove_track(t)
	_libraries[file] = lib
	return lib


func has_anim(key: String) -> bool:
	return _clip.has(key)


func play(key: String, blend := 0.2, speed := 1.0) -> void:
	if not _clip.has(key) or player == null:
		return
	if _frozen:
		return
	if current == key and player.is_playing():
		player.speed_scale = speed
		return
	current = key
	player.speed_scale = 1.0
	player.play(_clip[key], blend, speed)


## Plays a one-shot (cheer, rescue, get up) then returns to `after`.
func play_once(key: String, after := "idle", blend := 0.15, speed := 1.0) -> void:
	if not _clip.has(key) or player == null:
		return
	current = key
	player.speed_scale = 1.0
	player.play(_clip[key], blend, speed)
	await player.animation_finished
	if is_inside_tree() and current == key:
		play(after)


static func random_civilian_look(rng: RandomNumberGenerator) -> Dictionary:
	var skin: Color = SKIN_TONES[rng.randi_range(0, SKIN_TONES.size() - 1)]
	var shirt := Color.from_hsv(rng.randf(), rng.randf_range(0.2, 0.7), rng.randf_range(0.45, 0.9))
	var pants := Color.from_hsv(rng.randf_range(0.55, 0.7), rng.randf_range(0.1, 0.5), rng.randf_range(0.15, 0.5)) if rng.randf() < 0.7 else Color(0.75, 0.65, 0.45)
	var shoes := Color.from_hsv(rng.randf(), rng.randf_range(0.0, 0.4), rng.randf_range(0.1, 0.9))
	var long_sleeves := rng.randf() < 0.5
	var costume := {"torso": shirt, "upperarm": shirt, "hips": pants, "thighs": pants, "shins": pants, "feet": shoes}
	if long_sleeves:
		costume["forearm"] = shirt
	return {
		"body": {"Muscle": rng.randf_range(0.0, 0.4), "Slim": rng.randf_range(0.0, 0.6), "Heavy": rng.randf_range(0.0, 0.7) * float(rng.randf() < 0.5)},
		"height": rng.randf_range(0.92, 1.05),
		"skin": skin,
		"hair": HAIR[rng.randi_range(0, HAIR.size() - 1)],
		"costume": costume,
		"patterns": {"torso": 1 if rng.randf() < 0.2 else 0},
		"accent": shirt.darkened(0.35),
		"hair_style": ["crop", "crop", "afro", "long", "ponytail", "bun", "none"][rng.randi_range(0, 6)],
		"pieces": {"boots": shoes} if rng.randf() < 0.3 else {},
	}


static func hero_look(power: String) -> Dictionary:
	var info: Dictionary = Game.POWER_SETS[power]
	var suit: Color = info["suit"]
	var trim: Color = info["trim"]
	return {
		"body": {"Muscle": 0.6},
		"height": 1.0,
		"skin": SKIN_TONES[Game.rng.randi_range(0, SKIN_TONES.size() - 1)],
		"hair": HAIR[Game.rng.randi_range(0, HAIR.size() - 1)],
		"costume": {"torso": suit, "hips": trim, "upperarm": suit, "forearm": suit, "hands": trim, "thighs": suit, "shins": trim, "feet": trim, "neck": suit, "mask": trim},
		"patterns": {"torso": 0},
		"accent": trim,
		"emblem": true,
		"emblem_color": trim,
		"glow_color": info["glow"],
		"hair_style": ["crop", "mohawk", "long", "ponytail"][Game.rng.randi_range(0, 3)],
		"pieces": {"boots": trim, "gloves": trim, "belt": trim, "cape": suit.darkened(0.25)},
	}
