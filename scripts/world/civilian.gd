class_name Civilian
extends CharacterBody3D
## A city resident: a real, randomly rolled person (see Avatar.random_civilian_look). They
## stroll the sidewalks, stop to look around, run from fights, and some get trapped under
## rubble until a hero digs them out in the repair phase.

signal rescued

var trapped := false
var saved := false
var home := Vector3.ZERO
var avatar: Avatar
var _target := Vector3.ZERO
var _flee_from := Vector3.ZERO
var _flee_time := 0.0
var _pause := 0.0
var _idle_anim := "idle"
var _help: Label3D
var _t := 0.0


func setup(rng: RandomNumberGenerator, is_trapped := false, outfits: Array = []) -> void:
	collision_layer = Combat.CIVILIANS
	collision_mask = Combat.WORLD
	trapped = is_trapped
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)
	var gender := "male" if rng.randf() < 0.5 else "female"
	avatar = Avatar.new()
	add_child(avatar)
	avatar.build(gender, Avatar.random_civilian_look(rng, gender, outfits))
	avatar.rotation.y = rng.randf() * TAU
	_idle_anim = ["idle", "idle_alt", "idle_alt", "thumbs_up"][rng.randi_range(0, 3)] if rng.randf() < 0.35 else "idle"
	home = global_position
	_target = home
	_pause = rng.randf_range(0.0, 4.0)
	if trapped:
		_help = Label3D.new()
		_help.text = "HELP!"
		_help.font = Comic.font()
		_help.font_size = 84
		_help.outline_size = 18
		_help.outline_modulate = Comic.INK
		_help.modulate = Color(1, 1, 1)
		_help.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_help.no_depth_test = true
		_help.pixel_size = 0.01
		_help.position.y = 2.6
		add_child(_help)
		avatar.play("knock_down", 0.0)


func panic(from: Vector3) -> void:
	if trapped or saved:
		return
	_flee_from = from
	_flee_time = 4.0
	_pause = 0.0


func rescue() -> void:
	if saved:
		return
	saved = true
	trapped = false
	if _help:
		_help.text = "THANKS!"
		_help.modulate = Color(1.0, 0.85, 0.2)
	Comic.burst(get_tree(), global_position + Vector3.UP, Color(1.0, 0.9, 0.3), 14, 4.0)
	rescued.emit()
	avatar.play_once("get_up", "cheer", 0.15, 1.4)
	var tw := create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(avatar, "scale", Vector3(0.05, 0.05, 0.05), 0.35)
	tw.tween_callback(queue_free)


func _physics_process(delta: float) -> void:
	_t += delta
	if trapped:
		if _help:
			_help.position.y = 2.6 + sin(_t * 4.0) * 0.12
		return
	if saved:
		return
	var speed := 1.5
	if _flee_time > 0.0:
		_flee_time -= delta
		var away := global_position - _flee_from
		away.y = 0.0
		_target = global_position + away.normalized() * 6.0
		speed = 5.5
	elif _pause > 0.0:
		_pause -= delta
		speed = 0.0
	elif global_position.distance_to(_target) < 1.0:
		_target = home + Vector3(randf_range(-10, 10), 0, randf_range(-10, 10))
		_pause = randf_range(1.0, 6.0) if randf() < 0.5 else 0.0
	var dir := _target - global_position
	dir.y = 0.0
	if speed > 0.0 and dir.length() > 0.2:
		dir = dir.normalized()
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		avatar.rotation.y = lerp_angle(avatar.rotation.y, atan2(dir.x, dir.z), 8.0 * delta)
		avatar.move_anim("run" if speed > 3.0 else "walk", speed, 0.25)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		avatar.play(_idle_anim, 0.35)
	velocity.y = 0.0 if is_on_floor() else velocity.y - 24.0 * delta
	move_and_slide()
	if get_slide_collision_count() > 0 and _flee_time <= 0.0:
		_target = home
