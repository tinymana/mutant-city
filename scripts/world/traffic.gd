class_name Traffic
extends Node
## Keeps the district's streets moving: cars, taxis, buses and motorcycles driving lanes
## around the street grid, turning at intersections, and replacing the ones that got
## wrecked or abandoned (somewhere away from the hero, after a while).

const LANE := 2.2
## How far from an intersection's center a lane starts and ends (the turn happens inside).
const CLEAR := 7.0

var district: District
var vehicles: Array[Vehicle] = []
var target_count := 12
var _xs: Array[float] = []
var _zs: Array[float] = []
var _respawn := 0.0
var _abandoned: Array[Vehicle] = []


func setup(d: District, street_x: Array[float], street_z: Array[float]) -> void:
	district = d
	_xs = street_x
	_zs = street_z
	target_count = int(round(12.0 * float({"financial": 1.25, "midtown": 1.25, "uptown": 1.0, "docks": 0.7, "oldquarter": 0.6}.get(d.style_id, 1.0))))
	for k in target_count:
		spawn(k)


func _node(i: int) -> Vector3:
	return district.intersections[i]


func _neighbors(i: int) -> Array[int]:
	var rows := _zs.size()
	var xi := i / rows
	var zi := i % rows
	var out: Array[int] = []
	if xi > 0:
		out.append(i - rows)
	if xi < _xs.size() - 1:
		out.append(i + rows)
	if zi > 0:
		out.append(i - 1)
	if zi < rows - 1:
		out.append(i + 1)
	return out


func _lane_offset(a: int, b: int) -> Vector3:
	var d := (_node(b) - _node(a)).normalized()
	return d.cross(Vector3.UP) * LANE


## A new vehicle on a random street, k-th of the initial batch (or a respawn when k < 0).
func spawn(k := -1) -> Vehicle:
	var rng := district.rng
	var roll := rng.randf()
	var kind := "bus" if roll < 0.14 else ("moto" if roll < 0.36 else "car")
	var hero := get_tree().get_first_node_in_group("heroes") as Node3D if is_inside_tree() else null
	var a := 0
	var b := 0
	var t := 0.5
	for attempt in 30:
		a = rng.randi_range(0, district.intersections.size() - 1)
		var ns := _neighbors(a)
		b = ns[rng.randi_range(0, ns.size() - 1)]
		t = rng.randf_range(0.2, 0.8)
		var p := _node(a).lerp(_node(b), t)
		var ok := true
		for v in vehicles:
			if is_instance_valid(v) and v.global_position.distance_to(p) < 14.0:
				ok = false
				break
		if ok and k < 0 and hero and hero.global_position.distance_to(p) < 55.0:
			ok = false
		if ok:
			break
	var v := Vehicle.new()
	district.add_child(v)
	v.setup_vehicle(rng, kind, self)
	var o := _lane_offset(a, b)
	var start := _node(a).lerp(_node(b), t) + o
	var dir := (_node(b) - _node(a)).normalized()
	v._yaw = atan2(dir.x, dir.z)
	v.global_transform = Transform3D(Basis(Vector3.UP, v._yaw), Vector3(start.x, 0.05, start.z))
	v._leg = Vector2i(a, b)
	v._path.append(_node(b) + o - dir * CLEAR)
	v.speed = v.cruise
	vehicles.append(v)
	return v


## Queue the turn through the next intersection and the length of the street after it.
func next_leg(v: Vehicle) -> void:
	var a := v._leg.x
	var b := v._leg.y
	var ns := _neighbors(b)
	if ns.size() > 1:
		ns.erase(a)
	var c: int = ns[district.rng.randi_range(0, ns.size() - 1)]
	var d1 := (_node(b) - _node(a)).normalized()
	var d2 := (_node(c) - _node(b)).normalized()
	var o1 := _lane_offset(a, b)
	var o2 := _lane_offset(b, c)
	var p0 := _node(b) + o1 - d1 * CLEAR
	var p2 := _node(b) + o2 + d2 * CLEAR
	var ctrl := _node(b) + o1 if d1.dot(d2) > 0.9 else (_node(b) if d1.dot(d2) < -0.9 else _node(b) + o1 + o2)
	for s in range(1, 7):
		var u := s / 6.0
		v._path.append(p0.lerp(ctrl, u).lerp(ctrl.lerp(p2, u), u))
	v._path.append(_node(c) + o2 - d2 * CLEAR)
	v._leg = Vector2i(b, c)


## Blocked for good (rubble, a wreck): U-turn and head back the way it came.
func turn_around(v: Vehicle) -> void:
	var a := v._leg.x
	var b := v._leg.y
	var back := (_node(a) - _node(b)).normalized()
	var o := _lane_offset(b, a)
	v._path.clear()
	var here := v.global_position
	v._path.append(here + o * 2.0 + back * 3.0)
	v._path.append(_node(a) + o - back * CLEAR)
	v._leg = Vector2i(b, a)


func vehicle_stopped(v: Vehicle) -> void:
	vehicles.erase(v)
	if not v.is_wreck:
		_abandoned.append(v)


## Fights nearby: drivers floor it.
func panic(at: Vector3, radius: float) -> void:
	for v in vehicles:
		if is_instance_valid(v) and v.global_position.distance_to(at) < radius:
			v.panic()


func _physics_process(delta: float) -> void:
	vehicles.assign(vehicles.filter(func(v: Variant) -> bool: return is_instance_valid(v) and (v as Vehicle).driving))
	_respawn -= delta
	if _respawn <= 0.0:
		_respawn = 8.0
		if vehicles.size() < target_count:
			spawn()
		# Don't let abandoned cars pile up: the oldest ones get towed when nobody's looking.
		_abandoned.assign(_abandoned.filter(func(v: Variant) -> bool: return is_instance_valid(v) and not (v as Vehicle).is_wreck))
		if _abandoned.size() > 6:
			var old: Vehicle = _abandoned.pop_front()
			var hero := get_tree().get_first_node_in_group("heroes") as Node3D
			if hero == null or hero.global_position.distance_to(old.global_position) > 60.0:
				old.queue_free()
			else:
				_abandoned.append(old)
