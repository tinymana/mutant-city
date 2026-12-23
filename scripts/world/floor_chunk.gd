class_name FloorChunk
extends StaticBody3D
## One floor of a building. It takes damage from powers and enemies and reports to its building.
## States: 0 intact, 1 cracked, 2 broken, 3 destroyed.

var building: Node
var index := 0
var size := Vector3.ONE
var max_hp := 120.0
var hp := 120.0
var state := 0
var mesh: MeshInstance3D
var base_color := Color.WHITE
var _smoke: CPUParticles3D
## On fire (a city job): smoke and flames until a hero puts it out.
var burning := false
## Set once the walls start losing blocks.
var crumble: Crumble
var burn_time := 0.0
var _flames: CPUParticles3D


func setup(b: Node, i: int, s: Vector3, color: Color, hp_value: float) -> void:
	building = b
	index = i
	size = s
	base_color = color
	max_hp = hp_value
	hp = hp_value
	collision_layer = Combat.WORLD
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = s
	shape.shape = box
	add_child(shape)
	mesh = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s
	mesh.mesh = bm
	mesh.material_override = Comic.unique_material(color)
	(mesh.material_override as ShaderMaterial).set_shader_parameter("surface", 1)
	add_child(mesh)


func take_hit(info: Dictionary) -> void:
	if state >= 3 or building == null:
		return
	var dmg := float(info.get("damage", 0.0)) * float(info.get("building", 1.0))
	if dmg <= 0.0:
		return
	building.damage_floor(index, dmg, info.get("point", global_position), Combat.by_hero(info), info.get("source"))


## The closest point on this floor to a blast, so cone attacks can tell which side was hit.
func hit_point(from: Vector3) -> Vector3:
	var local := to_local(from)
	var half := size * 0.5
	local = Vector3(clampf(local.x, -half.x, half.x), clampf(local.y, -half.y, half.y), clampf(local.z, -half.z, half.z))
	return to_global(local)


func apply_hp(value: float) -> void:
	hp = clampf(value, 0.0, max_hp)
	var frac := hp / max_hp
	var new_state := 0
	if hp <= 0.0:
		new_state = 3
	elif frac < 0.45:
		new_state = 2
	elif frac < 0.995:
		new_state = 1
	if new_state != state and new_state < 3:
		_show_state(new_state)
	state = new_state


## The wall loses blocks until what's standing matches the health that's left. The
## knocked-out ones become debris thrown away from the blast.
func crumble_to_hp(at: Vector3, source: Object, most_debris := 9) -> int:
	if crumble == null:
		crumble = Crumble.new()
		add_child(crumble)
		crumble.setup(self)
	var keep := int(round(crumble.total * (Crumble.HOLDS + (1.0 - Crumble.HOLDS) * hp / max_hp)))
	var lost := crumble.knock_out(crumble.standing - keep, to_local(at))
	var step := maxi(1, int(ceil(lost.size() / float(most_debris))))
	for k in range(0, lost.size(), step):
		var p := to_global(lost[k])
		var out := (p - global_position)
		out.y = 0.0
		var away := (p - at).limit_length(1.0)
		Debris.throw(p + out.normalized() * 0.4, out.normalized() * randf_range(2.0, 6.0) + away * 2.0 + Vector3.UP * randf_range(0.5, 4.0), base_color.lerp(Color(0.6, 0.58, 0.6), 0.5), crumble.cell * randf_range(0.6, 1.05), source)
	return lost.size()


func whole_again() -> void:
	if crumble:
		crumble.clear()
		crumble = null


func _show_state(s: int) -> void:
	state = s
	var m := mesh.material_override as ShaderMaterial
	match s:
		0:
			m.set_shader_parameter("albedo", base_color)
			mesh.scale = Vector3.ONE
			mesh.rotation = Vector3.ZERO
			if _smoke:
				_smoke.emitting = false
		1:
			pass
		2:
			m.set_shader_parameter("albedo", base_color.darkened(0.12))
			_start_smoke()
	for c in get_children():
		if c.has_method("on_floor_state"):
			c.on_floor_state(s)


func _start_smoke() -> void:
	if _smoke == null:
		_smoke = CPUParticles3D.new()
		_smoke.amount = 10
		_smoke.lifetime = 2.2
		_smoke.direction = Vector3.UP
		_smoke.spread = 20.0
		_smoke.initial_velocity_min = 1.0
		_smoke.initial_velocity_max = 2.0
		_smoke.gravity = Vector3(0.4, 0.6, 0)
		_smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_smoke.emission_box_extents = Vector3(size.x * 0.4, 0.2, size.z * 0.4)
		var sm := SphereMesh.new()
		sm.radius = 0.7
		sm.height = 1.4
		sm.radial_segments = 8
		sm.rings = 4
		sm.material = Comic.material(Color(0.32, 0.28, 0.38), false, false)
		_smoke.mesh = sm
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.4))
		curve.add_point(Vector2(0.5, 1.0))
		curve.add_point(Vector2(1, 0))
		_smoke.scale_amount_curve = curve
		_smoke.position = Vector3(0, size.y * 0.5, 0)
		add_child(_smoke)
	_smoke.emitting = true


func set_destroyed(destroyed: bool) -> void:
	if not destroyed:
		whole_again()
	for c in get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).set_deferred("disabled", destroyed)
	visible = not destroyed
	if destroyed:
		hp = 0.0
		state = 3
		if _smoke:
			_smoke.emitting = false
	else:
		hp = max_hp
		_show_state(0)
		state = 0


func ignite() -> void:
	burning = true
	burn_time = 0.0
	_start_smoke()
	if _flames == null:
		_flames = CPUParticles3D.new()
		_flames.amount = 30
		_flames.lifetime = 0.7
		_flames.direction = Vector3.UP
		_flames.spread = 25.0
		_flames.initial_velocity_min = 1.5
		_flames.initial_velocity_max = 3.5
		_flames.gravity = Vector3(0, 2.0, 0)
		_flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_flames.emission_box_extents = Vector3(size.x * 0.48, size.y * 0.3, size.z * 0.48)
		var fm := BoxMesh.new()
		fm.size = Vector3.ONE * 0.6
		fm.material = Comic.glow_material(Color(1.0, 0.5, 0.1))
		_flames.mesh = fm
		var curve := Curve.new()
		curve.add_point(Vector2(0, 1.0))
		curve.add_point(Vector2(1, 0.1))
		_flames.scale_amount_curve = curve
		add_child(_flames)
	_flames.emitting = true


func extinguish() -> void:
	burning = false
	burn_time = 0.0
	if _flames:
		_flames.emitting = false
	if _smoke and state < 2:
		_smoke.emitting = false
