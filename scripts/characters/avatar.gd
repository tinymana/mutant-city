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
	"idle": "idle", "idle_alt": "idle_alt", "idle_fight": "idle", "walk": "walk", "run": "run",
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
## Keep every hair style and costume piece loaded (the character creator needs to swap
## them). Off for everyone else, so unused pieces are dropped and cost nothing.
var editable := false
var mesh: MeshInstance3D
var attachments := {}
var skeleton: Skeleton3D
var player: AnimationPlayer
var current := ""
var aim_right: ArmAim
var aim_left: ArmAim
## Flight poses (heroes only; created on first use).
var fly_pose: FlyPose
## True while the body is a physics ragdoll (knocked flying, knocked out).
var ragdolling := false
var _sim: PhysicalBoneSimulator3D
var _rag: Array[PhysicalBone3D] = []
var _model: Node3D
var _mat: ShaderMaterial
var _clip := {}
var _hands := {}
var _frozen := false
## Upper-body and head look (created on first use).
var body_look: BodyLook
## Jumping and landing poses (heroes; created on first use).
var air_pose: AirPose
## Straightens the walk/run legs on our body (see GaitFix).
var gait: GaitFix
## The animation blend tree: idle/walk/run blended by speed, plus two action slots that
## crossfade into each other, mixed over the top of the locomotion.
var tree: AnimationTree
var _bt: AnimationNodeBlendTree
var _slot := 0
var _mix := 0.0
var _mix_target := 0.0
var _mix_rate := 5.0
var _ab := 0.0
var _ab_target := 0.0
var _ab_rate := 5.0
var _loco := 0.0
var _loco_target := 0.0
var _loco_rate := 6.0
var _loco_ts := 1.0
var _once_t := -1.0
var _once_after := ""
var _cape_mat: ShaderMaterial
var _cape_wave := Vector2(0.08, 0.15)
## Locomotion clips and where they sit on the speed line (m/s at normal size).
const LOCO := {"idle": 0.0, "walk": 1.6, "run": 4.25}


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
## Blends the flight poses in (see FlyPose). Runs before the arm aims, so a hero can
## still blast or punch fist-first while flying.
func set_fly_pose(hover: float, cruise: float, boost := 0.0) -> void:
	if skeleton == null:
		return
	if fly_pose == null:
		if hover + cruise <= 0.001:
			return
		fly_pose = FlyPose.new()
		skeleton.add_child(fly_pose)
		skeleton.move_child(fly_pose, aim_right.get_index() if aim_right else 0)
	fly_pose.hover = hover
	fly_pose.cruise = cruise
	fly_pose.boost = boost
	fly_pose.active = hover + cruise > 0.001


## Turn the upper body (torso 0..1) and head (0..1) toward a world point. 0, 0 lets go.
func look_at_point(p: Vector3, torso: float, head: float) -> void:
	if skeleton == null:
		return
	if body_look == null:
		if torso + head <= 0.001:
			return
		body_look = BodyLook.new()
		skeleton.add_child(body_look)
		var at := skeleton.get_child_count() - 1
		if aim_right:
			at = aim_right.get_index()
		skeleton.move_child(body_look, at)
		if fly_pose and fly_pose.get_index() > body_look.get_index():
			skeleton.move_child(fly_pose, body_look.get_index())
	body_look.target = p
	body_look.torso = torso
	body_look.head = head


## The in-air body (see AirPose): rise/apex/fall share `air`; land is the touchdown crouch.
func set_air_pose(air: float, rise: float, apex: float, fall: float, land: float) -> void:
	if skeleton == null:
		return
	if air_pose == null:
		if air + land <= 0.001:
			return
		air_pose = AirPose.new()
		skeleton.add_child(air_pose)
		# Before the look and arm aims, so you can still look and blast mid-jump.
		var at := skeleton.get_child_count() - 1
		for m in [body_look, aim_right]:
			if m and m.get_index() < at:
				at = m.get_index()
		skeleton.move_child(air_pose, at)
	air_pose.air = air
	air_pose.rise = rise
	air_pose.apex = apex
	air_pose.fall = fall
	air_pose.land = land
	air_pose.active = air + land > 0.001


## Cape motion: stream (0 hangs, 1 streams straight back) and flutter (0..1).
func set_cape(stream: float, flutter: float) -> void:
	_cape_wave = Vector2(stream, flutter)
	if _cape_mat:
		_cape_mat.set_shader_parameter("cape_stream", stream)
		_cape_mat.set_shader_parameter("cape_flutter", flutter)
		var o := _cape_mat.next_pass as ShaderMaterial
		if o:
			o.set_shader_parameter("cape_stream", stream)
			o.set_shader_parameter("cape_flutter", flutter)


func aim_arm(right: bool, dir: Vector3, amount: float) -> void:
	var a := aim_right if right else aim_left
	if a == null:
		return
	a.target_dir = dir
	a.amount = amount


## Ragdoll bodies: [bone, end bone, radius, mass]. Built the first time they're needed.
const RAG_BONES := [
	["Hips", "Spine", 0.15, 12.0], ["Spine", "Chest", 0.14, 8.0], ["Chest", "UpperChest", 0.15, 8.0],
	["UpperChest", "Neck", 0.16, 9.0], ["Head", "", 0.12, 5.0],
	["LeftUpperArm", "LeftLowerArm", 0.055, 2.5], ["LeftLowerArm", "LeftHand", 0.045, 1.6],
	["RightUpperArm", "RightLowerArm", 0.055, 2.5], ["RightLowerArm", "RightHand", 0.045, 1.6],
	["LeftUpperLeg", "LeftLowerLeg", 0.08, 8.0], ["LeftLowerLeg", "LeftFoot", 0.06, 4.0], ["LeftFoot", "LeftToes", 0.05, 1.2],
	["RightUpperLeg", "RightLowerLeg", 0.08, 8.0], ["RightLowerLeg", "RightFoot", 0.06, 4.0], ["RightFoot", "RightToes", 0.05, 1.2],
]


func _build_ragdoll() -> void:
	_sim = PhysicalBoneSimulator3D.new()
	skeleton.add_child(_sim)
	var s := global_transform.basis.get_scale().x * _model.scale.x
	for e in RAG_BONES:
		var i := skeleton.find_bone(e[0])
		if i < 0:
			continue
		var v := Vector3(0, 0.22, 0)
		var j := skeleton.find_bone(e[1]) if e[1] != "" else -1
		if j >= 0:
			v = skeleton.get_bone_rest(j).origin
		var pb := PhysicalBone3D.new()
		pb.name = "rag_" + e[0]
		pb.bone_name = e[0]
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		var loose: bool = e[0].contains("Arm") or e[0].contains("Leg") or e[0] == "Head"
		pb.set("joint_constraints/swing_span", 70.0 if loose else 25.0)
		pb.set("joint_constraints/twist_span", 25.0)
		pb.mass = float(e[3]) * s * s * s
		pb.friction = 0.8
		pb.angular_damp = 1.5
		pb.linear_damp = 0.1
		pb.gravity_scale = 1.4
		pb.collision_layer = 0
		pb.collision_mask = Combat.WORLD
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		var r: float = e[2]
		cap.radius = r
		cap.height = maxf(v.length() + r * 1.2, r * 2.1)
		cs.shape = cap
		var y := v.normalized() if v.length() > 0.001 else Vector3.UP
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		cs.transform = Transform3D(Basis(x, y, x.cross(y)), v * 0.5)
		pb.add_child(cs)
		_sim.add_child(pb)
		_rag.append(pb)


## Goes limp and flies: `impulse` is a velocity in m/s (knockback) given to the whole body,
## a little extra to the chest so it tumbles.
## Asleep: too far away for anyone to see them breathe. Settles into standing first.
var napping := false


func nap(on: bool) -> void:
	if on == napping:
		return
	if on and not ragdolling and not _frozen:
		play("idle", 0.2)
		napping = true
		get_tree().create_timer(0.5).timeout.connect(func() -> void:
			if napping:
				process_mode = Node.PROCESS_MODE_DISABLED)
	elif not on:
		napping = false
		process_mode = Node.PROCESS_MODE_INHERIT


func ragdoll(impulse: Vector3) -> void:
	nap(false)
	if skeleton == null:
		return
	if _sim == null:
		_build_ragdoll()
	if aim_right:
		aim_right.amount = 0.0
		aim_left.amount = 0.0
	set_fly_pose(0.0, 0.0)
	set_air_pose(0.0, 0.0, 0.0, 0.0, 0.0)
	ragdolling = true
	_sim.physical_bones_start_simulation()
	var spin := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * impulse.length() * 0.15
	for pb in _rag:
		var extra := spin if pb.bone_name in ["UpperChest", "Head"] else Vector3.ZERO
		pb.apply_central_impulse((impulse + extra) * pb.mass)


## Back to animation. Returns where the hips came to rest so the owner can stand up there.
func end_ragdoll() -> Vector3:
	var at := hips_position()
	if _sim:
		_sim.physical_bones_stop_simulation()
	ragdolling = false
	return at


func hips_position() -> Vector3:
	for pb in _rag:
		if pb.bone_name == "Hips":
			return pb.global_position
	return global_position + Vector3.UP


## Carries a limp body along: the middle follows, the arms and legs flop after it.
func steer(vel: Vector3, k: float) -> void:
	for pb in _rag:
		var core: bool = pb.bone_name in ["Hips", "Spine", "Chest", "UpperChest"]
		pb.linear_velocity = pb.linear_velocity.lerp(vel, clampf(k if core else k * 0.45, 0.0, 1.0))


## True once the tumbling body has come (nearly) to rest.
func ragdoll_settled() -> bool:
	for pb in _rag:
		if pb.linear_velocity.length() > 0.6:
			return false
	return true


## Freezes the pose in place (ice, stuns).
func freeze(on: bool) -> void:
	if player == null or _frozen == on:
		return
	_frozen = on
	player.speed_scale = 0.0 if on else 1.0
	if tree:
		tree.active = not on


## Re-applies the whole look after an edit (the character creator calls this live).
func refresh() -> void:
	_model.scale = Vector3.ONE * float(look.get("height", 1.0))
	apply_body(look.get("body", {}))
	apply_costume()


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
			c = look.get("eye_color", Color(0.3, 0.45, 0.25))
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
			if key == "cape":
				mi.material_override = _make_cape_material(color, mi)
			else:
				mi.material_override = Comic.material(color, true, false, 0.009)
	if not editable:
		for key in attachments.keys():
			var mi: MeshInstance3D = attachments[key]
			if not mi.visible:
				mi.queue_free()
				attachments.erase(key)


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
	_setup_tree()
	if skeleton:
		gait = GaitFix.new()
		skeleton.add_child(gait)
		skeleton.move_child(gait, 0)
	play("idle", 0.0)


func _setup_tree() -> void:
	_bt = AnimationNodeBlendTree.new()
	var bs := AnimationNodeBlendSpace1D.new()
	bs.min_space = 0.0
	bs.max_space = 4.25
	bs.sync = true
	for k in LOCO:
		if _clip.has(k):
			var an := AnimationNodeAnimation.new()
			an.animation = _clip[k]
			bs.add_blend_point(an, LOCO[k], -1, StringName(k))
	_bt.add_node("loco", bs)
	_bt.add_node("loco_ts", AnimationNodeTimeScale.new())
	_bt.connect_node("loco_ts", 0, "loco")
	for s in ["a", "b"]:
		var an := AnimationNodeAnimation.new()
		an.animation = _clip.get("idle", "")
		_bt.add_node("act_" + s, an)
		_bt.add_node("seek_" + s, AnimationNodeTimeSeek.new())
		_bt.add_node("ts_" + s, AnimationNodeTimeScale.new())
		_bt.connect_node("seek_" + s, 0, "act_" + s)
		_bt.connect_node("ts_" + s, 0, "seek_" + s)
	_bt.add_node("ab", AnimationNodeBlend2.new())
	_bt.connect_node("ab", 0, "ts_a")
	_bt.connect_node("ab", 1, "ts_b")
	_bt.add_node("mix", AnimationNodeBlend2.new())
	_bt.connect_node("mix", 0, "loco_ts")
	_bt.connect_node("mix", 1, "ab")
	_bt.connect_node("output", 0, "mix")
	tree = AnimationTree.new()
	tree.name = "AvatarBlend"
	_model.add_child(tree)
	tree.root_node = NodePath("..")
	tree.anim_player = tree.get_path_to(player)
	tree.tree_root = _bt
	for s in ["a", "b"]:
		tree.set("parameters/ts_%s/scale" % s, 1.0)
	tree.set("parameters/loco_ts/scale", 1.0)
	tree.set("parameters/mix/blend_amount", 0.0)
	tree.set("parameters/ab/blend_amount", 0.0)
	tree.active = true


## Eases the blends toward their targets every frame.
func _process(delta: float) -> void:
	if tree == null or _frozen:
		return
	if _mix != _mix_target:
		_mix = move_toward(_mix, _mix_target, _mix_rate * delta)
		tree.set("parameters/mix/blend_amount", _mix)
	if gait:
		gait.amount = 0.0 if ragdolling else 1.0 - _mix
	if _ab != _ab_target:
		_ab = move_toward(_ab, _ab_target, _ab_rate * delta)
		tree.set("parameters/ab/blend_amount", _ab)
	if _loco != _loco_target:
		_loco = move_toward(_loco, _loco_target, _loco_rate * delta)
		tree.set("parameters/loco/blend_position", _loco)
	if _once_t >= 0.0:
		_once_t -= delta
		if _once_t < 0.0 and is_inside_tree():
			var after := _once_after
			_once_after = ""
			play(after, 0.25)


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
			_make_in_place(a)
			for t in range(a.get_track_count() - 1, -1, -1):
				var tp := String(a.track_get_path(t))
				if tp.ends_with(":LeftToes") or tp.ends_with(":RightToes"):
					a.remove_track(t)
	_libraries[file] = lib
	return lib


## Mixamo walk and run cycles travel forward and then snap back each loop. The game moves
## the character itself, so looping clips have that drift taken out (the bob stays).
static func _make_in_place(a: Animation) -> void:
	# One-shots (flips, rolls) are stripped too: the hero's own velocity carries them.
	for t in a.get_track_count():
		if a.track_get_type(t) != Animation.TYPE_POSITION_3D or not String(a.track_get_path(t)).ends_with(":Hips"):
			continue
		var k := a.track_get_key_count(t)
		if k < 2:
			continue
		var first: Vector3 = a.track_get_key_value(t, 0)
		var last: Vector3 = a.track_get_key_value(t, k - 1)
		var drift := Vector3(last.x - first.x, 0.0, last.z - first.z)
		if a.loop_mode != Animation.LOOP_NONE:
			if drift.length() < 0.05:
				continue
			var length := maxf(a.length, 0.001)
			for i in k:
				var v: Vector3 = a.track_get_key_value(t, i)
				a.track_set_key_value(t, i, v - drift * (a.track_get_key_time(t, i) / length))
		else:
			# One-shots that wander (flips, rolls) keep the hips over the body; falls and
			# knock-downs keep their travel.
			var lib_name := String(a.resource_name)
			if lib_name.begins_with("Knock") or lib_name.begins_with("Stand") or lib_name.begins_with("falling"):
				continue
			# Flips happen in the air, where the hero's own jump does the rising: keep the
			# hips level so the body spins around its middle instead of hopping again.
			var flip := lib_name == "Backflip" or lib_name == "Wall_Flip"
			for i in k:
				var v: Vector3 = a.track_get_key_value(t, i)
				a.track_set_key_value(t, i, Vector3(first.x, first.y if flip else v.y, first.z))
			continue
			for i in k:
				var v: Vector3 = a.track_get_key_value(t, i)
				a.track_set_key_value(t, i, Vector3(first.x, v.y, first.z))


## Natural ground speed of each looping clip in m/s, so playback can match real movement.
const CLIP_SPEED := {"walk": 1.6, "run": 4.25, "limp": 1.0}


## Plays a locomotion clip at the rate that matches `ground_speed` (no foot sliding).
## Walk and run blend smoothly by speed (no switching between clips).
func move_anim(key: String, ground_speed: float, blend := 0.2) -> void:
	var size := scale.x * (_model.scale.x if _model else 1.0)
	if not LOCO.has(key) or tree == null:
		var natural: float = CLIP_SPEED.get(key, 1.0) * size
		play(key, blend, clampf(ground_speed / maxf(natural, 0.01), 0.5, 2.8))
		return
	var s := ground_speed / maxf(size, 0.01)
	_set_loco(clampf(s, 0.0, 4.25), clampf(s / 4.25, 1.0, 2.8) if s > 4.25 else 1.0, blend)
	current = "run" if s > 2.9 else ("walk" if s > 0.3 else "idle")


func _set_loco(pos: float, ts: float, blend: float) -> void:
	_loco_target = pos
	if _mix_target > 0.0 or _mix > 0.0:
		_loco = pos
		tree.set("parameters/loco/blend_position", pos)
	if ts != _loco_ts:
		_loco_ts = ts
		tree.set("parameters/loco_ts/scale", ts)
	_mix_target = 0.0
	_mix_rate = 1.0 / maxf(blend, 0.05)
	_once_t = -1.0


func has_anim(key: String) -> bool:
	return _clip.has(key)


func play(key: String, blend := 0.2, speed := 1.0) -> void:
	if not _clip.has(key) or player == null:
		return
	if _frozen:
		return
	if tree and LOCO.has(key):
		_set_loco(LOCO[key], speed, blend)
		current = key
		return
	if current == key:
		if tree:
			tree.set("parameters/ts_%s/scale" % ["a", "b"][_slot], speed)
		return
	_start_action(key, blend, speed)


## Puts a clip in the free action slot and crossfades to it.
func _start_action(key: String, blend: float, speed: float, from := 0.0) -> void:
	current = key
	_once_t = -1.0
	if tree == null:
		player.play(_clip[key], blend)
		player.speed_scale = speed
		return
	var visible_act := _mix > 0.01 or _mix_target > 0.0
	var slot := (1 - _slot) if visible_act else _slot
	var s: String = ["a", "b"][slot]
	(_bt.get_node("act_" + s) as AnimationNodeAnimation).animation = _clip[key]
	tree.set("parameters/seek_%s/seek_request" % s, from)
	tree.set("parameters/ts_%s/scale" % s, speed)
	var rate := 1.0 / maxf(blend, 0.03)
	if visible_act:
		_ab_target = float(slot)
		_ab_rate = rate
	else:
		_ab = float(slot)
		_ab_target = _ab
		tree.set("parameters/ab/blend_amount", _ab)
	_slot = slot
	_mix_target = 1.0
	_mix_rate = rate


## Plays a one-shot (cheer, rescue, get up) then returns to `after`.
func play_once(key: String, after := "idle", blend := 0.15, speed := 1.0, from := 0.0) -> void:
	nap(false)
	if not _clip.has(key) or player == null:
		return
	_start_action(key, blend, speed, from)
	if tree == null:
		await player.animation_finished
		if is_inside_tree() and current == key:
			play(after)
		return
	var length := (player.get_animation(_clip[key]).length - from) / maxf(speed, 0.01)
	_once_t = maxf(0.05, length - 0.2)
	_once_after = after


## City residents: an outfit archetype, then everything else rolled so no two match.
const OUTFITS := ["casual", "casual", "jeans_tee", "business", "worker", "athletic", "dress", "hoodie", "elder", "courier"]


static func _rc(rng: RandomNumberGenerator, list: Array) -> Variant:
	return list[rng.randi_range(0, list.size() - 1)]


static func random_civilian_look(rng: RandomNumberGenerator, gender := "male", outfits: Array = []) -> Dictionary:
	var skin: Color = _rc(rng, SKIN_TONES)
	var hair: Color = _rc(rng, HAIR)
	var bright := Color.from_hsv(rng.randf(), rng.randf_range(0.35, 0.8), rng.randf_range(0.55, 0.95))
	var muted := Color.from_hsv(rng.randf(), rng.randf_range(0.05, 0.35), rng.randf_range(0.25, 0.75))
	var denim := Color.from_hsv(rng.randf_range(0.58, 0.64), rng.randf_range(0.35, 0.6), rng.randf_range(0.25, 0.55))
	var dark := Color.from_hsv(rng.randf(), rng.randf_range(0.0, 0.25), rng.randf_range(0.08, 0.25))
	var khaki := Color(0.72, 0.64, 0.46).lerp(muted, 0.25)
	var shoes: Color = _rc(rng, [Color(0.1, 0.08, 0.07), Color(0.92, 0.92, 0.9), Color(0.4, 0.26, 0.14), bright.darkened(0.2)])
	var outfit: String = _rc(rng, OUTFITS if outfits.is_empty() else outfits)
	var c := {}
	var pats := {}
	var pieces := {}
	var top: Color = bright if rng.randf() < 0.6 else muted
	var bottom: Color = denim if rng.randf() < 0.5 else (khaki if rng.randf() < 0.5 else dark)
	var styles := ["crop", "crop", "afro", "none", "mohawk"] if gender == "male" else ["long", "ponytail", "bun", "afro", "crop", "long"]
	var hair_style: String = _rc(rng, styles)
	var body := {"Muscle": rng.randf_range(0.0, 0.45), "Slim": rng.randf_range(0.0, 0.7), "Heavy": 0.0}
	if rng.randf() < 0.4:
		body["Heavy"] = rng.randf_range(0.2, 1.0)
	match outfit:
		"business":
			var suit: Color = _rc(rng, [dark, Color(0.2, 0.22, 0.3), Color(0.35, 0.33, 0.32), Color(0.45, 0.38, 0.3)])
			c = {"torso": suit, "upperarm": suit, "forearm": suit, "hips": suit, "thighs": suit, "shins": suit, "feet": Color(0.08, 0.06, 0.05)}
			pats["torso"] = 2
			pieces["belt"] = Color(0.1, 0.08, 0.06)
		"worker":
			var vest: Color = _rc(rng, [Color(1.0, 0.5, 0.05), Color(0.95, 0.85, 0.1)])
			c = {"torso": vest, "upperarm": muted, "hips": denim, "thighs": denim, "shins": denim, "feet": Color(0.45, 0.3, 0.15)}
			pats["torso"] = 1
			pieces = {"boots": Color(0.45, 0.3, 0.15), "gloves": Color(0.75, 0.6, 0.35), "belt": Color(0.25, 0.18, 0.1)}
			body["Muscle"] = rng.randf_range(0.3, 0.8)
		"athletic":
			c = {"torso": bright, "hips": dark, "thighs": dark, "feet": shoes}
			pats["torso"] = 2 if rng.randf() < 0.3 else 0
			body["Slim"] = rng.randf_range(0.3, 0.9)
			body["Heavy"] = 0.0
		"dress":
			c = {"torso": bright, "hips": bright, "thighs": bright, "feet": shoes}
			if rng.randf() < 0.5:
				c["upperarm"] = bright
			pats["torso"] = 1 if rng.randf() < 0.25 else 0
		"hoodie":
			c = {"torso": top, "upperarm": top, "forearm": top, "neck": top, "hips": bottom, "thighs": bottom, "shins": bottom, "feet": shoes}
		"elder":
			hair = Color(0.82, 0.82, 0.84)
			var cardigan := muted.lightened(0.15)
			c = {"torso": cardigan, "upperarm": cardigan, "forearm": cardigan, "hips": khaki, "thighs": khaki, "shins": khaki, "feet": Color(0.35, 0.25, 0.18)}
			body["Heavy"] = rng.randf_range(0.0, 0.6)
			body["Muscle"] = 0.0
		"courier":
			c = {"torso": bright, "upperarm": bright, "hips": dark, "thighs": dark, "feet": shoes}
			pieces = {"gloves": dark, "boots": dark}
		"jeans_tee":
			c = {"torso": top, "upperarm": top, "hips": denim, "thighs": denim, "shins": denim, "feet": shoes}
		_:
			c = {"torso": top, "upperarm": top, "hips": bottom, "thighs": bottom, "feet": shoes}
			if rng.randf() < 0.55:
				c["shins"] = bottom
			if rng.randf() < 0.4:
				c["forearm"] = top
			if rng.randf() < 0.2:
				pats["torso"] = _rc(rng, [1, 2, 3])
	return {
		"body": body,
		"height": rng.randf_range(0.9, 1.07),
		"skin": skin,
		"hair": hair,
		"costume": c,
		"patterns": pats,
		"accent": top.darkened(0.4) if outfit != "business" else Color(0.92, 0.92, 0.95),
		"hair_style": hair_style,
		"pieces": pieces,
	}


## The Red Hand gang: street clothes with red, a red bandana mask, and tougher builds.
static func gang_look(kind: String, rng: RandomNumberGenerator) -> Dictionary:
	var red := Color(0.82, 0.1, 0.1)
	var jacket: Color = _rc(rng, [Color(0.15, 0.15, 0.18), Color(0.25, 0.27, 0.3), Color(0.35, 0.18, 0.4), Color(0.4, 0.3, 0.22), Color(0.12, 0.2, 0.15)])
	var pants: Color = _rc(rng, [Color(0.12, 0.12, 0.16), Color(0.22, 0.26, 0.4), Color(0.3, 0.28, 0.24)])
	var look := {
		"body": {"Muscle": rng.randf_range(0.3, 0.8), "Slim": rng.randf_range(0.0, 0.4), "Heavy": rng.randf_range(0.0, 0.4)},
		"height": rng.randf_range(0.95, 1.05),
		"skin": _rc(rng, SKIN_TONES),
		"hair": _rc(rng, HAIR),
		"costume": {"torso": jacket, "upperarm": jacket, "forearm": jacket if rng.randf() < 0.6 else red, "hips": pants, "thighs": pants, "shins": pants, "feet": Color(0.08, 0.07, 0.07), "mask": red},
		"patterns": {"torso": 2 if rng.randf() < 0.4 else 0},
		"accent": red,
		"hair_style": _rc(rng, ["crop", "mohawk", "none", "crop", "afro"]),
		"pieces": {"gloves": red if rng.randf() < 0.5 else Color(0.08, 0.07, 0.07)},
	}
	match kind:
		"gunner":
			look["costume"]["torso"] = Color(0.42, 0.2, 0.5)
			look["pieces"]["belt"] = Color(0.1, 0.08, 0.06)
		"brute":
			look["body"] = {"Muscle": 0.6, "Heavy": rng.randf_range(0.3, 0.8), "Huge": rng.randf_range(0.6, 1.0)}
			look["pieces"] = {"shoulders": Color(0.55, 0.58, 0.64), "gloves": red, "boots": Color(0.1, 0.08, 0.08), "belt": red}
		"boss":
			var coat := Color(0.7, 0.1, 0.1)
			look["body"] = {"Muscle": 0.8, "Heavy": 0.6, "Huge": 1.0}
			look["costume"] = {"torso": coat, "upperarm": coat, "forearm": Color(0.2, 0.18, 0.22), "hips": Color(0.12, 0.1, 0.14), "thighs": Color(0.12, 0.1, 0.14), "shins": Color(0.12, 0.1, 0.14), "feet": Color(0.08, 0.07, 0.07), "mask": Color(0.12, 0.1, 0.14)}
			look["patterns"] = {"torso": 3}
			look["accent"] = Color(0.95, 0.8, 0.2)
			look["emblem"] = true
			look["emblem_color"] = Color(0.95, 0.8, 0.2)
			look["hair_style"] = "mohawk"
			look["hair"] = Color(0.85, 0.1, 0.1)
			look["pieces"] = {"shoulders": Color(0.85, 0.85, 0.9), "gloves": Color(0.2, 0.18, 0.22), "boots": Color(0.2, 0.18, 0.22), "belt": Color(0.95, 0.8, 0.2), "cape": Color(0.25, 0.05, 0.05)}
	return look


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


const CAPE_WAVE := """
uniform float cape_top = 1.45;
uniform float cape_len = 1.0;
uniform vec3 cape_back = vec3(0.0, 0.0, -1.0);
uniform float cape_stream = 0.08;
uniform float cape_flutter = 0.15;
vec3 cape_wave(vec3 v) {
	float d = clamp((cape_top - v.y) / max(cape_len, 0.01), 0.0, 1.0);
	float s = d * d;
	vec3 off = cape_back * (s * cape_len * cape_stream * 0.85);
	off.y += s * cape_len * cape_stream * 0.4;
	float w = sin(TIME * 6.5 - d * 5.0 + v.x * 2.5);
	off += cape_back * (w * (0.03 + cape_flutter * 0.1) * d);
	off.x += cos(TIME * 4.3 - d * 4.0) * (0.015 + cape_flutter * 0.05) * d;
	return v + off;
}
"""

static var _cape_toon: Shader
static var _cape_outline: Shader


## The cape gets its own material: the comic look, plus a vertex wave that streams it
## back when you run or fly and lets it sway and flutter.
func _make_cape_material(color: Color, mi: MeshInstance3D) -> ShaderMaterial:
	if _cape_toon == null:
		_cape_toon = Shader.new()
		_cape_toon.code = Comic.TOON_SHADER.replace("varying float glow;", "varying float glow;\n" + CAPE_WAVE).replace("void vertex() {", "void vertex() {\n\tVERTEX = cape_wave(VERTEX);")
		_cape_outline = Shader.new()
		_cape_outline.code = Comic.OUTLINE_SHADER.replace("uniform bool merged_mode = false;", "uniform bool merged_mode = false;\n" + CAPE_WAVE).replace("void vertex() {", "void vertex() {\n\tVERTEX = cape_wave(VERTEX);")
	var m := ShaderMaterial.new()
	m.shader = _cape_toon
	m.set_shader_parameter("albedo", color)
	var o := ShaderMaterial.new()
	o.shader = _cape_outline
	o.set_shader_parameter("thickness", 0.009)
	o.set_shader_parameter("box_mode", false)
	m.next_pass = o
	var box := mi.get_aabb()
	var back := Vector3(0, 0, -1)
	if skeleton:
		var ft := skeleton.find_bone("RightFoot")
		var toe := skeleton.find_bone("RightToes")
		if ft >= 0 and toe >= 0:
			var f := skeleton.get_bone_global_rest(toe).origin - skeleton.get_bone_global_rest(ft).origin
			f.y = 0.0
			if f.length() > 0.001:
				back = -f.normalized()
	for mat in [m, o]:
		mat.set_shader_parameter("cape_top", box.end.y - box.size.y * 0.05)
		mat.set_shader_parameter("cape_len", maxf(box.size.y, 0.2))
		mat.set_shader_parameter("cape_back", back)
		mat.set_shader_parameter("cape_stream", _cape_wave.x)
		mat.set_shader_parameter("cape_flutter", _cape_wave.y)
	_cape_mat = m
	return m
