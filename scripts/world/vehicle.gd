class_name Vehicle
extends Car
## Moving traffic: a car, taxi, bus or motorcycle that drives the street grid with people
## inside. Keeps to its lane, stops for people, other vehicles and rubble, honks and
## speeds off when a fight breaks out. Knock it hard or wreck it and it stops for good,
## and the people inside get hurt: they land beside it, hurt, until a hero helps them up.
## If a hero did it, every rider is on that hero's tab.

## How many people are inside.
var riders := 1
var kind := "car"
var driving := true
var speed := 0.0
var cruise := 11.0
var traffic: Traffic
var _path: Array[Vector3] = []
var _leg := Vector2i(-1, -1)  # intersection indices: from, to
var _stuck := 0.0
var _panic := 0.0
var _honk_cd := 0.0
var _hurt_done := false
var _last_info: Dictionary = {}
var _yaw := 0.0
## While > 0 the driver ignores other vehicles (a hero waved them through a jam).
var _waved := 0.0
## What stopped us last ("", "person", "vehicle", "wall").
var blocked_by := ""


func setup_vehicle(rng: RandomNumberGenerator, k: String, t: Traffic) -> void:
	kind = k
	traffic = t
	add_to_group("traffic")
	match kind:
		"bus":
			_build(rng, Vector3(2.7, 2.9, 11.0))
			riders = rng.randi_range(8, 14)
			cruise = 8.0
			wreck_cost = 120000
			wreck_trust = 4.0
			wreck_what = "bus"
			hp = 180.0
			mass = 4000.0
		"moto":
			_build(rng, Vector3(0.9, 1.6, 2.2))
			riders = 1
			cruise = 14.0
			wreck_cost = 15000
			wreck_trust = 1.5
			hp = 30.0
			mass = 250.0
		_:
			setup(rng)
			riders = 2 if _taxi else rng.randi_range(1, 2)
			cruise = rng.randf_range(10.0, 12.5)
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC


func _build(rng: RandomNumberGenerator, size: Vector3) -> void:
	add_to_group("cars")
	collision_layer = Combat.PROPS
	collision_mask = Combat.WORLD | Combat.PROPS
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position.y = size.y * 0.5 + 0.05
	add_child(cs)
	_body = Node3D.new()
	add_child(_body)
	var pieces: Array = []
	if kind == "bus":
		var stripe: Color = [Color(0.15, 0.45, 0.85), Color(0.9, 0.25, 0.25), Color(0.2, 0.65, 0.4)][rng.randi_range(0, 2)]
		var shell := Color(0.95, 0.94, 0.9)
		pieces.append({"size": Vector3(2.7, 2.5, 11.0), "color": shell, "pos": Vector3(0, 1.55, 0)})
		pieces.append({"size": Vector3(2.74, 0.35, 11.04), "color": stripe, "pos": Vector3(0, 0.75, 0)})
		pieces.append({"size": Vector3(2.76, 0.8, 9.6), "color": Color(0.45, 0.72, 0.9), "pos": Vector3(0, 2.05, -0.4)})
		pieces.append({"size": Vector3(2.3, 0.9, 0.06), "color": Color(0.45, 0.72, 0.9), "pos": Vector3(0, 2.0, 5.52)})
		pieces.append({"size": Vector3(1.6, 0.35, 0.1), "color": Comic.INK, "pos": Vector3(0, 2.75, 5.55)})
		pieces.append({"size": Vector3(2.6, 0.12, 10.6), "color": stripe.darkened(0.2), "pos": Vector3(0, 2.86, 0)})
		for z in [-3.8, 0.4, 3.8]:
			for x in [-1.3, 1.3]:
				pieces.append({"size": Vector3(0.35, 0.9, 0.9), "color": Comic.INK.lightened(0.1), "pos": Vector3(x, 0.45, z)})
		add_lights(2.7, 5.5, 0.85)
	else:
		var paint: Color = COLORS[rng.randi_range(0, COLORS.size() - 1)]
		pieces.append({"size": Vector3(0.3, 0.7, 0.7), "color": Comic.INK.lightened(0.1), "pos": Vector3(0, 0.38, 0.8)})
		pieces.append({"size": Vector3(0.3, 0.7, 0.7), "color": Comic.INK.lightened(0.1), "pos": Vector3(0, 0.38, -0.8)})
		pieces.append({"size": Vector3(0.45, 0.4, 1.6), "color": Comic.INK.lightened(0.2), "pos": Vector3(0, 0.7, 0)})
		pieces.append({"size": Vector3(0.55, 0.35, 0.7), "color": paint, "pos": Vector3(0, 0.95, 0.35)})
		# The rider: jacket, legs, a helmet that hides the face.
		var jacket: Color = [Color(0.15, 0.15, 0.18), Color(0.55, 0.2, 0.15), Color(0.2, 0.3, 0.55)][rng.randi_range(0, 2)]
		pieces.append({"size": Vector3(0.5, 0.65, 0.35), "color": jacket, "pos": Vector3(0, 1.4, -0.15), "rot": Vector3(0.35, 0, 0)})
		pieces.append({"size": Vector3(0.55, 0.3, 0.7), "color": Color(0.2, 0.22, 0.3), "pos": Vector3(0, 1.0, -0.25)})
		pieces.append({"size": Vector3(0.36, 0.36, 0.4), "color": paint.lightened(0.15), "pos": Vector3(0, 1.88, 0.0)})
		pieces.append({"size": Vector3(0.3, 0.12, 0.05), "color": Color(0.2, 0.25, 0.35), "pos": Vector3(0, 1.88, 0.21)})
	Comic.merged(_body, pieces)


func take_hit(info: Dictionary) -> void:
	_last_info = info
	super.take_hit(info)
	var kb: Vector3 = info.get("knockback", Vector3.ZERO)
	if not freeze or is_wreck:
		_stop()
	if not _hurt_done and (is_wreck or kb.length() > 8.0):
		_hurt_riders(Combat.by_hero(info))


func _stop() -> void:
	if not driving:
		return
	driving = false
	speed = 0.0
	if traffic:
		traffic.vehicle_stopped(self)


func _wreck() -> void:
	super._wreck()
	_stop()
	if traffic and traffic.district and not traffic.district.cars.has(self):
		traffic.district.cars.append(self)
	if not _hurt_done:
		_hurt_riders(Combat.by_hero(_last_info))


## The people inside are hurt: up to four land beside the vehicle and stay down until a
## hero helps them up. Each one carries their share of the blame if a hero did it.
func _hurt_riders(by_hero: bool) -> void:
	_hurt_done = true
	if riders <= 0 or traffic == null or traffic.district == null:
		return
	var d := traffic.district
	var shown := mini(riders, 4)
	var side := global_transform.basis.x.normalized()
	side.y = 0.0
	var fwd := global_transform.basis.z.normalized()
	fwd.y = 0.0
	if by_hero:
		Game.hurt_residents(riders)
	var total_trust := minf(7.0 * riders, 25.0)
	var left := riders
	for k in shown:
		var share := int(ceil(float(left) / float(shown - k)))
		left -= share
		var civ := Civilian.new()
		d.add_child(civ)
		# Spread out along both sides so nobody's label sits on top of anyone else's.
		var along := (float(k / 2) - 0.5) * (4.0 if kind == "bus" else 2.2)
		var at := global_position + side * (2.6 if k % 2 == 0 else -2.6) * (1.6 if kind == "bus" else 1.0) + fwd * along
		civ.global_position = Vector3(at.x, 0.4, at.z)
		civ.setup(d.rng, true, d.style.get("outfits", []))
		civ.set_hurt()
		d.civilians.append(civ)
		if by_hero:
			Game.cause_damage(30000 * share, total_trust * float(share) / float(riders), civ.global_position, "residents:%d" % share, civ)
	riders = 0


## Drive along the queued path. Points come from Traffic.next_leg().
func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if not driving:
		return
	if collision_layer == 0 or not freeze:
		_stop()
		return
	_honk_cd -= delta
	_panic = maxf(0.0, _panic - delta)
	if _path.size() < 4 and traffic:
		traffic.next_leg(self)
	if _path.is_empty():
		return
	var target_speed := cruise * (1.55 if _panic > 0.0 else 1.0)
	var fwd := Vector3(sin(_yaw), 0, cos(_yaw))
	_waved = maxf(0.0, _waved - delta)
	var blocked := _blocked_ahead(fwd)
	blocked_by = blocked
	if blocked != "":
		target_speed = 0.0
		_stuck += delta
		if blocked == "person" and _honk_cd <= 0.0 and speed < 1.0:
			_honk_cd = 3.5
			Comic.sfx(get_tree(), global_position + Vector3.UP * 3.0, "HONK!", Color(1, 1, 1), 60)
			# Shoo! Whoever's standing in the road gets out of the way.
			for c in traffic.district.civilians if traffic else []:
				if is_instance_valid(c) and not c.trapped and _in_front(global_position, fwd, (c as Node3D).global_position, 12.0, 2.5):
					c.panic(global_position)
		# Blocked for good (rubble, a wreck, someone hurt lying in the road): turn around.
		# Stuck in a queue behind moving traffic: wait much longer before giving up, so a
		# whole line doesn't U-turn at once.
		var patience := 3.0 if blocked == "wall" else (5.0 if blocked == "person" else 14.0)
		if traffic and _stuck > patience:
			traffic.turn_around(self)
			_stuck = 0.0
	else:
		_stuck = 0.0
	speed = move_toward(speed, target_speed, (16.0 if target_speed < speed else 6.0) * delta)
	var step := speed * delta
	var pos := global_position
	while step > 0.0 and not _path.is_empty():
		var to := _path[0] - pos
		to.y = 0.0
		var dist := to.length()
		if dist <= step:
			pos = Vector3(_path[0].x, pos.y, _path[0].z)
			step -= dist
			_path.pop_front()
		else:
			pos += to / dist * step
			step = 0.0
	if not _path.is_empty():
		var aim := _path[0] - pos
		if Vector2(aim.x, aim.z).length() > 0.05:
			_yaw = lerp_angle(_yaw, atan2(aim.x, aim.z), minf(1.0, 9.0 * delta))
	global_transform = Transform3D(Basis(Vector3.UP, _yaw), Vector3(pos.x, 0.05, pos.z))


## "" when the way is clear, "person"/"vehicle" when someone is in front, "wall" when
## something solid (rubble, a wreck, a building) blocks the lane.
func _blocked_ahead(fwd: Vector3) -> String:
	var half := 6.5 if kind == "bus" else 2.6
	var look := half + 2.0 + speed * 0.45
	var me := global_position
	for h in get_tree().get_nodes_in_group("heroes"):
		var hp3 := (h as Node3D).global_position
		if hp3.y < 3.0 and _in_front(me, fwd, hp3, look, 2.2):
			return "person"
	for c in traffic.district.civilians if traffic else []:
		if is_instance_valid(c) and _in_front(me, fwd, (c as Node3D).global_position, look, 1.8):
			return "person"
	if _waved <= 0.0 and traffic:
		var in_box := traffic.in_intersection(me)
		for v in traffic.vehicles:
			if v == self or not is_instance_valid(v):
				continue
			var ov := v as Vehicle
			if not _in_front(me, fwd, ov.global_position, look + (6.5 if ov.kind == "bus" else 2.6), 2.0):
				continue
			var same_way := Vector3(sin(ov._yaw), 0, cos(ov._yaw)).dot(fwd) > 0.5
			# Same lane: follow it. Crossing traffic: whoever is already in the
			# intersection goes first, so two cars never wait on each other forever.
			if same_way or (not in_box and traffic.in_intersection(ov.global_position)):
				return "vehicle"
	var q := PhysicsRayQueryParameters3D.create(me + Vector3.UP * 1.0 + fwd * half, me + Vector3.UP * 1.0 + fwd * (half + 3.0 + speed * 0.3), Combat.WORLD | Combat.PROPS, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		return "wall"
	return ""


static func _in_front(me: Vector3, fwd: Vector3, p: Vector3, look: float, width: float) -> bool:
	var d := p - me
	d.y = 0.0
	var ahead := d.dot(fwd)
	if ahead < 0.5 or ahead > look:
		return false
	return absf(d.dot(fwd.cross(Vector3.UP))) < width


func panic() -> void:
	if not driving:
		return
	if _panic <= 0.0 and _honk_cd <= 0.0:
		_honk_cd = 4.0
		Comic.sfx(get_tree(), global_position + Vector3.UP * 3.0, ["HONK! HONK!", "BEEEP!", "SCREEECH!"].pick_random(), Color(1, 1, 1), 70)
	_panic = 6.0
