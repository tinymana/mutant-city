class_name City
extends Node3D
## The whole island: five districts end to end with one set of streets, water all around
## and the rest of the world across the river. Only the part near you is really built. The
## next district goes up in small slices while you head toward it, far ones show as lit
## towers, and ones you've left are packed away. Whatever you broke is written down first,
## so it's still broken (and still on your bill) when you come back.

## You crossed into another district.
signal entered(d: District)
## A district finished building.
signal arrived(d: District)
## A district is about to be packed away: let go of anything in it.
signal leaving(d: District)

## North to south.
const ORDER := ["uptown", "midtown", "oldquarter", "docks", "financial"]
const WIDE := 400.0
const DEEP := 200.0
## Start building a district when you're this close to it, drop it when you're this far.
const NEAR := 105.0
const FAR := 175.0
## Half the island, out to the seawall.
const HALF := Vector2(208.0, 508.0)
## How far out you can wade or fly over the water.
const OFFSHORE := 45.0
const SEABED := -1.4

static var now: City

var hero: Hero
var active: District
var districts := {}
## What happened in districts that aren't built right now.
var ledger := {}
var _seed := 0
var _making: District
var _ghosts := {}
var _dying: Array[Node] = []
var _wet := false


func _enter_tree() -> void:
	now = self


func _exit_tree() -> void:
	if now == self:
		now = null


func setup(city_seed: int, start: String) -> void:
	_seed = city_seed
	add_child(Debris.new())
	_land()
	_shores()
	_far_side()
	for id in ORDER:
		_ghost(id)
	active = _load_now(start if ORDER.has(start) else "docks")


static func origin_of(id: String) -> Vector3:
	return Vector3(0, 0, (ORDER.find(id) - 2) * DEEP)


static func style_at(p: Vector3) -> String:
	return ORDER[clampi(int(floor(p.z / DEEP + 0.5)) + 2, 0, ORDER.size() - 1)]


## How far a point is from a district (0 inside it).
static func gap(p: Vector3, id: String) -> float:
	return maxf(0.0, absf(p.z - origin_of(id).z) - DEEP * 0.5)


## The built district at a spot, or the closest one that is.
static func at(p: Vector3) -> District:
	if now == null:
		return null
	var best: District = now.active
	for id in now.districts:
		if best == null or gap(p, id) < gap(p, best.style_id):
			best = now.districts[id]
	return best


## Every district that's really here.
static func built() -> Array:
	return now.districts.values() if now else []


static func on_island(p: Vector3, margin := 0.0) -> Vector3:
	return Vector3(clampf(p.x, -HALF.x - margin, HALF.x + margin), p.y, clampf(p.z, -HALF.y - margin, HALF.y + margin))


# --- Building ahead of you ------------------------------------------------------------

func _start(id: String) -> District:
	var d := District.new()
	d.name = id.capitalize()
	d.origin = origin_of(id)
	d.shared_north = ORDER.find(id) > 0
	add_child(d)
	d.begin(Island.seed_for(id, _seed), id)
	return d


func _load_now(id: String) -> District:
	if districts.has(id):
		return districts[id]
	var d := _making if _making and _making.style_id == id else _start(id)
	while d.step():
		pass
	_open(d)
	return d


func _open(d: District) -> void:
	if _making == d:
		_making = null
	districts[d.style_id] = d
	if _ghosts.has(d.style_id):
		(_ghosts[d.style_id] as Node3D).visible = false
	if ledger.has(d.style_id):
		_replay(d, ledger[d.style_id])
	arrived.emit(d)


func _process(_delta: float) -> void:
	_bury()
	if hero == null or not is_instance_valid(hero):
		return
	var p := hero.global_position
	# Indoors is somewhere else entirely: the island waits.
	if p.x > 2000.0:
		return
	_splash(p)
	# What to build next: whatever is closest, counting where you'll be in a moment.
	var soon := p + hero.velocity * 1.5
	var want := ""
	var how := NEAR
	for id in ORDER:
		var g := minf(gap(p, id), gap(soon, id))
		if not districts.has(id) and g < how:
			want = id
			how = g
	if _making and (want == "" or want != _making.style_id) and gap(p, _making.style_id) > FAR:
		_scrap(_making)
		_making = null
	if want != "" and _making == null:
		_making = _start(want)
	if _making:
		# A few thousandths of a second each frame; more when you're nearly there.
		var budget := lerpf(11000.0, 3500.0, clampf(gap(p, _making.style_id) / NEAR, 0.0, 1.0))
		var t0 := Time.get_ticks_usec()
		var more := true
		while more and Time.get_ticks_usec() - t0 < budget:
			more = _making.step()
		if not more:
			_open(_making)
	for id in districts.keys():
		var d: District = districts[id]
		if d != active and gap(p, id) > FAR and not _held(d):
			_close(d)
	var here := style_at(p)
	# A few steps past the middle of the street before it counts, so you don't flicker.
	if here != active.style_id and gap(p, active.style_id) > 5.0:
		active = districts[here] if districts.has(here) else _load_now(here)
		entered.emit(active)


## Somebody's still busy in there (a raid, a titan): don't pack it away yet.
func _held(d: District) -> bool:
	for n in get_tree().get_nodes_in_group("director"):
		if n.holds(d):
			return true
	return false


func _close(d: District) -> void:
	ledger[d.style_id] = write_down(d)
	leaving.emit(d)
	districts.erase(d.style_id)
	if _ghosts.has(d.style_id):
		(_ghosts[d.style_id] as Node3D).visible = true
	_scrap(d)


## Taking a district down all at once would stutter, so it goes a few pieces per frame.
func _scrap(d: District) -> void:
	d.visible = false
	d.process_mode = Node.PROCESS_MODE_DISABLED
	d.name = "Gone"
	_dying.append(d)


func _bury() -> void:
	if _dying.is_empty():
		return
	var d := _dying[0]
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < 1500:
		var n := d.get_child_count()
		if n == 0:
			d.queue_free()
			_dying.pop_front()
			return
		d.get_child(n - 1).free()


# --- Remembering ----------------------------------------------------------------------

## Everything that isn't how it was built: [who, how bad, what you owe for it].
func write_down(d: District, bills := true) -> Dictionary:
	var out := {"floors": [], "cars": [], "props": [], "holes": []}
	for bi in d.buildings.size():
		for f in d.buildings[bi].floors:
			if f.state > 0 or f.hp < f.max_hp * 0.98:
				out["floors"].append([bi, f.index, 0.0 if f.state >= 3 else f.hp / f.max_hp, _blame(f, bills), bills and f.has_meta("counted")])
	for i in d.parked:
		var c: Variant = d.cars[i]
		if not is_instance_valid(c):
			out["cars"].append([i, true, []])
		elif c.is_wreck or c.cleared:
			out["cars"].append([i, c.cleared, _blame(c, bills)])
	for i in d.props.size():
		if d.props[i].broken:
			out["props"].append([i, _blame(d.props[i], bills)])
	for k in d.craters:
		if is_instance_valid(k) and not k.fixed:
			out["holes"].append([k.global_position, k.radius, _blame(k, bills)])
	return out


static func _blame(n: Object, bills: bool) -> Array:
	return (n.get_meta("blame") as Array).duplicate() if bills and n.has_meta("blame") else []


static func _owe(n: Object, b: Array) -> void:
	if n and not b.is_empty():
		n.set_meta("blame", b.duplicate())


func _replay(d: District, s: Dictionary) -> void:
	var was := Net.applying
	Net.applying = true
	for r in s.get("floors", []):
		if int(r[0]) >= d.buildings.size():
			continue
		var b := d.buildings[int(r[0])]
		var f := b.floors[clampi(int(r[1]), 0, b.floors.size() - 1)]
		if float(r[2]) <= 0.0:
			if f.state < 3:
				b.ruin_from(f.index)
		elif f.state < 3:
			b._drop_proxy()
			f.apply_hp(f.max_hp * float(r[2]))
			f.crumble_to_hp(f.global_position + Vector3(0, 0, f.size.z * 0.5), null, 1)
		_owe(f, r[3])
		if r[4]:
			f.set_meta("counted", true)
	for r in s.get("cars", []):
		var c: Variant = d.cars[int(r[0])] if int(r[0]) < d.parked else null
		if is_instance_valid(c):
			if bool(r[1]):
				c.clear_wreck()
			elif not c.is_wreck:
				c._wreck()
				_owe(c, r[2])
	for r in s.get("props", []):
		var p := d.props[int(r[0])]
		if not p.broken:
			p._break(p.global_position + Vector3.LEFT, Vector3.ZERO)
		_owe(p, r[1])
	for r in s.get("holes", []):
		_owe(Crater.make(d, r[0], float(r[1]), false), r[2])
	# What friends did here while it was packed away.
	for o in s.get("later", []):
		_do(d, o)
	s.erase("later")
	Net.applying = was


## A friend changed something. If that district isn't built on this machine, note it down.
func hear(id: String, what: Array) -> void:
	var was := Net.applying
	Net.applying = true
	if districts.has(id):
		_do(districts[id], what)
	elif ORDER.has(id):
		if not ledger.has(id):
			ledger[id] = {}
		if not ledger[id].has("later"):
			ledger[id]["later"] = []
		ledger[id]["later"].append(what)
	Net.applying = was


func _do(d: District, o: Array) -> void:
	var i := int(o[1]) if o[1] is int else 0
	match o[0]:
		"hit":
			if i >= 0 and i < d.buildings.size() and int(o[2]) >= 0 and int(o[2]) < d.buildings[i].floors.size():
				d.buildings[i].damage_floor(int(o[2]), float(o[3]) / Building.TOUGH, o[4], false)
		"fix":
			if i >= 0 and i < d.buildings.size():
				d.buildings[i].repair_step()
		"car":
			if i >= 0 and i < d.parked and is_instance_valid(d.cars[i]):
				if bool(o[2]) and not d.cars[i].cleared:
					d.cars[i].clear_wreck()
				elif not bool(o[2]) and not d.cars[i].is_wreck:
					d.cars[i]._wreck()
		"prop":
			if i >= 0 and i < d.props.size():
				if bool(o[2]) and not d.props[i].broken:
					d.props[i]._break(d.props[i].global_position + Vector3.LEFT, Vector3.ZERO)
				elif not bool(o[2]):
					d.props[i].restore()


# --- The land and the water -------------------------------------------------------------

func _slab(size: Vector3, pos: Vector3) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = Combat.WORLD
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	b.add_child(cs)
	b.position = pos
	add_child(b)


func _plane(size: Vector2, y: float, shader: String) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.material_override = Comic.scenery(shader)
	mi.position.y = y
	add_child(mi)


func _land() -> void:
	_plane(HALF * 2.0, 0.0, "ground")
	_plane(Vector2(4200, 4200), -0.6, "water")
	_slab(Vector3(HALF.x * 2, 4.0, HALF.y * 2), Vector3(0, -2.0, 0))
	var out := HALF + Vector2.ONE * OFFSHORE
	_slab(Vector3(out.x * 2 + 40, 1.0, out.y * 2 + 40), Vector3(0, SEABED - 0.5, 0))
	for s in [-1.0, 1.0]:
		_slab(Vector3(2, 700, out.y * 2 + 4), Vector3(s * (out.x + 1), 340, 0))
		_slab(Vector3(out.x * 2 + 4, 700, 2), Vector3(0, 340, s * (out.y + 1)))


## A seawall and a railing all the way round, and piers where there's a harbor.
func _shores() -> void:
	var stone := Color(0.45, 0.42, 0.48)
	var iron := Color(0.25, 0.25, 0.3)
	for id in ORDER:
		var o := origin_of(id)
		var bits: Array = []
		for s in [-1.0, 1.0]:
			bits.append({"size": Vector3(2.4, 1.2, DEEP + 8.0), "pos": o + Vector3(s * (HALF.x + 0.9), -0.5, 0), "color": stone})
			bits.append({"size": Vector3(0.14, 0.12, DEEP), "pos": o + Vector3(s * (HALF.x + 0.6), 1.0, 0), "color": iron})
			for k in 34:
				bits.append({"size": Vector3(0.12, 1.0, 0.12), "pos": o + Vector3(s * (HALF.x + 0.6), 0.5, -DEEP * 0.5 + 3.0 + k * 5.9), "color": iron})
		Comic.merged(self, bits)
		if Island.style(id).get("harbor", false):
			for s in [-1.0, 1.0]:
				for k in 4:
					_pier(o + Vector3(s * HALF.x, 0, -75.0 + k * 50.0), Vector3(s, 0, 0))
	for s in [-1.0, 1.0]:
		var bits: Array = [
			{"size": Vector3(HALF.x * 2 + 4.0, 1.2, 2.4), "pos": Vector3(0, -0.5, s * (HALF.y + 0.9)), "color": stone},
			{"size": Vector3(HALF.x * 2, 0.12, 0.14), "pos": Vector3(0, 1.0, s * (HALF.y + 0.6)), "color": iron}]
		for k in 70:
			bits.append({"size": Vector3(0.12, 1.0, 0.12), "pos": Vector3(-HALF.x + 3.0 + k * 5.9, 0.5, s * (HALF.y + 0.6)), "color": iron})
		Comic.merged(self, bits)
	for k in 6:
		_pier(Vector3(-175.0 + k * 70.0, 0, HALF.y), Vector3(0, 0, 1))


func _pier(from: Vector3, way: Vector3) -> void:
	var side := Vector3(way.z, 0, way.x)
	var mid := from + way * 15.0
	Comic.textured(Comic.box(self, way.abs() * 28.0 + side.abs() * 6.0 + Vector3(0, 0.5, 0), Color(0.5, 0.38, 0.28), mid + Vector3(0, -0.2, 0)), 4)
	_slab(way.abs() * 28.0 + side.abs() * 6.0 + Vector3(0, 1.4, 0), mid + Vector3(0, -0.65, 0))
	var bits: Array = []
	for q in 5:
		for s in [-1.0, 1.0]:
			bits.append({"size": Vector3(0.45, 1.9, 0.45), "pos": from + way * (4.0 + q * 5.5) + side * s * 2.9 + Vector3(0, 0.1, 0), "color": Color(0.33, 0.24, 0.19)})
	bits.append({"size": Vector3(0.3, 2.6, 0.3), "pos": from + way * 27.0 + side * 2.5 + Vector3(0, 1.4, 0), "color": Color(0.2, 0.2, 0.24)})
	bits.append({"size": Vector3(0.6, 0.6, 0.6), "pos": from + way * 27.0 + side * 2.5 + Vector3(0, 2.9, 0), "color": Color(1.0, 0.8, 0.45), "glow": 1.6})
	Comic.merged(self, bits)


## Falling in is more embarrassing than dangerous.
func _splash(p: Vector3) -> void:
	var wet := p.y < -0.7
	if wet and not _wet:
		Comic.sfx(get_tree(), p + Vector3.UP * 2.5, "SPLASH!", Color(0.5, 0.85, 1.0), 120)
		Comic.burst(get_tree(), Vector3(p.x, -0.4, p.z), Color(0.6, 0.88, 1.0), 26, 8.0, 0.4, 0.7)
		Sound.at("water", p)
	_wet = wet


# --- The view ---------------------------------------------------------------------------

## A crowd of boxes with lit windows, drawn in one go: [middle, size, color] each.
func _towers(boxes: Array, lit_a: Color, lit_b: Color) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = BoxMesh.new()
	mm.instance_count = boxes.size()
	for i in boxes.size():
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(boxes[i][1]), boxes[i][0]))
		mm.set_instance_color(i, (boxes[i][2] as Color).srgb_to_linear())
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = Comic.scenery("skyline", {"lit_a": lit_a, "lit_b": lit_b, "crowd": 1.0})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


## A district you haven't reached yet: its real buildings, as shapes with lit windows.
func _ghost(id: String) -> void:
	var d := District.new()
	d.origin = origin_of(id)
	d.begin(Island.seed_for(id, _seed), id)
	var win: Array = d.style["windows"]
	_ghosts[id] = _towers(d.silhouette(), (win[0] as Color).lerp(Color(1.0, 0.8, 0.5), 0.45), win[win.size() - 1])
	d.free()


## The rest of the world, across the river.
func _far_side() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash("far:%d" % _seed)
	var colors := [Color(0.3, 0.24, 0.42), Color(0.36, 0.28, 0.48), Color(0.26, 0.22, 0.36)]
	var boxes: Array = []
	var bank := Color(0.2, 0.17, 0.27)
	var land: Array = []
	for s in [-1.0, 1.0]:
		land.append({"size": Vector3(500, 1.2, 2400), "pos": Vector3(s * 790.0, -0.5, 0), "color": bank})
		land.append({"size": Vector3(1080, 1.2, 400), "pos": Vector3(0, -0.5, s * 1060.0), "color": bank})
		for k in 110:
			var h := r.randf_range(18, 80) * (2.0 if r.randf() < 0.12 else 1.0)
			boxes.append([Vector3(s * r.randf_range(555, 760), h * 0.5, r.randf_range(-1000, 1000)), Vector3(r.randf_range(14, 34), h, r.randf_range(14, 34)), colors[k % 3]])
		for k in 60:
			var h := r.randf_range(18, 80) * (2.0 if r.randf() < 0.12 else 1.0)
			boxes.append([Vector3(r.randf_range(-520, 520), h * 0.5, s * r.randf_range(875, 1040)), Vector3(r.randf_range(14, 34), h, r.randf_range(14, 34)), colors[k % 3]])
	Comic.merged(self, land, false)
	_towers(boxes, Color(1.0, 0.82, 0.5), Color(0.6, 0.85, 1.0))
