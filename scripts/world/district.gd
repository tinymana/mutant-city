class_name District
extends Node3D
## Builds one procedurally generated district: a 5 x 2 grid of city blocks on a Manhattan
## street grid by the harbor, with destructible buildings, parked cars, a plaza with a relief
## shelter, residents, and a skyline beyond. The same seed always builds the same district.

signal floors_lost(count: int)

const BLOCK := 34.0
const STREET := 16.0
const COLS := 5
const ROWS := 2

const FACADES := [
	Color(0.72, 0.36, 0.28), Color(0.82, 0.62, 0.45), Color(0.55, 0.52, 0.62), Color(0.42, 0.5, 0.62),
	Color(0.86, 0.78, 0.62), Color(0.62, 0.32, 0.38), Color(0.36, 0.42, 0.5), Color(0.7, 0.55, 0.38),
]

var rng := RandomNumberGenerator.new()
var buildings: Array[Building] = []
var cars: Array[Car] = []
var civilians: Array[Civilian] = []
var intersections: Array[Vector3] = []
var block_centers: Array[Vector3] = []
var hero_spawn := Vector3.ZERO
var shelter_pos := Vector3.ZERO
var half_size := Vector2.ZERO
var total_floors := 0
var district_name := "The Docks"
var plaza_index := 7


func generate(seed_value: int) -> void:
	rng.seed = seed_value
	var inner_w := COLS * BLOCK + (COLS - 1) * STREET
	var inner_d := ROWS * BLOCK + (ROWS - 1) * STREET
	half_size = Vector2(inner_w * 0.5 + STREET, inner_d * 0.5 + STREET)
	_ground(inner_w, inner_d)
	var street_x: Array[float] = []
	var street_z: Array[float] = []
	for i in COLS + 1:
		street_x.append(-inner_w * 0.5 - STREET * 0.5 + i * (BLOCK + STREET))
	for j in ROWS + 1:
		street_z.append(-inner_d * 0.5 - STREET * 0.5 + j * (BLOCK + STREET))
	for x in street_x:
		for z in street_z:
			intersections.append(Vector3(x, 0, z))
	plaza_index = rng.randi_range(1, COLS - 2) + COLS * rng.randi_range(0, 1)
	for j in ROWS:
		for i in COLS:
			var c := Vector3(-inner_w * 0.5 + BLOCK * 0.5 + i * (BLOCK + STREET), 0, -inner_d * 0.5 + BLOCK * 0.5 + j * (BLOCK + STREET))
			block_centers.append(c)
			_block(c, block_centers.size() - 1 == plaza_index)
	_street_markings(street_x, street_z, inner_w, inner_d)
	_parked_cars(street_x, street_z, inner_w, inner_d)
	_harbor()
	_skyline()
	_bounds()
	for b in buildings:
		total_floors += b.floors.size()
		b.floors_lost.connect(func(n: int) -> void: floors_lost.emit(n))


func _ground(inner_w: float, inner_d: float) -> void:
	var ground := StaticBody3D.new()
	ground.collision_layer = Combat.WORLD
	add_child(ground)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(inner_w + STREET * 2 + 400, 1.0, inner_d + STREET * 2 + 400)
	cs.shape = shape
	cs.position.y = -0.5
	ground.add_child(cs)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(inner_w + STREET * 2 + 120, inner_d + STREET * 2 + 30)
	mi.mesh = pm
	mi.material_override = Comic.material(Color(0.22, 0.2, 0.27), false)
	mi.position = Vector3(0, 0, -15)
	ground.add_child(mi)


func _block(c: Vector3, plaza: bool) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Combat.WORLD
	add_child(body)
	body.position = c
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(BLOCK, 0.3, BLOCK)
	cs.shape = shape
	cs.position.y = 0.15
	body.add_child(cs)
	Comic.box(body, Vector3(BLOCK, 0.3, BLOCK), Color(0.62, 0.6, 0.66), Vector3(0, 0.15, 0))
	for corner in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(1, 0, 1)]:
		_lamp(c + corner * (BLOCK * 0.5 - 1.0))
	if plaza:
		_plaza(c)
		return
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var lot := c + Vector3(sx * 8.5, 0.3, sz * 8.5)
			if rng.randf() < 0.08:
				_tree(lot)
				continue
			var b := Building.new()
			add_child(b)
			b.position = lot
			var floors := rng.randi_range(3, 8)
			if rng.randf() < 0.18:
				floors = rng.randi_range(10, 13)
			var size := Vector2(rng.randf_range(11.0, 14.5), rng.randf_range(11.0, 14.5))
			var window := Color(1.0, 0.86, 0.45) if rng.randf() < 0.7 else Color(0.6, 0.85, 1.0)
			b.build(size, floors, FACADES[rng.randi_range(0, FACADES.size() - 1)], window, rng, Vector3(0, 0, sz))
			buildings.append(b)
	for k in 3:
		var civ := Civilian.new()
		add_child(civ)
		civ.position = c + Vector3(rng.randf_range(-BLOCK * 0.45, BLOCK * 0.45), 0.35, (BLOCK * 0.5 - 1.2) * (1 if rng.randf() < 0.5 else -1))
		civ.setup(rng)
		civilians.append(civ)


func _plaza(c: Vector3) -> void:
	hero_spawn = c + Vector3(0, 1.0, BLOCK * 0.5 + 4.0)
	shelter_pos = c + Vector3(-6, 0.3, -4)
	Comic.box(self, Vector3(BLOCK - 4, 0.12, BLOCK - 4), Color(0.36, 0.62, 0.36), c + Vector3(0, 0.36, 0), false)
	for p in [Vector3(9, 0, 9), Vector3(-10, 0, 10), Vector3(11, 0, -8), Vector3(3, 0, -11), Vector3(-12, 0, 2)]:
		_tree(c + p + Vector3(0, 0.3, 0))
	# The relief shelter where heroes serve the city between fights.
	var tent := Node3D.new()
	add_child(tent)
	tent.position = shelter_pos
	for leg in [Vector3(-3, 1.3, -2), Vector3(3, 1.3, -2), Vector3(-3, 1.3, 2), Vector3(3, 1.3, 2)]:
		Comic.box(tent, Vector3(0.2, 2.6, 0.2), Color(0.85, 0.85, 0.85), leg)
	Comic.box(tent, Vector3(6.8, 0.35, 4.8), Color(0.95, 0.95, 0.95), Vector3(0, 2.75, 0))
	Comic.box(tent, Vector3(6.9, 0.2, 0.9), Color(0.85, 0.15, 0.15), Vector3(0, 3.0, 0))
	Comic.box(tent, Vector3(4.0, 0.9, 1.0), Color(0.6, 0.42, 0.25), Vector3(0, 0.45, 1.2))
	for k in 4:
		Comic.box(tent, Vector3(0.7, 0.6, 0.7), Color(0.75, 0.6, 0.35), Vector3(-1.5 + k, 1.2, 1.2))
	var sign_label := Label3D.new()
	sign_label.text = "RELIEF SHELTER"
	sign_label.font = Comic.font()
	sign_label.font_size = 96
	sign_label.outline_size = 20
	sign_label.outline_modulate = Comic.INK
	sign_label.pixel_size = 0.012
	sign_label.position = Vector3(0, 3.6, 2.5)
	tent.add_child(sign_label)


func _tree(p: Vector3) -> void:
	var t := StaticBody3D.new()
	t.collision_layer = Combat.WORLD
	add_child(t)
	t.position = p
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.4
	cyl.height = 3.0
	cs.shape = cyl
	cs.position.y = 1.5
	t.add_child(cs)
	Comic.box(t, Vector3(0.5, 3.0, 0.5), Color(0.42, 0.28, 0.18), Vector3(0, 1.5, 0))
	Comic.sphere(t, 2.0 + rng.randf() * 0.6, Color(0.28, 0.58, 0.3).lightened(rng.randf() * 0.15), Vector3(0, 4.0, 0))


func _lamp(p: Vector3) -> void:
	var l := Node3D.new()
	add_child(l)
	l.position = p + Vector3(0, 0.3, 0)
	Comic.box(l, Vector3(0.18, 5.0, 0.18), Color(0.2, 0.22, 0.24), Vector3(0, 2.5, 0))
	Comic.box(l, Vector3(0.7, 0.25, 0.4), Color(1.0, 0.9, 0.55), Vector3(0, 5.0, 0), false)


func _street_markings(street_x: Array[float], street_z: Array[float], inner_w: float, inner_d: float) -> void:
	var yellow := Color(1.0, 0.8, 0.15)
	for z in street_z:
		var x := -inner_w * 0.5 - STREET
		while x < inner_w * 0.5 + STREET:
			Comic.box(self, Vector3(3.0, 0.03, 0.3), yellow, Vector3(x, 0.02, z), false)
			x += 6.0
	for x in street_x:
		var z := -inner_d * 0.5 - STREET
		while z < inner_d * 0.5 + STREET:
			Comic.box(self, Vector3(0.3, 0.03, 3.0), yellow, Vector3(x, 0.02, z), false)
			z += 6.0
	# Crosswalks at every intersection.
	for p in intersections:
		for k in 6:
			Comic.box(self, Vector3(0.7, 0.03, 4.0), Color(0.92, 0.92, 0.92), p + Vector3(-5.0 + k * 2.0, 0.025, STREET * 0.5 + 2.2), false)


func _parked_cars(street_x: Array[float], street_z: Array[float], inner_w: float, inner_d: float) -> void:
	for z in street_z:
		var x := -inner_w * 0.5
		while x < inner_w * 0.5:
			for side in [-1.0, 1.0]:
				if rng.randf() < 0.32 and not _near_intersection(Vector3(x, 0, z)):
					_car(Vector3(x, 0.05, z + side * 5.4), PI * 0.5)
			x += 8.0
	for x in street_x:
		var z := -inner_d * 0.5
		while z < inner_d * 0.5:
			for side in [-1.0, 1.0]:
				if rng.randf() < 0.32 and not _near_intersection(Vector3(x, 0, z)):
					_car(Vector3(x + side * 5.4, 0.05, z), 0.0)
			z += 8.0


func _near_intersection(p: Vector3) -> bool:
	for i in intersections:
		if absf(i.x - p.x) < STREET * 0.75 and absf(i.z - p.z) < STREET * 0.75:
			return true
	return false


func _car(p: Vector3, yaw: float) -> void:
	var car := Car.new()
	add_child(car)
	car.position = p
	car.rotation.y = yaw
	car.setup(rng)
	cars.append(car)


func _harbor() -> void:
	var edge := half_size.y
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1200, 500)
	water.mesh = pm
	water.material_override = Comic.material(Color(0.2, 0.45, 0.7), false)
	water.position = Vector3(0, -0.6, edge + 250)
	add_child(water)
	Comic.box(self, Vector3(half_size.x * 2 + 120, 0.6, 3.0), Color(0.45, 0.42, 0.48), Vector3(0, -0.3, edge + 1.5))
	for k in 6:
		var px := -half_size.x + 20 + k * (half_size.x * 2 - 40) / 5.0
		Comic.box(self, Vector3(6, 0.6, 26), Color(0.5, 0.38, 0.28), Vector3(px, -0.1, edge + 15))
	var rail := Comic.box(self, Vector3(half_size.x * 2, 1.0, 0.2), Color(0.25, 0.25, 0.3), Vector3(0, 0.5, edge + 0.2))
	rail.name = "HarborRail"


func _skyline() -> void:
	var colors := [Color(0.3, 0.24, 0.42), Color(0.36, 0.28, 0.48), Color(0.26, 0.22, 0.36)]
	for k in 70:
		var side := rng.randi_range(0, 2)
		var p := Vector3.ZERO
		match side:
			0:
				p = Vector3(rng.randf_range(-half_size.x - 120, half_size.x + 120), 0, -half_size.y - rng.randf_range(30, 160))
			1:
				p = Vector3(-half_size.x - rng.randf_range(30, 140), 0, rng.randf_range(-half_size.y - 100, half_size.y))
			2:
				p = Vector3(half_size.x + rng.randf_range(30, 140), 0, rng.randf_range(-half_size.y - 100, half_size.y))
		var h := rng.randf_range(25, 95)
		var w := rng.randf_range(12, 26)
		Comic.box(self, Vector3(w, h, w), colors[k % 3], p + Vector3(0, h * 0.5, 0), false)
	# A spire on the horizon, Manhattan-style.
	var spire := Vector3(30, 0, -half_size.y - 140)
	Comic.box(self, Vector3(30, 140, 30), Color(0.34, 0.28, 0.46), spire + Vector3(0, 70, 0), false)
	Comic.box(self, Vector3(18, 40, 18), Color(0.38, 0.3, 0.5), spire + Vector3(0, 160, 0), false)
	Comic.box(self, Vector3(3, 50, 3), Color(0.42, 0.34, 0.56), spire + Vector3(0, 205, 0), false)


func _bounds() -> void:
	var walls := StaticBody3D.new()
	walls.collision_layer = Combat.WORLD
	add_child(walls)
	var hx := half_size.x
	var hz := half_size.y
	for d in [[Vector3(0, 30, -hz - 1), Vector3(hx * 2 + 4, 60, 2)], [Vector3(0, 30, hz + 1), Vector3(hx * 2 + 4, 60, 2)],
			[Vector3(-hx - 1, 30, 0), Vector3(2, 60, hz * 2 + 4)], [Vector3(hx + 1, 30, 0), Vector3(2, 60, hz * 2 + 4)]]:
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = d[1]
		cs.shape = shape
		cs.position = d[0]
		walls.add_child(cs)


func destruction_fraction() -> float:
	var lost := 0
	for b in buildings:
		lost += b.floors.size() - b.intact_floors()
	return float(lost) / maxf(1.0, total_floors)


func panic(at: Vector3, radius := 25.0) -> void:
	for c in civilians:
		if is_instance_valid(c) and c.global_position.distance_to(at) < radius:
			c.panic(at)


func random_street_point() -> Vector3:
	return intersections[rng.randi_range(0, intersections.size() - 1)]
