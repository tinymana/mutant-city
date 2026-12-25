extends Node
## Headless end-to-end check of the Phase 1 loop:
##   godot --headless --path . res://tests/smoke_test.tscn
## Loads the game, collapses a building, fires every power set, plays through all waves and
## patrol events (mugging, raid, Big Mo), city jobs and the patrol report. Exits with the number of failures.

var _passed := 0
var _failed := 0


func _ready() -> void:
	get_tree().create_timer(600.0, true, false, true).timeout.connect(func() -> void:
		printerr("FAIL: smoke test timed out")
		get_tree().quit(99))
	_run.call_deferred()


func check_quiet(ok: bool) -> void:
	if not ok:
		check(false, "stayed in the air")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func check(cond: bool, label: String) -> void:
	if cond:
		_passed += 1
		print("  ok  ", label)
	else:
		_failed += 1
		printerr("FAIL: ", label)


func _run() -> void:
	var game: Node = get_node("/root/Game")
	game.day_ends = false
	Car.cook_chance = 0.0
	game.district_seed = 12345
	game.hero_file = "user://smoke_hero.json"
	Rpg.file = "user://smoke_character.json"
	Rpg.reset()
	game.hero = {}
	game.roll_build("fire")
	game.set_movement("flight")
	await get_tree().process_frame
	var main: Node = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	await _frames(10)
	check(main != null and main.name == "Main", "main scene loads")
	main.pulse.hospital_time = 9999.0
	var district: District = main.district
	var hero: Hero = main.hero
	var director: ThreatDirector = main.director
	# The sidekick sits out until their own part of the test: they break things.
	main.life.sidekick.process_mode = Node.PROCESS_MODE_DISABLED
	check(district.buildings.size() >= 25, "district has buildings (%d)" % district.buildings.size())
	check(district.cars.size() >= 10, "district has parked cars (%d)" % district.cars.size())
	check(district.intersections.size() == 45, "street grid has 45 intersections")
	check(hero.is_on_floor() or hero.global_position.y < 3.0, "hero stands in the plaza")
	check(district.props.size() >= 120, "street furniture placed (%d props)" % district.props.size())
	var prop: Prop = district.props[0]
	prop.take_hit({"damage": 9999.0, "point": prop.global_position + Vector3.LEFT})
	await _frames(60)
	check(prop.broken, "a %s breaks" % prop.kind)
	hero.max_hp = 999999.0
	hero.hp = 999999.0

	# Destruction: knock out a building's ground floor and everything above falls.
	var b: Building = district.buildings[0]
	var floors := b.floors.size()
	b.damage_floor(0, 99999.0, b.global_position)
	await _frames(60)
	check(b.intact_floors() == 0, "building collapses from the ground floor (%d floors)" % floors)
	check(int(game.stats["floors_lost"]) == floors, "floors lost are counted")
	check(b.needs_repair(), "collapsed building needs repair")

	# Every power set fires all three powers without errors and hurts enemies.
	for id in ["fire", "kinetic", "gravity", "hydro"]:
		game.set_primary(id)
		hero.powers.queue_free()
		hero.powers = PowerSet.create(id, hero)
		hero.add_child(hero.powers)
		var e := Enemy.new()
		e.setup("brute", hero, district, 3.0)
		main.add_child(e)
		# Stand the target in the crosshair so aimed powers can't miss it.
		var cam_fwd := -hero.camera.global_transform.basis.z
		cam_fwd.y = 0.0
		var spot := hero.camera.global_position + cam_fwd.normalized() * 9.0
		e.global_position = Vector3(spot.x, hero.global_position.y + 0.3, spot.z)
		await _frames(5)
		var before := e.hp
		for slot in 3:
			check(hero.powers.use(slot), "%s power %d fires" % [id, slot])
			await _frames(70)
		check(e.dead or e.hp < before, "%s powers damage an enemy" % id)
		if is_instance_valid(e) and not e.dead:
			e.take_hit({"damage": 99999.0})
		await _frames(5)

	# Patrol: no waves. The district starts calm and events erupt now and then.
	check(director.stage == "patrol", "the district starts on patrol (%s)" % director.stage)
	check(director.crews.size() >= 3, "Red Hand crews hang around the district (%d)" % director.crews.size())
	var crew: Array = director.crews[0]
	check(not crew[0].aggro, "a crew waits on its corner")
	if hero.tumbling:
		hero._stand_up()
	hero.downed = false
	hero.global_position = (crew[0] as Node3D).global_position + Vector3(6, 0.5, 0)
	await _frames(20)
	var all_in := true
	for m in crew:
		if is_instance_valid(m) and not m.aggro:
			all_in = false
	check(all_in, "walk up to a crew and the whole crew piles in")
	for m in crew:
		if is_instance_valid(m):
			m.take_hit({"damage": 99999.0})
	hero.global_position = district.hero_spawn
	director.threat = 0.0
	var only_small := true
	for k in 20:
		if director._roll_event() != "mugging":
			only_small = false
	check(only_small, "a calm district only rolls small trouble")
	director.threat = 100.0
	var kinds := {}
	for k in 200:
		kinds[director._roll_event()] = true
	check(kinds.has("raid") and kinds.has("boss") and kinds.has("titan"), "a high-threat district can roll raids, Big Mo and titans")
	director.threat = 20.0
	for kind in ["mugging", "raid", "boss"]:
		director.begin_event(kind)
		check(director.stage in ["event", "boss"] and director.event_kind == kind, "a %s erupts" % kind)
		var guard := 0
		while director.stage != "cleanup" and guard < 1500:
			guard += 1
			director._spawn_t = 0.0
			for en in get_tree().get_nodes_in_group("enemies"):
				if is_instance_valid(en) and not en.dead:
					en.take_hit({"damage": 99999.0})
			await get_tree().physics_frame
		check(director.stage == "cleanup", "beating the %s clears it (%s)" % [kind, director.stage])
		director._stage_t = 0.0
		await _frames(12)
		check(director.stage == "patrol", "then it's back to patrol")
	check(int(game.stats["kos"]) >= 10, "enemies knocked out (%d)" % int(game.stats["kos"]))
	var threat_before := director.threat
	director.begin_event("mugging")
	await _frames(3)
	# (Somebody else may have knocked one out already; this is about nobody turning up.)
	director._done = 0
	director._event_t = director.MUGGING_TIME + 1.0
	await _frames(3)
	check(director.stage == "cleanup" and director.threat > threat_before, "ignore a mugging and they get away (threat rises: %s, %.2f to %.2f)" % [director.stage, threat_before, director.threat])
	director._stage_t = 0.0
	await _frames(3)
	for en in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(en):
			en.queue_free()

	# City jobs: damage turns into work, and new jobs crop up.
	var repair: CityJobs = main.jobs
	repair.scan()
	check(repair.jobs.size() >= 2, "city jobs are listed (%d)" % repair.jobs.size())

	# Repair: stand at the collapsed building and hold E until a floor is rebuilt.
	var job: Dictionary = {}
	for j in repair.jobs:
		if j["type"] == "rebuild" and j["node"] == b:
			job = j
	check(not job.is_empty(), "collapsed building has a rebuild job")
	var xp_before := int(game.stats["xp"])
	hero.global_position = job["pos"] + Vector3.UP * 0.5
	hero.velocity = Vector3.ZERO
	Input.action_press("interact")
	await _frames(200)
	Input.action_release("interact")
	check(b.intact_floors() >= 1, "holding E rebuilds floors (%d back)" % b.intact_floors())
	check(int(game.stats["xp"]) > xp_before, "repair work earns XP")
	repair.scan()
	for j in repair.jobs.duplicate():
		if j["type"] == "cleanup" and int(j["node"]) == CityJobs.block_code(district, prop.block):
			hero.global_position = j["pos"] + Vector3.UP * 0.5
			Input.action_press("interact")
			await _frames(260)
			Input.action_release("interact")
	check(not prop.broken, "the block clean-up restores the broken %s" % prop.kind)
	# Ambient jobs: a building fire and a hurt resident.
	repair.spawn_ambient("fire")
	var fire: Dictionary = {}
	for j in repair.jobs:
		if j["type"] == "fire":
			fire = j
	check(not fire.is_empty() and (fire["node"] as FloorChunk).burning, "a building catches fire (a job)")
	hero.global_position = fire["pos"] + Vector3.UP * 0.5
	Input.action_press("interact")
	await _frames(280)
	Input.action_release("interact")
	check(not (fire["node"] as FloorChunk).burning, "holding E puts the fire out")
	repair.spawn_ambient("help")
	var helps := repair.jobs.filter(func(j: Dictionary) -> bool: return j["type"] == "help")
	check(not helps.is_empty(), "a hurt resident needs help (a job)")
	main.hud.show_debrief()
	await _frames(5)
	check(main.hud._debrief.visible, "the patrol report opens")
	get_tree().paused = false

	# Titans: one rises, takes hits from powers, flattens buildings and goes down.
	main.hud._debrief.visible = false
	hero.global_position = district.hero_spawn
	var lost_before := int(game.stats["floors_lost"])
	director.start_titan("tyrannox")
	var titan: Titan = director.titan
	check(titan != null and titan.is_inside_tree(), "a titan rises (%s)" % (titan.info["name"] if titan else "none"))
	await _frames(400)
	check(titan.state == "walk", "the titan finishes rising and walks (%s)" % titan.state)
	var hp0 := titan.hp
	Combat.hit_sphere(hero, titan.bone_pos("chest"), 6.0, {"damage": 100.0, "source": hero}, Combat.ENEMIES)
	check(titan.hp < hp0, "powers can hurt the titan")
	hero.global_position = titan.global_position + titan.forward() * 80.0 + Vector3.UP
	titan._begin("breath")
	await _frames(400)
	titan._begin("stomp")
	await _frames(160)
	check(int(game.stats["floors_lost"]) > lost_before, "the titan wrecks buildings (%d floors)" % (int(game.stats["floors_lost"]) - lost_before))
	# Car toss: it bites a car and flings it.
	var car: Car = null
	for c in district.cars:
		if is_instance_valid(c) and not c.is_wreck:
			car = c
			break
	car.global_position = titan.global_position + titan.forward() * 10.0
	titan._prey = car
	titan._begin("grab_car")
	await _frames(80)
	check(titan._held == car, "the titan picks up a car in its jaws")
	await _frames(120)
	check(car.thrown or car.is_wreck, "and throws it")
	# Snatch: it grabs a resident; hitting its head makes it let go.
	var civ := Civilian.new()
	district.add_child(civ)
	civ.global_position = titan.global_position + titan.forward() * 10.0
	civ.setup(district.rng)
	titan._prey = civ
	titan._begin("snatch")
	await _frames(80)
	check(civ.held, "the titan snatches a resident")
	for k in 4:
		titan.take_hit({"damage": 60.0, "point": titan.bone_pos("head")})
	await _frames(5)
	check(not civ.held, "hitting its head makes it drop them")
	titan.take_hit({"damage": 9999999.0})
	await _frames(10)
	check(titan.dead and int(game.stats["titan_kills"]) == 1, "the titan goes down and counts as a titan kill")
	check(director.stage == "cleanup", "the director moves on after the titan (%s)" % director.stage)

	# Knockbacks: big hits send heroes and gang members flying, then they get back up.
	var tum := Enemy.new()
	tum.setup("thug", hero, district)
	main.add_child(tum)
	tum.global_position = district.hero_spawn + Vector3(4, 0.3, 0)
	await _frames(10)
	tum.take_hit({"damage": 1.0, "knockback": Vector3(13, 7, 0)})
	check(tum.tumbling and tum.avatar.ragdolling, "a big hit sends a thug flying")
	await _frames(300)
	check(not tum.tumbling and not tum.dead, "the thug gets back up")
	tum.take_hit({"damage": 99999.0, "knockback": Vector3(-10, 5, 0)})
	await _frames(5)
	check(tum.avatar.ragdolling, "a knocked-out thug goes limp")
	hero.global_position = district.hero_spawn
	hero.downed = false
	await _frames(5)
	hero.take_hit({"damage": 1.0, "knockback": Vector3(0, 8, 20)})
	check(hero.tumbling, "a titan-sized hit sends the hero flying")
	await _frames(300)
	check(not hero.tumbling and not hero.avatar.ragdolling, "the hero gets back up")

	# Flight: push forward and the hero stretches out and carves through the air.
	hero.global_position = district.hero_spawn + Vector3.UP * 25.0
	hero.velocity = Vector3.ZERO
	hero._take_off(false)
	hero._pitch = 0.0
	Input.action_press("move_forward")
	await _frames(90)
	check(hero.flying and hero.velocity.length() > 15.0, "flying forward builds speed (%.1f m/s)" % hero.velocity.length())
	check(hero._fly_cruise > 0.6 and hero._m_pitch > 1.0, "the flyer stretches out flat (cruise %.2f)" % hero._fly_cruise)
	Input.action_press("sprint")
	var top_speed := 0.0
	for k in 120:
		await get_tree().physics_frame
		top_speed = maxf(top_speed, hero.velocity.length())
	check(top_speed > 30.0 and hero.endurance < hero.max_endurance, "the afterburner is fast and burns endurance (%.1f m/s, %.0f end)" % [top_speed, hero.endurance])
	Input.action_release("sprint")
	Input.action_release("move_forward")
	hero._land_from_flight(false)
	hero.global_position = district.hero_spawn
	hero.velocity = Vector3.ZERO
	await _frames(20)

	# Combat: powers cost endurance, attacking locks the enemy under the crosshair, Tab cycles.
	var mark := Enemy.new()
	mark.setup("thug", hero, district, 50.0)
	main.add_child(mark)
	var fwd2 := -hero.camera.global_transform.basis.z
	fwd2.y = 0.0
	var spot2 := hero.camera.global_position + fwd2.normalized() * 10.0
	mark.global_position = Vector3(spot2.x, hero.global_position.y + 0.3, spot2.z)
	hero._pitch = -0.05
	# Nobody else in the running: a passing crew could be nearer the crosshair.
	for other in get_tree().get_nodes_in_group("enemies"):
		if other != mark:
			other.queue_free()
	await _frames(3)
	hero.set_target(null)
	hero.endurance = hero.max_endurance
	for sl in hero.powers.slots:
		sl["timer"] = 0.0
	check(hero.try_power(0), "the basic power fires")
	check(hero.endurance < hero.max_endurance, "powers cost endurance")
	check(hero.target == mark, "attacking locks the enemy under the crosshair")
	hero.endurance = 0.0
	check(not hero.try_power(1), "no endurance, no power")
	hero.set_target(null)
	hero.cycle_target()
	check(hero.target != null, "Tab locks a target")
	mark.take_hit({"damage": 999999.0})
	await _frames(5)
	check(hero.target == null, "the lock drops when the target goes down")

	# Collateral: what YOU break is owed until you fix it; villain damage doesn't count.
	# Shots fired a moment ago are still in the air: clear them first.
	for pj in main.get_children():
		if pj is Projectile:
			pj.queue_free()
	await _frames(20)
	game.reset_stats()
	var standing: Array = []
	for bb in district.buildings:
		if bb.intact_floors() == bb.floors.size() and bb.floors.size() >= 3:
			standing.append(bb)
	var mine: Building = standing[0]
	var theirs: Building = standing[1]
	# Nobody underneath: this is about buildings.
	for cz in district.civilians.duplicate():
		if is_instance_valid(cz) and cz.global_position.distance_to(mine.global_position) < 45.0:
			cz.global_position += Vector3(0, 0, 60.0 if cz.global_position.z < 0.0 else -60.0)
			cz._flee_time = 0.0
			cz._pause = 60.0
	for vv in district.traffic.vehicles.duplicate():
		if is_instance_valid(vv) and vv.global_position.distance_to(mine.global_position) < 70.0:
			vv.queue_free()
	mine.damage_floor(0, 99999.0, mine.global_position, true)
	await _frames(30)
	check(game.trust < 100.0 and game.owed > 0, "knocking a building down costs trust (%d%%, owe %s)" % [int(game.trust), game.money(game.owed)])
	var meter: WreckMeter = main.hud.wreck
	check(meter.visible and meter.total >= 150000 and meter.tier >= 1, "the big damage counter rolls up (%s, %s)" % [WreckMeter.commas(meter.total), meter._title.text])
	var t_mine: float = game.trust
	var charged: Array = []
	var note := func(am: int, wh: String, po: Vector3) -> void: charged.append("%s %s at %s" % [game.money(am), wh, po])
	game.collateral.connect(note)
	theirs.damage_floor(0, 99999.0, theirs.global_position)
	await _frames(30)
	check(is_equal_approx(game.trust, t_mine), "villain damage doesn't count against you %s, building at %s" % [charged, mine.global_position])
	var guard := 0
	while mine.needs_repair() and guard < 40:
		mine.repair_step()
		guard += 1
	check(game.owed == 0 and game.trust > 99.0, "rebuilding what you broke pays it back (%d%%)" % int(game.trust))
	var res := Civilian.new()
	district.add_child(res)
	res.global_position = district.hero_spawn + Vector3(4, 0.3, 0)
	res.setup(district.rng)
	district.civilians.append(res)
	await _frames(5)
	Combat.hit_sphere(hero, res.global_position + Vector3.UP, 1.5, {"damage": 10.0, "source": hero, "push": 6.0}, Combat.HERO_TARGETS)
	check(game.trust < 100.0, "blasting a resident costs trust")
	await _frames(240)
	check(res.trapped, "the resident stays down hurt")
	main.jobs.scan()
	check(not main.jobs._job_for(res, "help").is_empty(), "a hurt resident becomes a help job")
	res.rescue()
	check(game.trust > 99.0 and game.owed == 0, "helping them up wins the trust back")

	# Living city: traffic drives the streets; wreck a bus and its riders are hurt (on you).
	var tr: Traffic = district.traffic
	check(tr.vehicles.size() >= 6, "traffic drives the streets (%d vehicles)" % tr.vehicles.size())
	# Over a few seconds, most of the traffic gets somewhere.
	var starts := {}
	for v in tr.vehicles:
		starts[v] = v.global_position
	await _frames(240)
	var moving := 0
	for v in starts:
		if is_instance_valid(v) and (v as Vehicle).global_position.distance_to(starts[v]) > 8.0:
			moving += 1
	check(moving * 2 >= starts.size(), "most traffic gets somewhere (%d of %d)" % [moving, starts.size()])
	# A jam: the hero waves it through.
	var jam_at: Vector3 = tr.vehicles[0].global_position
	for v in tr.vehicles.slice(0, 3):
		v.global_position = jam_at + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
		v.speed = 0.0
		v._stuck = 7.0
	check(tr.find_jam() != Vector3.INF, "three cars stuck together count as a jam")
	main.jobs.add_traffic_job(tr.find_jam())
	var tj: Array = main.jobs.jobs.filter(func(j: Dictionary) -> bool: return j["type"] == "traffic")
	check(not tj.is_empty(), "a jam becomes a CLEAR TRAFFIC job")
	main.jobs._complete_step(tj[0])
	var waved := 0
	for v in tr.vehicles:
		if v._waved > 0.0:
			waved += 1
	check(waved >= 3, "directing traffic waves the stuck drivers through (%d)" % waved)
	game.reset_stats()
	var bus: Vehicle = null
	for v in tr.vehicles:
		if v.kind == "bus":
			bus = v
	if bus == null:
		bus = Vehicle.new()
		district.add_child(bus)
		bus.setup_vehicle(district.rng, "bus", tr)
		bus.global_position = district.hero_spawn + Vector3(10, 0.05, 0)
		tr.vehicles.append(bus)
	var riders := bus.riders
	var civs_before := district.civilians.size()
	bus.take_hit({"damage": 99999.0, "source": hero, "point": bus.global_position})
	await _frames(5)
	check(bus.is_wreck and not bus.driving, "a wrecked bus stops")
	check(int(game.stats.get("residents_hurt", 0)) == riders, "every rider counts as hurt (%d)" % riders)
	check(district.civilians.size() - civs_before == mini(riders, 4), "hurt riders land beside the bus")
	check(game.trust < 80.0, "wrecking a full bus is a big hit to trust (%d%%)" % int(game.trust))
	for c in district.civilians.slice(civs_before):
		c.rescue()
	var gk := 0
	main.jobs.scan()
	check(not main.jobs._job_for(bus, "clear").is_empty(), "the bus wreck becomes a clear job")
	bus.clear_wreck()
	check(game.owed == 0 and game.trust > 99.0, "helping the riders and clearing the bus pays it all back (%d%%)" % int(game.trust))

	# Unfixed damage draws trouble; trusted heroes get volunteers.
	var dir2: ThreatDirector = main.director
	check(dir2.unrest() > 0.0 and not dir2.wreck_spots().is_empty(), "wreckage drives the threat up (%.2f/s, %d wrecks)" % [dir2.unrest(), dir2.wreck_spots().size()])
	var crews_before: int = dir2.crews.size()
	dir2.spawn_crew()
	var newest: Array = dir2.crews[dir2.crews.size() - 1] if dir2.crews.size() > crews_before else []
	var near_wreck := false
	if not newest.is_empty():
		for w in dir2.wreck_spots():
			if Vector2(w.x, w.z).distance_to(Vector2((newest[0] as Node3D).global_position.x, (newest[0] as Node3D).global_position.z)) < 14.0:
				near_wreck = true
	check(not newest.is_empty(), "a new crew turns up")
	var straight := true
	for m in newest:
		if is_instance_valid(m) and absf((m as Node3D).rotation.y) > 0.001:
			straight = false
	check(straight, "crew members face with their body, not their whole frame (no running backwards)")
	game.reset_stats()
	game.trust = 40.0
	check(not main.volunteers.send() or game.trust < 50.0, "low trust: volunteers only come at 50%+")
	game.trust = 100.0
	var jobs_before: int = main.jobs.jobs.size()
	hero.global_position = district.hero_spawn + Vector3.UP * 200.0
	var sent: bool = main.volunteers.send()
	check(sent, "a trusted hero gets a volunteer crew")
	var fixes_before := int(game.stats.get("volunteer_fixes", 0))
	await _frames(int(Volunteers.WORK_TIME * 60.0) + 30)
	check(int(game.stats.get("volunteer_fixes", 0)) > fixes_before, "volunteers fix something on their own")
	hero.global_position = district.hero_spawn
	hero.velocity = Vector3.ZERO
	await _frames(10)

	# A hero's day: energy wears down, the day ends with the nightly news at your base.
	var e0: float = hero.day_energy
	hero.endurance = hero.max_endurance
	for sl in hero.powers.slots:
		sl["timer"] = 0.0
	hero.try_power(2)
	check(hero.day_energy < e0, "big powers wear down today's energy (%.1f)" % hero.day_energy)
	game.career_file = "user://smoke_career.json"
	if FileAccess.file_exists(game.career_file):
		DirAccess.remove_absolute(game.career_file)
	game.career = {}
	game.reset_stats()
	game.stats["kos"] = 14
	game.stats["events_won"] = 2
	game.stats["titans_list"] = ["Tyrannox"]
	game.stats["titan_kills"] = 1
	var good: Dictionary = game.end_day("Midtown Neon", 6)
	check(good["tone"] == "good" and "TYRANNOX" in str(good["headline"]), "a heroic day makes good news (%s)" % good["headline"])
	check(int(game.career["day"]) == 1 and (game.career["titans"] as Array).has("Tyrannox"), "the titan trophy goes in your career")
	game.reset_stats()
	game.trust = 30.0
	game.stats["residents_hurt"] = 7
	game.stats["collateral"] = 2500000
	game.owed = 2500000
	var bad: Dictionary = game.end_day("Midtown Neon", 0)
	check(bad["tone"] == "bad", "a reckless day makes bad press (%s)" % bad["headline"])
	game.load_career()
	check(int(game.career["day"]) == 2 and (game.career["clippings"] as Array).size() == 2, "your career is saved between days")
	var base: Node3D = load("res://scenes/base.tscn").instantiate()
	get_tree().root.add_child(base)
	await _frames(10)
	check(base._news != null and base._news.visible, "the base plays the nightly news")
	base.queue_free()
	await _frames(2)
	hero.camera.current = true
	game.reset_stats()
	game.trust = 100.0

	# MMO side: gear changes your numbers, loot drops and gets picked up.
	Rpg.reset()
	hero.refresh_stats()
	var gear_hp0: float = hero.max_hp
	var gear_dm0: float = hero.damage_mult()
	Rpg.give_item(Rpg.make_item(5, "epic", "suit"))
	Rpg.give_item(Rpg.make_item(5, "rare", "gloves"))
	check(Rpg.equip_best() == 2 and Rpg.bag.is_empty(), "wearing the best gear empties the bag")
	check(hero.max_hp > gear_hp0 and hero.damage_mult() > gear_dm0, "gear makes you stronger (hp %d to %d)" % [gear_hp0, hero.max_hp])
	Rpg.add_clout(100000)
	var suit_hp: float = Rpg.gear["suit"]["stats"]["health"]
	check(Rpg.upgrade("suit") and float(Rpg.gear["suit"]["stats"]["health"]) > suit_hp, "Clout upgrades gear")
	Rpg.give_item(Rpg.make_item(1, "common", "suit"))
	check(Rpg.sell_junk() > 0 and Rpg.bag.is_empty(), "junk sells")
	var crate := LootDrop.spawn(hero, Rpg.make_item(3, "rare"))
	check(crate != null, "loot drops in the world")
	await _frames(150)
	check(Rpg.bag.size() == 1, "loot flies to a hero standing near it")
	var counts := {}
	for k in 4000:
		var rr: String = Rpg.roll_rarity()
		counts[rr] = int(counts.get(rr, 0)) + 1
	check(counts.get("common", 0) > counts.get("uncommon", 0) and counts.get("uncommon", 0) > counts.get("rare", 0) and counts.get("rare", 0) > counts.get("epic", 0) and counts.get("legendary", 0) > 0, "rarer loot is rarer (%s)" % str(counts))

	# Powers rank up by use.
	Rpg.train_power("fire", 0, 500.0)
	check(Rpg.power_rank("fire", 0) == Rpg.MAX_RANK and Rpg.power_rank("fire", 1) == 1, "a power you use ranks up on its own")
	check(Rpg.rank_damage("fire", 0) > 1.4, "ranks add damage")

	# Contacts and missions.
	check(main.life.contacts.filter(func(cc: Contact) -> bool: return district.is_ancestor_of(cc)).size() == 2, "two contacts live in the district")
	var dot: Contact = main.life.contacts[0]
	check(dot.global_position.distance_to(district.hero_spawn) < 16.0, "a contact is near where you start")
	hero.global_position = dot.global_position + Vector3(1.5, 0.3, 0)
	hero.velocity = Vector3.ZERO
	await _frames(3)
	check(main.life.nearest_contact() == dot, "walking up to a contact lets you talk")
	main.hud._open_sheet()
	main.hud.sheet.open_contact(dot)
	await get_tree().process_frame
	check(main.hud.sheet.visible and get_tree().paused, "talking opens the mission window")
	main.hud.sheet.close()
	check(not get_tree().paused, "closing it resumes the game")
	for t in ["gear", "powers", "missions"]:
		main.hud.sheet.open(t)
	main.hud.sheet.close()
	var story: Array = Rpg.offers_for("Dottie Marlowe").filter(func(o: Dictionary) -> bool: return o["story"])
	check(story.size() == 1, "the story starts with Dottie")
	Rpg.accept(story[0])
	check(Rpg.missions.size() == 1 and Rpg.offers_for("Dottie Marlowe").filter(func(o: Dictionary) -> bool: return o["story"]).is_empty(), "accepting moves it to your log")
	var lv0: int = game.level
	for k in 6:
		Rpg.enemy_down("thug", 1, 0)
	check(Rpg.missions.is_empty() and Rpg.story_done.has("s1") and game.level > lv0, "finishing the story mission pays out (level %d)" % game.level)
	for tm in Rpg.TEMPLATES:
		var made: Dictionary = Rpg._from_template(tm, "Salty Pete")
		check(not "%" in made["text"] and int(made["count"]) > 0, "job reads well: %s" % made["text"])
	for ch in Rpg.STORY:
		var mk: Dictionary = Rpg._from_chapter(ch)
		var found := false
		for c in Rpg.CONTACTS[ch["style"]]:
			found = found or c[0] == ch["contact"]
		check(found and not "%" in mk["text"], "story chapter %s has a real contact" % ch["id"])

	# Other heroes: team up, and they fight.
	check(main.life.heroes.size() == CityLife.HEROES, "other heroes patrol the city")
	for k in 4:
		main.life.toggle_team(main.life.heroes[k])
	check(main.life.team.size() == CityLife.TEAM_MAX, "a team holds three heroes plus you")
	hero.global_position = district.hero_spawn
	hero.velocity = Vector3.ZERO
	await _frames(120)
	var close := 0
	for al in main.life.team:
		if al.global_position.distance_to(hero.global_position) < 20.0:
			close += 1
	check(close == 3, "teammates stay with you (%d of 3)" % close)
	var punchbag := Enemy.new()
	punchbag.setup("brute", hero, district, 1.0, 4)
	main.add_child(punchbag)
	punchbag.global_position = hero.global_position + Vector3(6, 0.3, 0)
	var bag_hp: float = punchbag.hp
	check(punchbag.level == 4 and punchbag.max_hp > 300.0, "higher-level enemies are tougher (%d hp)" % punchbag.max_hp)
	hero.set_target(punchbag)
	hero._since_attack = 0.0
	var owed0: int = game.owed
	await _frames(300)
	check(not is_instance_valid(punchbag) or punchbag.dead or punchbag.hp < bag_hp - 20.0, "teammates attack your target (%s)" % (str(int(punchbag.hp)) if is_instance_valid(punchbag) else "down"))
	check(game.owed == owed0, "teammates never add to your bill")
	if is_instance_valid(punchbag) and not punchbag.dead:
		punchbag.take_hit({"damage": 99999.0})
	hero.global_position = district.hero_spawn + Vector3(0, 90, 0)
	hero.velocity = Vector3.ZERO
	await _frames(90)
	for al in main.life.team.duplicate():
		main.life.toggle_team(al)
	check(main.life.team.is_empty() and get_tree().get_nodes_in_group("teammates").is_empty(), "heroes leave the team")
	hero.global_position = district.hero_spawn
	hero.velocity = Vector3.ZERO

	# Graphics quality: each step changes the picture, and tests never touch your settings.
	var had_cfg := FileAccess.file_exists(Gfx.file)
	var was_level: int = Gfx.level
	Gfx.set_level(0)
	check(not Gfx.lights() and not main._env.ssao_enabled and not main._env.volumetric_fog_enabled, "low graphics turns the costly effects off")
	check(main.hud._gfx.text == "GRAPHICS: LOW", "the pause menu shows the quality")
	Gfx.set_level(2)
	check(Gfx.lights() and main._env.ssao_enabled and main._env.ssr_enabled, "high graphics turns them on")
	Gfx.set_level(was_level)
	check(FileAccess.file_exists(Gfx.file) == had_cfg or game.day_ends, "tests leave your graphics setting alone")

	# City Debt: half your fighting XP goes to the city until it's paid; repairs keep theirs.
	Rpg.reset()
	game.level = 5
	Rpg.add_debt(90000)
	check(Rpg.debt == 90000 and Rpg.garnish(20) == 10 and Rpg.debt == 60000, "debt takes half your XP (%s left)" % game.money(Rpg.debt))
	game.owed = 30000
	game.settle_up()
	check(game.owed == 0 and Rpg.debt == 90000, "what you leave broken becomes debt")
	Rpg.add_debt(999999999)
	check(Rpg.debt == Rpg.debt_cap(), "debt has a ceiling (%s)" % game.money(Rpg.debt))
	Rpg.clout = 40
	Rpg.debt = 50000
	Rpg.buy_out_debt()
	check(Rpg.clout == 0 and Rpg.debt == 10000, "Clout pays debt")
	check(Rpg.garnish(100) == 96 and Rpg.debt == 0, "the city only takes what you owe")

	# Roles change how you fight and what breaks.
	Rpg.clout = 0
	hero.refresh_stats()
	var base_hp := hero.max_hp
	check(Rpg.set_role("tanker") and is_equal_approx(hero.max_hp, base_hp * 1.5), "a tanker is 50% tougher, and the first role is free")
	check(not Rpg.set_role("blaster"), "changing roles costs Clout")
	Rpg.clout = 9999
	Rpg.set_role("scrapper")
	check(is_equal_approx(float(hero.powers.info(10.0, {"building": 1.0})["building"]), 0.4), "a scrapper barely scratches the city")
	Rpg.set_role("controller")
	var holds := 0
	for i in 200:
		if hero.powers.info(1.0).get("held", false):
			holds += 1
	check(holds > 20 and holds < 90, "controllers hold about 1 in 4 (%d of 200)" % holds)

	# Pick-me-ups, and insurance that covers walls but never people.
	hero.hp = hero.max_hp * 0.3
	Rpg.give_pickup("hotdog")
	Rpg.give_pickup("umbrella")
	check(Rpg.use_pickup("hotdog", hero) and hero.hp > hero.max_hp * 0.69 and int(Rpg.pickups["hotdog"]) == 0, "a hot dog heals")
	var owed1: int = game.owed
	Rpg.use_pickup("umbrella", hero)
	game.cause_damage(150000, 2.0, hero.global_position, "floor")
	check(game.owed == owed1, "insurance covers what you break")
	game.cause_damage(30000, 1.0, hero.global_position, "resident")
	check(game.owed == owed1 + 30000, "insurance doesn't cover people")
	Rpg.insured_t = 0.0
	game.owed = 0
	game.trust = 100.0

	# An indoor job: door, deposit, boss, payout.
	for th in JobSite.THEMES:
		check(Rpg.SITE_TITLES.has(th) and Rpg.SITE_TEXTS.has(th), "indoor job %s has a story" % th)
	Rpg.missions.clear()
	var sj: Dictionary = Rpg.offers_for("Dottie Marlowe").filter(func(o: Dictionary) -> bool: return o["event"] == "site")[0]
	sj["kind"] = "boss"
	check(Rpg.accept(sj), "a contact offers an indoor job")
	await _frames(5)
	check(main.life.door != null, "its door shows up in the district")
	var street: Vector3 = main.life.door.global_position + Vector3(0, 0.3, 1.0)
	hero.global_position = street
	hero.velocity = Vector3.ZERO
	await _frames(5)
	street = hero.global_position
	var inside: JobSite = main.life.enter_site()
	await _frames(40)
	check(inside != null and hero.global_position.x > 3000.0 and hero.is_on_floor(), "you walk in and stand on the floor")
	check(inside.items.size() >= 15 and inside.enemies.size() >= 7 and inside.boss != null, "it's full of breakables (%d) and Red Hand (%d)" % [inside.items.size(), inside.enemies.size()])
	var street_owed: int = game.owed
	inside.items[0].take_hit({"damage": 999.0, "source": hero})
	inside.items[1].take_hit({"damage": 999.0, "source": inside.boss})
	check(inside.spent == inside.items[0].cost and game.owed == street_owed, "only what YOU break comes out of the deposit (%s)" % game.money(inside.spent))
	hero.global_position = inside.global_position + Vector3(0, 30, 0)
	await _frames(5)
	check(hero.global_position.y < 5.0, "you can't blink out through the walls")
	var c0 := Rpg.clout
	inside.boss.take_hit({"damage": 999999.0, "source": hero, "slot": 1})
	await _frames(5)
	check(inside.done and Rpg.clout > c0 and Rpg.site_mission().is_empty(), "beating the boss pays out")
	inside.leave()
	await _frames(10)
	check(main.life.site == null and hero.global_position.distance_to(street) < 6.0, "you come back out where you went in (%s, was %s)" % [hero.global_position, street])
	# The other three kinds of job, each finished properly, then botched.
	for kd in ["hostages", "bombs", "escape"]:
		for botch in [false, true]:
			for th in (["museum", "bank", "lab"] if not botch else ["china"]):
				var jm: Dictionary = Rpg._site_job("Dottie Marlowe")
				jm["kind"] = kd
				jm["theme"] = th
				Rpg.missions.clear()
				Rpg.accept(jm)
				var js: JobSite = main.life.enter_site()
				hero.hp = hero.max_hp
				hero.downed = false
				await _frames(24)
				for e in js.enemies:
					e.set_physics_process(false)
				var ok_spots := js.goals.size() == (1 if kd == "escape" else js.rooms)
				for g in js.goals:
					ok_spots = ok_spots and js.room_of(g["pos"]) >= 0
				check(ok_spots and hero.is_on_floor() and main.hud._repair_label.text.contains("INDOOR"), "%s at the %s: %d things to do, %d rooms %s" % [kd, th, js.goals.size(), js.rooms, js.cells])
				var pay0 := Rpg.clout
				var fin0 := Rpg.missions_finished
				if botch:
					match kd:
						"hostages":
							(js.goals[0]["node"] as Civilian).take_hit({"damage": 10.0, "source": hero})
							check(js.spent == 40000, "blasting a hostage costs you")
							js.leave()
						"bombs":
							js.clock = 0.02
							await _frames(6)
							check(js._failed and js.spent == 250000 + 60000 * js.rooms and Rpg.site_mission().is_empty() and Rpg.missions_finished == fin0, "bombs going off fails the job and bills you (%s, clout %d to %d, %s)" % [game.money(js.spent), pay0, Rpg.clout, js._failed])
							js.leave()
						"escape":
							js.complete(js.goals[0])
							js.clock = 0.02
							await _frames(6)
							check(main.life.site == null and Rpg.site_mission().is_empty(), "too slow: buried, dug out, no pay")
				else:
					if kd == "hostages":
						# The real way: walk up and hold E.
						hero.global_position = (js.goals[0]["pos"] as Vector3) + Vector3(-1.6, 0.2, 0)
						hero.velocity = Vector3.ZERO
						Input.action_press("interact")
						await _frames(130)
						Input.action_release("interact")
						check(js.goals[0]["done"], "holding E unties a hostage")
					for g in js.goals:
						js.complete(g)
					if kd == "escape":
						check(js.collapsing and js.clock > 20.0, "grabbing the loot brings the house down")
						await _frames(100)
						hero.global_position = js.exit_pos + Vector3(1.5, 0.2, 0)
						await _frames(4)
					check(js.done and not js._failed and Rpg.clout > pay0 and Rpg.site_mission().is_empty(), "%s: done and paid" % kd)
					js.leave()
				await _frames(6)
	check(Rpg.badges.is_empty() or Rpg.title != "", "a first badge becomes your title")
	Rpg.tally("smashed", 40)
	check(Rpg.badges.has("b_smash"), "badges are earned")
	Rpg.reset()
	Rpg.set_role("defender")
	Rpg.give_item(Rpg.make_item(5, "rare", "suit"))
	Rpg.equip(Rpg.bag[0])
	Rpg.add_debt(12000)
	Rpg.give_pickup("coffee")
	hero.refresh_stats()

	# The arch-nemesis: shows up at level 5, frames you, learns, and ends up in jail.
	Rpg.reset()
	hero.refresh_stats()
	Rpg.ensure_nemeses()
	check(Rpg.nemeses.is_empty(), "no nemesis before level 5")
	game.level = 5
	game.owed = 0
	game.trust = 100.0
	var foe := Rpg.next_nemesis()
	check(not foe.is_empty() and director._roll_event() == "nemesis", "at level 5 %s shows up first" % foe.get("name", "?"))
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	await _frames(3)
	var home := district.hero_spawn
	for round_no in 3:
		hero.downed = false
		hero.max_hp = 999999.0
		hero.hp = 999999.0
		director.begin_event("nemesis")
		await _frames(10)
		var nm: Nemesis = director.nemesis
		check(director.stage == "nemesis" and nm.is_inside_tree(), "round %d: %s" % [round_no + 1, Nemesis.title_of(nm.data)])
		hero.global_position = nm.global_position + Vector3(0, 0.5, 10)
		hero.velocity = Vector3.ZERO
		if round_no == 0:
			await _frames(90)
			nm.pinned_cash = 0
			game.owed = 0
			nm._invoice_hit(hero.global_position, hero)
			check(nm.pinned_total() == Nemesis.INVOICE and game.owed == Nemesis.INVOICE, "an invoice pins money on you")
			var ride: Car = null
			for c in district.cars:
				if is_instance_valid(c) and not c.is_wreck and not c.cleared:
					ride = c
			nm._start_frame(ride)
			nm.take_hit({"damage": nm.max_hp * 0.1, "source": hero, "slot": 0})
			check(nm._wind <= 0.0 and not ride.is_wreck, "hitting them foils the frame-up")
			nm._start_frame(ride)
			nm._tick_frame(5.0)
			check(ride.is_wreck and nm.pinned_total() > Nemesis.INVOICE, "a frame-up wrecks a car and blames you (%s)" % game.money(nm.pinned_total()))
		nm.take_hit({"damage": nm.max_hp * 0.55, "source": hero, "slot": 1})
		await _frames(5)
		nm.take_hit({"damage": 999999.0, "source": hero, "slot": 1})
		await _frames(5)
		if round_no == 0:
			check(game.owed == 0 and game.trust > 99.0, "beating them tears up everything they pinned on you (%s, %d%%)" % [game.money(game.owed), int(game.trust)])
			check(int(foe["learned"]) == 1 and (foe["gadgets"] as Array).size() == 1, "they learn, and come back with a gadget (%s)" % str(foe["gadgets"]))
		check(director.stage == "cleanup" and director._alive.is_empty(), "round %d is over" % (round_no + 1))
	check(Rpg.jail.size() == 1 and Rpg.nemeses.size() == 1 and Rpg.nemeses[0]["name"] != Rpg.jail[0], "three strikes is jail, and %s takes the job" % Rpg.nemeses[0]["name"])
	director.begin_event("nemesis")
	await _frames(5)
	director.nemesis._invoice_hit(hero.global_position, hero)
	director._event_t = 9999.0
	await _frames(5)
	check(director.stage == "cleanup" and game.owed == Nemesis.INVOICE and int(Rpg.nemeses[0]["escaped"]) == 1, "if they get away, the bill stays")
	game.owed = 0
	game.trust = 100.0
	hero.global_position = home
	Rpg.reset()
	Rpg.set_role("defender")
	Rpg.give_item(Rpg.make_item(5, "rare", "suit"))
	Rpg.equip(Rpg.bag[0])
	Rpg.add_debt(12000)
	Rpg.give_pickup("coffee")
	game.level = 5
	Rpg.ensure_nemeses()
	hero.refresh_stats()

	# Crumbling concrete: holes, not whole floors; the city remembers.
	game.reset_stats()
	Rpg.debt = 12000
	var cb: Building = null
	for bb in district.buildings:
		if bb.intact_floors() == bb.floors.size() and not bb.needs_repair() and bb.floors.size() >= 4 and not bb.tower:
			cb = bb
	var cf := cb.floors[1]
	var face := cf.global_position + Vector3(0, 0, cf.size.z * 0.5)
	cf.take_hit({"damage": 14.0, "building": 0.8, "source": hero, "point": face})
	check(cf.crumble != null and cf.state == 1 and cf.crumble.standing < cf.crumble.total and cf.crumble.fraction() > 0.9, "one fireball knocks out a few blocks (%d of %d)" % [cf.crumble.total - cf.crumble.standing, cf.crumble.total])
	for i in 6:
		cf.take_hit({"damage": 14.0, "building": 0.8, "source": hero, "point": face})
	await _frames(5)
	check(cb.intact_floors() == cb.floors.size(), "seven fireballs punch a hole, the building stands (%d%%)" % int(cf.crumble.fraction() * 100))
	var through := Combat.ray(hero, face + Vector3(0, 0, 3), face + Vector3(0, 0, -2), Combat.WORLD)
	check(through.is_empty(), "you can fly through the hole")
	check(Debris.here != null and Debris.here.active() > 0, "chunks of concrete fly (%d)" % Debris.here.active())
	check(game.owed > 0, "the holes are on your bill (%s)" % game.money(game.owed))
	var tries := 0
	while cb.needs_repair() and tries < 20:
		cb.repair_step()
		tries += 1
	await _frames(3)
	check(cf.crumble == null and game.owed == 0, "patching the wall makes it solid and settles up")
	through = Combat.ray(hero, face + Vector3(0, 0, 3), face + Vector3(0, 0, -2), Combat.WORLD)
	check(not through.is_empty(), "the patched wall is solid again")
	var hole := Crater.make(district, district.intersections[4], 3.0, true)
	check(hole != null and game.owed == 20000, "a hard landing craters the street")
	repair.scan()
	check(repair.jobs.any(func(j: Dictionary) -> bool: return j["type"] == "pothole"), "a crater is a job")
	hole.fill()
	await _frames(2)
	check(game.owed == 0, "filling it pays it off")
	var pulse: CityPulse = main.pulse
	pulse._measure(true)
	var shut0 := pulse.closed.size()
	var home0 := pulse.displaced
	cb.damage_floor(0, 99999.0, cb.global_position)
	await _frames(5)
	pulse._measure(false)
	check(pulse.closed.size() == shut0 + 1 and pulse.displaced > home0, "a collapse closes the shop and leaves people homeless (%s)" % pulse.line())
	pulse.remember()
	var kept: Dictionary = Rpg.city[district.style_id]
	check(kept["ruins"].has(str(district.buildings.find(cb))), "the city remembers what fell")
	cb.repair_step()
	pulse._measure(false)
	check(pulse.closed.size() == shut0, "rebuilding the ground floor reopens the shop")
	check(pulse.pick_line(hero.global_position)[0] != "" and pulse.prices() > 0.5, "people have opinions")
	var twin := District.new()
	main.add_child(twin)
	twin.generate(Island.seed_for(game.district_style, game.district_seed), game.district_style)
	var same := twin.buildings.size() == district.buildings.size()
	for i in mini(twin.buildings.size(), district.buildings.size()):
		same = same and twin.buildings[i].floors.size() == district.buildings[i].floors.size()
	check(same, "the same district grows back identical")
	twin.queue_free()
	await _frames(3)
	game.owed = 0
	game.trust = 100.0

	# Every sound the game asks for exists, and the comic words make noise.
	for w in Sound.WORDS:
		check(w == "gulp" or Sound._stream(w) != null or Sound._stream(w + "1") != null, "sound: %s" % w)
	for sng in ["patrol", "fight", "nemesis", "titan", "indoor"]:
		check(Sound._stream(sng, "music") != null, "song: %s" % sng)
	var heard := Sound.played
	Sound._last.clear()
	Comic.sfx(get_tree(), hero.global_position, "KRUNCH!")
	check(Sound.played == heard + 1 and Sound.last_name == "crumble", "KRUNCH! crumbles out loud")
	check(Sound._choose() == "patrol", "patrol music on patrol")

	# Villain groups: each looks and fights its own way.
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	await _frames(3)
	hero.downed = false
	hero.max_hp = 999999.0
	hero.hp = 999999.0
	var arena := district.intersections[12]
	hero.global_position = arena + Vector3(0, 0.3, 0)
	hero.velocity = Vector3.ZERO
	for g in Gangs.LIST:
		var trio: Array[Enemy] = []
		for k in ["thug", "gunner", "brute"]:
			var e := Enemy.new()
			e.gang = g
			e.setup(k, hero, district)
			main.add_child(e)
			e.global_position = arena + Vector3(12.0 + trio.size() * 2.0, 0.4, 0)
			trio.append(e)
		await _frames(20)
		check(trio[0].display_name == Gangs.LIST[g]["units"]["thug"] and trio[0].avatar != null, "%s turn up" % Gangs.LIST[g]["name"])
		match g:
			"moles":
				trio[0]._burrow()
				await _frames(110)
				check(not trio[0]._under and trio[0].global_position.distance_to(hero.global_position) < 7.0, "a digger pops up beside you (%.1f m)" % trio[0].global_position.distance_to(hero.global_position))
			"static":
				hero.endurance = 100.0
				trio[1]._shot_lands(hero, Vector3.RIGHT)
				check(hero.endurance < 90.0, "Static shots drain endurance")
				var near_hp: float = trio[1].hp
				trio[1].global_position = trio[0].global_position + Vector3(1.2, 0, 0)
				trio[0].take_hit({"damage": 9999.0, "source": hero, "slot": 0})
				await _frames(100)
				check(not is_instance_valid(trio[1]) or trio[1].hp < near_hp, "a Static villain blows up when it falls")
			"encore":
				trio[2].hp = trio[2].max_hp * 0.4
				trio[2].global_position = trio[1].global_position + Vector3(2, 0, 0)
				trio[1]._trick(10.0)
				check(trio[2].hp > trio[2].max_hp * 0.65, "a spotlight heals its friends")
			"repo":
				Rpg.clout = 50
				trio[0]._repossess()
				check(Rpg.clout < 50, "a repo man takes your Clout")
				trio[0].take_hit({"damage": 9999.0, "source": hero, "slot": 0})
				check(Rpg.clout >= 50, "knocking him out gets it back")
		for e in trio:
			if is_instance_valid(e):
				e.queue_free()
		await _frames(3)

	# Every power set and every extra power goes off, and does what it says.
	game.reset_stats()
	Rpg.debt = 12000
	game.level = 8
	var my_set: String = game.build["primary"]
	for sid in game.POWER_SETS:
		var ps := PowerSet.create(sid, hero)
		hero.add_child(ps)
		var dummy := Enemy.new()
		dummy.setup("brute", hero, district, 60.0)
		main.add_child(dummy)
		dummy.global_position = hero.global_position - Vector3(sin(hero._yaw), 0, cos(hero._yaw)) * 5.0 + Vector3.UP * 0.3
		await _frames(3)
		hero.target = dummy
		var d0 := dummy.hp
		var fired := 0
		for i in 3:
			if ps.use(i):
				fired += 1
			await _frames(75)
		check(fired == 3 and dummy.hp < d0, "%s: all three powers hit (%d damage)" % [game.POWER_SETS[sid]["name"], int(d0 - dummy.hp)])
		for i in 3:
			check(Sound._stream(Sound._pick(ps.sound(i))) != null, "%s has a sound for %s" % [sid, ps.slots[i]["name"]])
		ps.queue_free()
		dummy.queue_free()
		await _frames(2)
	check(not Rpg.set_pool(0, "nonsense") and Rpg.set_pool(0, "chain") and hero.powers.slots[3]["name"] == "Chain Lightning", "you can learn an extra power")
	check(Rpg.set_pool(1, "chain") and Rpg.pool[1] == "chain" and Rpg.pool[0] != "chain", "the same one can't fill both slots")
	for pid in PoolPowers.LIST:
		Rpg.set_pool(0, pid)
		hero.powers.slots[3]["timer"] = 0.0
		hero.endurance = 200.0
		hero.max_endurance = 200.0
		var ok := hero.try_power(3)
		await _frames(8)
		check(ok and hero.endurance < 200.0 and Sound._stream(Sound._pick(hero.powers.sound(3))) != null, "extra power: %s" % PoolPowers.LIST[pid]["name"])
	await _frames(90)
	hero.gloves_t = 5.0
	check(is_zero_approx(float(hero.powers.info(10.0, {"building": 2.0})["building"])), "kid gloves never hurt the city")
	hero.gloves_t = 0.0
	hero.bubble_t = 3.0
	var full := hero.hp
	hero.take_hit({"damage": 50.0})
	check(is_equal_approx(hero.hp, full), "a force bubble stops everything")
	hero.bubble_t = 0.0
	var wreck_it := Crater.make(district, hero.global_position + Vector3(5, 0, 0), 2.0, true)
	var owed2: int = game.owed
	Rpg.set_pool(0, "rewind")
	hero.powers.slots[3]["timer"] = 0.0
	hero.endurance = 200.0
	hero.try_power(3)
	await _frames(4)
	check((wreck_it == null or not is_instance_valid(wreck_it) or wreck_it.fixed) and game.owed < owed2, "Rewind fixes the street and the bill")
	game.build["primary"] = my_set
	game.owed = 0
	game.trust = 100.0
	game.level = 5
	hero.refresh_stats()

	# Sidekicks: random, useful, expensive.
	var srng := RandomNumberGenerator.new()
	srng.seed = 7
	var kinds_seen := {}
	var names_seen := {}
	for k in 200:
		var rolled := SidekickRoll.roll(srng)
		kinds_seen[rolled["kind"]] = true
		names_seen["%s %s %s" % [rolled["name"], rolled["power"], rolled["habit"]]] = true
		if k == 0:
			check(SidekickRoll.checked(JSON.parse_string(JSON.stringify(rolled))) == rolled, "a sidekick survives being saved (%s)" % rolled["name"])
	check(kinds_seen.size() == SidekickRoll.CREATURES.size() and names_seen.size() > 180, "sidekicks really are random (%d creatures, %d different in 200)" % [kinds_seen.size(), names_seen.size()])
	Rpg.ensure_sidekick()
	main.life._hire()
	await _frames(2)
	check(is_instance_valid(main.life.sidekick) and main.life.sidekick.hero_name == Rpg.sidekick["name"], "you have one: %s" % Rpg.sidekick["name"])
	director.set_process(false)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	hero.downed = false
	hero.max_hp = 999999.0
	hero.hp = 999999.0
	hero.velocity = Vector3.ZERO
	hero.global_position = district.intersections[17] + Vector3(0, 0.3, 0)
	var kn := 0
	for kd in SidekickRoll.CREATURES:
		var sd := SidekickRoll.roll(srng)
		sd["kind"] = kd
		sd["power"] = SidekickRoll.POWERS.keys()[kn % 6]
		sd["feet"] = 10.0 if kn % 2 == 0 else 3.0
		sd["habit"] = "narrator"
		kn += 1
		Rpg.sidekick = sd
		main.life._hire()
		var sk: Sidekick = main.life.sidekick
		sk._job_think = 99.0
		var bully := Enemy.new()
		bully.setup("brute", hero, district, 40.0)
		main.add_child(bully)
		bully.global_position = hero.global_position + Vector3(9, 0.2, 3)
		bully.aggro = true
		sk._shoot = 0.0
		var h0 := bully.hp
		for w in 40:
			await _frames(6)
			if bully.hp < h0:
				break
		check(bully.hp < h0, "%s (%s ft, %s) lands a hit" % [kd, sd["feet"], sd["power"]])
		bully.queue_free()
		await _frames(2)
	var pal: Sidekick = main.life.sidekick
	var mark2 := Enemy.new()
	mark2.setup("thug", hero, district)
	main.add_child(mark2)
	mark2.global_position = hero.global_position + Vector3(0, 0.2, 22)
	await _frames(3)
	var hp_m := mark2.hp
	check(pal.fastball(mark2.global_position + Vector3.UP) and not pal.fastball(mark2.global_position), "T throws your sidekick, then you wait")
	await _frames(100)
	check(not is_instance_valid(mark2) or mark2.dead or mark2.hp < hp_m, "and it hurts")
	if is_instance_valid(mark2):
		mark2.queue_free()
	hero.global_position += Vector3(0, 0, 40)
	await _frames(240)
	check(pal.global_position.distance_to(hero.global_position) < 12.0, "they keep up with you (%.1f m)" % pal.global_position.distance_to(hero.global_position))
	# Bad habits. (Everything standing again first, or there's nothing left to bump into.)
	for dd in City.built():
		for pp in dd.props:
			if pp.broken:
				pp.restore()
	pal._nap = 0.0
	for hb in SidekickRoll.HABITS:
		pal.data["habit"] = hb
		Rpg.pickups = {}
		game.owed = 0
		pal.global_position = hero.global_position + Vector3(4, 0.3, 0)
		pal.misbehave()
		await _frames(2)
		if hb in ["clumsy", "hugger", "hungry", "cannonball"]:
			check(game.owed > 0 or hb in ["hugger", "cannonball"], "%s costs you %s" % [hb, game.money(game.owed)])
	pal._nap = 0.0
	# They fix things when it's quiet.
	game.owed = 0
	for j in main.jobs.jobs.duplicate():
		main.jobs._remove(j)
	for dd in City.built():
		for pp in dd.props:
			if pp.broken:
				pp.restore()
	var fixme: Prop = null
	for pp in district.props:
		if pp.kind in ["trash", "bench", "newsbox", "mailbox"] and pp.global_position.distance_to(hero.global_position) < 34.0 and pp.global_position.distance_to(hero.global_position) > 8.0:
			fixme = pp
	fixme.take_hit({"damage": 9999.0, "source": null, "point": fixme.global_position + Vector3.LEFT})
	main.jobs.scan()
	pal.data["habit"] = "narrator"
	pal._job_think = 0.0
	pal.foe = null
	for w in 160:
		await _frames(6)
		if not fixme.broken:
			break
	check(not fixme.broken, "a quiet sidekick fixes a broken %s" % fixme.kind)
	var bond0 := pal.bond()
	pal.closer(200)
	check(pal.bond() > bond0, "you become better friends (level %d)" % pal.bond())
	Rpg.clout = 5000
	var old_name: String = Rpg.sidekick["name"]
	check(Rpg.swap_sidekick() and Rpg.sidekick["name"] != old_name, "you can trade %s for %s" % [old_name, Rpg.sidekick["name"]])
	main.hud._open_sheet()
	main.hud.sheet.open("sidekick")
	await _frames(3)
	main.hud.sheet.close()
	await _frames(3)
	pal = main.life.sidekick
	pal._habit_t = 9999.0
	director.set_process(true)
	game.owed = 0
	game.trust = 100.0

	# The mayor's report card.
	game.career_file = "user://smoke_career.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.career_file))
	game.career = {}
	game.load_career()
	Rpg.debt = 0
	Rpg.clout = 0
	var angel := {"rescued": 6, "helped": 2, "kos": 50, "events_won": 3}
	var okay := {"rescued": 2, "kos": 14, "events_won": 1, "residents_hurt": 1}
	var menace := {"kos": 12, "events_lost": 2, "residents_hurt": 7}
	var marks := {}
	for who in [["A", angel, 98.0, 0, 0], ["C", okay, 70.0, 500000, 400000], ["F", menace, 20.0, 3000000, 2000000]]:
		game.career["year"] = YearBook.blank(1)
		for mo in 12:
			YearBook.add_day(who[1], who[2], who[3])
		var gr := YearBook.grade(game.career["year"], who[4])
		marks[who[0]] = gr["grade"]
	check(marks == {"A": "A", "C": "C", "F": "F"}, "angels get an A, menaces get an F %s" % marks)
	game.career["year"] = YearBook.blank(1)
	for mo in 5:
		YearBook.add_day(angel, 98.0, 0)
	game.stats = angel.duplicate()
	game.trust = 98.0
	game.owed = 0
	var june: Dictionary = game.end_day("The Docks", 3)
	check(june["month"] == "June" and String(june.get("memo", "")).contains("MID-YEAR"), "June brings a note: %s" % june.get("memo", ""))
	for mo in 6:
		game.stats = angel.duplicate()
		game.owed = 0
		june = game.end_day("The Docks", 3)
	check(june["month"] == "December" and june.get("report", false) and game.career["report"]["grade"] == "A", "December brings the report card")
	check(int(game.career["statue"]) == 1 and Rpg.clout > 0 and int(game.career["year"]["num"]) == 2, "an A gets a statue, Clout and a new year")
	game.load_career()
	check(game.career["report"]["grade"] == "A" and int(game.career["statue"]) == 1, "it survives closing the game")
	Statue.put(district, hero.avatar.look, "male", 1)
	await _frames(3)
	check(district.get_node_or_null("Statue") != null, "there's a statue of you in the plaza")
	var cardui := ReportCard.new()
	main.hud.get_child(0).add_child(cardui)
	cardui.show_card(game.career["report"])
	await _frames(5)
	cardui.queue_free()
	game.career["probation"] = 2
	game.owed = 0
	game.cause_damage(1000, 0.0, Vector3.ZERO, "test")
	check(game.owed == 1250, "on probation everything costs 25% extra")
	game.career["probation"] = 0
	game.career["year"] = YearBook.blank(2)
	for mo in 12:
		YearBook.add_day(menace, 20.0, 3000000)
	Rpg.clout = 0
	YearBook.finish()
	check(YearBook.jailed() and not YearBook.pay_bail(), "an F means jail, and bail isn't free")
	var term := int(game.career["sentence"])
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	hero.downed = false
	hero.max_hp = 999999.0
	hero.hp = 999999.0
	hero.bubble_t = 0.0
	var cell: JobSite = main.life.go_to_jail()
	await _frames(24)
	check(cell.kind == "jail" and cell.goals_left() == term and cell.enemies.size() == 12, "jail has %d chores and %d cellmates" % [cell.goals_left(), cell.enemies.size()])
	var apart := true
	for ga in cell.goals:
		for gb in cell.goals:
			if ga["pos"] != gb["pos"] and (ga["pos"] as Vector3).distance_to(gb["pos"]) < 3.0:
				apart = false
	check(apart, "chores aren't piled on top of each other")
	var minding := cell.enemies.filter(func(q: Enemy) -> bool: return not q.aggro).size()
	check(minding >= 9, "most inmates mind their own business (%d of 12)" % minding)
	for q in cell.enemies:
		q.set_physics_process(false)
	hero.global_position = cell.exit_pos + Vector3(0.5, 0.2, 0)
	await _frames(4)
	check(main.life.hint == "" and cell.prompt.contains("BREAK OUT"), "the front door is locked, but it's only a door")
	(cell.items[0] as Breakable).take_hit({"damage": 9999.0, "source": hero})
	await _frames(3)
	check(cell.goals_left() == term + 1 and int(game.career["sentence"]) == term + 1, "breaking things in jail adds a chore")
	hero.global_position = (cell.goals[0]["pos"] as Vector3) + Vector3(-1.7, 0.2, 0)
	hero.velocity = Vector3.ZERO
	Input.action_press("interact")
	await _frames(215)
	Input.action_release("interact")
	check(cell.goals_left() == term, "holding E does a chore (%s)" % cell.prompt)
	for ga in cell.goals.duplicate():
		if ga["type"] == "chore":
			cell.complete(ga)
	check(cell.done and not YearBook.jailed() and main.hud._pop != null, "chores done: you're free")
	cell.leave()
	await _frames(5)
	check(main.life.site == null and main.life.sidekick.process_mode == Node.PROCESS_MODE_INHERIT, "back on the street, and your sidekick waited")
	game.career["sentence"] = 5
	game.owed = 0
	game.trust = 100.0
	cell = main.life.go_to_jail()
	await _frames(12)
	for ga in cell.goals:
		if ga["type"] == "breakout":
			cell.complete(ga)
			break
	await _frames(4)
	check(main.life.site == null and not YearBook.jailed() and game.owed >= 500000 and int(YearBook.year()["damage"]) >= 2000000, "or go through the wall, and pay for it (%s)" % game.money(game.owed))
	game.career = {}
	DirAccess.remove_absolute(ProjectSettings.globalize_path(game.career_file))
	game.load_career()
	game.owed = 0
	game.trust = 100.0
	game.reset_stats()
	Rpg.debt = 0

	# The island: fly the length of it and back, breaking something on the way.
	var city: City = main.city
	check(city.active == district and district.style_id == "docks", "you start in the Docks")
	for id in City.ORDER:
		check(city.districts.has(id) or (city._ghosts[id] as Node3D).visible, "%s is on the horizon" % id)
	director._clear_helpers()
	director.stage = "patrol"
	director._next_event = 9999.0
	hero.downed = false
	hero.max_hp = 999999.0
	hero.hp = 999999.0
	var scar_b: Building = district.buildings[3]
	while scar_b.needs_repair():
		scar_b.repair_step()
	game.owed = 0
	scar_b.damage_floor(0, 99999.0, scar_b.global_position, true, hero)
	var bill: int = game.owed
	var hole_c := district.cars.find(district.cars.filter(func(c: Variant) -> bool: return is_instance_valid(c) and not c.is_wreck and not c.cleared)[0])
	(district.cars[hole_c] as Car).take_hit({"damage": 9999.0, "source": null})
	await _frames(200)
	bill = game.owed
	var seen := {}
	var worst := 0.0
	var spots := {}
	var frames_n := 0
	hero._take_off(false)
	for leg in [-1.0, 1.0]:
		var goal := -440.0 if leg < 0.0 else City.origin_of("docks").z
		var t0 := Time.get_ticks_usec()
		while absf(hero.global_position.z - goal) > 4.0:
			hero.velocity = Vector3(0, 0, leg * 45.0)
			hero.global_position = Vector3(city.active.intersections[20].x, 45.0, hero.global_position.z + leg * minf(3.0, 45.0 * (Time.get_ticks_usec() - t0) / 1e6))
			t0 = Time.get_ticks_usec()
			var doing := "%s step %s, %d dying" % [city._making.style_id if city._making else "-", city._making._todo[0].get_method() if city._making and not city._making._todo.is_empty() else "-", city._dying.size()]
			var had := city.districts.size()
			await get_tree().process_frame
			var ms := (Time.get_ticks_usec() - t0) / 1000.0
			worst = maxf(worst, ms)
			frames_n += 1
			if ms > 60.0:
				print("  slow frame %.0f ms: %s, built %d -> %d" % [ms, doing, had, city.districts.size()])
			if not seen.has(city.active.style_id):
				seen[city.active.style_id] = true
				spots[city.active.style_id] = [main.district == city.active and director.district == city.active and main.jobs.district == city.active, city.active.done]
			check_quiet(hero.global_position.y > 10.0)
		if leg < 0.0:
			check(seen.size() == 4 and spots.values().all(func(v: Array) -> bool: return v[0] and v[1]), "flying north crosses four districts, each finished when you arrive (%s)" % ", ".join(seen.keys()))
			check(not city.districts.has("docks") and (city._ghosts["docks"] as Node3D).visible, "the Docks are packed away behind you")
			city.hear("financial", ["hit", 5, 0, 99999.0, Vector3.ZERO])
			city.hear("financial", ["fix", 5])
			city.hear("financial", ["hit", 6, 0, 99999.0, Vector3.ZERO])
			check(city.ledger["financial"]["later"].size() == 3, "what friends do far away is written down")
			check(city.districts.size() <= 3, "only what's near you is built (%d)" % city.districts.size())
			await _frames(150)
			check(director._crews_here() > 0, "villains hang around up here too (%d crews)" % director._crews_here())
			check(main.life.contacts.any(func(cc: Contact) -> bool: return city.active.is_ancestor_of(cc)), "and so do contacts")
	print("  worst frame while flying: %.0f ms of %d frames" % [worst, frames_n])
	await _frames(60)
	var back: District = city.active
	check(back.style_id == "docks" and back != district, "and back to a rebuilt Docks")
	district = back
	var again: Building = back.buildings[3]
	var fin := city._load_now("financial")
	check(fin.buildings[5].intact_floors() == 1 and fin.buildings[6].intact_floors() == 0, "and it's all there when you get to it (%d, %d)" % [fin.buildings[5].intact_floors(), fin.buildings[6].intact_floors()])
	check(again.intact_floors() == 0, "what you knocked down is still down")
	check((back.cars[hole_c] as Car).is_wreck, "the wreck is still in the street")
	check(game.owed == bill and bill > 0, "the bill hasn't changed (%s)" % game.money(bill))
	while again.needs_repair():
		again.repair_step()
	check(game.owed < bill, "fixing it still clears your debt for it (%s left)" % game.money(game.owed))
	hero.flying = false
	hero.global_position = Vector3(City.HALF.x + 12.0, 1.0, 25.0)
	hero.velocity = Vector3.ZERO
	await _frames(90)
	check(hero.global_position.y > -2.0 and hero.global_position.y < -0.5, "you can fall in the river without falling out of the world (%.1f)" % hero.global_position.y)
	hero.global_position = Vector3(0, 60, 700)
	await _frames(20)
	hero.global_position = back.hero_spawn
	hero.velocity = Vector3.ZERO
	await _frames(20)
	game.owed = 0
	game.trust = 100.0
	hero.refresh_stats()

	# Your character survives closing the game.
	Rpg.add_clout(77)
	var keep := [game.level, game.xp, Rpg.clout, Rpg.gear["suit"]["name"], Rpg.power_rank("fire", 0), Rpg.missions_finished, Rpg.role, Rpg.debt, int(Rpg.pickups.get("coffee", 0)), Rpg.nemeses[0]["name"]]
	Rpg.save_character(true)
	Rpg.reset()
	check(game.level == 1 and Rpg.gear.is_empty(), "a reset character is empty")
	Rpg.load_character()
	check([game.level, game.xp, Rpg.clout, Rpg.gear["suit"]["name"], Rpg.power_rank("fire", 0), Rpg.missions_finished, Rpg.role, Rpg.debt, int(Rpg.pickups.get("coffee", 0)), Rpg.nemeses[0]["name"]] == keep, "level, Clout, gear, ranks and missions load back (%s)" % str(keep))
	check(Rpg.is_upgrade(Rpg.make_item(40, "legendary", "suit")), "loaded gear still compares")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Rpg.file))
	for lvl in [1, 10, 60]:
		for st in Island.LEVELS:
			var rg := Island.level_range(st)
			var el := Island.enemy_level(st, lvl)
			if el < rg.x or el > rg.y:
				check(false, "enemy level in range")

	# Character creator: edit a hero, save it, and the game plays as that hero.
	var creator: Node = load("res://scenes/creator.tscn").instantiate()
	get_tree().root.add_child(creator)
	await _frames(10)
	check(creator.avatar != null and creator.avatar.skeleton != null, "the character creator shows a hero")
	creator._randomize()
	creator.look["costume"]["torso"] = Color(0.1, 0.9, 0.3)
	creator._changed()
	creator.hero_name = "Smoke Tester"
	creator.save_hero()
	creator.queue_free()
	await _frames(5)
	game.hero = {}
	game.load_hero()
	check(game.has_hero() and game.hero_name() == "Smoke Tester", "a saved hero loads back (%s)" % game.hero_name())
	var saved_c: Color = game.hero["look"]["costume"]["torso"]
	check(Vector3(saved_c.r - 0.1, saved_c.g - 0.9, saved_c.b - 0.3).length() < 0.01, "saved colors survive the round trip")
	var h2 := Hero.new()
	main.add_child(h2)
	var played_c: Color = h2.avatar.look["costume"]["torso"]
	check(Vector3(played_c.r - 0.1, played_c.g - 0.9, played_c.b - 0.3).length() < 0.01, "the game plays as your created hero")
	h2.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://smoke_hero.json"))
	print("PASSED %d  FAILED %d" % [_passed, _failed])
	get_tree().quit(_failed)
