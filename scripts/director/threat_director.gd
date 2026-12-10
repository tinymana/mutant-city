class_name ThreatDirector
extends Node
## Rolls the fight, the way Left 4 Dead's AI Director paces a level: four escalating Red Hand
## waves at hot spots around the hero, breathers between them, then the boss, Big Mo.
## Tension builds through waves, peaks with the boss, then releases into the repair phase.

signal stage_changed(stage: String, title: String, subtitle: String)
signal progress_changed(done: int, total: int)
signal caption(text: String)
signal boss_spawned(boss: Enemy)
signal fight_over

const WAVES := [
	{"title": "Red Hand raid", "units": {"thug": 6}},
	{"title": "They brought guns", "units": {"thug": 6, "gunner": 3}},
	{"title": "A brute joins the fight", "units": {"thug": 7, "gunner": 3, "brute": 1}},
	{"title": "All-out gang war", "units": {"thug": 7, "gunner": 4, "brute": 2}},
]

var hero: Hero
var district: District
var stage := "idle"
var wave := 0
var threat := 15.0
var boss: Enemy
var _queue: Array[String] = []
var _alive: Array[Enemy] = []
var titan: Titan
var _total := 0
var _done := 0
var _spawn_t := 0.0
var _stage_t := 0.0
var _hot_spot := Vector3.ZERO


func _ready() -> void:
	add_to_group("director")


func start() -> void:
	stage = "intro"
	_stage_t = 3.0
	stage_changed.emit("intro", district.district_name.to_upper(), "Red Hand gang activity reported")
	caption.emit("Meanwhile, in %s…" % district.district_name)


func _process(delta: float) -> void:
	match stage:
		"intro":
			_stage_t -= delta
			if _stage_t <= 0.0:
				_begin_wave(1)
		"wave":
			_trickle(delta)
			if _queue.is_empty() and _alive.is_empty():
				_wave_cleared()
		"breather":
			_stage_t -= delta
			if _stage_t <= 0.0:
				if wave < WAVES.size():
					_begin_wave(wave + 1)
				else:
					_begin_boss()
		"boss", "titan":
			pass
		"cleanup":
			_stage_t -= delta
			if _stage_t <= 0.0:
				stage = "done"
				fight_over.emit()


func _begin_wave(n: int) -> void:
	wave = n
	stage = "wave"
	var w: Dictionary = WAVES[n - 1]
	_queue.clear()
	for k in w["units"]:
		for i in int(w["units"][k]):
			_queue.append(k)
	_queue.shuffle()
	_total = _queue.size()
	_done = 0
	_spawn_t = 0.5
	threat = minf(100.0, threat + 15.0)
	_hot_spot = _pick_hot_spot(18.0, 55.0)
	district.panic(_hot_spot, 35.0)
	stage_changed.emit("wave", "WAVE %d OF %d" % [n, WAVES.size()], w["title"])
	progress_changed.emit(0, _total)
	caption.emit(["Here they come!", "More of 'em! Heads up!", "A brute! Hit it from the side!", "The whole gang's here!"][n - 1])


func _trickle(delta: float) -> void:
	_spawn_t -= delta
	var cap := 7 + wave
	if _spawn_t > 0.0 or _queue.is_empty() or _alive.size() >= cap:
		return
	_spawn_t = 0.55
	_spawn(_queue.pop_back(), _hot_spot)


func _spawn(kind: String, around: Vector3) -> Enemy:
	var e := Enemy.new()
	e.setup(kind, hero, district, 1.0 + (Game.level - 1) * 0.1)
	get_parent().add_child(e)
	var off := Vector3(randf_range(-7, 7), 0, randf_range(-7, 7))
	e.global_position = around + off + Vector3.UP * 0.5
	e.died.connect(_on_enemy_died)
	_alive.append(e)
	Comic.burst(get_tree(), e.global_position + Vector3.UP, Color(0.85, 0.2, 0.2), 10, 3.0, 0.4)
	return e


func _on_enemy_died(e: Enemy) -> void:
	_alive.erase(e)
	if e == boss:
		_boss_down()
		return
	if stage == "wave":
		_done += 1
		progress_changed.emit(_done, _total)
	threat = maxf(0.0, threat - 1.0)


func _wave_cleared() -> void:
	stage = "breather"
	_stage_t = 6.0
	var bonus := Game.add_xp(15 * wave)
	caption.emit("Wave cleared! +%d XP" % bonus)
	stage_changed.emit("breather", "WAVE CLEARED!", "Catch your breath…" if wave < WAVES.size() else "Something big is coming…")
	if hero:
		hero.heal(hero.max_hp * 0.35)


func _begin_boss() -> void:
	stage = "boss"
	var spot := _pick_hot_spot(35.0, 80.0)
	boss = _spawn("boss", spot)
	boss.phase_changed.connect(func(_p: int) -> void:
		caption.emit("Big Mo is furious! Watch for flying cars!")
		stage_changed.emit("boss", "BIG MO", "Phase 2: enraged"))
	for i in 3:
		_spawn("thug", spot)
	district.panic(spot, 45.0)
	threat = 100.0
	stage_changed.emit("boss", "BIG MO", "Red Hand boss")
	caption.emit("It's Big Mo! Dodge the charge, then hit hard!")
	boss_spawned.emit(boss)


## A titan attack instead of the gang: the next titan in the roster rises at the far edge
## of the district and heads for the hero.
func start_titan(titan_id := "") -> void:
	if titan_id == "":
		titan_id = TitanRoster.next_id()
	var data: Dictionary = TitanRoster.TITANS[titan_id]
	stage = "titan"
	titan = TitanRoster.create(titan_id)
	titan.hero = hero
	titan.district = district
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
	stage = "cleanup"
	_stage_t = 8.0
	threat = 10.0
	var bonus := Game.add_xp(int(t.info.get("xp", 500)))
	caption.emit("%s is down! +%d XP" % [t.info["name"], bonus])
	stage_changed.emit("cleanup", "%s IS DOWN!" % t.info["name"], "The whole city saw that")


func boss_summon(at: Vector3) -> void:
	if stage != "boss":
		return
	caption.emit("Big Mo called for backup!")
	for i in 3:
		_spawn("thug", at + Vector3(randf_range(-10, 10), 0, randf_range(-10, 10)))


func _boss_down() -> void:
	stage = "cleanup"
	_stage_t = 3.0
	threat = 10.0
	var bonus := Game.add_xp(100)
	caption.emit("Big Mo is down! +%d XP" % bonus)
	stage_changed.emit("cleanup", "BIG MO IS DOWN!", "%s is safe… for now" % district.district_name)
	for e in _alive.duplicate():
		if is_instance_valid(e):
			e.take_hit({"damage": 9999.0})


func _pick_hot_spot(min_d: float, max_d: float) -> Vector3:
	var options: Array[Vector3] = []
	for p in district.intersections:
		var d := p.distance_to(Vector3(hero.global_position.x, 0, hero.global_position.z))
		if d >= min_d and d <= max_d:
			options.append(p)
	if options.is_empty():
		return district.random_street_point()
	return options[randi_range(0, options.size() - 1)]


func alive_count() -> int:
	return _alive.size()
