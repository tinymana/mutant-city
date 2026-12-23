class_name District
extends Node3D
## Builds one procedurally generated district of the island: an 8 x 4 grid of city blocks
## with destructible buildings, parked cars, a plaza with a relief shelter, residents and a
## skyline beyond. A style from Island.DISTRICTS sets the look (heights, facades, glass,
## signage, trees, lanterns, the harbor, who lives there). Same seed, same district.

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
var _far_mats := {}
var plaza_index := 7
## Green blocks besides the main plaza.
var _parks: Array = []
var _tower_blocks: Array = []
var traffic: Traffic
var craters: Array[Crater] = []
## How many cars were parked here to start with (the same on every machine).
var parked := 0


func generate(seed_value: int, district_style := "docks") -> void:
	rng.seed = seed_value
	style_id = district_style
	style = Island.style(district_style)
	district_name = style["name"]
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
	plaza_index = rng.randi_range(1, COLS - 2) + COLS * rng.randi_range(1, ROWS - 2)
	# Whole blocks given over to skyscrapers.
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
	for j in ROWS:
		for i in COLS:
			var c := Vector3(-inner_w * 0.5 + BLOCK * 0.5 + i * (BLOCK + STREET), 0, -inner_d * 0.5 + BLOCK * 0.5 + j * (BLOCK + STREET))
			block_centers.append(c)
			_block(c, block_centers.size() - 1 == plaza_index, block_centers.size() - 1)
	_street_markings(street_x, street_z, inner_w, inner_d)
	_parked_cars(street_x, street_z, inner_w, inner_d)
	if style.get("lanterns", false):
		_lanterns(street_x, street_z, inner_w, inner_d)
	if style.get("harbor", false):
		_harbor()
	_skyline()
	_bounds()
	add_child(Debris.new())
	parked = cars.size()
	for b in buildings:
		b.make_proxy()
	for c in cars:
		Comic.only_near(c, 130.0)
	for p in props:
		Comic.only_near(p, 110.0)
	traffic = Traffic.new()
	traffic.name = "Traffic"
	add_child(traffic)
	traffic.setup(self, street_x, street_z)
	_pick_spawn()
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
	# The ground runs out under the distant skyline; by the harbor it stops at the water.
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	var edge := inner_d * 0.5 + STREET
	if style.get("harbor", false):
		pm.size = Vector2(1400, 700)
		mi.position = Vector3(0, 0, edge - 350.0)
	else:
		pm.size = Vector2(1400, 1400)
	mi.mesh = pm
	mi.material_override = Comic.scenery("ground")
	ground.add_child(mi)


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
	if index in _tower_blocks:
		_skyscraper(c)
		return
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var lot := c + Vector3(sx * 8.5, 0.3, sz * 8.5)
			if rng.randf() < float(style.get("trees", 0.08)):
				_prop("tree", lot, rng.randf() * TAU, index)
				continue
			var b := Building.new()
			add_child(b)
			b.position = lot
			var fr: Vector2i = style.get("floors", Vector2i(3, 8))
			var floors := rng.randi_range(fr.x, fr.y)
			if rng.randf() < float(style.get("tall_chance", 0.18)):
				var tr: Vector2i = style.get("tall_floors", Vector2i(10, 13))
				floors = rng.randi_range(tr.x, tr.y)
			var size := Vector2(rng.randf_range(11.0, 14.5), rng.randf_range(11.0, 14.5))
			var facades: Array = style.get("facades", FACADES)
			var windows: Array = style.get("windows", [Color(1.0, 0.86, 0.45)])
			b.build(size, floors, facades[rng.randi_range(0, facades.size() - 1)], windows[rng.randi_range(0, windows.size() - 1)], rng, Vector3(0, 0, sz), style)
			buildings.append(b)
	for k in 3:
		var civ := Civilian.new()
		add_child(civ)
		civ.position = c + Vector3(rng.randf_range(-BLOCK * 0.45, BLOCK * 0.45), 0.35, (BLOCK * 0.5 - 1.2) * (1 if rng.randf() < 0.5 else -1))
		civ.setup(rng, false, style.get("outfits", []))
		civilians.append(civ)


## A whole-block tower: a lobby at street level, setbacks as it rises, a crown and a spire.
func _skyscraper(c: Vector3) -> void:
	var b := Building.new()
	add_child(b)
	b.position = c + Vector3(0, 0.3, 0)
	var tr: Vector2i = style.get("tower_stories", Vector2i(30, 50))
	var stories := rng.randi_range(tr.x, tr.y)
	var per := 3
	var size := Vector2(rng.randf_range(23.0, 27.0), rng.randf_range(23.0, 27.0))
	var facades: Array = style.get("facades", FACADES)
	var windows: Array = style.get("windows", [Color(1.0, 0.86, 0.45)])
	var front := Vector3(0, 0, 1.0 if rng.randf() < 0.5 else -1.0)
	b.build_tower(size, int(ceil(stories / float(per))), per, facades[rng.randi_range(0, facades.size() - 1)], windows[rng.randi_range(0, windows.size() - 1)], rng, front, style)
	buildings.append(b)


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
	hero_spawn = c + Vector3(0, 1.0, BLOCK * 0.5 - 1.5)
	shelter_pos = c + Vector3(-6, 0.3, -4)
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
		var x := -inner_w * 0.5 - STREET
		while x < inner_w * 0.5 + STREET:
			paint.append({"size": Vector3(3.0, 0.03, 0.3), "pos": Vector3(x, 0.02, z), "color": yellow})
			x += 6.0
	for x in street_x:
		var z := -inner_d * 0.5 - STREET
		while z < inner_d * 0.5 + STREET:
			paint.append({"size": Vector3(0.3, 0.03, 3.0), "pos": Vector3(x, 0.02, z), "color": yellow})
			z += 6.0
	# Crosswalks at every intersection.
	for p in intersections:
		# The far side of the last street is the water's edge: nobody crosses there.
		if p.z > street_z[street_z.size() - 1] - 1.0:
			continue
		for k in 6:
			paint.append({"size": Vector3(0.7, 0.03, 4.0), "pos": p + Vector3(-5.0 + k * 2.0, 0.025, STREET * 0.5 + 2.2), "color": Color(0.82, 0.81, 0.84)})
	Comic.merged(self, paint, false)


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
	pm.size = Vector2(2600, 1600)
	water.mesh = pm
	water.material_override = Comic.scenery("water")
	water.position = Vector3(0, -0.6, edge + 800)
	add_child(water)
	Comic.box(self, Vector3(half_size.x * 2 + 120, 0.6, 3.0), Color(0.45, 0.42, 0.48), Vector3(0, -0.3, edge + 1.5))
	for k in 6:
		var px := -half_size.x + 20 + k * (half_size.x * 2 - 40) / 5.0
		Comic.textured(Comic.box(self, Vector3(6, 0.6, 26), Color(0.5, 0.38, 0.28), Vector3(px, -0.1, edge + 15)), 4)
		var piles: Array = []
		for q in 5:
			for sx in [-1.0, 1.0]:
				piles.append({"size": Vector3(0.45, 1.9, 0.45), "pos": Vector3(px + sx * 2.9, 0.1, edge + 4.0 + q * 5.5), "color": Color(0.33, 0.24, 0.19)})
		piles.append({"size": Vector3(0.3, 2.6, 0.3), "pos": Vector3(px + 2.5, 1.4, edge + 27.0), "color": Color(0.2, 0.2, 0.24)})
		piles.append({"size": Vector3(0.6, 0.6, 0.6), "pos": Vector3(px + 2.5, 2.9, edge + 27.0), "color": Color(1.0, 0.8, 0.45), "glow": 1.6})
		Comic.merged(self, piles)
	var rail := Comic.box(self, Vector3(half_size.x * 2, 1.0, 0.2), Color(0.25, 0.25, 0.3), Vector3(0, 0.5, edge + 0.2))
	rail.name = "HarborRail"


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
		var h := rng.randf_range(25, 95) * float(style.get("skyline", 1.0)) * (2.2 if rng.randf() < 0.12 else 1.0)
		var w := rng.randf_range(12, 26)
		_far_tower(Vector3(w, h, w), colors[k % 3], p)
	# Without a harbor, the city carries on to the south too.
	if not style.get("harbor", false):
		for k in 30:
			var p := Vector3(rng.randf_range(-half_size.x - 120, half_size.x + 120), 0, half_size.y + rng.randf_range(30, 150))
			var h := rng.randf_range(20, 80)
			var w := rng.randf_range(12, 26)
			_far_tower(Vector3(w, h, w), colors[k % 3], p)
	# A spire on the horizon, Manhattan-style.
	var spire := Vector3(30, 0, -half_size.y - 140)
	_far_tower(Vector3(30, 140, 30), Color(0.34, 0.28, 0.46), spire)
	_far_tower(Vector3(18, 40, 18), Color(0.38, 0.3, 0.5), spire + Vector3(0, 140, 0))
	Comic.box(self, Vector3(3, 50, 3), Color(0.42, 0.34, 0.56), spire + Vector3(0, 205, 0), false)


## A distant building: windows by the hundred, sometimes a setback, a mast and a red
## warning light, so the horizon reads as a real city.
func _far_tower(size: Vector3, wall: Color, base: Vector3) -> void:
	var win: Array = style.get("windows", [Color(1.0, 0.86, 0.45)])
	var key := "%s%s" % [style_id, wall.to_html()]
	if not _far_mats.has(key):
		_far_mats[key] = Comic.scenery("skyline", {"wall": wall, "lit_a": (win[0] as Color).lerp(Color(1.0, 0.8, 0.5), 0.45), "lit_b": win[win.size() - 1]})
	var parts := [[size, 0.0]]
	if size.y > 55.0 and rng.randf() < 0.6:
		parts = [[Vector3(size.x, size.y * 0.7, size.z), 0.0], [Vector3(size.x * 0.68, size.y * 0.3, size.z * 0.68), size.y * 0.7]]
	for q in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = q[0]
		mi.mesh = bm
		mi.material_override = _far_mats[key]
		mi.position = base + Vector3(0, float(q[1]) + (q[0] as Vector3).y * 0.5, 0)
		add_child(mi)
	if size.y > 80.0:
		Comic.merged(self, [
			{"size": Vector3(0.5, 12.0, 0.5), "pos": base + Vector3(0, size.y + 6.0, 0), "color": Color(0.3, 0.26, 0.38)},
			{"size": Vector3(1.3, 1.3, 1.3), "pos": base + Vector3(0, size.y + 12.0, 0), "color": Color(1.0, 0.22, 0.18), "glow": 1.6},
		], false)


func _bounds() -> void:
	var walls := StaticBody3D.new()
	walls.collision_layer = Combat.WORLD
	add_child(walls)
	var hx := half_size.x
	var hz := half_size.y
	for d in [[Vector3(0, 200, -hz - 1), Vector3(hx * 2 + 4, 400, 2)], [Vector3(0, 200, hz + 1), Vector3(hx * 2 + 4, 400, 2)],
			[Vector3(-hx - 1, 200, 0), Vector3(2, 400, hz * 2 + 4)], [Vector3(hx + 1, 200, 0), Vector3(2, 400, hz * 2 + 4)]]:
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = d[1]
		cs.shape = shape
		cs.position = d[0]
		walls.add_child(cs)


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
