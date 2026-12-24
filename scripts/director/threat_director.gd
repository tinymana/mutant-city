class_name ThreatDirector
extends Node
## Runs the district's trouble. Most of the time the hero is on patrol: helping, repairing,
## keeping the city on its feet. Every so often something erupts, rolled from the district's
## threat level: a mugging (common), a Red Hand raid, Big Mo himself (rare), or a titan
## attack (very rare). Open jobs left undone and fights that end badly raise the threat,
## so a neglected district gets more dangerous; finished jobs and won fights calm it down.

signal stage_changed(stage: String, title: String, subtitle: String)
signal progress_changed(done: int, total: int)
signal caption(text: String)
signal boss_spawned(boss: Enemy)
signal event_started(kind: String)
signal event_ended(kind: String, won: bool)

## kind: [title, subtitle, base weight, minimum threat, units]
const EVENTS := {
	"mugging": ["MUGGING!", "A resident is being robbed", 50.0, 0.0, {"thug": 2}],
	"raid": ["RED HAND RAID", "The gang is hitting a block", 30.0, 15.0, {"thug": 5, "gunner": 2}],
	"boss": ["BIG MO", "The Red Hand boss is in town", 9.0, 40.0, {"thug": 3}],
	"nemesis": ["ARCH-NEMESIS", "It's personal", 16.0, 0.0, {"thug": 2}],
	"invasion": ["ALIEN INVASION", "The Zorble Vacation Club is picking up guests", 6.0, 30.0, {"thug": 3, "gunner": 2}],
	"titan": ["TITAN ATTACK", "Something huge is rising", 4.0, 55.0, {}],
}
## How long a mugging waits for a hero before the muggers get away.
const MUGGING_TIME := 60.0
## How long a nemesis sticks around before leaving you with the bill.
const NEMESIS_TIME := 150.0
## How long the mothership stays once it comes down.
const TOUR_TIME := 130.0

var hero: Hero
var district: District
var jobs: CityJobs
var stage := "idle"
var event_kind := ""
var threat := 15.0
var boss: Enemy
var titan: Titan
var nemesis: Nemesis
## The villain group behind the current event.
var gang := "red_hand"
## The invasion: the big ship, who's already on it, and how far along things are.
var mothership: Saucer
var aboard: Array = []
var _phase := 0
var _crowd_t := 0.0
var _told := false
## Other events since the last nemesis visit (they never come twice in a row).
var _since_nemesis := 2
## Whose nemesis is next: {data, owner}.
var _foe := {}
var _queue: Array[String] = []
var _alive: Array[Enemy] = []
var _total := 0
var _done := 0
var _spawn_t := 0.0
var _stage_t := 0.0
var _next_event := 45.0
var _event_t := 0.0
var _hot_spot := Vector3.ZERO
var _beacon: Node3D
var _victim: Civilian
## Street crews: Red Hand groups hanging around corners, City of Heroes style.
var crews: Array = []
var _crew_t := 5.0
var _crew_check := 1.0
## Just crossed into a new district: its crews turn up quickly.
var _settling := 0.0
var _lonely := 0.0


func _ready() -> void:
	add_to_group("director")
	stage_changed.connect(func(s: String, t: String, sub: String) -> void: Net.stage(s, t, sub, _hot_spot))
	caption.connect(Net.caption)
	progress_changed.connect(Net.progress)


## Patrol begins: no fight, just a district that needs a hero.
func start() -> void:
	for i in _crew_target():
		spawn_crew()
	stage = "patrol"
	_next_event = randf_range(35.0, 60.0)
	stage_changed.emit("patrol", "PATROL · " + district.district_name.to_upper(), "Help out and keep an ear on the radio")
	caption.emit("Meanwhile, in %s… The city needs a hero." % district.district_name)


func _process(delta: float) -> void:
	_crew_t -= delta
	_settling = maxf(0.0, _settling - delta)
	_walked_away(delta)
	_crew_check -= delta
	if _crew_check <= 0.0:
		_crew_check = 1.0
		_retire_crews()
	if _crew_t <= 0.0:
		_crew_t = 20.0 if _settling <= 0.0 else 0.8
		_refresh_crews()
	match stage:
		"patrol":
			# What's left broken raises the threat: wreckage draws looters and crews,
			# hurt people and fires make the whole district nervous.
			threat = clampf(threat + delta * (unrest() - 0.05), 0.0, 100.0)
			_next_event -= delta * (1.0 + threat / 100.0)
			if Input.is_action_just_pressed("radio"):
				_next_event = minf(_next_event, 2.0)
				caption.emit("Radio: checking the police scanner…")
			if _next_event <= 0.0:
				begin_event(_roll_event())
		"event":
			_event_t += delta
			_trickle(delta)
			if event_kind == "invasion":
				_invasion(delta)
			elif event_kind == "mugging" and _event_t > MUGGING_TIME and _done == 0:
				_end_event(false)
			elif _queue.is_empty() and _alive.is_empty():
				_end_event(true)
		"boss", "titan":
			pass
		"nemesis":
			_event_t += delta
			_trickle(delta)
			if is_instance_valid(nemesis) and not nemesis.dead and _event_t > NEMESIS_TIME:
				_nemesis_escapes()
		"cleanup":
			_stage_t -= delta
			if _stage_t <= 0.0:
				_back_to_patrol()


## Rolls what erupts next. Bigger events only become possible as the threat climbs.
func _roll_event() -> String:
	var total := 0.0
	var weights := {}
	# With friends in town, anybody's nemesis might turn up.
	_foe = Net.pick_nemesis() if Net.active else {"data": Rpg.next_nemesis(), "owner": 1}
	var foe: Dictionary = _foe["data"]
	if not foe.is_empty() and int(foe["met"]) == 0 and (not Net.active or _since_nemesis >= 2):
		return "nemesis"
	for k in EVENTS:
		var e: Array = EVENTS[k]
		if k == "nemesis" and (foe.is_empty() or _since_nemesis < 2):
			continue
		if threat < float(e[3]):
			continue
		var w := float(e[2]) * (1.0 + threat / 50.0 * (0.0 if k == "mugging" else 1.0))
		weights[k] = w
		total += w
	var r := randf() * total
	for k in weights:
		r -= weights[k]
		if r <= 0.0:
			return k
	return "mugging"


func begin_event(kind: String) -> void:
	if kind == "titan":
		start_titan()
		event_started.emit("titan")
		return
	var e: Array = EVENTS[kind].duplicate()
	gang = Gangs.pick(district.style_id) if district.style_id != "" else "red_hand"
	if kind == "invasion":
		gang = "visitors"
	var g := Gangs.get_gang(gang)
	if kind == "raid":
		e[0] = g["raid"]
		e[1] = "%s are hitting a block" % g["name"]
	elif kind == "boss":
		e[0] = String(g["units"]["boss"]).to_upper()
		e[1] = "%s's boss is in town" % g["name"]
	_lonely = 0.0
	event_kind = kind
	stage = kind if kind in ["boss", "nemesis"] else "event"
	_since_nemesis = 0 if kind == "nemesis" else _since_nemesis + 1
	_event_t = 0.0
	_queue.clear()
	var units: Dictionary = e[4].duplicate()
	if kind == "raid" and threat > 50.0:
		units["brute"] = 1
	for k in units:
		for i in int(units[k]):
			_queue.append(k)
	_queue.shuffle()
	_total = _queue.size() + (1 if kind == "boss" else 0)
	_done = 0
	_spawn_t = 0.3
	_hot_spot = _pick_hot_spot(25.0, 70.0)
	_place_beacon(_hot_spot)
	district.panic(_hot_spot, 35.0)
	if kind == "mugging":
		_victim = Civilian.new()
		district.add_child(_victim)
		_victim.global_position = _hot_spot + Vector3(1.5, 0.4, 0)
		_victim.setup(district.rng, true, district.style.get("outfits", []))
		_victim.set_hurt()
		district.civilians.append(_victim)
		caption.emit("Radio: a mugging in progress! Follow the red beam!")
	elif kind == "invasion":
		_ships_arrive()
	elif kind == "raid":
		caption.emit("Radio: %s hitting a block! %s" % [g["name"], g["trick"]])
	elif kind == "boss":
		boss = _spawn("boss", _hot_spot)
		boss.phase_changed.connect(func(_p: int) -> void:
			caption.emit("%s is furious! Watch for flying debris!" % g["units"]["boss"])
			stage_changed.emit("boss", e[0], "Phase 2: enraged"))
		caption.emit("It's %s! Dodge the charge, then hit hard!" % g["units"]["boss"])
		boss_spawned.emit(boss)
	elif kind == "nemesis":
		_nemesis_arrives()
		stage_changed.emit(stage, Nemesis.title_of(nemesis.data), e[1])
		event_started.emit(kind)
		return
	stage_changed.emit(stage, e[0], e[1])
	progress_changed.emit(0, _total)
	event_started.emit(kind)


func _trickle(delta: float) -> void:
	_spawn_t -= delta
	if _spawn_t > 0.0 or _queue.is_empty() or _alive.size() >= 8:
		return
	_spawn_t = 0.45
	_spawn(_queue.pop_back(), _hot_spot)


func _spawn(kind: String, around: Vector3) -> Enemy:
	var e := Enemy.new()
	e.gang = gang
	e.setup(kind, hero, district)
	get_parent().add_child(e)
	var off := Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))
	e.global_position = around + off + Vector3.UP * 0.5
	e.died.connect(_on_enemy_died)
	_alive.append(e)
	Comic.burst(get_tree(), e.global_position + Vector3.UP, Gangs.get_gang(gang)["color"], 10, 3.0, 0.4)
	return e


func _on_enemy_died(e: Enemy) -> void:
	_alive.erase(e)
	if e == nemesis:
		_nemesis_down()
		return
	if e == boss:
		_boss_down()
		return
	if stage == "event" and event_kind == "invasion":
		_ship_down(e)
		return
	if stage == "event" or stage == "boss":
		_done += 1
		progress_changed.emit(_done, _total)


func _end_event(won: bool) -> void:
	var e: Array = EVENTS[event_kind]
	stage = "cleanup"
	_stage_t = 4.0
	_remove_beacon()
	var kept := _tour_over(won) if event_kind == "invasion" else 0
	if won:
		var xp := {"mugging": 20, "raid": 60, "invasion": 180}.get(event_kind, 40) as int
		var bonus := Game.add_xp(xp)
		threat = maxf(0.0, threat - (10.0 if event_kind == "mugging" else 25.0))
		caption.emit("%s handled! +%d XP" % [String(e[0]).capitalize().replace("!", ""), bonus])
		if event_kind == "invasion":
			caption.emit("The mothership is gone! +%d XP. %s" % [bonus, "Everybody it took is back, with a tote bag." if kept > 0 else "Nobody sat through the presentation."])
		stage_changed.emit("cleanup", "CLEARED!" if event_kind != "invasion" else "TOUR CANCELLED!", "Back to patrol")
		if is_instance_valid(_victim) and not _victim.saved:
			_victim.rescue()
	else:
		threat = minf(100.0, threat + 12.0)
		caption.emit("Too slow… they got away." if event_kind != "invasion" else ("The mothership left with %d resident%s. They'll be back. With brochures." % [kept, "" if kept == 1 else "s"] if kept > 0 else "The mothership left. Nobody was on it, but it took some photos."))
		stage_changed.emit("cleanup", "THEY GOT AWAY", "The city noticed")
		for en in _alive.duplicate():
			if is_instance_valid(en):
				en.queue_free()
		_alive.clear()
	event_ended.emit(event_kind, won)
	if won:
		Rpg.notify("event_won", event_kind)
	_victim = null


func _back_to_patrol() -> void:
	stage = "patrol"
	event_kind = ""
	_next_event = randf_range(70.0, 140.0)
	stage_changed.emit("patrol", "PATROL · " + district.district_name.to_upper(), "Help out and keep an ear on the radio")


func _place_beacon(at: Vector3) -> void:
	_remove_beacon()
	_beacon = Node3D.new()
	district.add_child(_beacon)
	_beacon.global_position = at
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.2
	cm.bottom_radius = 1.2
	cm.height = 80.0
	cm.radial_segments = 12
	beam.mesh = cm
	beam.material_override = Comic.glow_material(Color(1.0, 0.15, 0.1, 0.35))
	beam.position.y = 40.0
	_beacon.add_child(beam)


func _remove_beacon() -> void:
	if is_instance_valid(_beacon):
		_beacon.queue_free()
	_beacon = null


## How many crews hang around: more in a dangerous district.
func _crew_target() -> int:
	var extra := 0
	var m := get_tree().current_scene
	# A block that's given up is easy pickings.
	if m and m.get("pulse") and m.pulse.mood < 40.0:
		extra = 1
	return _crew_base() + extra


func _crew_base() -> int:
	return 6 + int(threat / 20.0)


## A crew of 3-5 on a corner away from the hero: thugs, maybe gunners, maybe a brute.
## How fast the threat climbs from unfinished damage (per second).
const UNREST := {"rebuild": 0.035, "clear": 0.02, "cleanup": 0.01, "help": 0.025, "rescue": 0.025, "fire": 0.05}

func unrest() -> float:
	var u := 0.0
	if jobs:
		for j in jobs.jobs:
			u += float(UNREST.get(j["type"], 0.015))
	return u


## Where the city is still broken (collapsed floors, wrecks, smashed street furniture).
func wreck_spots() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if jobs:
		for j in jobs.jobs:
			if j["type"] in ["rebuild", "clear", "cleanup"]:
				out.append(j["pos"])
	return out


func spawn_crew() -> void:
	var spot := Vector3.ZERO
	var looters := false
	# Broken blocks breed trouble: crews like to set up where the wreckage is.
	var wrecks := wreck_spots()
	wrecks.shuffle()
	if randf() < 0.65:
		for w in wrecks:
			var p := Vector3(w.x, 0.0, w.z) + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))
			if p.distance_to(hero.global_position) < 35.0:
				continue
			var crowded := false
			for c in crews:
				if not (c as Array).is_empty() and is_instance_valid(c[0]) and (c[0] as Node3D).global_position.distance_to(p) < 28.0:
					crowded = true
			if not crowded:
				spot = p
				looters = true
				break
	for attempt in 12:
		if spot != Vector3.ZERO:
			break
		var p := district.random_street_point()
		if p.distance_to(hero.global_position) < 35.0:
			continue
		var crowded := false
		for c in crews:
			if not (c as Array).is_empty() and is_instance_valid(c[0]) and (c[0] as Node3D).global_position.distance_to(p) < 28.0:
				crowded = true
		if not crowded:
			spot = p
			break
	if spot == Vector3.ZERO:
		return
	var kinds := ["thug", "thug", "thug"]
	if randf() < 0.7:
		kinds.append("gunner")
	if randf() < 0.4:
		kinds.append("thug" if randf() < 0.6 else "gunner")
	if threat > 35.0 and randf() < 0.35:
		kinds.append("brute")
	# A bigger team draws a bigger crowd.
	for ally in get_tree().get_nodes_in_group("teammates"):
		kinds.append("gunner" if randf() < 0.35 else "thug")
	var crew: Array = []
	var who := Gangs.pick(district.style_id)
	for i in kinds.size():
		var e := Enemy.new()
		e.gang = who
		e.setup(kinds[i], hero, district)
		e.loiter = true
		e.aggro = false
		get_parent().add_child(e)
		var ang := TAU * i / kinds.size()
		e.global_position = spot + Vector3(cos(ang), 0, sin(ang)) * 2.4 + Vector3.UP * 0.4
		e._home = e.global_position
		crew.append(e)
	for e in crew:
		e.crew = crew
		# Turn only the body model to face the group. Rotating the enemy itself would add
		# to the model's own facing and send them running backwards.
		var en := e as Enemy
		var to: Vector3 = spot - en.global_position
		if en._model and Vector2(to.x, to.z).length() > 0.01:
			en._model.rotation.y = atan2(to.x, to.z)
	crews.append(crew)
	if looters and stage == "patrol":
		caption.emit("Looters are picking through the wreckage in %s!" % district.district_name)


## Beaten crews are replaced (a little later) somewhere else in the district.
func _refresh_crews() -> void:
	_retire_crews()
	if _crews_here() < _crew_target() and stage == "patrol":
		spawn_crew()


func _crews_here() -> int:
	var n := 0
	for c in crews:
		for e in c:
			if is_instance_valid(e) and not e.dead:
				if City.gap(e.global_position, district.style_id) <= 0.0:
					n += 1
				break
	return n


## Crews you've left well behind stop existing. They won't mind.
func settle() -> void:
	_settling = 7.0
	_crew_t = 0.3
	_thin(func(p: Vector3) -> bool: return City.gap(p, district.style_id) > 60.0)


func move_out(d: District) -> void:
	_thin(func(p: Vector3) -> bool: return City.gap(p, d.style_id) <= 0.0)
	if is_instance_valid(_victim) and d.is_ancestor_of(_victim):
		_victim = null


func _thin(gone: Callable) -> void:
	var stay: Array = []
	for c in crews:
		var at := Vector3.INF
		for e in c:
			if is_instance_valid(e) and not e.dead:
				at = (e as Node3D).global_position
				break
		if at != Vector3.INF and gone.call(at) and _closest_hero(at) > 50.0:
			for e in c:
				if is_instance_valid(e) and not e.dead:
					e.queue_free()
		else:
			stay.append(c)
	crews = stay


func _closest_hero(p: Vector3) -> float:
	var best := INF
	for h in get_tree().get_nodes_in_group("heroes"):
		if h is Hero:
			best = minf(best, (h as Hero).global_position.distance_to(p))
	return best


## An event is still going on in this district.
func holds(d: District) -> bool:
	if stage in ["event", "boss", "nemesis"] and City.gap(_hot_spot, d.style_id) <= 0.0:
		return true
	return stage == "titan" and is_instance_valid(titan) and City.gap(titan.global_position, d.style_id) <= 20.0


## You flew off in the middle of it. They'll finish without you.
func _walked_away(delta: float) -> void:
	var spot := event_position()
	if not stage in ["event", "boss", "nemesis"] or spot == Vector3.ZERO or _closest_hero(spot) < 260.0:
		_lonely = 0.0
		return
	_lonely += delta
	if _lonely < 12.0:
		return
	_lonely = 0.0
	if stage == "nemesis":
		if is_instance_valid(nemesis) and not nemesis.dead:
			_nemesis_escapes()
		return
	_queue.clear()
	boss = null
	_end_event(false)


## Drops beaten crews from the list (and tells missions about them).
func _retire_crews() -> void:
	var live: Array = []
	for c in crews:
		var any := false
		for e in c:
			if is_instance_valid(e) and not e.dead:
				any = true
		if any:
			live.append(c)
		else:
			Rpg.notify("crew")
	crews = live


## The nearest crew still standing, for the HUD tracker (zero when none).
func nearest_crew() -> Vector3:
	var best := Vector3.ZERO
	var best_d := INF
	for c in crews:
		for e in c:
			if is_instance_valid(e) and not e.dead:
				var d := (e as Node3D).global_position.distance_to(hero.global_position)
				if d < best_d:
					best_d = d
					best = (e as Node3D).global_position
				break
	return best


## Where the current event is, for the HUD (zero when there is none).
func event_position() -> Vector3:
	if stage == "titan" and is_instance_valid(titan):
		return titan.global_position
	if stage == "nemesis" and is_instance_valid(nemesis):
		return nemesis.global_position
	if stage in ["event", "boss"]:
		return _hot_spot
	return Vector3.ZERO


## A titan rises (from the roster rotation) at the far edge of the district.
func start_titan(titan_id := "") -> void:
	if titan_id == "":
		titan_id = TitanRoster.next_id()
	var data: Dictionary = TitanRoster.TITANS[titan_id]
	stage = "titan"
	event_kind = "titan"
	titan = TitanRoster.create(titan_id)
	titan.hero = hero
	titan.district = district
	# More heroes, more titan.
	titan.max_hp *= 1.0 + 0.6 * maxi(0, Net.players.size() - 1)
	titan.hp = titan.max_hp
	get_parent().add_child(titan)
	var spot := _far_spot()
	titan.global_position = spot
	titan.look_at(Vector3(hero.global_position.x, spot.y, hero.global_position.z), Vector3.UP, true)
	titan.health_changed.connect(func(h: float, m: float) -> void: progress_changed.emit(int(m - h), int(m)))
	titan.caption.connect(func(t: String) -> void: caption.emit(t))
	titan.died.connect(_titan_down)
	threat = 100.0
	district.panic(spot, 90.0)
	stage_changed.emit("titan", data["name"], "TITAN ATTACK · " + data["title"])
	progress_changed.emit(0, int(titan.max_hp))
	caption.emit(data["intro"])
	titan.pick_quarry()
	Net.titan_rises(titan)


func _far_spot() -> Vector3:
	var best := district.random_street_point()
	var best_d := 0.0
	for p in district.intersections:
		var d := p.distance_to(Vector3(hero.global_position.x, 0, hero.global_position.z))
		if d > best_d:
			best_d = d
			best = p
	return Vector3(best.x, 0.0, best.z)


func _titan_down(t: Titan) -> void:
	Net.titan_died(t)
	stage = "cleanup"
	_stage_t = 10.0
	threat = 10.0
	var tl: Array = Game.stats.get("titans_list", [])
	tl.append(str(t.info.get("name", "Titan")))
	Game.stats["titans_list"] = tl
	var bonus := Game.add_xp(int(t.info.get("xp", 500)))
	caption.emit("%s is down! +%d XP" % [t.info["name"], bonus])
	stage_changed.emit("cleanup", "%s IS DOWN!" % t.info["name"], "The whole city saw that")
	event_ended.emit("titan", true)


# --- The arch-nemesis ---------------------------------------------------------------

func _nemesis_arrives() -> void:
	if _foe.is_empty() or (_foe["data"] as Dictionary).is_empty():
		_foe = Net.pick_nemesis() if Net.active else {"data": Rpg.next_nemesis(), "owner": 1}
	var d: Dictionary = _foe["data"]
	if d.is_empty():
		d = Nemesis.roll([], Rpg.rng)
	nemesis = Nemesis.new()
	nemesis.owner_peer = int(_foe["owner"])
	_foe = {}
	nemesis.prepare(d, hero, district)
	get_parent().add_child(nemesis)
	nemesis.global_position = _hot_spot + Vector3.UP * 0.5
	nemesis.died.connect(_on_enemy_died)
	nemesis.says.connect(func(t: String) -> void: caption.emit("%s: \"%s\"" % [d["name"], t]))
	_alive.append(nemesis)
	boss_spawned.emit(nemesis)
	var line := ""
	if int(d["met"]) == 0:
		line = "%s has it in for you. %s" % [d["name"], d["grudge"]]
	elif int(d["beaten"]) == 0:
		line = "%s is back, and still has your unpaid bill." % d["name"]
	else:
		line = "%s is back" % d["name"]
		var g: Array = d["gadgets"]
		if not g.is_empty():
			line += ", and %s" % Nemesis.GADGETS[g[g.size() - 1]]
		line += "."
		if nemesis.owner_peer == Net.my_id() and int(d["learned"]) >= 0 and d["learned_set"] == Game.build["primary"]:
			line += " They came prepared for %s." % hero.powers.slots[int(d["learned"])]["name"]
	if Net.active and Net.players.size() > 1:
		line = "%s is %s's arch-nemesis, but they brought invoices for everyone." % [d["name"], str(Net.players.get(nemesis.owner_peer, {"name": "somebody"})["name"])]
	d["met"] = int(d["met"]) + 1
	Rpg._dirty = true
	caption.emit(line)
	get_tree().create_timer(7.0).timeout.connect(func() -> void:
		if stage == "nemesis":
			caption.emit("Win and everything they pin on you is torn up. Hit them during a FRAME-UP to stop it."))


func nemesis_lawyers(at: Vector3) -> void:
	for i in 3:
		var e := _spawn("gunner" if i == 0 else "thug", at)
		e.display_name = ["Junior Partner", "Senior Partner", "Unpaid Intern"][i]


func _nemesis_down() -> void:
	var n := nemesis
	var d := n.data
	var torn := n.tear_up()
	var mine := n.owner_peer == Net.my_id()
	var jailed := Rpg.nemesis_beaten(d, n.last_slot) if mine else int(d["beaten"]) + 1 >= Nemesis.STRIKES
	Net.nemesis_over(n, true)
	stage = "cleanup"
	_stage_t = 7.0
	threat = maxf(0.0, threat - 25.0)
	_remove_beacon()
	Game.bump("nemesis_beaten")
	Game.stats["nemesis_name"] = d["name"]
	var bonus := Game.add_xp(80)
	caption.emit("%s: \"%s\"" % [d["name"], "Prison? Do they validate parking?" if jailed else Nemesis.EXITS.pick_random()])
	Rpg.feed.emit("%s beaten! +%d XP%s" % [d["name"], bonus, (", and %s in phony charges torn up" % Game.money(torn)) if torn > 0 else ""], Color(0.5, 1.0, 0.6))
	get_tree().create_timer(4.0).timeout.connect(func() -> void:
		caption.emit(Nemesis.MEMOS[(Rpg.memos - 1) % Nemesis.MEMOS.size()]))
	stage_changed.emit("cleanup", "%s IS GOING TO JAIL!" % String(d["name"]).to_upper() if jailed else "CASE DISMISSED!", "Every phony charge torn up")
	_clear_helpers()
	event_ended.emit("nemesis", true)
	Rpg.notify("event_won", "nemesis")


func _nemesis_escapes() -> void:
	var d := nemesis.data
	var stuck := nemesis.pinned_total()
	_alive.erase(nemesis)
	Net.nemesis_over(nemesis, false)
	nemesis.escape()
	d["escaped"] = int(d["escaped"]) + 1
	Rpg._dirty = true
	stage = "cleanup"
	_stage_t = 5.0
	threat = minf(100.0, threat + 8.0)
	_remove_beacon()
	Game.bump("nemesis_escaped")
	Game.stats["nemesis_name"] = d["name"]
	if Net.active and Net.players.size() > 1:
		caption.emit("%s got away, and the bills are staying." % d["name"])
		if stuck > 0:
			Rpg.feed.emit("%s stuck you with %s." % [d["name"], Game.money(stuck)], Color(1.0, 0.6, 0.5))
	else:
		caption.emit("%s got away%s" % [d["name"], (" and stuck you with %s." % Game.money(stuck)) if stuck > 0 else ". At least you don't owe anything new."])
	stage_changed.emit("cleanup", "THEY GOT AWAY", "The bill is in the mail")
	_clear_helpers()
	event_ended.emit("nemesis", false)


## The hired help runs off when the boss is done.
func _clear_helpers() -> void:
	_queue.clear()
	for e in _alive.duplicate():
		if is_instance_valid(e) and not e.dead:
			e._die(false)
	_alive.clear()


func boss_summon(at: Vector3) -> void:
	if stage != "boss":
		return
	caption.emit("%s called for backup!" % Gangs.get_gang(gang)["units"]["boss"])
	for i in 3:
		_spawn("thug", at + Vector3(randf_range(-10, 10), 0, randf_range(-10, 10)))


func _boss_down() -> void:
	stage = "cleanup"
	_stage_t = 5.0
	threat = 10.0
	_remove_beacon()
	var bonus := Game.add_xp(100)
	caption.emit("%s is down! +%d XP" % [Gangs.get_gang(gang)["units"]["boss"], bonus])
	stage_changed.emit("cleanup", "%s IS DOWN!" % String(Gangs.get_gang(gang)["units"]["boss"]).to_upper(), "%s is safe… for now" % district.district_name)
	for e in _alive.duplicate():
		if is_instance_valid(e):
			e.take_hit({"damage": 9999.0})
	event_ended.emit("boss", true)
	Rpg.notify("event_won", "boss")


func _pick_hot_spot(min_d: float, max_d: float) -> Vector3:
	var options: Array[Vector3] = []
	for p in district.intersections:
		var d := p.distance_to(Vector3(hero.global_position.x, 0, hero.global_position.z))
		if d >= min_d and d <= max_d:
			options.append(p)
	if options.is_empty():
		return district.random_street_point()
	# Trouble starts where things are still broken.
	var wrecks := wreck_spots()
	if not wrecks.is_empty() and randf() < 0.65:
		var w: Vector3 = wrecks[randi_range(0, wrecks.size() - 1)]
		options.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.distance_to(w) < b.distance_to(w))
		return options[0]
	return options[randi_range(0, options.size() - 1)]


# --- The invasion -------------------------------------------------------------------------

## True on a friend's machine too, where the host runs the show.
func is_invasion() -> bool:
	if event_kind == "invasion" and stage == "event":
		return true
	return stage == "event" and is_instance_valid(mothership)


func _ships_arrive() -> void:
	_phase = 1
	_told = false
	aboard.clear()
	var n := 3 + clampi(Net.players.size() - 1, 0, 2)
	mothership = _launch("mothership", _hot_spot + Vector3(30, 170, 30))
	mothership.mode = "parked"
	mothership.post = Vector3(_hot_spot.x, maxf(72.0, _roof_near(_hot_spot, 26.0) + 26.0), _hot_spot.z)
	for i in n:
		var a := TAU * i / n
		var s := _launch("saucer", mothership.post + Vector3(cos(a), 0, sin(a)) * 16.0 + Vector3.UP * (6.0 + i * 5.0))
		var at := district.random_street_point() if i > 0 else _hot_spot
		for k in 8:
			if at.distance_to(_hot_spot) < 60.0:
				break
			at = district.random_street_point()
		s.post = Vector3(at.x, Saucer.CRUISE, at.z)
		s.home = mothership
		s._clock = -3.0 * i
		s.delivered.connect(_boarded)
	_total = n + 1
	caption.emit("Radio: lights over %s. They're offering residents a free 90-minute presentation. DON'T LET THEM BOARD!" % district.district_name)
	get_tree().create_timer(8.0).timeout.connect(func() -> void:
		if stage == "event" and event_kind == "invasion" and _phase == 1:
			caption.emit("Hit a saucer while it's beaming and it drops them. The beam lifts heroes, too!"))


func _launch(kind: String, at: Vector3) -> Saucer:
	var s := Saucer.new()
	s.gang = "visitors"
	s.setup(kind, hero, district, 1.0 + (0.5 * maxi(0, Net.players.size() - 1) if kind == "mothership" else 0.0))
	s.position = at
	get_parent().add_child(s)
	s.global_position = at
	s.died.connect(_on_enemy_died)
	_alive.append(s)
	return s


## The tallest thing around a spot, so a very large ship doesn't park inside it.
func _roof_near(at: Vector3, reach: float) -> float:
	var top := 0.0
	for b in district.buildings:
		if is_instance_valid(b) and Vector2(b.global_position.x - at.x, b.global_position.z - at.z).length() < reach:
			top = maxf(top, b.floor_h * b.intact_floors())
	return top


func saucers_left() -> int:
	var n := 0
	for s in _alive:
		if is_instance_valid(s) and s is Saucer and s != mothership and not s.dead:
			n += 1
	return n


func _boarded(s: Saucer) -> void:
	_alive.erase(s)
	aboard.append_array(s.cargo)
	var n := s.cargo.size()
	s.cargo = []
	if stage != "event":
		return
	_done += 1
	progress_changed.emit(_done, _total)
	if n > 0:
		caption.emit("A saucer made it back with %d resident%s. Beat the mothership to get them back!" % [n, "" if n == 1 else "s"])


func _ship_down(e: Enemy) -> void:
	if e == mothership:
		_done = _total
		progress_changed.emit(_done, _total)
		_end_event(true)
	elif e is Saucer:
		_done += 1
		progress_changed.emit(_done, _total)
		if not _told:
			_told = true
			caption.emit("Saucer down! Mind where they land: the crash goes on YOUR bill. The harbor is free.")


func _invasion(delta: float) -> void:
	if _phase == 1:
		if saucers_left() == 0 and is_instance_valid(mothership):
			_phase = 2
			_event_t = 0.0
			_crowd_t = 24.0
			# Low enough to reach, high enough to clear the rooftops around it.
			mothership.engage(Vector3(_hot_spot.x, maxf(24.0, _roof_near(_hot_spot, 17.0) + 8.0), _hot_spot.z))
			for k in ["brute", "gunner", "thug", "thug"]:
				_queue.append(k)
			stage_changed.emit("event", "THE MOTHERSHIP", "It wants the whole block")
			boss_spawned.emit(mothership)
			caption.emit("The mothership is coming down itself! Ride its beam up, or knock it out from here!")
	elif _phase == 2:
		_crowd_t -= delta
		if _crowd_t <= 0.0:
			_crowd_t = 24.0
			if _queue.is_empty() and _alive.size() < 5:
				_queue.append_array(["thug", "thug", "gunner"])
		if _event_t > TOUR_TIME:
			_end_event(false)


## Everyone off the bus (or everyone away with it). Returns how many had been taken.
func _tour_over(won: bool) -> int:
	_phase = 0
	_queue.clear()
	var ships: Array = []
	for s in _alive.duplicate():
		if is_instance_valid(s) and s is Saucer and not s.dead:
			ships.append(s)
			_alive.erase(s)
			if not won:
				aboard.append_array(s.cargo)
				s.cargo = []
				if s._guest != null and s.mode == "beam":
					s.spill()
	for s in ships:
		s.depart()
	var n := 0
	for i in aboard.size():
		var c: Variant = aboard[i]
		if not is_instance_valid(c) or not c.is_inside_tree():
			continue
		n += 1
		if won:
			var a := TAU * i / aboard.size()
			c.global_position = _hot_spot + Vector3(cos(a) * 4.0, 3.5, sin(a) * 4.0)
			c.visible = true
			c.drop(Vector3(cos(a), 1.0, sin(a)))
			if c._help:
				c._help.text = ["I GOT A TOTE BAG!", "I ALMOST SIGNED!", "THE SNACKS WERE GOOD!", "THEY WANTED MY EMAIL!"].pick_random()
			Game.bump("rescued")
		else:
			c.eaten()
	aboard.clear()
	if won:
		Game.bump("invasions_beaten")
		_clear_helpers()
	elif n > 0:
		Game.bump("abducted", n)
		Game.let_down(4.0 * n)
	return n


func alive_count() -> int:
	return _alive.size()
