class_name Building
extends Node3D
## A stack of FloorChunks. Destroying a floor brings down every floor above it into a rubble
## pile. In the repair phase, heroes rebuild it floor by floor.

signal floors_lost(count: int)
signal changed

const FLOOR_H := 3.4

var footprint := Vector2(12, 12)
var floors: Array[FloorChunk] = []
var base_color := Color.WHITE
var front_dir := Vector3.FORWARD
var _rubble: StaticBody3D
var _rubble_mesh: MeshInstance3D
var _rubble_shape: BoxShape3D
var _rubble_amount := 0
var _rest_y: Array[float] = []
var _roof: Node3D


func build(size: Vector2, floor_count: int, color: Color, window_color: Color, rng: RandomNumberGenerator, front: Vector3) -> void:
	footprint = size
	base_color = color
	front_dir = front
	for i in floor_count:
		var f := FloorChunk.new()
		var s := Vector3(size.x, FLOOR_H, size.y)
		add_child(f)
		f.position = Vector3(0, FLOOR_H * (i + 0.5), 0)
		_rest_y.append(f.position.y)
		var shade := color.darkened(0.06) if i % 2 == 1 else color
		f.setup(self, i, s, shade, 140.0 if i == 0 else 110.0)
		_add_windows(f, s, window_color, rng, i == 0)
		floors.append(f)
	_build_roof(rng)
	_build_rubble()


func _add_windows(f: FloorChunk, s: Vector3, window_color: Color, rng: RandomNumberGenerator, ground: bool) -> void:
	var h := s.y * (0.62 if ground else 0.42)
	var y := -s.y * 0.08 if ground else 0.1
	var lit := window_color if rng.randf() < 0.55 else window_color.darkened(0.55)
	var glow := lit * 0.35 if lit == window_color else Color.BLACK
	var mat := Comic.material(lit, false, true, 0.0, glow)
	var faces := [
		[Vector3(0, y, s.z * 0.5 + 0.03), Vector3(s.x * 0.84, h, 0.08)],
		[Vector3(0, y, -s.z * 0.5 - 0.03), Vector3(s.x * 0.84, h, 0.08)],
		[Vector3(s.x * 0.5 + 0.03, y, 0), Vector3(0.08, h, s.z * 0.84)],
		[Vector3(-s.x * 0.5 - 0.03, y, 0), Vector3(0.08, h, s.z * 0.84)],
	]
	for face in faces:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = face[1]
		mi.mesh = bm
		mi.material_override = mat
		mi.position = face[0]
		f.add_child(mi)
	# Window mullions: dark vertical strips that read as separate windows.
	var mull := Comic.material(Comic.INK.lightened(0.15), false)
	var count := int(s.x / 2.6)
	for k in range(1, count):
		var x := -s.x * 0.42 + s.x * 0.84 * float(k) / count
		for z_sign in [1.0, -1.0]:
			var m := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.22, h + 0.04, 0.1)
			m.mesh = bm
			m.material_override = mull
			m.position = Vector3(x, y, z_sign * (s.z * 0.5 + 0.06))
			f.add_child(m)


func _build_roof(rng: RandomNumberGenerator) -> void:
	_roof = Node3D.new()
	add_child(_roof)
	_roof.position.y = FLOOR_H * floors.size()
	Comic.box(_roof, Vector3(footprint.x + 0.4, 0.5, footprint.y + 0.4), base_color.darkened(0.3), Vector3(0, 0.25, 0))
	if rng.randf() < 0.55:
		# A classic Manhattan water tower.
		var tower := Node3D.new()
		_roof.add_child(tower)
		tower.position = Vector3(rng.randf_range(-footprint.x * 0.25, footprint.x * 0.25), 0.5, rng.randf_range(-footprint.y * 0.25, footprint.y * 0.25))
		for leg in [Vector3(-0.8, 1.0, -0.8), Vector3(0.8, 1.0, -0.8), Vector3(-0.8, 1.0, 0.8), Vector3(0.8, 1.0, 0.8)]:
			Comic.box(tower, Vector3(0.18, 2.0, 0.18), Color(0.25, 0.2, 0.25), leg)
		var tank := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.25
		cyl.bottom_radius = 1.25
		cyl.height = 2.4
		cyl.radial_segments = 14
		tank.mesh = cyl
		tank.material_override = Comic.material(Color(0.55, 0.36, 0.24), true, false, 0.05)
		tank.position = Vector3(0, 3.2, 0)
		tower.add_child(tank)
		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.05
		cm.bottom_radius = 1.35
		cm.height = 0.9
		cm.radial_segments = 14
		cone.mesh = cm
		cone.material_override = Comic.material(Color(0.38, 0.26, 0.2), true, false, 0.05)
		cone.position = Vector3(0, 4.85, 0)
		tower.add_child(cone)
	else:
		Comic.box(_roof, Vector3(2.4, 1.4, 2.0), Color(0.6, 0.58, 0.62), Vector3(rng.randf_range(-2, 2), 1.2, rng.randf_range(-2, 2)))


func _build_rubble() -> void:
	_rubble = StaticBody3D.new()
	_rubble.collision_layer = Combat.WORLD
	add_child(_rubble)
	var cs := CollisionShape3D.new()
	_rubble_shape = BoxShape3D.new()
	_rubble_shape.size = Vector3(footprint.x + 2.0, 0.1, footprint.y + 2.0)
	cs.shape = _rubble_shape
	_rubble.add_child(cs)
	_rubble_mesh = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1, 1, 1)
	_rubble_mesh.mesh = bm
	_rubble_mesh.material_override = Comic.material(base_color.darkened(0.45))
	_rubble.add_child(_rubble_mesh)
	_rubble.visible = false
	cs.disabled = true


func _update_rubble() -> void:
	var h := clampf(0.6 + _rubble_amount * 0.45, 0.0, 3.2)
	var on := _rubble_amount > 0
	_rubble.visible = on
	for c in _rubble.get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).set_deferred("disabled", not on)
	_rubble_shape.size = Vector3(footprint.x + 2.0, h, footprint.y + 2.0)
	_rubble.position.y = h * 0.5
	_rubble_mesh.scale = Vector3(footprint.x + 2.0, h, footprint.y + 2.0)
	_rubble_mesh.rotation.y = 0.04 * _rubble_amount


func intact_floors() -> int:
	var n := 0
	for f in floors:
		if f.state < 3:
			n += 1
	return n


func damage_floor(i: int, dmg: float, point: Vector3) -> void:
	var f := floors[i]
	if f.state >= 3:
		return
	f.apply_hp(f.hp - dmg)
	if f.state >= 3:
		collapse_from(i, point)
	changed.emit()


func collapse_from(i: int, point: Vector3) -> void:
	var lost := 0
	for k in range(i, floors.size()):
		var f := floors[k]
		if f.state >= 3 and not f.visible:
			continue
		lost += 1
		f.state = 3
		f.hp = 0.0
		for c in f.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).set_deferred("disabled", true)
		var drop := f.position.y - FLOOR_H * 0.4
		var tw := f.create_tween()
		tw.tween_property(f, "position:y", f.position.y - drop, 0.45 + 0.05 * (k - i)).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.parallel().tween_property(f, "rotation", Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.2), randf_range(-0.3, 0.3)), 0.5)
		tw.tween_callback(_finish_fall.bind(f, k))
	_roof.visible = false
	if lost > 0:
		Comic.sfx(get_tree(), point + Vector3.UP * 2.0, ["KRAKOOM!", "CRUNCH!", "KRASH!"].pick_random(), Color(1.0, 0.6, 0.15), 160)
		Comic.burst(get_tree(), global_position + Vector3.UP * 2.0, base_color.darkened(0.3), 40, 12.0, 0.9, 1.1)
		Comic.burst(get_tree(), global_position + Vector3.UP * 1.0, Color(0.55, 0.5, 0.6), 30, 6.0, 1.4, 1.5)
		_rubble_amount += lost
		_update_rubble()
		Game.bump("floors_lost", lost)
		floors_lost.emit(lost)


func _finish_fall(f: FloorChunk, k: int) -> void:
	f.visible = false
	f.position.y = _rest_y[k]
	f.rotation = Vector3.ZERO


func needs_repair() -> bool:
	for f in floors:
		if f.state > 0:
			return true
	return false


func damage_fraction() -> float:
	var total := 0.0
	for f in floors:
		total += 1.0 - f.hp / f.max_hp
	return total / maxf(1.0, floors.size())


## Rebuilds the lowest destroyed floor, or patches the most damaged one.
## Returns "rebuilt", "patched" or "" when nothing is left to fix.
func repair_step() -> String:
	for k in floors.size():
		var f := floors[k]
		if f.state >= 3:
			f.set_destroyed(false)
			f.position.y = _rest_y[k]
			f.rotation = Vector3.ZERO
			f.scale = Vector3(1.0, 0.05, 1.0)
			var tw := f.create_tween()
			tw.tween_property(f, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_rubble_amount = maxi(0, _rubble_amount - 1)
			_update_rubble()
			if intact_floors() == floors.size():
				_roof.visible = true
			Comic.burst(get_tree(), f.global_position, Color(1.0, 0.85, 0.2), 16, 5.0, 0.4, 0.6)
			changed.emit()
			return "rebuilt"
	var worst: FloorChunk = null
	for f in floors:
		if f.state > 0 and (worst == null or f.hp < worst.hp):
			worst = f
	if worst:
		worst.set_destroyed(false)
		Comic.burst(get_tree(), worst.global_position, Color(0.6, 1.0, 0.6), 12, 4.0, 0.35, 0.5)
		changed.emit()
		return "patched"
	return ""


## Where heroes stand to repair: on the sidewalk in front of the building.
func site_position() -> Vector3:
	return global_position + front_dir * (footprint.y * 0.5 + 2.2)
