class_name Crater
extends Node3D
## A hole in the street with the asphalt pushed up around it. Somebody has to fill it in.

var radius := 3.0
var fixed := false


static func make(district: District, at: Vector3, r: float, by_hero: bool) -> Crater:
	if City.now and at.x < 2000.0:
		district = City.at(at)
	if district == null or at.y > 0.9 or at.x > 2000.0 or absf(at.x) > district.half_size.x or absf(at.z - district.origin.z) > district.half_size.y:
		return null
	for c in district.craters:
		if is_instance_valid(c) and c.global_position.distance_to(at) < c.radius + r * 0.5:
			return null
	while district.craters.size() >= 14:
		var old: Crater = district.craters.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	var k := Crater.new()
	k.radius = r
	district.add_child(k)
	k.global_position = Vector3(at.x, 0.0 if at.y < 0.25 else 0.3, at.z)
	k._build()
	district.craters.append(k)
	Net.crater(at, r)
	if by_hero:
		Game.cause_damage(20000, 0.8, at, "street", k)
	for n in 5:
		Debris.throw(at + Vector3.UP * 0.5, Vector3(randf_range(-5, 5), randf_range(5, 9), randf_range(-5, 5)), Color(0.3, 0.28, 0.33), randf_range(0.35, 0.7), null)
	return k


func _build() -> void:
	var road := Color(0.24, 0.22, 0.29)
	var pieces: Array = []
	for i in 5:
		var s := radius * (1.25 - i * 0.2)
		pieces.append({"size": Vector3(s, 0.03, s), "pos": Vector3(0, 0.03 + i * 0.006, 0), "color": Color(0.1, 0.08, 0.12).lerp(Color(0.2, 0.15, 0.14), i / 5.0), "rot": Vector3(0, i * 0.5 + randf(), 0)})
	var n := int(radius * 5.0)
	for i in n:
		var a := TAU * i / n + randf_range(-0.12, 0.12)
		var d := radius * randf_range(0.72, 0.98)
		var tilt := randf_range(0.2, 0.5)
		pieces.append({"size": Vector3(randf_range(0.45, 0.85), 0.18, randf_range(0.4, 0.75)), "pos": Vector3(sin(a) * d, 0.16, cos(a) * d), "color": road.lightened(randf() * 0.12), "rot": Vector3(-tilt, a, 0)})
	Comic.merged(self, pieces)
	pieces = []
	# Cracks running out from it.
	for i in 6:
		var a := TAU * i / 6.0 + randf() * 0.6
		var d := radius * 1.35
		pieces.append({"size": Vector3(0.09, 0.02, radius * randf_range(0.6, 1.1)), "pos": Vector3(sin(a) * d, 0.035, cos(a) * d), "color": Color(0.07, 0.06, 0.09), "rot": Vector3(0, a, 0)})
	Comic.merged(self, pieces, false)


func fill() -> void:
	fixed = true
	Net.crater_filled(global_position)
	Game.repair_blame(self, global_position)
	Comic.burst(get_tree(), global_position + Vector3.UP * 0.3, Color(0.4, 0.38, 0.44), 16, 4.0)
	queue_free()
