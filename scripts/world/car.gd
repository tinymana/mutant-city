class_name Car
extends RigidBody3D
## A parked car. Powers can knock it flying; enough damage leaves a burning wreck that
## heroes clear away in the repair phase.

signal wrecked

const COLORS := [Color(0.9, 0.75, 0.1), Color(0.85, 0.2, 0.2), Color(0.2, 0.45, 0.85), Color(0.95, 0.95, 0.92), Color(0.2, 0.7, 0.45), Color(0.55, 0.3, 0.7)]

var hp := 70.0
var is_wreck := false
var cleared := false
var _body: Node3D
var _fire: CPUParticles3D
var _taxi := false


func setup(rng: RandomNumberGenerator) -> void:
	add_to_group("cars")
	collision_layer = Combat.PROPS
	collision_mask = Combat.WORLD | Combat.PROPS
	mass = 900.0
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	_taxi = rng.randf() < 0.3
	var color: Color = Color(1.0, 0.8, 0.05) if _taxi else COLORS[rng.randi_range(0, COLORS.size() - 1)]
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0, 1.4, 4.3)
	cs.shape = shape
	cs.position.y = 0.75
	add_child(cs)
	_body = Node3D.new()
	add_child(_body)
	Comic.box(_body, Vector3(2.0, 0.8, 4.3), color, Vector3(0, 0.65, 0))
	Comic.box(_body, Vector3(1.8, 0.7, 2.2), color.lightened(0.1), Vector3(0, 1.4, -0.2))
	Comic.box(_body, Vector3(1.84, 0.5, 2.0), Color(0.55, 0.8, 0.95), Vector3(0, 1.42, -0.2), false)
	if _taxi:
		Comic.box(_body, Vector3(0.7, 0.3, 0.4), Color(1, 1, 1), Vector3(0, 1.9, -0.2))
	for w in [Vector3(-0.95, 0.38, 1.35), Vector3(0.95, 0.38, 1.35), Vector3(-0.95, 0.38, -1.35), Vector3(0.95, 0.38, -1.35)]:
		Comic.box(_body, Vector3(0.35, 0.76, 0.76), Comic.INK.lightened(0.1), w)


func take_hit(info: Dictionary) -> void:
	if cleared:
		return
	var dmg := float(info.get("damage", 0.0)) * float(info.get("building", 1.0))
	var kb: Vector3 = info.get("knockback", Vector3.ZERO)
	if kb.length() > 2.0 or dmg > 25.0:
		freeze = false
		apply_central_impulse((kb if kb.length() > 0.1 else Vector3.UP * 4.0) * mass * 0.35)
		apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * mass * 1.5)
	if is_wreck:
		return
	hp -= dmg
	if hp <= 0.0:
		_wreck()


func _wreck() -> void:
	is_wreck = true
	Comic.sfx(get_tree(), global_position + Vector3.UP * 1.5, "KA-BLAM!", Color(1.0, 0.45, 0.1), 130)
	Comic.burst(get_tree(), global_position + Vector3.UP, Color(1.0, 0.5, 0.1), 30, 9.0, 0.6, 0.8)
	for c in _body.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).material_override = Comic.material(Color(0.16, 0.14, 0.17))
	_fire = CPUParticles3D.new()
	_fire.amount = 24
	_fire.lifetime = 0.8
	_fire.direction = Vector3.UP
	_fire.spread = 15.0
	_fire.initial_velocity_min = 2.0
	_fire.initial_velocity_max = 4.0
	_fire.gravity = Vector3(0, 1.0, 0)
	_fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_fire.emission_box_extents = Vector3(0.8, 0.2, 1.6)
	var fm := BoxMesh.new()
	fm.size = Vector3.ONE * 0.45
	fm.material = Comic.glow_material(Color(1.0, 0.55, 0.1))
	_fire.mesh = fm
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	_fire.scale_amount_curve = curve
	_fire.position.y = 1.4
	add_child(_fire)
	wrecked.emit()


func clear_wreck() -> void:
	cleared = true
	if _fire:
		_fire.emitting = false
	freeze = true
	collision_layer = 0
	var tw := create_tween()
	tw.tween_property(_body, "scale", Vector3(0.05, 0.05, 0.05), 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
