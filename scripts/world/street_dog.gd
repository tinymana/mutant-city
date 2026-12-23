class_name StreetDog
extends Node3D
## Somebody's dog. Trots after its person, sits when they stop, barks at capes, and bolts
## when things blow up. It can't be hurt. We checked.

var owner_civ: Civilian
var hero: Hero
var _legs: Array[Node3D] = []
var _tail: Node3D
var _t := randf() * 5.0
var _bark := 4.0


func setup(c: Civilian, h: Hero) -> void:
	owner_civ = c
	hero = h
	var coat: Color = [Color(0.75, 0.55, 0.3), Color(0.25, 0.22, 0.22), Color(0.92, 0.88, 0.8), Color(0.55, 0.35, 0.2)][randi_range(0, 3)]
	Comic.merged(self, [
		{"size": Vector3(0.3, 0.3, 0.7), "pos": Vector3(0, 0.45, 0), "color": coat},
		{"size": Vector3(0.28, 0.28, 0.3), "pos": Vector3(0, 0.7, 0.42), "color": coat.lightened(0.08)},
		{"size": Vector3(0.14, 0.13, 0.2), "pos": Vector3(0, 0.63, 0.64), "color": coat.darkened(0.25)},
		{"size": Vector3(0.08, 0.16, 0.1), "pos": Vector3(-0.13, 0.88, 0.36), "color": coat.darkened(0.3)},
		{"size": Vector3(0.08, 0.16, 0.1), "pos": Vector3(0.13, 0.88, 0.36), "color": coat.darkened(0.3)},
		{"size": Vector3(0.32, 0.07, 0.12), "pos": Vector3(0, 0.56, 0.3), "color": Color(0.9, 0.2, 0.2)},
	])
	for p in [Vector3(-0.1, 0.32, 0.24), Vector3(0.1, 0.32, 0.24), Vector3(-0.1, 0.32, -0.24), Vector3(0.1, 0.32, -0.24)]:
		var l := Node3D.new()
		l.position = p
		add_child(l)
		Comic.merged(l, [{"size": Vector3(0.1, 0.32, 0.1), "pos": Vector3(0, -0.16, 0), "color": coat.darkened(0.12)}])
		_legs.append(l)
	_tail = Node3D.new()
	_tail.position = Vector3(0, 0.56, -0.34)
	add_child(_tail)
	Comic.merged(_tail, [{"size": Vector3(0.07, 0.07, 0.32), "pos": Vector3(0, 0.08, -0.12), "color": coat, "rot": Vector3(0.6, 0, 0)}])
	global_position = c.global_position + Vector3(1, 0, 0)


func _process(delta: float) -> void:
	if not is_instance_valid(owner_civ) or not is_instance_valid(hero):
		queue_free()
		return
	visible = owner_civ.visible
	_t += delta
	var goal := owner_civ.global_position + owner_civ.avatar.global_transform.basis.x * 0.9
	var to := goal - global_position
	var flat := Vector3(to.x, 0, to.z)
	var d := flat.length()
	var sp := minf(7.0, d * 2.2) if d > 0.5 else 0.0
	if d > 30.0:
		global_position = goal
	elif sp > 0.0:
		global_position += flat.normalized() * sp * delta
		rotation.y = lerp_angle(rotation.y, atan2(flat.x, flat.z), 9.0 * delta)
	global_position.y = move_toward(global_position.y, owner_civ.global_position.y, 4.0 * delta)
	for i in 4:
		_legs[i].rotation.x = sin(_t * 14.0 + (0.0 if i in [0, 3] else PI)) * clampf(sp / 5.0, 0.0, 1.0) * 0.8
	_tail.rotation.y = sin(_t * 11.0) * 0.6
	_bark -= delta
	if _bark <= 0.0 and hero.global_position.distance_to(global_position) < 9.0:
		_bark = randf_range(7.0, 16.0)
		Comic.sfx(get_tree(), global_position + Vector3.UP * 1.3, ["WOOF!", "BORK!", "ARF ARF!"].pick_random(), Color(1.0, 0.95, 0.85), 56)
