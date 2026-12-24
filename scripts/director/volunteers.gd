class_name Volunteers
extends Node
## When the city trusts its hero, residents pitch in. Every so often a volunteer crew
## turns up at some damage away from you (a collapsed floor, a wreck, smashed street
## furniture), works on it for a few seconds, and fixes it. Paramedics come too once
## trust is high. If it was your mess, the bill is cleared but you only get half the trust
## back: the city did it, not you. Below 50% trust nobody volunteers, and it's all on you.

const MIN_TRUST := 50.0
const MEDIC_TRUST := 75.0
const WORK_TIME := 7.0
## Volunteers don't take jobs this close to you: those are yours.
const NEAR_HERO := 30.0

var jobs: CityJobs
var district: District
var hero: Hero
var _timer := 20.0
var _crews: Array[Dictionary] = []


## Seconds between crews: every ~40 s at 50% trust, every ~12 s at 100%.
static func interval(trust: float) -> float:
	return lerpf(40.0, 12.0, clampf((trust - MIN_TRUST) / (100.0 - MIN_TRUST), 0.0, 1.0))


func _process(delta: float) -> void:
	for c in _crews.duplicate():
		_work(c, delta)
	# With a sidekick around, they do the helping.
	if Game.trust < MIN_TRUST or not get_tree().get_nodes_in_group("sidekicks").is_empty():
		_timer = maxf(_timer, 10.0)
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = interval(Game.trust)
		send()


## Send a crew to the nearest-to-done piece of damage away from the hero. Returns false
## if there's nothing for them to do.
func send() -> bool:
	if jobs == null or district == null:
		return false
	var allowed := ["rebuild", "clear", "cleanup"]
	if Game.trust >= MEDIC_TRUST:
		allowed += ["help", "rescue"]
	var best: Dictionary = {}
	for j in jobs.jobs:
		if not (j["type"] in allowed) or j.get("volunteers", false):
			continue
		var p: Vector3 = j["pos"]
		if hero and p.distance_to(hero.global_position) < NEAR_HERO:
			continue
		if best.is_empty() or int(j["steps"]) < int(best["steps"]):
			best = j
	if best.is_empty():
		return false
	best["volunteers"] = true
	var crew := {"job": best, "t": 0.0, "people": [], "tap": 0.0}
	var pos: Vector3 = best["pos"]
	var count := 1 if best["type"] in ["help", "rescue"] else 2
	for k in count:
		var v := Civilian.new()
		district.add_child(v)
		v.global_position = Vector3(pos.x, 0.4, pos.z) + Vector3(randf_range(-3, 3), 0, randf_range(2.0, 4.0))
		v.setup(district.rng, false, district.style.get("outfits", []))
		v.home = v.global_position
		v._target = v.global_position
		v._pause = 999.0
		v.saved = true
		v._show_help("PARAMEDIC" if best["type"] in ["help", "rescue"] else "VOLUNTEER", Color(1.0, 0.85, 0.2))
		v.look_at(Vector3(pos.x, v.global_position.y, pos.z), Vector3.UP, true)
		crew["people"].append(v)
	_crews.append(crew)
	return true


func _work(c: Dictionary, delta: float) -> void:
	var job: Dictionary = c["job"]
	c["t"] = float(c["t"]) + delta
	c["tap"] = float(c["tap"]) - delta
	var done_already := not jobs.jobs.has(job)
	var pos: Vector3 = job["pos"]
	if float(c["tap"]) <= 0.0 and not done_already:
		c["tap"] = 1.6
		Comic.sfx(get_tree(), pos + Vector3.UP * 2.0, ["TAP TAP!", "CLANK!", "HEAVE!", "ALMOST!"].pick_random(), Color(1.0, 0.85, 0.2), 54)
	if float(c["t"]) < WORK_TIME and not done_already:
		return
	if not done_already:
		_fix(job)
	_crews.erase(c)
	for v in c["people"]:
		if is_instance_valid(v):
			var tw := (v as Node3D).create_tween()
			tw.tween_interval(2.5)
			tw.tween_property(v, "scale", Vector3.ONE * 0.05, 0.4)
			tw.tween_callback((v as Node).queue_free)


## Fix one piece of the job, the same way a hero would.
func _fix(job: Dictionary, credit := "VOLUNTEERS FIXED IT!") -> void:
	Game.volunteer_fix = true
	var node: Variant = job["node"]
	match str(job["type"]):
		"rebuild":
			if is_instance_valid(node):
				(node as Building).repair_step()
		"clear":
			if is_instance_valid(node):
				(node as Car).clear_wreck()
		"cleanup":
			for p in CityJobs.broken_on(int(node)):
				p.restore()
		"help", "rescue":
			if is_instance_valid(node):
				(node as Civilian).rescue()
	Game.volunteer_fix = false
	job.erase("volunteers")
	Game.bump("volunteer_fixes" if credit.begins_with("VOLUNTEERS") else "sidekick_fixes")
	Comic.sfx(get_tree(), (job["pos"] as Vector3) + Vector3.UP * 3.0, credit, Color(0.45, 1.0, 0.55), 66)
	jobs.scan()
