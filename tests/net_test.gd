extends Node
## Two-computer co-op check. Run both at once (tests/net_test.sh does):
##   godot --headless --path . res://tests/net_test.tscn -- host
##   godot --headless --path . res://tests/net_test.tscn -- join

var role := "host"
var bad := 0


func _ready() -> void:
	role = "join" if OS.get_cmdline_user_args().has("join") else "host"
	get_tree().create_timer(170.0, true, false, true).timeout.connect(func() -> void:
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
	# Things that happened before the friend arrives.
	m.district.buildings[2].damage_floor(0, 99999.0, m.district.buildings[2].global_position, true, m.hero)
	m.district.cars[4].take_hit({"damage": 999.0, "source": m.hero})
	check(await until(func() -> bool: return not Net._ready_peers.is_empty(), 60.0), "a friend joins and loads in")
	var r: RemoteHero = Net.remote(Net.players.keys()[1])
	check(r != null and r._power_id() == "kinetic", "their hero is here, with their powers")
	var goal: Vector3 = m.district.hero_spawn + Vector3(0, 20, -12)
	check(await until(func() -> bool: return r.global_position.distance_to(goal) < 6.0), "you see them fly (%s)" % r.global_position)
	check(await until(func() -> bool: return r._since_attack < 1.0), "you see them use a power")
	m.director.begin_event("raid")
	var n0: int = m.director._total
	check(await until(func() -> bool: return m.director._done >= 1, 40.0), "their punch knocks out one of your raiders (%d of %d)" % [m.director._done, n0])
	var b: Building = m.district.buildings[6]
	var owed: int = Game.owed
	check(await until(func() -> bool: return b.intact_floors() == 0), "a building they knock down falls here too")
	check(Game.owed == owed, "and it isn't on your bill")
	check(await until(func() -> bool: return b.intact_floors() > 0), "their repairs show up here")
	r.take_hit({"damage": 5000.0, "source": null})
	check(await until(func() -> bool: return r.hp < r.max_hp * 0.97), "a villain can hurt them")
	check(await until(func() -> bool: return Net.remotes.is_empty(), 40.0), "when they leave, their hero goes")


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
	var hp0: float = m.hero.hp
	check(await until(func() -> bool: return m.hero.hp < hp0 - 1000.0), "villains on the host's machine can hurt you")
	await wait(2.0)
