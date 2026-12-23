class_name CityJobs
extends Node
## The everyday work of a hero, always on: rebuild damaged floors, put out building fires,
## help hurt residents, dig out trapped ones, clear burning wrecks, fix broken street
## furniture and serve at the relief shelter. Damage from fights turns into jobs on its own,
## and new small jobs crop up around the district over time. Hold E at a job to work it.
## Some power sets are better at some jobs (Kinetic and Gravity lift beams faster, Ice/Water
## puts out fires faster, Fire welds floors back together).

signal prompt(text: String, fraction: float)
signal job_done(type: String, xp: int)
signal changed

const REACH := 4.5
## A fire left burning this long eats the floor it is on.
const FIRE_TIME := 75.0
const COLORS := {
	"rebuild": Color(1.0, 0.8, 0.1), "clear": Color(1.0, 0.5, 0.2), "rescue": Color(0.4, 1.0, 0.5),
	"serve": Color(0.45, 0.8, 1.0), "cleanup": Color(0.85, 0.6, 1.0), "help": Color(1.0, 0.55, 0.75),
	"fire": Color(1.0, 0.35, 0.15), "traffic": Color(0.4, 0.9, 1.0),
	"pothole": Color(0.95, 0.75, 0.55),
}

var hero: Hero
var district: District
var jobs: Array[Dictionary] = []
var done_count := 0
var active := true
var _scan_t := 0.5
var _ambient_t := 14.0
var _hold := 0.0
var _current: Dictionary = {}


func _process(delta: float) -> void:
	if not active or hero == null or district == null:
		return
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 2.5
		scan()
	_ambient_t -= delta
	if _ambient_t <= 0.0:
		_ambient_t = randf_range(22.0, 40.0)
		spawn_ambient()
	_burn(delta)
	_work(delta)
	# Beams are for finding a job from afar: up close they'd only block the view.
	for j in jobs:
		var m: Node3D = j.get("marker")
		if is_instance_valid(m):
			(m.get_node("Beam") as Node3D).visible = m.global_position.distance_to(hero.global_position) > 24.0


# --- Finding work ----------------------------------------------------------------

## Turns whatever is broken in the district into jobs, and drops jobs that are done.
func scan() -> void:
	for d in City.built():
		_scan(d)
	for j in jobs.duplicate():
		if typeof(j["node"]) == TYPE_OBJECT and not is_instance_valid(j["node"]):
			_remove(j)
		elif j["type"] == "traffic" and Time.get_ticks_msec() - int(j.get("born", 0)) > 25000:
			# Jams that sorted themselves out go away.
			var tr := City.at(j["pos"]).traffic
			var jam := tr.find_jam() if tr else Vector3.INF
			if jam == Vector3.INF or jam.distance_to(j["pos"]) > 30.0:
				_remove(j)
	changed.emit()


## A block, as one number: which district and which block in it.
static func block_code(d: District, bi: int) -> int:
	return City.ORDER.find(d.style_id) * 1000 + bi


static func broken_on(code: int) -> Array[Prop]:
	var id: String = City.ORDER[code / 1000]
	var none: Array[Prop] = []
	return (City.now.districts[id] as District).broken_props(code % 1000) if City.now and City.now.districts.has(id) else none


## Work in a district that's being packed away waits there for you.
func move_out(d: District) -> void:
	for j in jobs.duplicate():
		if City.gap(j["pos"], d.style_id) <= 0.0:
			_remove(j)


## New part of town: its own shelter line, and a fresh look round.
func move_in() -> void:
	for j in jobs.duplicate():
		if j["type"] == "serve":
			_remove(j)
	_scan_t = 0.2


func _scan(district: District) -> void:
	for b in district.buildings:
		var steps := 0
		for f in b.floors:
			if f.state > 0 and not f.burning:
				steps += 1
		var j := _job_for(b, "rebuild")
		if steps > 0:
			if j.is_empty():
				_add_job("rebuild", b, b.site_position(), steps)
			elif int(j["steps"]) != steps:
				j["steps"] = steps
				_label_text(j)
		elif not j.is_empty():
			_remove(j)
	for c in district.cars:
		if is_instance_valid(c) and c.is_wreck and not c.cleared and not c.thrown and _job_for(c, "clear").is_empty():
			_add_job("clear", c, c.global_position, 1)
	for bi in district.block_centers.size():
		var broken := district.broken_props(bi)
		var j := _job_for(block_code(district, bi), "cleanup")
		if not broken.is_empty() and j.is_empty():
			_add_job("cleanup", block_code(district, bi), broken[0].home_position(), clampi(int(ceil(broken.size() / 2.0)), 1, 5))
		elif broken.is_empty() and not j.is_empty():
			_remove(j)
	for k in district.craters:
		if is_instance_valid(k) and not k.fixed and _job_for(k, "pothole").is_empty():
			_add_job("pothole", k, k.global_position, 1)
	for civ in district.civilians:
		if is_instance_valid(civ) and civ.trapped and not civ.saved and _job_for(civ, "rescue").is_empty() and _job_for(civ, "help").is_empty():
			_add_job("help" if civ.has_meta("blame") else "rescue", civ, civ.global_position, 1)


## Small things that need a hero: a hurt resident, a building fire, a line at the shelter,
## a burst hydrant. At most a handful at once.
func spawn_ambient(kind := "") -> void:
	var ambient := 0
	for j in jobs:
		if j["type"] in ["help", "fire", "serve"]:
			ambient += 1
	if ambient >= 4 and kind == "":
		return
	if kind == "":
		kind = ["help", "help", "fire", "serve", "hydrant"][randi_range(0, 4)]
	match kind:
		"help":
			var civ := Civilian.new()
			district.add_child(civ)
			civ.global_position = _nearby_corner() + Vector3(randf_range(-3, 3), 0.4, randf_range(-3, 3))
			civ.setup(district.rng, true, district.style.get("outfits", []))
			civ.set_hurt()
			district.civilians.append(civ)
			_add_job("help", civ, civ.global_position, 1)
		"fire":
			var options: Array = []
			for b in district.buildings:
				for f in b.floors:
					if f.state == 0 and f.index >= 1 and not f.burning and b.global_position.distance_to(hero.global_position) < 140.0:
						options.append(f)
			if options.is_empty():
				return
			var fl: FloorChunk = options[randi_range(0, options.size() - 1)]
			fl.ignite()
			_add_job("fire", fl, (fl.building as Building).site_position(), 2)
			Comic.sfx(get_tree(), fl.global_position + Vector3.UP * 3.0, "FIRE!", Color(1.0, 0.4, 0.1), 120)
		"serve":
			if _job_for(null, "serve").is_empty():
				_add_job("serve", null, district.shelter_pos + Vector3(0, 0, 3.0), 3)
		"hydrant":
			var hs: Array = []
			for p in district.props:
				if p.kind == "hydrant" and not p.broken and p.global_position.distance_to(hero.global_position) < 140.0:
					hs.append(p)
			if not hs.is_empty():
				(hs[randi_range(0, hs.size() - 1)] as Prop).take_hit({"damage": 9999.0, "point": Vector3.ZERO})
	changed.emit()


## Of a few random corners, the one closest to the hero (but not on top of them).
func _nearby_corner() -> Vector3:
	var best := district.random_street_point()
	for k in 5:
		var p := district.random_street_point()
		var d := p.distance_to(hero.global_position)
		if d > 22.0 and (d < best.distance_to(hero.global_position) or best.distance_to(hero.global_position) < 22.0):
			best = p
	return best


## Fires left alone spread their damage into the floor.
func _burn(delta: float) -> void:
	for j in jobs.duplicate():
		if j["type"] != "fire":
			continue
		var f := j["node"] as FloorChunk
		if not is_instance_valid(f) or not f.burning:
			_remove(j)
			continue
		f.burn_time += delta
		if f.burn_time > FIRE_TIME:
			f.extinguish()
			(f.building as Building).damage_floor(f.index, f.max_hp * 0.3, f.global_position)
			Comic.sfx(get_tree(), f.global_position + Vector3.UP * 3.0, "IT'S SPREADING!", Color(1.0, 0.35, 0.15), 120)
			_remove(j)


func _job_for(node: Variant, type: String) -> Dictionary:
	for j in jobs:
		if j["type"] == type and j["node"] == node:
			return j
	return {}


## Traffic jammed somewhere: a job to go and wave it through.
func add_traffic_job(at: Vector3) -> void:
	for j in jobs:
		if j["type"] == "traffic" and (j["pos"] as Vector3).distance_to(at) < 35.0:
			return
	_add_job("traffic", null, Vector3(at.x, 0.0, at.z), 1)
	jobs[jobs.size() - 1]["born"] = Time.get_ticks_msec()
	changed.emit()


func _add_job(type: String, node: Variant, pos: Vector3, steps: int) -> void:
	var job := {"type": type, "node": node, "pos": pos, "steps": steps}
	job["marker"] = _marker(pos, type)
	jobs.append(job)
	_label_text(job)


func _remove(job: Dictionary) -> void:
	if is_instance_valid(job.get("marker")):
		(job["marker"] as Node3D).queue_free()
	jobs.erase(job)
	if _current == job:
		_current = {}
		_hold = 0.0


func _marker(pos: Vector3, type: String) -> Node3D:
	var m := Node3D.new()
	get_parent().add_child(m)
	m.global_position = pos
	var color: Color = COLORS[type]
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.5
	cm.height = 40.0
	cm.radial_segments = 10
	beam.mesh = cm
	beam.material_override = Comic.glow_material(Color(color.r, color.g, color.b, 0.28))
	beam.position.y = 20.0
	beam.name = "Beam"
	m.add_child(beam)
	var ringm := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.6
	tm.outer_radius = 1.9
	tm.rings = 24
	tm.ring_segments = 4
	ringm.mesh = tm
	ringm.material_override = Comic.glow_material(color)
	ringm.position.y = 0.35
	m.add_child(ringm)
	var label := Label3D.new()
	label.name = "Label"
	label.font = Comic.font()
	label.font_size = 80
	label.outline_size = 18
	label.outline_modulate = Comic.INK
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.012
	label.position.y = 4.0
	m.add_child(label)
	return m


static func title(type: String, steps: int) -> String:
	match type:
		"rebuild":
			return "REBUILD ×%d" % steps
		"clear":
			return "CLEAR WRECK"
		"rescue":
			return "RESCUE!"
		"serve":
			return "SERVE ×%d" % steps
		"cleanup":
			return "FIX THE BLOCK ×%d" % steps
		"help":
			return "HELP A RESIDENT"
		"fire":
			return "PUT OUT FIRE"
		"traffic":
			return "CLEAR TRAFFIC"
		"pothole":
			return "FILL THE CRATER"
	return type.to_upper()


func _label_text(job: Dictionary) -> void:
	var m: Node3D = job.get("marker")
	if is_instance_valid(m):
		(m.get_node("Label") as Label3D).text = title(job["type"], int(job["steps"]))


## The nearest few jobs, for the HUD tracker.
func nearest(count: int) -> Array[Dictionary]:
	var sorted := jobs.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return hero.global_position.distance_to(a["pos"]) < hero.global_position.distance_to(b["pos"]))
	var out: Array[Dictionary] = []
	for j in sorted.slice(0, count):
		out.append(j)
	return out


# --- Doing the work -----------------------------------------------------------------

func _speed(type: String) -> float:
	var p: String = Game.build["primary"]
	match type:
		"rebuild":
			if p == "kinetic" or p == "gravity":
				return 1.5
			if p == "fire":
				return 1.25
		"clear":
			if p == "hydro":
				return 1.6
			if p == "kinetic":
				return 1.3
		"fire":
			if p == "hydro":
				return 2.0
	return 1.0


func _need(type: String) -> float:
	return {"rebuild": 1.4, "clear": 1.6, "rescue": 2.0, "serve": 1.2, "cleanup": 1.3, "help": 1.6, "fire": 1.5, "traffic": 1.2, "pothole": 1.2}[type]


func _verb(type: String) -> String:
	var p: String = Game.build["primary"]
	match type:
		"rebuild":
			return {"kinetic": "LIFT BEAMS", "gravity": "FLOAT BEAMS", "fire": "WELD FLOORS", "storm": "WELD FLOORS"}.get(p, "REBUILD")
		"clear":
			return "DOUSE & CLEAR" if p == "hydro" else "CLEAR WRECK"
		"rescue":
			return "DIG OUT"
		"cleanup":
			return "FIX STREET (LAMPS, HYDRANTS, TREES)"
		"help":
			return "PATCH THEM UP"
		"fire":
			return "DOUSE THE FLAMES" if p == "hydro" else "SMOTHER THE FIRE"
		"traffic":
			return "DIRECT TRAFFIC"
		"pothole":
			return "PATCH THE STREET"
	return "HAND OUT SUPPLIES"


func _work(delta: float) -> void:
	# Indoors: the job site has its own things to hold E on.
	if hero.global_position.x > 2000.0:
		return
	_current = _nearest_job()
	if _current.is_empty() or hero.tumbling:
		_hold = 0.0
		hero.busy = false
		hero.work = ""
		prompt.emit("", 0.0)
		return
	var type: String = _current["type"]
	var holding := hero._ctl() and Input.is_action_pressed("interact") and not hero.downed
	hero.busy = holding
	hero.work = type if holding else ""
	hero.work_pos = _current["pos"]
	if holding:
		_hold += delta * _speed(type) * Roles.trait_of("repair")
		if randf() < delta * 5.0:
			Comic.burst(get_tree(), (_current["pos"] as Vector3) + Vector3.UP * 1.5, Game.power_info()["glow"], 4, 3.0, 0.3, 0.4)
	else:
		_hold = maxf(0.0, _hold - delta * 2.0)
	var need := _need(type)
	var left := "" if int(_current["steps"]) <= 1 else "  (%d left)" % int(_current["steps"])
	prompt.emit("HOLD E: %s%s" % [_verb(type), left], _hold / need)
	if _hold >= need:
		_hold = 0.0
		_complete_step(_current)


func _nearest_job() -> Dictionary:
	var best: Dictionary = {}
	var best_d := REACH
	for j in jobs:
		var d := hero.global_position.distance_to(j["pos"])
		if d < best_d:
			best = j
			best_d = d
	return best


func _complete_step(job: Dictionary) -> void:
	var type: String = job["type"]
	var xp := 0
	var pos: Vector3 = job["pos"]
	match type:
		"rebuild":
			var b := job["node"] as Building
			var r := b.repair_step()
			xp = 10 if r == "rebuilt" else 6
			Game.bump("floors_rebuilt")
			Comic.sfx(get_tree(), pos + Vector3.UP * 3.0, ["KA-CHUNK!", "CLANG!", "RAT-A-TAT!"].pick_random(), Color(1.0, 0.85, 0.2), 100)
		"clear":
			var c := job["node"] as Car
			if is_instance_valid(c):
				c.clear_wreck()
			xp = 12
			Game.bump("cleared")
			Comic.sfx(get_tree(), pos + Vector3.UP * 2.0, "HEAVE-HO!", Color(1.0, 0.6, 0.25), 100)
		"rescue", "help":
			var civ := job["node"] as Civilian
			if is_instance_valid(civ):
				civ.rescue()
			xp = 25 if type == "rescue" else 15
			Game.bump("rescued" if type == "rescue" else "helped")
			Comic.sfx(get_tree(), pos + Vector3.UP * 3.0, "SAVED!" if type == "rescue" else "ALL BETTER!", COLORS[type], 120)
		"fire":
			var f := job["node"] as FloorChunk
			if int(job["steps"]) <= 1 and is_instance_valid(f):
				f.extinguish()
			xp = 12
			Game.bump("fires_out")
			Comic.sfx(get_tree(), pos + Vector3.UP * 3.0, "FSSSSH!", Color(0.6, 0.85, 1.0), 110)
		"cleanup":
			var broken := broken_on(int(job["node"]))
			var per := int(ceil(broken.size() / maxf(1.0, float(job["steps"]))))
			for k in mini(per, broken.size()):
				broken[k].restore()
			xp = 8
			Game.bump("props_fixed", mini(per, broken.size()))
			Comic.sfx(get_tree(), pos + Vector3.UP * 2.0, "GOOD AS NEW!", Color(0.85, 0.6, 1.0), 90)
		"traffic":
			var tr := City.at(pos).traffic
			if tr:
				tr.clear_jam(pos)
			xp = 10
			Game.bump("jams_cleared")
			Comic.sfx(get_tree(), pos + Vector3.UP * 3.0, ["BEEP BEEP!", "MOVE ALONG!", "TRAFFIC CLEARED!"].pick_random(), Color(0.4, 0.9, 1.0), 100)
		"pothole":
			var k := job["node"] as Crater
			if is_instance_valid(k):
				k.fill()
			xp = 9
			Game.bump("potholes")
			Comic.sfx(get_tree(), pos + Vector3.UP * 2.0, "SMOOTH!", Color(0.95, 0.75, 0.55), 90)
		"serve":
			xp = 10
			Game.bump("served")
			Comic.sfx(get_tree(), pos + Vector3.UP * 3.0, ["THANK YOU!", "BLESS YOU!", "OUR HERO!"].pick_random(), Color(0.45, 0.8, 1.0), 90)
	xp = Game.add_xp(xp, true)
	done_count += 1
	Rpg.notify("job", type)
	Rpg.add_clout(3 + Game.level)
	# Honest work pays off what you owe the city, whoever broke it.
	if Rpg.debt > 0:
		var paid := Rpg.pay_debt((30000 + Game.level * 6000) * (2 if Rpg.role == "defender" else 1))
		Comic.sfx(get_tree(), pos + Vector3.UP * 4.0, "DEBT -%s" % Game.money(paid), Color(0.45, 1.0, 0.55), 70)
	job_done.emit(type, xp)
	job["steps"] = int(job["steps"]) - 1
	if int(job["steps"]) <= 0:
		_remove(job)
	else:
		_label_text(job)
	changed.emit()
