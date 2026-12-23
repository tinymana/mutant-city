class_name RemoteHero
extends Hero
## A friend's hero on your screen. Their machine decides where they are and what they hit;
## yours draws it, smoothing between the updates.

var peer := 0
var who := {}
var _to := Vector3.ZERO
var _tag: Label3D
var _aim := Vector3.ZERO
var _heard := false


func _init() -> void:
	is_local = false


func _apply_build() -> void:
	movement = str(who.get("movement", "none"))
	max_hp = 100.0
	hp = 100.0


func _power_id() -> String:
	var p := str(who.get("power", "fire"))
	return p if Game.POWER_SETS.has(p) else "fire"


func _build_model() -> void:
	var glow: Color = Game.POWER_SETS[_power_id()]["glow"]
	avatar = Avatar.new()
	add_child(avatar)
	var look: Dictionary = who.get("look", {})
	avatar.build(str(who.get("gender", "male")), look if not look.is_empty() else Avatar.hero_look(_power_id()))
	model = avatar
	right_hand = avatar.bone_node("RightHand")
	for bone in ["RightHand", "LeftHand"]:
		Comic.sphere(avatar.bone_node(bone), 0.075, glow, Vector3(0, 0.08, 0)).material_override = Comic.glow_material(glow)
	_tag = Label3D.new()
	_tag.font = Comic.font()
	_tag.font_size = 52
	_tag.outline_size = 14
	_tag.outline_modulate = Comic.INK
	_tag.modulate = Color(0.55, 1.0, 0.65)
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.no_depth_test = true
	_tag.text = "%s  LV %d" % [str(who.get("name", "Hero")), int(who.get("level", 1))]
	_tag.position.y = 2.5
	add_child(_tag)
	_to = global_position


func hear(pos: Vector3, vel: Vector3, yaw: float, pitch: float, flags: int, frac: float) -> void:
	_to = pos
	velocity = vel
	_yaw = yaw
	_pitch = pitch
	hp = max_hp * frac
	flying = (flags & 1) != 0
	busy = (flags & 8) != 0
	_boosting = (flags & 16) != 0
	downed = (flags & 2) != 0
	var limp := (flags & 6) != 0
	if limp and not avatar.ragdolling:
		avatar.ragdoll(vel * 0.6 + Vector3.UP * 2.0)
	elif not limp and avatar.ragdolling:
		avatar.end_ragdoll()
		avatar.play_once("get_up", "idle", 0.1, 1.5)
	tumbling = limp
	if not _heard or global_position.distance_to(pos) > 14.0:
		_heard = true
		global_position = pos


func _physics_process(delta: float) -> void:
	_since_attack += delta
	_since_hurt += delta
	_recover = maxf(0.0, _recover - delta)
	_anim_lock = maxf(0.0, _anim_lock - delta)
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			_set_flash(false)
	pivot.rotation.y = _yaw
	arm.rotation.x = _pitch
	var cam := get_viewport().get_camera_3d()
	if cam:
		_tag.pixel_size = 0.008 * clampf(cam.global_position.distance_to(global_position) / 14.0, 0.5, 5.0)
	if tumbling:
		global_position = global_position.lerp(_to, 1.0 - exp(-6.0 * delta))
		return
	# Keep moving the way they were going, and ease toward where they really are.
	_to += velocity * delta
	var keep := velocity
	velocity += (_to - global_position) * 9.0
	move_and_slide()
	if global_position.distance_to(_to) > 3.0:
		global_position = global_position.lerp(_to, 0.3)
	velocity = keep
	_animate(delta, Vector2(velocity.x, velocity.z).length())


func show_power(slot: int, at: Vector3) -> void:
	_aim = at
	powers.slots[slot]["timer"] = 0.0
	_since_attack = 0.0
	powers.use(slot)
	Sound.at(powers.sound(slot), hand_pos())
	_after_attack(slot)


func aim_point() -> Vector3:
	return _aim if _aim != Vector3.ZERO else global_position + forward_flat() * 20.0


## Villains on the host's machine hit us here; our own machine decides what it does to us.
func take_hit(info: Dictionary) -> void:
	if downed:
		return
	_set_flash(true)
	_flash = 0.12
	if Net.hosting and not info.get("source") is Hero:
		Net.hurt_remote(peer, info)


func _crack_street(_r: float) -> void:
	pass


func refresh_stats() -> void:
	pass
