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
## Thrown by a titan: explodes on the first thing it hits.
var thrown := false
var _thrower: Node3D
var _flight := 0.0
## The repair bill and trust it costs when a hero wrecks it.
var wreck_cost := 40000
var wreck_trust := 2.5
var wreck_what := "car"
## How often a burning wreck goes off a moment later (tests set this to 0).
static var cook_chance := 0.6
var _hero_did_it: Object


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
	var pieces: Array = [
		{"size": Vector3(2.0, 0.8, 4.3), "pos": Vector3(0, 0.65, 0), "color": color},
		{"size": Vector3(1.8, 0.7, 2.2), "pos": Vector3(0, 1.4, -0.2), "color": color.lightened(0.1)},
		{"size": Vector3(1.84, 0.5, 2.0), "pos": Vector3(0, 1.42, -0.2), "color": Color(0.55, 0.8, 0.95)},
	]
	if _taxi:
		pieces.append({"size": Vector3(0.7, 0.3, 0.4), "pos": Vector3(0, 1.9, -0.2), "color": Color(1, 1, 1)})
	for w in [Vector3(-0.95, 0.38, 1.35), Vector3(0.95, 0.38, 1.35), Vector3(-0.95, 0.38, -1.35), Vector3(0.95, 0.38, -1.35)]:
		pieces.append({"size": Vector3(0.35, 0.76, 0.76), "pos": w, "color": Comic.INK.lightened(0.1)})
	# One mesh per car: a street full of them stays cheap to draw.
	Comic.merged(_body, pieces)
	add_lights(2.0, 2.15, 0.72)


## Headlights at the front, tail lights at the back.
func add_lights(width: float, half_len: float, y: float) -> void:
	var on := is_in_group("traffic")
	var pieces: Array = []
	for sx in [-1.0, 1.0]:
		pieces.append({"size": Vector3(0.38, 0.22, 0.08), "pos": Vector3(sx * width * 0.34, y, half_len + 0.03), "color": Color(1.0, 0.95, 0.78), "glow": 1.8 if on else 0.0})
		pieces.append({"size": Vector3(0.38, 0.2, 0.08), "pos": Vector3(sx * width * 0.34, y, -half_len - 0.03), "color": Color(0.95, 0.12, 0.1), "glow": 1.2 if on else 0.0})
	Comic.merged(_body, pieces, false)


## A titan picks the car up in its jaws: it stops being physical until thrown.
func hold() -> void:
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	collision_layer = 0


## Flung at `vel` (m/s). Blows up on impact, hurting heroes and smashing buildings.
func throw(vel: Vector3, thrower: Node3D) -> void:
	thrown = true
	_thrower = thrower
	_flight = 0.0
	collision_layer = Combat.PROPS
	freeze = false
	linear_velocity = vel
	angular_velocity = Vector3(randf_range(-3, 3), randf_range(-2, 2), randf_range(-3, 3))
	contact_monitor = true
	max_contacts_reported = 4
	if not body_entered.is_connected(_on_impact):
		body_entered.connect(_on_impact)


func _physics_process(delta: float) -> void:
	if not thrown:
		return
	_flight += delta
	var hero := get_tree().get_first_node_in_group("heroes") as Node3D
	if (hero and hero != _thrower and hero.global_position.distance_to(global_position) < 2.8) or _flight > 4.0:
		_explode()


func _on_impact(_body: Node) -> void:
	if thrown and _flight > 0.15:
		_explode()


func _explode() -> void:
	if not thrown:
		return
	thrown = false
	var p := global_position
	Comic.sfx(get_tree(), p + Vector3.UP * 3.0, ["KA-BOOOM!", "KRA-KOOM!", "BLAM!"].pick_random(), Color(1.0, 0.45, 0.1), 170)
	Comic.ring(get_tree(), p, 8.0, Color(1.0, 0.5, 0.2), 0.4)
	Comic.burst(get_tree(), p, Color(1.0, 0.55, 0.15), 40, 12.0, 0.9, 0.9)
	# In co-op the host's machine decides who a titan's car landed on.
	if Net.client() and _thrower is Titan:
		Net.applying = true
		if not is_wreck:
			_wreck()
		Net.applying = false
		return
	if is_instance_valid(_thrower) and _thrower is Hero:
		# A hero threw this one. Somebody was still paying it off.
		if not is_wreck:
			Game.cause_damage(wreck_cost, wreck_trust, p, wreck_what, self)
		Combat.hit_sphere(_thrower, p, 6.0, {"damage": 48.0, "source": _thrower, "building": 1.4, "push": 16.0, "pop": 7.0, "slot": 1}, Combat.HERO_TARGETS)
		if not is_wreck:
			_wreck()
		return
	Combat.hit_sphere(_thrower if is_instance_valid(_thrower) else self, p, 7.5, {"damage": 38.0, "source": _thrower, "building": 3.0, "push": 18.0, "pop": 7.0}, Combat.ENEMY_TARGETS)
	if not is_wreck:
		_wreck()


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
		if Combat.by_hero(info):
			Game.cause_damage(wreck_cost, wreck_trust, global_position, wreck_what, self)
			_hero_did_it = info.get("source")
		_wreck()


func _wreck() -> void:
	is_wreck = true
	Net.car_changed(self, false)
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
	if randf() < cook_chance and not Net.applying and (not Net.client() or _hero_did_it):
		cook_off()


## The fire reaches the gas tank. Anything nearby goes with it, and if you started it,
## all of that is yours too.
func cook_off() -> void:
	await get_tree().create_timer(randf_range(1.3, 2.4)).timeout
	if cleared or not is_inside_tree():
		return
	var p := global_position + Vector3.UP * 0.6
	var src: Object = _hero_did_it if is_instance_valid(_hero_did_it) else null
	Comic.sfx(get_tree(), p + Vector3.UP * 3.0, ["KA-BOOOM!", "GAS TANK!", "BA-DOOM!"].pick_random(), Color(1.0, 0.5, 0.12), 160)
	Comic.ring(get_tree(), p, 6.5, Color(1.0, 0.55, 0.2), 0.4)
	Comic.burst(get_tree(), p, Color(1.0, 0.55, 0.15), 50, 12.0, 0.8, 0.8)
	freeze = false
	apply_central_impulse(Vector3(randf_range(-2, 2), 7.0, randf_range(-2, 2)) * mass)
	apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * mass * 3.0)
	Combat.hit_sphere(self, p, 6.5, {"damage": 40.0, "source": src if src else self, "building": 1.6, "push": 14.0, "pop": 6.0, "slot": -1}, Combat.WORLD | Combat.ENEMIES | Combat.PROPS | (Combat.CIVILIANS if src else Combat.HERO))


func clear_wreck() -> void:
	cleared = true
	Net.car_changed(self, true)
	Game.repair_blame(self, global_position)
	if _fire:
		_fire.emitting = false
	freeze = true
	collision_layer = 0
	var tw := create_tween()
	tw.tween_property(_body, "scale", Vector3(0.05, 0.05, 0.05), 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(queue_free)
