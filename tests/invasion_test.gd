extends Node
## Checks the alien invasion and the Mind powers on their own (quicker than the smoke test):
##   godot --headless --path . res://tests/invasion_test.tscn

var bad := 0
var count := 0
var main: Node
var hero: Hero
var d: ThreatDirector


func _ready() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	count += 1
	if not ok:
		bad += 1
	print("%s %s" % ["ok  " if ok else "FAIL", what])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func until(f: Callable, frames := 900) -> bool:
	for i in frames:
		if f.call():
			return true
		await get_tree().physics_frame
	return false


func _foe(kind: String, at: Vector3) -> Enemy:
	var e := Enemy.new()
	e.setup(kind, hero, main.district)
	main.add_child(e)
	e.global_position = at
	e.max_hp = 5000.0
	e.hp = 5000.0
	return e


func _aim(at: Vector3) -> void:
	hero.set_target(null)
	var to := at - hero.camera.global_position
	hero._yaw = atan2(-to.x, -to.z)
	hero._pitch = atan2(to.y, Vector2(to.x, to.z).length())
	hero.pivot.rotation.y = hero._yaw
	hero.arm.rotation.x = hero._pitch


func _run() -> void:
	Game.day_ends = false
	Car.cook_chance = 0.0
	Game.hero_file = "user://invasion_hero.json"
	Rpg.file = "user://invasion_rpg.json"
	Rpg.reset()
	Game.level = 10
	Game.district_seed = 4242
	Game.district_style = "docks"
	Game.roll_build("psychic")
	Game.set_movement("flight")
	main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	await _frames(30)
	hero = main.hero
	d = main.director
	hero.max_hp = 999999.0
	hero.hp = 999999.0
	hero.endurance = 999.0
	hero.max_endurance = 999.0
	main.life.sidekick.process_mode = Node.PROCESS_MODE_DISABLED
	d.set_process(false)
	for c in d.crews:
		for e in c:
			e.queue_free()
	d.crews.clear()
	await _frames(3)
	check(hero.powers is PsychicPowers and hero.powers.slots[2]["name"] == "Puppet Show", "a Mind hero has Mind powers")
	for i in 3:
		check(Sound._stream(Sound._pick(hero.powers.sound(i))) != null, "%s has a sound" % hero.powers.slots[i]["name"])
	await _moves()
	await _powers()
	await _invasion()
	await _loss()
	print("INVASION TEST %s (%d checks, %d failed)" % ["PASSED" if bad == 0 else "FAILED", count, bad])
	get_tree().quit(bad)


func _moves() -> void:
	# Straight at a parked car.
	var over := 0
	var tried := 0
	for c in main.district.cars:
		if tried >= 5 or not is_instance_valid(c) or c.is_in_group("traffic"):
			continue
		var side: Vector3 = c.global_transform.basis.x
		if not Combat.ray(hero, c.global_position + side * 1.6 + Vector3.UP, c.global_position + side * 9.0 + Vector3.UP, 9).is_empty() or not Combat.ray(hero, c.global_position - side * 1.6 + Vector3.UP, c.global_position - side * 6.0 + Vector3.UP, 9).is_empty():
			continue
		tried += 1
		hero.global_position = c.global_position + side * 8.0 + Vector3.UP * 0.2
		hero.velocity = Vector3.ZERO
		hero._yaw = atan2(side.x, side.z)
		Input.action_press("move_forward")
		await _frames(110)
		Input.action_release("move_forward")
		if (hero.global_position - c.global_position).dot(-side) > 1.5:
			over += 1
		await _frames(20)
	check(tried > 0 and over >= tried - 1, "run at a parked car and you go over it (%d of %d)" % [over, tried])
	hero.global_position = main.district.hero_spawn + Vector3(0, 0.3, 0)
	await _frames(20)
	Input.action_press("move_right")
	await _frames(30)
	var worst := 0.0
	var last := hero.model.rotation.y
	for i in 40:
		hero.endurance = 999.0
		hero.try_power(0)
		await _frames(1)
		worst = maxf(worst, absf(angle_difference(last, hero.model.rotation.y)))
		last = hero.model.rotation.y
	Input.action_release("move_right")
	check(worst < 0.35, "shooting on the run doesn't snap you round (%.2f)" % worst)
	await _frames(40)
	hero._process(0.5)
	check(hero.pivot.position.distance_to(Hero.EYE) < 0.15 and hero.model.position.length() < 0.15, "standing still, the camera settles on you")
	hero.global_position += Vector3(0, 40, 0)
	hero._process(0.016)
	check(hero.pivot.position.distance_to(Hero.EYE) < 0.4, "a teleport doesn't drag the camera")
	hero.global_position = main.district.hero_spawn + Vector3(0, 0.3, 0)
	await _frames(5)


func _powers() -> void:
	var p := hero.powers as PsychicPowers
	var street: Vector3 = main.district.hero_spawn
	hero.global_position = street + Vector3(0, 0.3, 0)
	hero.velocity = Vector3.ZERO
	await _frames(10)
	var fwd := hero.forward_flat()
	# One thug, thrown.
	var one := _foe("thug", hero.global_position + fwd * 7.0)
	await _frames(20)
	_aim(one.global_position + Vector3.UP)
	hero.set_target(one)
	var hp0 := one.hp
	check(hero.try_power(1), "Yeet fires")
	await _frames(28)
	check(one.tumbling and one.middle().y > 2.2, "it lifts them off the ground (%.1f m)" % one.middle().y)
	hero.set_target(null)
	var was := one.middle()
	await _frames(25)
	check(one.middle().distance_to(was) > 4.0, "and throws them (%.1f m)" % one.middle().distance_to(was))
	check(await until(func() -> bool: return not one.tumbling, 400), "they get up again")
	check(one.hp < hp0 - 20.0, "and it hurt (%d)" % int(hp0 - one.hp))
	one.queue_free()
	await _frames(40)
	# A crowd, a brute and a boss.
	hero.global_position = street + Vector3(0, 0.3, 0)
	hero.velocity = Vector3.ZERO
	fwd = hero.forward_flat()
	var crowd: Array[Enemy] = []
	var kinds := ["thug", "gunner", "thug", "brute", "boss", "thug", "gunner", "thug"]
	for i in kinds.size():
		var a := TAU * i / kinds.size()
		crowd.append(_foe(kinds[i], hero.global_position + fwd * 10.0 + Vector3(cos(a), 0.05, sin(a)) * 4.0))
	await _frames(15)
	_aim(hero.global_position + fwd * 14.0)
	var bills: int = Game.owed
	hero.powers.slots[2]["timer"] = 0.0
	check(hero.try_power(2), "Puppet Show fires")
	await _frames(70)
	var up := 0
	for e in crowd:
		if e.tumbling and e.middle().y > 3.0:
			up += 1
	check(up == crowd.size(), "the whole crowd is in the air, limp (%d of %d)" % [up, crowd.size()])
	check(crowd[4].tumbling and crowd[4].middle().y > 3.0, "even the boss (%.1f m)" % crowd[4].middle().y)
	check(p._threads.size() >= crowd.size(), "on strings")
	var sum0 := 0.0
	for e in crowd:
		sum0 += e.hp
	check(await until(func() -> bool: return p._show_t < 0.0, 200), "the show ends")
	check(p._threads.is_empty(), "the strings are gone")
	await _frames(150)
	var sum1 := 0.0
	for e in crowd:
		sum1 += e.hp
	check(sum1 < sum0 - 200.0, "the landing hurts (%d)" % int(sum0 - sum1))
	await _frames(200)
	var lost := 0
	for e in crowd:
		if e.global_position.y < -2.0 or not e.global_position.is_finite():
			lost += 1
	check(lost == 0, "nobody fell through the world")
	print("     puppet show bill: %d" % (Game.owed - bills))
	for e in crowd:
		e.queue_free()
	await _frames(5)
	# Nobody there: somebody's car.
	var ride: Car = null
	for c in main.district.cars:
		if is_instance_valid(c) and not c.is_wreck and not c.is_in_group("traffic"):
			ride = c
			break
	hero.global_position = ride.global_position + Vector3(0, 0.4, 9.0)
	hero.velocity = Vector3.ZERO
	await _frames(5)
	_aim(ride.global_position + Vector3.UP * 0.7)
	await _frames(3)
	Game.owed = 0
	hero.powers.slots[1]["timer"] = 0.0
	hero.endurance = 999.0
	hero.try_power(1)
	check(await until(func() -> bool: return Game.owed > 0, 420), "with nobody to throw, you throw a car and pay for it (%s)" % Game.money(Game.owed))
	Game.owed = 0


func _people() -> int:
	var n := 0
	for c in get_tree().get_nodes_in_group("civilians"):
		if Saucer._can_board(c):
			n += 1
	return n


func _ships() -> Array:
	var out := []
	for s in d._alive:
		if is_instance_valid(s) and s is Saucer and s != d.mothership and not s.dead:
			out.append(s)
	return out


func _invasion() -> void:
	hero.global_position = main.district.hero_spawn + Vector3(0, 0.3, 0)
	await _frames(3)
	Game.trust = 100.0
	d.set_process(true)
	d._crew_t = 9999.0
	d.stage = "patrol"
	d._next_event = 9999.0
	print("     people about: %d" % _people())
	d.begin_event("invasion")
	check(d.stage == "event" and d.is_invasion() and is_instance_valid(d.mothership), "the ships arrive")
	check(Sound._choose() == "invasion" and Sound._stream("invasion", "music") != null, "with their own music")
	check(_ships().size() == 3 and d._total == 4, "three saucers and a mothership")
	check(not d.mothership.is_in_group("enemies"), "you can't hit the mothership yet")
	check(await until(func() -> bool:
		for s in _ships():
			if s.mode == "beam":
				return true
		return false, 2400), "a saucer beams somebody up")
	var ship: Saucer = null
	for s in _ships():
		if s.mode == "beam":
			ship = s
	var guest: Civilian = ship._guest
	await _frames(60)
	check(guest.held and guest.global_position.y > 1.5, "they float up (%.1f m)" % guest.global_position.y)
	hero.flying = false
	hero.global_position = Vector3(ship.global_position.x + 0.5, 1.0, ship.global_position.z)
	hero.velocity = Vector3.ZERO
	await _frames(12)
	check(hero.global_position.y > 2.0, "the beam lifts you, too (%.1f m)" % hero.global_position.y)
	var saved: int = Game.stats["rescued"]
	ship.take_hit({"damage": 50.0, "source": hero, "slot": 0, "point": ship.global_position})
	await _frames(3)
	check(not guest.held and ship._guest == null and int(Game.stats["rescued"]) == saved + 1, "hit it and it drops them")
	check(await until(func() -> bool: return not is_instance_valid(guest) or not guest.avatar.ragdolling, 500), "they land and get up")
	# Let one fill up and go home.
	check(await until(func() -> bool: return d.aboard.size() > 0, 7000), "leave them alone and residents end up on the mothership (%d)" % d.aboard.size())
	var taken: int = d.aboard.size()
	# Shoot the others down.
	Game.owed = 0
	var guard := 0
	while not _ships().is_empty() and guard < 12:
		guard += 1
		var s: Saucer = _ships()[0]
		if s.cargo.size() > 0:
			print("     %d inside" % s.cargo.size())
		s.take_hit({"damage": 9999.0, "source": hero, "slot": 0, "point": s.global_position, "knockback": Vector3(3, 0, 0)})
		check(s.dead and s.mode == "fall", "a saucer goes down")
		var held := [weakref(s)]
		s = null
		check(await until(func() -> bool: return held[0].get_ref() == null, 700), "and hits the ground")
	print("     crash bill: %s" % Game.money(Game.owed))
	check(Game.owed > 0, "the crash is on your bill")
	check(await until(func() -> bool: return d._phase == 2, 60), "then the mothership comes down")
	var m := d.mothership
	check(m.is_in_group("enemies") and main.hud._boss == m, "and it can be fought")
	await until(func() -> bool: return m.global_position.distance_to(m.post) < 4.0, 900)
	check(m.global_position.y < 75.0 and m.global_position.y > 20.0, "it hovers over the block (%.0f m)" % m.global_position.y)
	var floors := 0
	for b in main.district.buildings:
		floors += b.intact_floors()
	var owed: int = Game.owed
	m._evict()
	await _frames(120)
	check(Game.owed == owed, "what it wrecks is not on your bill")
	hero._take_off(false)
	hero.global_position = m.global_position + Vector3(16, 2, 0)
	hero.velocity = Vector3.ZERO
	await _frames(2)
	_aim(m.global_position)
	await _frames(2)
	hero.set_target(m)
	hero.powers.slots[0]["timer"] = 0.0
	hero.endurance = 999.0
	var h0 := m.hp
	hero.try_power(0)
	await _frames(60)
	check(m.hp < h0, "you can hurt it (%d)" % int(h0 - m.hp))
	m.take_hit({"damage": 99999.0, "source": hero, "slot": 0, "point": m.global_position})
	await _frames(5)
	check(d.stage == "cleanup" and int(Game.stats.get("invasions_beaten", 0)) == 1, "beat it and the invasion is over")
	check(d.aboard.is_empty() and int(Game.stats.get("abducted", 0)) == 0, "and everybody comes home (%d)" % taken)
	check(NightlyNews.report(Game.stats, 90.0, 0, "The Docks", 2, "Tester")["headline"].contains("ALIEN"), "it makes the news")
	m = null
	await _frames(420)
	check(not is_instance_valid(d.mothership), "the mothership leaves")
	check(d.stage == "patrol", "back to patrol")
	d._next_event = 9999.0


func _loss() -> void:
	Game.trust = 100.0
	Game.stats["invasions_beaten"] = 0
	d.begin_event("invasion")
	await _frames(5)
	for s in _ships():
		for k in 2:
			var c: Variant = s._find_guest(s.post, 200.0)
			if c != null:
				c.grab()
				s._guest = c
				s.stow()
		s.mode = "home"
	check(await until(func() -> bool: return d._phase == 2, 1500), "full saucers go home")
	var n: int = d.aboard.size()
	check(n >= 4, "with people on board (%d)" % n)
	d._event_t = 9999.0
	await _frames(5)
	check(d.stage == "cleanup" and int(Game.stats.get("abducted", 0)) == n, "run out of time and they're gone")
	check(Game.trust < 100.0 - n * 3.0, "and the city takes it badly (%d%%)" % int(Game.trust))
	check(NightlyNews.report(Game.stats, 50.0, 0, "The Docks", 0, "Tester")["headline"].contains("PRESENTATION"), "that makes the news too")
	await _frames(400)
	check(get_tree().get_nodes_in_group("enemies").filter(func(e: Node) -> bool: return e is Saucer).is_empty(), "no ships left behind")
