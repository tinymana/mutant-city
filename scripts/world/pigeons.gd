class_name Pigeons
extends Node3D
## A flock pecking at the sidewalk. Land near them and they all go up at once.

var hero: Hero
var _birds: Array[Node3D] = []
var _spot: Array[Vector3] = []
var _wings: Array[Node3D] = []
var _up := 0.0
var _t := 0.0


func setup(h: Hero) -> void:
	hero = h
	for i in 7:
		var b := Node3D.new()
		add_child(b)
		var c := Color(0.55, 0.57, 0.66).lerp(Color(0.8, 0.78, 0.76), randf() * 0.6)
		Comic.merged(b, [
			{"size": Vector3(0.15, 0.15, 0.3), "pos": Vector3(0, 0.15, 0), "color": c},
			{"size": Vector3(0.11, 0.13, 0.11), "pos": Vector3(0, 0.27, 0.14), "color": Color(0.3, 0.45, 0.42)},
			{"size": Vector3(0.05, 0.04, 0.08), "pos": Vector3(0, 0.26, 0.22), "color": Color(1.0, 0.7, 0.3)},
		], false)
		for s in [-1.0, 1.0]:
			var w := Node3D.new()
			w.position = Vector3(s * 0.07, 0.2, 0)
			b.add_child(w)
			Comic.merged(w, [{"size": Vector3(0.26, 0.03, 0.2), "pos": Vector3(s * 0.12, 0, 0), "color": c.darkened(0.2)}], false)
			w.set_meta("side", s)
			_wings.append(w)
		b.position = Vector3(randf_range(-1.6, 1.6), 0, randf_range(-1.6, 1.6))
		b.rotation.y = randf() * TAU
		_birds.append(b)
		_spot.append(b.position)


func _process(delta: float) -> void:
	if not is_instance_valid(hero):
		return
	var d := hero.global_position.distance_to(global_position)
	if d > 90.0:
		return
	_t += delta
	if _up <= 0.0 and d < 6.5:
		_up = 14.0
		Comic.sfx(get_tree(), global_position + Vector3.UP * 1.5, "FLAP FLAP FLAP!", Color(0.85, 0.88, 0.95), 60)
	_up = maxf(0.0, _up - delta)
	for i in _birds.size():
		var b := _birds[i]
		if _up > 0.0:
			var a := _t * 0.9 + i * 0.7
			var goal := Vector3(sin(a) * (7.0 + i * 0.6), 9.0 + sin(_t * 1.3 + i) * 1.5, cos(a) * (7.0 + i * 0.6)) if _up > 3.0 else _spot[i]
			var to := goal - b.position
			b.position += to * minf(1.0, delta * 1.8)
			if Vector2(to.x, to.z).length() > 0.3:
				b.rotation.y = lerp_angle(b.rotation.y, atan2(to.x, to.z), 6.0 * delta)
			b.rotation.x = 0.0
		else:
			b.position = b.position.lerp(_spot[i], minf(1.0, delta * 4.0))
			b.rotation.x = maxf(0.0, sin(_t * 3.0 + i * 1.9)) * 0.6
	for w in _wings:
		var s: float = w.get_meta("side")
		w.rotation.z = s * (sin(_t * 24.0) * 0.9 if _up > 0.4 else -1.2)
