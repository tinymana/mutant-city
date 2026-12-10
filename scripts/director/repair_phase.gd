class_name RepairPhase
extends Node
## After the fight: a timed repair phase. Heroes rebuild collapsed floors, clear burning wrecks,
## dig out trapped residents and serve at the relief shelter, earning XP for each job.
## Some power sets are better at some jobs (Kinetic and Gravity lift beams faster, Ice/Water
## puts out wreck fires faster, Fire welds floors back together).

signal started(total_steps: int)
signal progress(done: int, total: int, time_left: float)
signal prompt(text: String, fraction: float)
signal finished

const DURATION := 120.0
const REACH := 4.5

var hero: Hero
var district: District
var active := false
var time_left := DURATION
var jobs: Array[Dictionary] = []
var total_steps := 0
var done_steps := 0
var _hold := 0.0
var _current: Dictionary = {}


func start() -> void:
	active = true
	time_left = DURATION
	jobs.clear()
	total_steps = 0
	done_steps = 0
	var collapsed: Array[Building] = []
	for b in district.buildings:
		if b.needs_repair():
			var steps := 0
			for f in b.floors:
				if f.state > 0:
					steps += 1
			_add_job("rebuild", b, b.site_position(), steps)
			if b.intact_floors() < b.floors.size():
				collapsed.append(b)
	for c in district.cars:
		if is_instance_valid(c) and c.is_wreck and not c.cleared:
			_add_job("clear", c, c.global_position, 1)
	for bi in district.block_centers.size():
		var broken := district.broken_props(bi)
		if not broken.is_empty():
			var steps := clampi(int(ceil(broken.size() / 2.0)), 1, 5)
			_add_job("cleanup", bi, broken[0].home_position(), steps)
	collapsed.shuffle()
	var to_trap := clampi(collapsed.size(), 1, 4)
	for k in to_trap:
		var near: Vector3 = collapsed[k].site_position() if k < collapsed.size() else district.random_street_point() + Vector3(4, 0, 4)
		var civ := Civilian.new()
		district.add_child(civ)
		civ.global_position = near + Vector3(6.0 if randf() < 0.5 else -6.0, 0.4, 0)
		civ.setup(district.rng, true, district.style.get("outfits", []))
		district.civilians.append(civ)
		_add_job("rescue", civ, civ.global_position, 1)
	_add_job("serve", null, district.shelter_pos + Vector3(0, 0, 3.0), 3)
	started.emit(total_steps)
	progress.emit(done_steps, total_steps, time_left)


func _add_job(type: String, node: Variant, pos: Vector3, steps: int) -> void:
	var job := {"type": type, "node": node, "pos": pos, "steps": steps, "marker": _marker(pos, type, steps)}
	jobs.append(job)
	total_steps += steps


func _marker(pos: Vector3, type: String, steps: int) -> Node3D:
	var m := Node3D.new()
	district.add_child(m)
	m.global_position = pos
	var color: Color = {"rebuild": Color(1.0, 0.8, 0.1), "clear": Color(1.0, 0.5, 0.2), "rescue": Color(0.4, 1.0, 0.5), "serve": Color(0.45, 0.8, 1.0), "cleanup": Color(0.85, 0.6, 1.0)}[type]
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.5
	cm.bottom_radius = 0.5
	cm.height = 40.0
	cm.radial_segments = 10
	beam.mesh = cm
	beam.material_override = Comic.glow_material(Color(color.r, color.g, color.b, 0.28))
	beam.position.y = 20.0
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
	_label_text(label, type, steps)
	return m


func _label_text(label: Label3D, type: String, steps: int) -> void:
	match type:
		"rebuild":
			label.text = "REBUILD ×%d" % steps
		"clear":
			label.text = "CLEAR WRECK"
		"rescue":
			label.text = "RESCUE!"
		"serve":
			label.text = "SERVE ×%d" % steps
		"cleanup":
			label.text = "FIX THE BLOCK ×%d" % steps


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
	return 1.0


func _need(type: String) -> float:
	return {"rebuild": 1.4, "clear": 1.6, "rescue": 2.0, "serve": 1.2, "cleanup": 1.3}[type]


func _verb(type: String) -> String:
	var p: String = Game.build["primary"]
	match type:
		"rebuild":
			return {"kinetic": "LIFT BEAMS", "gravity": "FLOAT BEAMS", "fire": "WELD FLOORS", "hydro": "REBUILD"}[p]
		"clear":
			return "DOUSE & CLEAR" if p == "hydro" else "CLEAR WRECK"
		"rescue":
			return "DIG OUT"
		"cleanup":
			return "FIX STREET (LAMPS, HYDRANTS, TREES)"
	return "HAND OUT SUPPLIES"


func _process(delta: float) -> void:
	if not active:
		return
	time_left -= delta
	if time_left <= 0.0 or (hero.is_local and Input.is_action_just_pressed("finish_repair")):
		finish()
		return
	_current = _nearest_job()
	if _current.is_empty():
		_hold = 0.0
		hero.busy = false
		prompt.emit("", 0.0)
	else:
		var type: String = _current["type"]
		var holding := hero.is_local and Input.is_action_pressed("interact") and not hero.downed
		hero.busy = holding
		if holding:
			_hold += delta * _speed(type)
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
	progress.emit(done_steps, total_steps, time_left)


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
		"rescue":
			var civ := job["node"] as Civilian
			if is_instance_valid(civ):
				civ.rescue()
			xp = 25
			Game.bump("rescued")
			Comic.sfx(get_tree(), pos + Vector3.UP * 3.0, "SAVED!", Color(0.4, 1.0, 0.5), 120)
		"cleanup":
			var broken := district.broken_props(int(job["node"]))
			var per := int(ceil(broken.size() / maxf(1.0, float(job["steps"]))))
			for k in mini(per, broken.size()):
				broken[k].restore()
			xp = 8
			Game.bump("props_fixed", mini(per, broken.size()))
			Comic.sfx(get_tree(), pos + Vector3.UP * 2.0, "GOOD AS NEW!", Color(0.85, 0.6, 1.0), 90)
		"serve":
			xp = 10
			Game.bump("served")
			Comic.sfx(get_tree(), pos + Vector3.UP * 3.0, ["THANK YOU!", "BLESS YOU!", "OUR HERO!"].pick_random(), Color(0.45, 0.8, 1.0), 90)
	Game.add_xp(xp, true)
	done_steps += 1
	job["steps"] = int(job["steps"]) - 1
	if int(job["steps"]) <= 0:
		(job["marker"] as Node3D).queue_free()
		jobs.erase(job)
		if jobs.is_empty():
			finish()
	else:
		_label_text((job["marker"] as Node3D).get_node("Label"), type, int(job["steps"]))


func finish() -> void:
	if not active:
		return
	active = false
	hero.busy = false
	prompt.emit("", 0.0)
	for j in jobs:
		if is_instance_valid(j["marker"]):
			(j["marker"] as Node3D).queue_free()
	finished.emit()


func restored_fraction() -> float:
	return float(done_steps) / maxf(1.0, total_steps)
