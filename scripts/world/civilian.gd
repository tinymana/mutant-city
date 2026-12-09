class_name Civilian
extends CharacterBody3D
## A city resident. They stroll the sidewalks, run from fights, and some get trapped under
## rubble until a hero digs them out in the repair phase.

signal rescued

const SKIN := [Color(0.98, 0.82, 0.68), Color(0.82, 0.6, 0.42), Color(0.55, 0.36, 0.24), Color(0.36, 0.24, 0.16)]
const CLOTHES := [Color(0.9, 0.4, 0.3), Color(0.3, 0.6, 0.9), Color(0.95, 0.85, 0.3), Color(0.4, 0.8, 0.5), Color(0.75, 0.5, 0.85), Color(0.95, 0.95, 0.95)]

var trapped := false
var saved := false
var home := Vector3.ZERO
var _target := Vector3.ZERO
var _flee_from := Vector3.ZERO
var _flee_time := 0.0
var _model: Node3D
var _help: Label3D
var _t := 0.0


func setup(rng: RandomNumberGenerator, is_trapped := false) -> void:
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
	_model = Node3D.new()
	add_child(_model)
	var cloth: Color = CLOTHES[rng.randi_range(0, CLOTHES.size() - 1)]
	Comic.capsule(_model, 0.32, 1.0, cloth, Vector3(0, 0.95, 0))
	Comic.sphere(_model, 0.24, SKIN[rng.randi_range(0, SKIN.size() - 1)], Vector3(0, 1.62, 0))
	Comic.box(_model, Vector3(0.5, 0.5, 0.4), cloth.darkened(0.4), Vector3(0, 0.3, 0))
	home = global_position
	_target = home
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
		_model.rotation.z = 0.25


func panic(from: Vector3) -> void:
	if trapped or saved:
		return
	_flee_from = from
	_flee_time = 4.0


func rescue() -> void:
	if saved:
		return
	saved = true
	trapped = false
	if _help:
		_help.text = "THANKS!"
		_help.modulate = Color(1.0, 0.85, 0.2)
	_model.rotation.z = 0.0
	Comic.burst(get_tree(), global_position + Vector3.UP, Color(1.0, 0.9, 0.3), 14, 4.0)
	rescued.emit()
	var tw := create_tween()
	tw.tween_interval(1.2)
	tw.tween_property(_model, "scale", Vector3(0.05, 0.05, 0.05), 0.35)
	tw.tween_callback(queue_free)


func _physics_process(delta: float) -> void:
	_t += delta
	if trapped:
		if _help:
			_help.position.y = 2.6 + sin(_t * 4.0) * 0.12
		return
	if saved:
		return
	var speed := 1.6
	if _flee_time > 0.0:
		_flee_time -= delta
		var away := global_position - _flee_from
		away.y = 0.0
		_target = global_position + away.normalized() * 6.0
		speed = 5.5
	elif global_position.distance_to(_target) < 1.0:
		_target = home + Vector3(randf_range(-10, 10), 0, randf_range(-10, 10))
	var dir := _target - global_position
	dir.y = 0.0
	if dir.length() > 0.2:
		dir = dir.normalized()
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		_model.rotation.y = lerp_angle(_model.rotation.y, atan2(dir.x, dir.z), 8.0 * delta)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	velocity.y = 0.0 if is_on_floor() else velocity.y - 24.0 * delta
	move_and_slide()
	if get_slide_collision_count() > 0 and _flee_time <= 0.0:
		_target = home
