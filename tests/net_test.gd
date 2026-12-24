extends Node
## Two-computer co-op check. Run both at once (tests/net_test.sh does):
##   godot --headless --path . res://tests/net_test.tscn -- host
##   godot --headless --path . res://tests/net_test.tscn -- join

var role := "host"
var bad := 0


func _ready() -> void:
	role = "join" if OS.get_cmdline_user_args().has("join") else "host"
	get_tree().create_timer(330.0, true, false, true).timeout.connect(func() -> void:
		print("[%s] FAIL timed out" % role)
		get_tree().quit(9))
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	print("[%s] %s %s" % [role, "ok  " if ok else "FAIL", what])
	if not ok:
		bad += 1


func wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func until(f: Callable, s := 25.0) -> bool:
	var t := 0.0
	while t < s:
		if f.call():
			return true
		await wait(0.1)
		t += 0.1
	return false


func _run() -> void:
	# Step out of the way, so the game can change scenes without taking the test along.
	get_tree().current_scene = null
	Game.day_ends = false
	Car.cook_chance = 0.0
	Game.hero_file = "user://net_%s_hero.json" % role
	Rpg.file = "user://net_%s.json" % role
	Rpg.reset()
	Game.hero = {}
	Game.level = 6
	Game.roll_build("fire" if role == "host" else "kinetic")
	Game.set_movement("flight")
	if role == "host":
		await _host()
	else:
		await _join()
	print("[%s] DONE, %d failed" % [role, bad])
	Net.leave()
	await wait(0.3)
	get_tree().quit(bad)


func _calm(h: Hero) -> void:
	h.max_hp = 100000.0
	h.hp = 100000.0


func _host() -> void:
	check(Net.host(), "opens a game")
	Game.district_seed = 777
	Game.district_style = "docks"
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	check(await until(func() -> bool: return Net.main != null), "the city loads")
	var m: Node = Net.main
	await wait(1.0)
	_calm(m.hero)
	m.life.sidekick._habit_t = 9999.0
	m.life.sidekick._job_think = 9999.0
	# Things that happened before the friend arrives.
	m.district.buildings[2].damage_floor(0, 99999.0, m.district.buildings[2].global_position, true, m.hero)
	m.district.cars[4].take_hit({"damage": 999.0, "source": m.hero})
	check(await until(func() -> bool: return not Net._ready_peers.is_empty(), 60.0), "a friend joins and loads in")
	var r: RemoteHero = Net.remote(Net.players.keys()[1])
	check(r != null and r._power_id() == "kinetic", "their hero is here, with their powers")
	var pal: Variant = Net.sides.get(r.peer)
	check(is_instance_valid(pal) and pal.ghost and pal.hero_name == Net.players[r.peer]["side"]["name"], "and they brought %s" % (pal.hero_name if is_instance_valid(pal) else "nobody"))
	var goal: Vector3 = m.district.hero_spawn + Vector3(0, 20, -12)
	check(await until(func() -> bool: return r.global_position.distance_to(goal) < 6.0), "you see them fly (%s)" % r.global_position)
	check(await until(func() -> bool: return r._since_attack < 1.0), "you see them use a power")
	check(await until(func() -> bool: return is_instance_valid(pal) and pal.global_position.distance_to(pal._net_pos) < 3.0 and pal._net_pos.distance_to(m.district.hero_spawn) < 60.0), "their sidekick moves around on your screen")
	m.director.begin_event("raid")
	var n0: int = m.director._total
	check(await until(func() -> bool: return m.director._done >= 1, 40.0), "their punch knocks out one of your raiders (%d of %d)" % [m.director._done, n0])
	var b: Building = m.district.buildings[6]
	var owed: int = Game.owed
	check(await until(func() -> bool: return b.intact_floors() == 0), "a building they knock down falls here too")
	check(Game.owed == owed, "and it isn't on your bill")
	check(await until(func() -> bool: return b.intact_floors() > 0), "their repairs show up here")
	await _host_bosses(m, r)
	r.take_hit({"damage": 5000.0, "source": null})
	check(await until(func() -> bool: return r.hp < r.max_hp * 0.97), "a villain can hurt them")
	check(await until(func() -> bool: return Net.remotes.is_empty(), 40.0), "when they leave, their hero goes")


func _host_bosses(m: Node, r: RemoteHero) -> void:
	# Same titan, two screens.
	var d: ThreatDirector = m.director
	d._clear_helpers()
	d.start_titan()
	var t := d.titan as ReptileTitan
	check(t.max_hp > 6000.0, "a titan facing two heroes is tougher (%d)" % t.max_hp)
	check(await until(func() -> bool: return t.state == "walk", 40.0), "it climbs out of the harbor")
	await wait(1.5)
	check(await until(func() -> bool: return t.hp < t.max_hp - 100.0, 30.0), "a friend's hit hurts it (%d)" % t.hp)
	t._move_cd = 99.0
	t._prey = m.district.cars[9]
	t._begin("grab_car")
	await wait(3.5)
	t.quarry = r
	t._move_cd = 99.0
	t._begin("breath")
	await wait(3.0)
	t.hp = 1.0
	t.take_hit({"damage": 50.0, "source": m.hero, "point": t.global_position})
	check(t.dead, "it goes down")
	await wait(3.0)
	# Their nemesis, and everybody's problem.
	d._foe = {"data": Nemesis.from_net(Net.players[r.peer]["foe"]), "owner": r.peer}
	check(not (d._foe["data"] as Dictionary).is_empty(), "you know who their nemesis is")
	d.begin_event("nemesis")
	var n := d.nemesis
	n._attack_cd = 99.0
	_calm_foe(n)
	await wait(2.0)
	n._attack_cd = 99.0
	var owed: int = Game.owed
	n._invoice_hit(r.global_position, r)
	await wait(1.0)
	n.target = r
	n._retarget = 99.0
	n._start_frame(m.district.cars[20])
	await wait(3.0)
	check(m.district.cars[20].is_wreck, "it wrecks a car")
	check(Game.owed == owed, "and none of it is on your bill (%s)" % Game.money(Game.owed - owed))
	await wait(1.5)
	n.take_hit({"damage": 9999999.0, "source": m.hero, "slot": 1})
	await wait(3.0)
	# Aliens, and a friend who can lift people with their mind.
	d._stage_t = 0.0
	await wait(0.5)
	for c in d.crews:
		for e in c:
			if is_instance_valid(e):
				e.queue_free()
	d._crew_t = 999.0
	d.begin_event("invasion")
	var ships: Array = d._alive.filter(func(e: Variant) -> bool: return e is Saucer and e != d.mothership)
	check(ships.size() == 4, "one more saucer for one more hero (%d)" % ships.size())
	check(await until(func() -> bool: return d._alive.any(func(e: Variant) -> bool: return is_instance_valid(e) and not e is Saucer and e.tumbling and e._float_t > 0.0), 40.0), "your friend's mind lifts a villain you're running")
	check(await until(func() -> bool: return d._alive.any(func(e: Variant) -> bool: return is_instance_valid(e) and not e is Saucer and e._fling_t > 0.0), 20.0), "and throws it")
	await wait(4.0)
	for s in ships:
		if is_instance_valid(s) and not s.dead:
			s.take_hit({"damage": 99999.0, "source": m.hero, "slot": 0, "point": s.global_position})
	check(await until(func() -> bool: return d._phase == 2, 20.0), "the mothership comes down")
	await wait(4.0)
	d.mothership.take_hit({"damage": 999999.0, "source": m.hero, "slot": 0, "point": d.mothership.global_position})
	check(d.stage == "cleanup", "and goes home")
	await wait(3.0)


func _calm_foe(n: Nemesis) -> void:
	n.max_hp = 5000.0
	n.hp = 5000.0


func _join_bosses(m: Node) -> void:
	var d: ThreatDirector = m.director
	check(await until(func() -> bool: return is_instance_valid(d.titan)), "the host's titan rises here too")
	var t := d.titan as ReptileTitan
	check(t.puppet and d.stage == "titan", "and the host is running it")
	check(await until(func() -> bool: return t.state == "walk", 40.0), "it climbs out")
	t.take_hit({"damage": 200.0, "source": m.hero, "point": t.bone_pos("chest")})
	check(await until(func() -> bool: return t.hp < t.max_hp - 100.0), "its health matches (%d)" % t.hp)
	check(await until(func() -> bool: return t._held == m.district.cars[9]), "it picks up the same car")
	check(await until(func() -> bool: return t.state == "breath"), "it breathes when the host's does")
	check(t.global_position.distance_to(t._net_pos) < 6.0, "it stands in the same place (%.1f m)" % t.global_position.distance_to(t._net_pos))
	var xp0: int = Game.xp + Game.level * 100000
	check(await until(func() -> bool: return not is_instance_valid(t) or t.dead), "it goes down here too")
	await wait(0.3)
	check(Game.xp + Game.level * 100000 > xp0, "and you get the XP")
	var own: Dictionary = Rpg.next_nemesis()
	check(await until(func() -> bool: return is_instance_valid(d.nemesis)), "your nemesis turns up in the host's city")
	var n := d.nemesis
	check(n.puppet and n.data["name"] == own["name"] and n.owner_peer == Net.my_id(), "it's really yours: %s" % n.data["name"])
	var owed: int = Game.owed
	check(await until(func() -> bool: return Game.owed >= owed + Nemesis.INVOICE), "an invoice lands on YOUR bill (%s)" % Game.money(Game.owed - owed))
	check(await until(func() -> bool: return n._wind > 0.0), "you see the frame-up coming")
	check(await until(func() -> bool: return n.framed.size() == 1), "and it's pinned on you (%s)" % Game.money(Game.owed - owed))
	check(await until(func() -> bool: return Game.owed <= owed), "beating them tears it all up")
	check(await until(func() -> bool: return int(own["beaten"]) == 1), "and your nemesis remembers it")
	await wait(1.0)
	var crafts := func() -> Array: return Net.enemies.values().filter(func(e: Variant) -> bool: return is_instance_valid(e) and e is Saucer)
	check(await until(func() -> bool: return crafts.call().size() == 5), "the host's saucers are in your sky too")
	check(await until(func() -> bool: return d.is_invasion()), "you know it's an invasion")
	var greeter := [null]
	check(await until(func() -> bool:
		for e in Net.enemies.values():
			if is_instance_valid(e) and not e is Saucer and e.gang == "visitors" and not e.dead:
				greeter[0] = e
				return true
		return false), "aliens on the street")
	var g: Enemy = greeter[0]
	m.hero.global_position = g.global_position + Vector3(0, 12, 8)
	await wait(0.6)
	for i in 14:
		if is_instance_valid(g):
			g.levitate(g._net_pos * Vector3(1, 0, 1) + Vector3.UP * 6.0, 0.4, m.hero)
		await wait(0.12)
	check(is_instance_valid(g) and g.tumbling and g.middle().y > 2.5, "you see it float (%.1f m)" % (g.middle().y if is_instance_valid(g) else 0.0))
	if is_instance_valid(g):
		g.fling(Vector3(20, 4, 0), m.hero, 10.0, 2)
	check(await until(func() -> bool: return crafts.call().any(func(s: Saucer) -> bool: return s._beam_on), 30.0), "you see the beam")
	check(await until(func() -> bool: return is_instance_valid(d.mothership) and d.mothership.mode == "engaged", 40.0), "the mothership comes down here too")
	check(m.hud._boss == d.mothership, "and its health is on your screen")
	check(await until(func() -> bool: return d.stage == "cleanup", 20.0), "and leaves")
	await wait(1.0)


func _join() -> void:
	await wait(4.0)
	check(Net.join("127.0.0.1"), "calls the host")
	check(await until(func() -> bool: return Net.main != null, 40.0), "loads the host's city")
	var m: Node = Net.main
	check(Game.district_seed == 777 and m.district.style_id == "docks", "it's the same city")
	_calm(m.hero)
	await wait(1.5)
	check(m.district.buildings[2].intact_floors() == 0, "what already fell is down here too")
	check(m.district.cars[4].is_wreck, "and the wrecked car is wrecked")
	check(Net.remotes.size() == 1, "the host's hero is here")
	check(Net.sides.size() == 1 and is_instance_valid(m.life.sidekick) and not m.life.sidekick.ghost, "so is the host's sidekick, and yours")
	m.life.sidekick._habit_t = 9999.0
	m.life.sidekick._job_think = 9999.0
	check(await until(func() -> bool: return Net.enemies.size() > 5), "the host's villains are here (%d)" % Net.enemies.size())
	m.hero._take_off(false)
	m.hero.global_position = m.district.hero_spawn + Vector3(0, 20, -12)
	m.hero.velocity = Vector3.ZERO
	await wait(2.0)
	m.hero.endurance = 999.0
	check(m.hero.try_power(1), "uses a power")
	check(await until(func() -> bool: return m.director.stage == "event"), "the host's event starts here too")
	await wait(5.0)
	var xp0: int = Game.xp + Game.level * 1000
	var foe: Enemy = null
	for k in Net.enemies:
		var e: Enemy = Net.enemies[k]
		if is_instance_valid(e) and not e.dead and e.aggro and not e.loiter and e.global_position.distance_to(m.director._hot_spot) < 25.0:
			foe = e
	check(foe != null, "raiders are on the street")
	if foe:
		m.hero.global_position = foe.global_position + Vector3(0, 0.5, 5)
		await wait(0.5)
		foe.take_hit({"damage": 99999.0, "source": m.hero, "slot": 0, "knockback": Vector3(0, 5, -8)})
		check(await until(func() -> bool: return not is_instance_valid(foe) or foe.dead), "your punch lands on the host's villain")
		check(Game.xp + Game.level * 1000 > xp0, "and you get the XP")
	await wait(1.5)
	var b: Building = m.district.buildings[6]
	b.damage_floor(0, 99999.0, b.global_position, true, m.hero)
	check(Game.owed > 0, "what you break is on your bill")
	await wait(4.0)
	b.repair_step()
	await _join_bosses(m)
	# Levelling up put your health back to normal.
	_calm(m.hero)
	var hp0: float = m.hero.hp
	check(await until(func() -> bool: return m.hero.hp < hp0 - 1000.0), "villains on the host's machine can hurt you")
	await wait(2.0)
