class_name JobSite
extends Node3D
## An indoor mission: a few rooms full of Red Hand and, unfortunately, full of somebody's
## very expensive things. You put down a security deposit at the door. What YOU break comes
## out of it, what's left becomes your bonus, and anything past it goes on your City Debt.
## It's built far away from the city and taken down when you leave.

signal finished(result: Dictionary)
signal left
signal deposit_changed(spent: int, deposit: int)

const ROOM := Vector3(24.0, 7.5, 19.0)
const DOOR := 5.0
const AT := Vector3(4000.0, 0.0, 0.0)

## item: [name, price, size, color, shape, toughness]
const THEMES := {
	"museum": {"name": "MUSEUM OF VERY OLD THINGS", "floor": Color(0.62, 0.5, 0.42), "wall": Color(0.45, 0.22, 0.26), "trim": Color(0.85, 0.68, 0.3), "light": Color(1.0, 0.86, 0.66),
		"boss": "Artful Roger", "items": [
			["MING-ISH VASE", 45000, Vector3(0.9, 2.0, 0.9), Color(0.3, 0.5, 0.9), "vase", 14.0],
			["GENUINE FAKE PAINTING", 30000, Vector3(2.2, 2.4, 0.8), Color(0.25, 0.5, 0.4), "painting", 16.0],
			["EXTREMELY OLD BOX", 20000, Vector3(1.3, 1.1, 1.0), Color(0.55, 0.4, 0.22), "box", 34.0],
			["CAVEMAN'S TV", 60000, Vector3(1.6, 1.8, 0.9), Color(0.7, 0.6, 0.45), "screen", 20.0]]},
	"china": {"name": "GRANDMA'S CHINA SHOP", "floor": Color(0.7, 0.62, 0.55), "wall": Color(0.42, 0.55, 0.6), "trim": Color(0.95, 0.9, 0.84), "light": Color(1.0, 0.92, 0.8),
		"boss": "The Bull", "items": [
			["ENTIRE SHELF OF PLATES", 25000, Vector3(2.4, 2.6, 0.9), Color(0.85, 0.9, 1.0), "shelf", 18.0],
			["GRANDMA'S FAVORITE URN", 50000, Vector3(0.9, 1.9, 0.9), Color(0.95, 0.6, 0.7), "vase", 12.0],
			["GRANDPA'S URN (OCCUPIED)", 70000, Vector3(0.9, 1.9, 0.9), Color(0.4, 0.4, 0.5), "vase", 12.0],
			["TEA SET FOR FORTY", 35000, Vector3(2.0, 2.4, 0.9), Color(0.6, 0.85, 0.75), "shelf", 18.0]]},
	"startup": {"name": "DISRUPTLY HEADQUARTERS", "floor": Color(0.42, 0.44, 0.52), "wall": Color(0.3, 0.32, 0.44), "trim": Color(0.3, 0.9, 0.75), "light": Color(0.8, 0.94, 1.0),
		"boss": "Chief Punching Officer", "items": [
			["SERVER WITH THE BACKUPS", 80000, Vector3(1.3, 2.5, 1.0), Color(0.3, 0.9, 0.6), "screen", 26.0],
			["$9 COFFEE MACHINE", 40000, Vector3(1.3, 1.6, 0.9), Color(0.8, 0.82, 0.88), "box", 26.0],
			["OFFICE FISH, KEVIN", 55000, Vector3(2.2, 2.0, 0.9), Color(0.3, 0.7, 0.95), "tank", 16.0],
			["CEO'S STANDING DESK", 15000, Vector3(2.0, 1.7, 0.9), Color(0.35, 0.65, 1.0), "screen", 22.0]]},
	"warehouse": {"name": "PIER 13 (TOTALLY LEGAL GOODS)", "floor": Color(0.4, 0.38, 0.42), "wall": Color(0.36, 0.3, 0.3), "trim": Color(0.95, 0.55, 0.2), "light": Color(1.0, 0.8, 0.55),
		"boss": "Forklift Frank", "items": [
			["CRATE OF 'FRAGILE'", 20000, Vector3(1.6, 1.5, 1.4), Color(0.72, 0.52, 0.3), "box", 30.0],
			["LOST CITY HALL FILES", 35000, Vector3(2.2, 2.6, 0.9), Color(0.85, 0.75, 0.5), "shelf", 24.0],
			["IMPORTED LOBSTERS", 45000, Vector3(2.2, 1.9, 0.9), Color(0.35, 0.65, 0.8), "tank", 16.0],
			["PALLET OF TELEVISIONS", 60000, Vector3(1.8, 1.9, 1.0), Color(0.55, 0.65, 1.0), "screen", 22.0]]},
}

var theme := {}
var mission := {}
var hero: Hero
var district: District
var deposit := 250000
var spent := 0
var enemies: Array[Enemy] = []
var boss: Enemy
var items: Array[Breakable] = []
var done := false
var entry := Vector3.ZERO
var exit_pos := Vector3.ZERO
var rooms := 3
var _back := Vector3.ZERO
var _rng := RandomNumberGenerator.new()


func open(h: Hero, d: District, m: Dictionary) -> void:
	hero = h
	district = d
	mission = m
	_rng.seed = hash(str(m.get("id", "site")))
	theme = THEMES.get(m.get("theme", ""), THEMES["museum"])
	rooms = 3 if Game.level < 6 else 4
	deposit = int(m.get("deposit", 250000))
	global_position = AT
	_back = hero.global_position
	for i in rooms:
		_room(i)
	entry = AT + Vector3(-ROOM.x * 0.5 + 7.8, 0.2, 0.0)
	exit_pos = AT + Vector3(-ROOM.x * 0.5 + 1.0, 0.0, 0.0)
	_door_frame(Vector3(-ROOM.x * 0.5 + 0.02, 0, 0), Color(0.45, 1.0, 0.6), "WAY OUT")
	_go(entry, -PI * 0.5)


## Moves the hero in or out without their fall, flight or old target coming along.
func _go(to: Vector3, yaw: float) -> void:
	hero.flying = false
	hero.velocity = Vector3.ZERO
	hero.global_position = to
	hero._last_safe = to
	hero._yaw = yaw
	hero._pitch = -0.12
	hero.target = null
	hero.reset_physics_interpolation()


func _solid(size: Vector3, pos: Vector3, color: Color, surface := 0) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = Combat.WORLD
	b.collision_mask = 0
	b.position = pos
	add_child(b)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	var mi := Comic.box(b, size, color, Vector3.ZERO, false)
	if surface > 0:
		Comic.textured(mi, surface)


func _room(i: int) -> void:
	var x := i * ROOM.x
	var wall: Color = theme["wall"]
	var trim: Color = theme["trim"]
	var h := ROOM.y
	_solid(Vector3(ROOM.x, 1.0, ROOM.z + 2.0), Vector3(x, -0.5, 0), theme["floor"], 2)
	_solid(Vector3(ROOM.x, 1.0, ROOM.z + 2.0), Vector3(x, h + 0.5, 0), wall.darkened(0.3))
	for s in [-1.0, 1.0]:
		_solid(Vector3(ROOM.x, h, 1.0), Vector3(x, h * 0.5, s * (ROOM.z * 0.5 + 0.5)), wall, 1)
	# The wall into this room, with a doorway unless it's the first one.
	var wx := x - ROOM.x * 0.5
	if i == 0:
		_solid(Vector3(1.0, h, ROOM.z), Vector3(wx - 0.5, h * 0.5, 0), wall, 1)
	else:
		var side := (ROOM.z - DOOR) * 0.5
		for s in [-1.0, 1.0]:
			_solid(Vector3(0.8, h, side), Vector3(wx, h * 0.5, s * (DOOR * 0.5 + side * 0.5)), wall, 1)
		_solid(Vector3(0.8, h - 4.4, DOOR), Vector3(wx, 4.4 + (h - 4.4) * 0.5, 0), wall, 1)
	if i == rooms - 1:
		_solid(Vector3(1.0, h, ROOM.z), Vector3(x + ROOM.x * 0.5 + 0.5, h * 0.5, 0), wall, 1)
	var bits: Array = []
	for s in [-1.0, 1.0]:
		bits.append({"size": Vector3(ROOM.x - 0.8, 0.35, 0.12), "pos": Vector3(x, 0.18, s * (ROOM.z * 0.5 - 0.06)), "color": trim.darkened(0.3)})
		bits.append({"size": Vector3(ROOM.x - 0.8, 0.22, 0.12), "pos": Vector3(x, h - 1.4, s * (ROOM.z * 0.5 - 0.06)), "color": trim})
		for k in 2:
			var px := x + (k - 0.5) * ROOM.x * 0.5
			bits.append({"size": Vector3(4.5, 0.18, 0.5), "pos": Vector3(px, h - 0.12, s * 4.2), "color": theme["light"], "glow": 1.3})
	Comic.merged(self, bits, false)
	for k in 2:
		var l := OmniLight3D.new()
		l.position = Vector3(x + (k - 0.5) * ROOM.x * 0.5, h - 1.6, 0)
		l.light_color = theme["light"]
		l.light_energy = 1.25
		l.omni_range = 16.0
		l.omni_attenuation = 0.9
		add_child(l)
	_stuff(i)
	_crew(i)


## Expensive things, mostly along the walls, with a couple right where the fighting happens.
func _stuff(i: int) -> void:
	var x := i * ROOM.x
	var list: Array = theme["items"]
	var spots: Array[Vector3] = []
	for s in [-1.0, 1.0]:
		for k in 5:
			spots.append(Vector3(x + (k - 2) * 4.2, 0, s * (ROOM.z * 0.5 - 1.5)))
	spots.append(Vector3(x - 3.0, 0, -3.6))
	spots.append(Vector3(x + 4.0, 0, 3.8))
	for p in spots:
		if _rng.randf() < 0.22:
			continue
		var it: Array = list[_rng.randi_range(0, list.size() - 1)]
		var b := Breakable.new()
		add_child(b)
		b.position = p
		b.rotation.y = 0.0 if p.z < 0.0 else PI
		b.setup(it[0], it[1], it[2], it[3], it[4], it[5])
		b.smashed.connect(_on_smashed.bind(b))
		items.append(b)


func _crew(i: int) -> void:
	var last := i == rooms - 1
	var kinds: Array = []
	if last:
		kinds = ["brute", "thug", "gunner"]
	else:
		kinds = ["thug", "thug", "gunner"] if i > 0 else ["thug", "thug"]
	if Game.level >= 8:
		kinds.append("thug")
	kinds.append_array(["thug"] if hero.get_tree().get_nodes_in_group("teammates").size() > 0 else [])
	var crew: Array = []
	for k in kinds.size():
		var e := Enemy.new()
		var is_boss: bool = last and k == 0
		e.setup(kinds[k], hero, district, 2.4 if is_boss else 1.0)
		e.loiter = true
		e.local_only = true
		e.aggro = false
		e.notice = 9.5
		add_child(e)
		var p := AT + Vector3(i * ROOM.x + 6.5 + (k % 2) * 3.0, 0.3, (k - kinds.size() * 0.5 + 0.5) * 2.8)
		e.global_position = p
		e._home = p
		if is_boss:
			boss = e
			e.display_name = theme["boss"]
			e.died.connect(func(_e: Enemy) -> void: _win())
		crew.append(e)
		enemies.append(e)
	for e in crew:
		e.crew = crew


func _door_frame(pos: Vector3, color: Color, text: String) -> void:
	SiteDoor.frame(self, pos, PI * 0.5, color, text)


func _on_smashed(cost: int, item: String, mine: bool, b: Breakable) -> void:
	var at := b.global_position + Vector3.UP * 2.6
	if not mine:
		Comic.sfx(get_tree(), at, "THAT ONE'S ON THEM", Color(0.7, 0.9, 1.0), 60)
		return
	Rpg.tally("smashed", 1)
	if Rpg.insured_t > 0.0:
		Comic.sfx(get_tree(), at, "COVERED!", Color(0.6, 0.88, 1.0), 80)
		return
	spent += cost
	Rpg._since_broke = 0.0
	Comic.sfx(get_tree(), at, "-%s  %s" % [Game.money(cost), item], Color(1.0, 0.45, 0.35), 64)
	deposit_changed.emit(spent, deposit)


func left_fraction() -> float:
	return clampf(1.0 - float(spent) / maxf(1.0, deposit), 0.0, 1.0)


static func grade(spent_now: int, deposit_now: int) -> Array:
	var f := 1.0 - float(spent_now) / maxf(1.0, deposit_now)
	if spent_now <= 0:
		return ["S", "NOT A SCRATCH!"]
	if f >= 0.7:
		return ["A", "PRETTY TIDY!"]
	if f >= 0.35:
		return ["B", "COULD BE WORSE"]
	if f >= 0.0:
		return ["C", "THEY'LL NEED A MOP"]
	return ["F", "YOU OWE THEM MONEY"]


func _win() -> void:
	if done:
		return
	done = true
	# The rest lose their nerve when the boss goes down.
	for e in enemies:
		if is_instance_valid(e) and not e.dead:
			e.last_slot = -1
			e._die(false)
	var g := grade(spent, deposit)
	var over := maxi(0, spent - deposit)
	if over > 0:
		Rpg.add_debt(over, "damages at %s" % String(theme["name"]).capitalize())
	var result := {"grade": g[0], "text": g[1], "spent": spent, "deposit": deposit, "over": over, "left": left_fraction()}
	mission["clout"] = int(round(int(mission["clout"]) * (0.4 + 1.6 * left_fraction())))
	if g[0] == "S":
		mission["rarity"] = "epic" if Game.level >= 10 else "rare"
		Rpg.tally("spotless", 1)
	mission["done"] = ""
	Rpg.notify_site(mission)
	finished.emit(result)


## Back out onto the street.
func leave() -> void:
	if not done and spent > 0:
		# Walking out early: you still pay for what you broke.
		Rpg.add_debt(spent, "a job you walked out on")
	set_physics_process(false)
	_go(_back + Vector3.UP * 0.3, hero._yaw)
	left.emit()
	queue_free()


func _physics_process(_delta: float) -> void:
	if hero == null or not is_instance_valid(hero) or hero.tumbling:
		return
	# Blinked through a wall? Come back in.
	var p := hero.global_position - AT
	if p.x < -ROOM.x * 0.5 - 1.5 or p.x > ROOM.x * (rooms - 0.5) + 1.5 or absf(p.z) > ROOM.z * 0.5 + 1.5 or p.y < -2.0 or p.y > ROOM.y + 1.0:
		_go(entry, -PI * 0.5)


func at_exit() -> bool:
	return hero.global_position.distance_to(exit_pos) < 4.0 or (done and boss_room_exit().distance_to(hero.global_position) < 4.0)


## Once the job's done, a second way out opens at the back.
func boss_room_exit() -> Vector3:
	return AT + Vector3(ROOM.x * (rooms - 0.5) - 1.0, 0, 0)


func open_back_door() -> void:
	SiteDoor.frame(self, Vector3(ROOM.x * (rooms - 0.5) - 0.02, 0, 0), -PI * 0.5, Color(0.45, 1.0, 0.6), "WAY OUT")
