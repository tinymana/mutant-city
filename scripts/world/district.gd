class_name District
extends Node3D
## Builds one procedurally generated district of the island: an 8 x 4 grid of city blocks
## with destructible buildings, parked cars, a plaza with a relief shelter, residents and a
## its own look. City joins the five of them into one island. A style from Island.DISTRICTS sets the look (heights, facades, glass,
## signage, trees, lanterns, who lives there). Same seed, same district.

signal floors_lost(count: int)

const BLOCK := 34.0
const STREET := 16.0
const COLS := 8
const ROWS := 4

const FACADES := [
	Color(0.72, 0.36, 0.28), Color(0.82, 0.62, 0.45), Color(0.55, 0.52, 0.62), Color(0.42, 0.5, 0.62),
	Color(0.86, 0.78, 0.62), Color(0.62, 0.32, 0.38), Color(0.36, 0.42, 0.5), Color(0.7, 0.55, 0.38),
]

var rng := RandomNumberGenerator.new()
var buildings: Array[Building] = []
var cars: Array[Car] = []
var props: Array[Prop] = []
var civilians: Array[Civilian] = []
var intersections: Array[Vector3] = []
var block_centers: Array[Vector3] = []
var hero_spawn := Vector3.ZERO
var shelter_pos := Vector3.ZERO
var half_size := Vector2.ZERO
var total_floors := 0
var district_name := "The Docks"
var style_id := "docks"
var style: Dictionary = {}
var plaza_index := 7
## Green blocks besides the main plaza.
var _parks: Array = []
var _tower_blocks: Array = []
var traffic: Traffic
var craters: Array[Crater] = []
## How many cars were parked here to start with (the same on every machine).
var parked := 0


## Where this district sits on the island. Everything inside is built around its own middle.
var origin := Vector3.ZERO
## Another district starts right north of us: they own the street in between.
var shared_north := false
## Everything is built, restored and safe to play in.
var done := false
var _todo: Array[Callable] = []
var _seed := 0


## Builds the whole district at once.
func generate(seed_value: int, district_style := "docks") -> void:
	begin(seed_value, district_style)
	while step():
		pass


## Plans the district and lines up the work: hundreds of small steps, so the next district
## can go up while you're flying toward it. Same seed, same district, however it's sliced.
func begin(seed_value: int, district_style := "docks") -> void:
	position = origin
	_seed = seed_value
	rng.seed = seed_value
	style_id = district_style
	style = Island.style(district_style)
	district_name = style["name"]
	var inner_w := COLS * BLOCK + (COLS - 1) * STREET
	var inner_d := ROWS * BLOCK + (ROWS - 1) * STREET
	half_size = Vector2(inner_w * 0.5 + STREET, inner_d * 0.5 + STREET)
	var street_x: Array[float] = []
	var street_z: Array[float] = []
	for i in COLS + 1:
		street_x.append(-inner_w * 0.5 - STREET * 0.5 + i * (BLOCK + STREET))
	for j in ROWS + 1:
		street_z.append(-inner_d * 0.5 - STREET * 0.5 + j * (BLOCK + STREET))
	for x in street_x:
		for z in street_z:
			intersections.append(origin + Vector3(x, 0, z))
	_roles()
	for i in COLS * ROWS:
		block_centers.append(origin + block_at(i))
	for i in COLS * ROWS:
		_todo.append(_block.bind(block_at(i), i == plaza_index, i))
		if i == plaza_index or i in _parks:
			continue
		if i in _tower_blocks:
			_todo.append(_skyscraper.bind(block_at(i), i))
		else:
			for k in 4:
				_todo.append(_lot.bind(block_at(i), i, k))
			_todo.append(_strollers.bind(block_at(i)))
	_todo.append(_street_markings.bind(street_x, street_z, inner_w, inner_d))
	for z in street_z:
		_todo.append(_park_along_x.bind(z, inner_w))
	for x in street_x:
		_todo.append(_park_along_z.bind(x, inner_d))
	if style.get("lanterns", false):
		_todo.append(_lanterns.bind(street_x, street_z, inner_w, inner_d))
	_todo.append(_finish.bind(street_x, street_z))


## Does the next bit of building work. False when there's nothing left.
func step() -> bool:
	if _todo.is_empty():
		return false
	(_todo.pop_front() as Callable).call()
	return not _todo.is_empty()


func _finish(street_x: Array[float], street_z: Array[float]) -> void:
	parked = cars.size()
	for c in cars:
		Comic.only_near(c, 130.0)
	for k in range(0, props.size(), 60):
		_todo.append(_shy.bind(k))
	_todo.append(func() -> void:
		traffic = Traffic.new()
		traffic.name = "Traffic"
		add_child(traffic)
		traffic.setup(self, street_x, street_z)
		_pick_spawn()
		for b in buildings:
			total_floors += b.floors.size()
			b.floors_lost.connect(func(n: int) -> void: floors_lost.emit(n))
		done = true)


func _shy(from: int) -> void:
	for k in range(from, mini(from + 60, props.size())):
		Comic.only_near(props[k], 110.0)


## The middle of a block, seen from the middle of the district.
static func block_at(i: int) -> Vector3:
	var w := COLS * BLOCK + (COLS - 1) * STREET
	var d := ROWS * BLOCK + (ROWS - 1) * STREET
	return Vector3(-w * 0.5 + BLOCK * 0.5 + (i % COLS) * (BLOCK + STREET), 0, -d * 0.5 + BLOCK * 0.5 + (i / COLS) * (BLOCK + STREET))


## Which block is the plaza, which are parks and which hold a skyscraper.
func _roles() -> void:
	plaza_index = rng.randi_range(1, COLS - 2) + COLS * rng.randi_range(1, ROWS - 2)
	_tower_blocks.clear()
	var sk: Vector2i = style.get("skyscrapers", Vector2i(0, 0))
	var want := rng.randi_range(sk.x, sk.y)
	var picks: Array = range(COLS * ROWS)
	picks.erase(plaza_index)
	# Shuffled with the district's own dice, so the same towers stand here every visit.
	for k in range(picks.size() - 1, 0, -1):
		var j := rng.randi_range(0, k)
		var t: int = picks[k]
		picks[k] = picks[j]
		picks[j] = t
	want = int(round(want * COLS * ROWS / 10.0))
	for k in mini(want, picks.size()):
		_tower_blocks.append(picks[k])
	_parks = picks.slice(want, want + 2)


## What stands on a lot. Each lot rolls its own dice, so the far-away view of a district
## can show the right buildings long before they're built.
func _plan_lot(index: int, k: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d:%d:%d" % [_seed, index, k])
	var facades: Array = style.get("facades", FACADES)
	var windows: Array = style.get("windows", [Color(1.0, 0.86, 0.45)])
	if index in _tower_blocks:
		var ts: Vector2i = style.get("tower_stories", Vector2i(30, 50))
		return {"rng": r, "floors": int(ceil(r.randi_range(ts.x, ts.y) / 3.0)), "size": Vector2(r.randf_range(23.0, 27.0), r.randf_range(23.0, 27.0)),
			"color": facades[r.randi_range(0, facades.size() - 1)], "window": windows[r.randi_range(0, windows.size() - 1)], "tree": false}
	var tree := r.randf() < float(style.get("trees", 0.08))
	var fr: Vector2i = style.get("floors", Vector2i(3, 8))
	if r.randf() < float(style.get("tall_chance", 0.18)):
		fr = style.get("tall_floors", Vector2i(10, 13))
	return {"rng": r, "tree": tree, "floors": r.randi_range(fr.x, fr.y), "size": Vector2(r.randf_range(11.0, 14.5), r.randf_range(11.0, 14.5)),
		"color": facades[r.randi_range(0, facades.size() - 1)], "window": windows[r.randi_range(0, windows.size() - 1)]}


## The district as plain boxes with lit windows: [middle, size, wall color] for each.
func silhouette() -> Array:
	var out: Array = []
	for i in COLS * ROWS:
		if i == plaza_index or i in _parks:
			continue
		var tower: bool = i in _tower_blocks
		for k in (1 if tower else 4):
			var p := _plan_lot(i, k)
			if p["tree"]:
				continue
			var sz: Vector2 = p["size"]
			var h := float(p["floors"]) * Building.FLOOR_H * (3.0 if tower else 1.0)
			var at := origin + block_at(i) + (Vector3.ZERO if tower else _corner(k)) + Vector3(0, 0.3, 0)
			if tower:
				for q in [[0.0, 0.6, 1.0], [0.6, 0.82, 0.78], [0.82, 1.0, 0.56]]:
					out.append([at + Vector3(0, h * (q[0] + q[1]) * 0.5, 0), Vector3(sz.x * q[2], h * (q[1] - q[0]), sz.y * q[2]), p["color"]])
			else:
				out.append([at + Vector3(0, h * 0.5, 0), Vector3(sz.x, h, sz.y), p["color"]])
	return out


static func _corner(k: int) -> Vector3:
	return Vector3(-8.5 if k < 2 else 8.5, 0, -8.5 if k % 2 == 0 else 8.5)


func _block(c: Vector3, plaza: bool, index: int) -> void:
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
	Comic.textured(Comic.box(body, Vector3(BLOCK, 0.3, BLOCK), Color(0.62, 0.6, 0.66), Vector3(0, 0.15, 0)), 2)
	_street_furniture(c, index, plaza)
	if index in _parks:
		_park(c, index)
		return
	if plaza:
		_plaza(c, index)
		return


func _lot(c: Vector3, index: int, k: int) -> void:
	var p := _plan_lot(index, k)
	var lot := c + _corner(k) + Vector3(0, 0.3, 0)
	if p["tree"]:
		_prop("tree", lot, rng.randf() * TAU, index)
		return
	var b := Building.new()
	add_child(b)
	b.position = lot
	Comic.keep_raw = true
	b.build(p["size"], p["floors"], p["color"], p["window"], p["rng"], Vector3(0, 0, -1.0 if k % 2 == 0 else 1.0), style)
	Comic.keep_raw = false
	buildings.append(b)
	_todo.push_front(b.make_proxy)


func _strollers(c: Vector3) -> void:
	for k in 3:
		var civ := Civilian.new()
		add_child(civ)
		civ.position = c + Vector3(rng.randf_range(-BLOCK * 0.45, BLOCK * 0.45), 0.35, (BLOCK * 0.5 - 1.2) * (1 if rng.randf() < 0.5 else -1))
		civ.setup(rng, false, style.get("outfits", []))
		civilians.append(civ)


## A whole-block tower: a lobby at street level, setbacks as it rises, a crown and a spire.
func _skyscraper(c: Vector3, index: int) -> void:
	var p := _plan_lot(index, 0)
	var r: RandomNumberGenerator = p["rng"]
	var b := Building.new()
	add_child(b)
	b.position = c + Vector3(0, 0.3, 0)
	Comic.keep_raw = true
	b.build_tower(p["size"], p["floors"], 3, p["color"], p["window"], r, Vector3(0, 0, 1.0 if r.randf() < 0.5 else -1.0), style)
	Comic.keep_raw = false
	buildings.append(b)
	_todo.push_front(b.make_proxy)


## Start the hero in the plaza with a clear view: no lamp, tree or bench on top of them
## or between them and the camera (which sits behind them, toward the street).
func _pick_spawn() -> void:
	var c := block_centers[plaza_index]
	for dz in [-10.0, -12.0, -8.5, -14.0]:
		for dx in [0.0, 3.0, -3.0, 6.0, -6.0, 9.0, -9.0]:
			var p := c + Vector3(dx, 1.0, BLOCK * 0.5 + dz)
			if _spawn_clear(p):
				hero_spawn = p
				return


func _spawn_clear(p: Vector3) -> bool:
	var a := Vector2(p.x, p.z)
	var b := a + Vector2(0, 7.0)
	for pr in props:
		if not is_instance_valid(pr):
			continue
		var q := Vector2(pr.global_position.x, pr.global_position.z)
		var r := 2.6 if pr.kind == "tree" else 1.6
		if q.distance_to(a) < r + 0.6:
			return false
		var ab := b - a
		var t := clampf((q - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		if q.distance_to(a + ab * t) < r:
			return false
	return true


## A neighborhood park: grass, trees, a pond and somewhere to sit.
func _park(c: Vector3, index: int) -> void:
	Comic.textured(Comic.box(self, Vector3(BLOCK - 5, 0.12, BLOCK - 5), Color(0.31, 0.56, 0.33), c + Vector3(0, 0.36, 0), false), 3)
	var path := Color(0.76, 0.68, 0.54)
	Comic.merged(self, [
		{"size": Vector3(2.2, 0.04, BLOCK - 5), "pos": c + Vector3(0, 0.44, 0), "color": path},
		{"size": Vector3(BLOCK - 5, 0.04, 2.2), "pos": c + Vector3(0, 0.445, 0), "color": path},
	], false)
	var pond := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 4.2
	pm.bottom_radius = 4.2
	pm.height = 0.06
	pm.radial_segments = 24
	pond.mesh = pm
	pond.material_override = Comic.scenery("water")
	pond.position = c + Vector3(7.5, 0.46, 7.5)
	add_child(pond)
	for k in 14:
		var p := Vector3(rng.randf_range(-13, 13), 0.4, rng.randf_range(-13, 13))
		if absf(p.x) < 2.2 or absf(p.z) < 2.2 or Vector2(p.x - 7.5, p.z - 7.5).length() < 5.6:
			continue
		_prop("tree", c + p, rng.randf() * TAU, index)
	for p in [Vector3(-3, 0.4, 5), Vector3(3, 0.4, -5), Vector3(-5, 0.4, -3), Vector3(3, 0.4, 3)]:
		_prop("bench", c + p, rng.randf() * TAU, index)
	for k in 5:
		var civ := Civilian.new()
		add_child(civ)
		civ.position = c + Vector3(rng.randf_range(-10, 10), 0.6, rng.randf_range(-1, 1))
		civ.setup(rng, false, style.get("outfits", []))
		civilians.append(civ)


func _plaza(c: Vector3, index: int) -> void:
	hero_spawn = origin + c + Vector3(0, 1.0, BLOCK * 0.5 - 1.5)
	shelter_pos = origin + c + Vector3(-6, 0.3, -4)
	Comic.textured(Comic.box(self, Vector3(BLOCK - 4, 0.12, BLOCK - 4), Color(0.33, 0.58, 0.34), c + Vector3(0, 0.36, 0), false), 3)
	for p in [Vector3(9, 0, 9), Vector3(-10, 0, 10), Vector3(11, 0, -8), Vector3(3, 0, -11), Vector3(-12, 0, 2), Vector3(12, 0, 1), Vector3(-4, 0, 11)]:
		_prop("tree", c + p + Vector3(0, 0.4, 0), rng.randf() * TAU, index)
	for p in [Vector3(5, 0, 5), Vector3(-6, 0, 6), Vector3(7, 0, -3)]:
		_prop("bench", c + p + Vector3(0, 0.4, 0), rng.randf_range(-0.4, 0.4), index)
	for p in [Vector3(0, 0, 4), Vector3(4, 0, 0), Vector3(-2, 0, -2)]:
		_prop("planter", c + p + Vector3(0, 0.4, 0), 0.0, index)
	# Hedges around the park lawn.
	var hedge: Array = []
	for side in [-1.0, 1.0]:
		hedge.append({"size": Vector3(BLOCK - 8, 0.9, 0.9), "pos": c + Vector3(0, 0.8, side * (BLOCK * 0.5 - 2.5)), "color": Color(0.22, 0.48, 0.26)})
		hedge.append({"size": Vector3(0.9, 0.9, BLOCK - 14), "pos": c + Vector3(side * (BLOCK * 0.5 - 2.5), 0.8, 0), "color": Color(0.22, 0.48, 0.26)})
	Comic.merged(self, hedge)
	# The relief shelter where heroes serve the city between fights.
	var tent := Node3D.new()
	add_child(tent)
	tent.position = shelter_pos - origin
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


func _prop(kind: String, pos: Vector3, yaw: float, block_index: int) -> Prop:
	var p := Prop.new()
	add_child(p)
	p.position = pos
	p.rotation.y = yaw
	p.setup(kind, rng, block_index)
	p.remember_home()
	props.append(p)
	return p


## Lamps, traffic lights and a mix of street furniture along each side of a block.
func _street_furniture(c: Vector3, index: int, plaza: bool) -> void:
	var edge := BLOCK * 0.5 - 1.4
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_prop("traffic", c + Vector3(sx * edge, 0.3, sz * edge), 0.0 if sz > 0.0 else PI, index)
	var sides := [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]
	var has_stop := rng.randf() < 0.4
	var stop_side := rng.randi_range(0, 3)
	var hydrants := 0
	for si in 4:
		var n: Vector3 = sides[si]
		var along := Vector3(absf(n.z), 0, absf(n.x))
		var yaw := atan2(n.x, n.z)
		_prop("lamp", c + n * edge + Vector3(0, 0.3, 0), yaw, index)
		if has_stop and si == stop_side:
			_prop("busstop", c + n * (edge - 0.6) + along * 8.5 + Vector3(0, 0.3, 0), yaw, index)
		if not plaza and rng.randf() < float(style.get("street_trees", 0.0)):
			for t in [-9.0, 0.0, 9.0]:
				_prop("tree", c + n * (edge - 0.4) + along * t + Vector3(0, 0.3, 0), rng.randf() * TAU, index)
		var slots := [-11.5, -6.5, 4.5, 11.0] if not plaza else [-11.5, 11.0]
		for t in slots:
			if rng.randf() < 0.45:
				continue
			var kinds := ["bench", "trash", "trash", "newsbox", "mailbox", "planter", "hydrant"]
			var k: String = kinds[rng.randi_range(0, kinds.size() - 1)]
			if k == "hydrant":
				if hydrants > 0:
					k = "trash"
				hydrants += 1
			var inset := 0.0 if k == "bench" or k == "planter" else 0.3
			_prop(k, c + n * (edge - inset) + along * t + Vector3(0, 0.3, 0), yaw, index)


func _street_markings(street_x: Array[float], street_z: Array[float], inner_w: float, inner_d: float) -> void:
	# All the paint in one mesh: hundreds of stripes for the price of one.
	var paint: Array = []
	var yellow := Color(0.95, 0.74, 0.18)
	for z in street_z:
		if shared_north and z == street_z[0]:
			continue
		var x := -inner_w * 0.5 - STREET
		while x < inner_w * 0.5 + STREET:
			paint.append({"size": Vector3(3.0, 0.03, 0.3), "pos": Vector3(x, 0.02, z), "color": yellow})
			x += 6.0
	for x in street_x:
		var z := -inner_d * 0.5 - STREET * 0.5 + 1.0
		while z < inner_d * 0.5 + STREET * 0.5:
			paint.append({"size": Vector3(0.3, 0.03, 3.0), "pos": Vector3(x, 0.02, z), "color": yellow})
			z += 6.0
	# Crosswalks at every intersection.
	for q in intersections:
		var p := q - origin
		# The next district (or the water) starts past the last street.
		if p.z > street_z[street_z.size() - 1] - 1.0:
			continue
		for k in 6:
			paint.append({"size": Vector3(0.7, 0.03, 4.0), "pos": p + Vector3(-5.0 + k * 2.0, 0.025, STREET * 0.5 + 2.2), "color": Color(0.82, 0.81, 0.84)})
	Comic.merged(self, paint, false)


func _park_along_x(z: float, inner_w: float) -> void:
	if shared_north and z < -half_size.y + STREET:
		return
	var x := -inner_w * 0.5
	while x < inner_w * 0.5:
		for side in [-1.0, 1.0]:
			if rng.randf() < 0.32 and not _near_intersection(Vector3(x, 0, z)):
				_car(Vector3(x, 0.05, z + side * 5.4), PI * 0.5)
		x += 8.0


func _park_along_z(x: float, inner_d: float) -> void:
	var z := -inner_d * 0.5
	while z < inner_d * 0.5:
		for side in [-1.0, 1.0]:
			if rng.randf() < 0.32 and not _near_intersection(Vector3(x, 0, z)):
				_car(Vector3(x + side * 5.4, 0.05, z), 0.0)
		z += 8.0


func _near_intersection(p: Vector3) -> bool:
	for i in intersections:
		if absf(i.x - origin.x - p.x) < STREET * 0.75 and absf(i.z - origin.z - p.z) < STREET * 0.75:
			return true
	return false


func _car(p: Vector3, yaw: float) -> void:
	var car := Car.new()
	add_child(car)
	car.position = p
	car.rotation.y = yaw
	car.setup(rng)
	cars.append(car)


## Strings of paper lanterns hung across the streets (Old Quarter).
func _lanterns(street_x: Array[float], street_z: Array[float], inner_w: float, inner_d: float) -> void:
	var pieces: Array = []
	var glows: Array = []
	var colors := [Color(0.95, 0.2, 0.15), Color(1.0, 0.55, 0.15), Color(1.0, 0.8, 0.25)]
	for x in street_x:
		for k in int(inner_d / 9.5):
			var z := -inner_d * 0.5 + 6.0 + k * (inner_d - 12.0) / (int(inner_d / 9.5) - 1.0)
			_lantern_string(Vector3(x - STREET * 0.5, 0, z), Vector3(x + STREET * 0.5, 0, z), pieces, glows, colors)
	for z in street_z:
		if shared_north and z == street_z[0]:
			continue
		for k in int(inner_w / 15.0):
			var x := -inner_w * 0.5 + 6.0 + k * (inner_w - 12.0) / (int(inner_w / 15.0) - 1.0)
			_lantern_string(Vector3(x, 0, z - STREET * 0.5), Vector3(x, 0, z + STREET * 0.5), pieces, glows, colors)
	Comic.merged(self, pieces)
	Comic.merged(self, glows)


func _lantern_string(a: Vector3, b: Vector3, pieces: Array, glows: Array, colors: Array) -> void:
	var h := rng.randf_range(7.5, 10.5)
	var dir := (b - a)
	var len := dir.length()
	var along := dir / len
	var size := Vector3(absf(along.x) * len + 0.05, 0.05, absf(along.z) * len + 0.05)
	pieces.append({"size": size, "pos": (a + b) * 0.5 + Vector3(0, h + 0.35, 0), "color": Comic.INK})
	var n := 5
	for i in n:
		var t := (i + 0.5) / n
		var sag := sin(t * PI) * 0.7
		var p := a.lerp(b, t) + Vector3(0, h - sag, 0)
		glows.append({"size": Vector3(0.55, 0.7, 0.55), "pos": p, "color": colors[rng.randi_range(0, colors.size() - 1)], "glow": 0.9})


func broken_props(block_index: int) -> Array[Prop]:
	var out: Array[Prop] = []
	for p in props:
		if p.block == block_index and p.broken:
			out.append(p)
	return out


func destruction_fraction() -> float:
	var lost := 0
	for b in buildings:
		lost += b.floors.size() - b.intact_floors()
	return float(lost) / maxf(1.0, total_floors)


func panic(at: Vector3, radius := 25.0) -> void:
	if traffic:
		traffic.panic(at, radius * 1.4)
	for c in civilians:
		if is_instance_valid(c) and c.global_position.distance_to(at) < radius:
			c.panic(at)


## A street corner (on the sidewalk, out of the traffic lanes).
func random_street_point() -> Vector3:
	var c := intersections[rng.randi_range(0, intersections.size() - 1)]
	var k := STREET * 0.5 + 2.2
	return c + Vector3(k if rng.randf() < 0.5 else -k, 0, k if rng.randf() < 0.5 else -k)
