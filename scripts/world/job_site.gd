class_name JobSite
extends Node3D
## An indoor mission: a few rooms full of villains and, unfortunately, full of somebody's
## very expensive things. You put down a security deposit at the door. What YOU break comes
## out of it, what's left becomes your bonus, and anything past it goes on your City Debt.
## Four kinds: beat the boss, untie the hostages, defuse the bombs, or grab something and
## get out before the roof comes down. The rooms turn corners, differently every time.
## It's built far away from the city and taken down when you leave.

signal finished(result: Dictionary)
signal left
signal deposit_changed(spent: int, deposit: int)

const ROOM := Vector3(24.0, 7.5, 19.0)
const DOOR := 5.0
const AT := Vector3(4000.0, 0.0, 0.0)

## item: [name, price, size, color, shape, toughness]
const THEMES := {
	"museum": {"gang": "encore", "loot": "THE CURSED SPOON", "name": "MUSEUM OF VERY OLD THINGS", "floor": Color(0.62, 0.5, 0.42), "wall": Color(0.45, 0.22, 0.26), "trim": Color(0.85, 0.68, 0.3), "light": Color(1.0, 0.86, 0.66),
		"boss": "Artful Roger", "items": [
			["MING-ISH VASE", 45000, Vector3(0.9, 2.0, 0.9), Color(0.3, 0.5, 0.9), "vase", 14.0],
			["GENUINE FAKE PAINTING", 30000, Vector3(2.2, 2.4, 0.8), Color(0.25, 0.5, 0.4), "painting", 16.0],
			["EXTREMELY OLD BOX", 20000, Vector3(1.3, 1.1, 1.0), Color(0.55, 0.4, 0.22), "box", 34.0],
			["CAVEMAN'S TV", 60000, Vector3(1.6, 1.8, 0.9), Color(0.7, 0.6, 0.45), "screen", 20.0]]},
	"china": {"gang": "repo", "loot": "GRANDMA'S SECRET RECIPE", "name": "GRANDMA'S CHINA SHOP", "floor": Color(0.7, 0.62, 0.55), "wall": Color(0.42, 0.55, 0.6), "trim": Color(0.95, 0.9, 0.84), "light": Color(1.0, 0.92, 0.8),
		"boss": "The Bull", "items": [
			["ENTIRE SHELF OF PLATES", 25000, Vector3(2.4, 2.6, 0.9), Color(0.85, 0.9, 1.0), "shelf", 18.0],
			["GRANDMA'S FAVORITE URN", 50000, Vector3(0.9, 1.9, 0.9), Color(0.95, 0.6, 0.7), "vase", 12.0],
			["GRANDPA'S URN (OCCUPIED)", 70000, Vector3(0.9, 1.9, 0.9), Color(0.4, 0.4, 0.5), "vase", 12.0],
			["TEA SET FOR FORTY", 35000, Vector3(2.0, 2.4, 0.9), Color(0.6, 0.85, 0.75), "shelf", 18.0]]},
	"startup": {"gang": "static", "loot": "THE ONLY COPY OF THE CODE", "name": "DISRUPTLY HEADQUARTERS", "floor": Color(0.42, 0.44, 0.52), "wall": Color(0.3, 0.32, 0.44), "trim": Color(0.3, 0.9, 0.75), "light": Color(0.8, 0.94, 1.0),
		"boss": "Chief Punching Officer", "items": [
			["SERVER WITH THE BACKUPS", 80000, Vector3(1.3, 2.5, 1.0), Color(0.3, 0.9, 0.6), "screen", 26.0],
			["$9 COFFEE MACHINE", 40000, Vector3(1.3, 1.6, 0.9), Color(0.8, 0.82, 0.88), "box", 26.0],
			["OFFICE FISH, KEVIN", 55000, Vector3(2.2, 2.0, 0.9), Color(0.3, 0.7, 0.95), "tank", 16.0],
			["CEO'S STANDING DESK", 15000, Vector3(2.0, 1.7, 0.9), Color(0.35, 0.65, 1.0), "screen", 22.0]]},
	"warehouse": {"gang": "red_hand", "loot": "THE REAL ACCOUNT BOOKS", "name": "PIER 13 (TOTALLY LEGAL GOODS)", "floor": Color(0.4, 0.38, 0.42), "wall": Color(0.36, 0.3, 0.3), "trim": Color(0.95, 0.55, 0.2), "light": Color(1.0, 0.8, 0.55),
		"boss": "Forklift Frank", "items": [
			["CRATE OF 'FRAGILE'", 20000, Vector3(1.6, 1.5, 1.4), Color(0.72, 0.52, 0.3), "box", 30.0],
			["LOST CITY HALL FILES", 35000, Vector3(2.2, 2.6, 0.9), Color(0.85, 0.75, 0.5), "shelf", 24.0],
			["IMPORTED LOBSTERS", 45000, Vector3(2.2, 1.9, 0.9), Color(0.35, 0.65, 0.8), "tank", 16.0],
			["PALLET OF TELEVISIONS", 60000, Vector3(1.8, 1.9, 1.0), Color(0.55, 0.65, 1.0), "screen", 22.0]]},
	"bank": {"gang": "moles", "loot": "SOMEBODY'S DEPOSIT BOX", "name": "FIRST BANK OF TRUST US", "floor": Color(0.55, 0.52, 0.5), "wall": Color(0.3, 0.4, 0.36), "trim": Color(0.9, 0.75, 0.35), "light": Color(1.0, 0.94, 0.78),
		"boss": "Dig Doug Senior", "items": [
			["MARBLE BUST OF THE FOUNDER", 50000, Vector3(1.0, 2.1, 1.0), Color(0.9, 0.88, 0.84), "vase", 26.0],
			["CASH MACHINE", 45000, Vector3(1.2, 2.2, 0.9), Color(0.35, 0.75, 0.6), "screen", 26.0],
			["WALL OF MORTGAGES", 30000, Vector3(2.2, 2.6, 0.9), Color(0.9, 0.86, 0.7), "shelf", 20.0],
			["PEN ON A LITTLE CHAIN", 15000, Vector3(1.5, 1.2, 0.9), Color(0.5, 0.34, 0.2), "box", 30.0]]},
	"lab": {"gang": "static", "loot": "THE THING IN THE JAR", "name": "DEFINITELY SAFE LABORATORIES", "floor": Color(0.62, 0.66, 0.72), "wall": Color(0.5, 0.58, 0.66), "trim": Color(0.6, 1.0, 0.4), "light": Color(0.86, 1.0, 0.95),
		"boss": "Professor Rerun", "items": [
			["BIG TANK OF GOO", 60000, Vector3(1.6, 2.4, 1.2), Color(0.5, 1.0, 0.4), "tank", 16.0],
			["VERY EXPENSIVE MICROSCOPE", 45000, Vector3(1.2, 1.6, 0.9), Color(0.8, 0.85, 0.92), "box", 20.0],
			["SUPERCOMPUTER (IT'S OK)", 80000, Vector3(1.6, 2.5, 1.0), Color(0.4, 0.8, 1.0), "screen", 26.0],
			["SAMPLES. DO NOT LICK", 25000, Vector3(2.2, 2.4, 0.9), Color(0.9, 0.7, 1.0), "shelf", 18.0]]},
}

## Where a failing report card gets you. Everyone in here was put here by you.
const JAIL := {"gang": "red_hand", "loot": "", "name": "MUTANT CITY JAIL", "floor": Color(0.5, 0.5, 0.54), "wall": Color(0.42, 0.45, 0.5), "trim": Color(1.0, 0.55, 0.15), "light": Color(0.88, 0.95, 1.0),
	"boss": "", "items": [
		["THE GOOD BUNK", 1, Vector3(2.2, 2.1, 0.9), Color(0.5, 0.6, 0.75), "shelf", 24.0],
		["THE ONE TV", 1, Vector3(1.6, 1.9, 0.9), Color(0.55, 0.65, 1.0), "screen", 22.0],
		["WARDEN'S BONSAI", 1, Vector3(0.9, 1.9, 0.9), Color(0.3, 0.62, 0.35), "vase", 14.0],
		["VENDING MACHINE (EMPTY)", 1, Vector3(1.3, 2.2, 0.9), Color(0.9, 0.35, 0.3), "box", 30.0]]}
## [what it says over it, what you do, the sound you make, how it looks]
const CHORES := [
	["MOP", "MOP THE FLOOR", "SQUEAK SQUEAK", "bucket"], ["POTATOES", "PEEL 400 POTATOES", "ONLY 396 TO GO", "bucket"],
	["LAUNDRY", "FOLD VILLAIN CAPES", "SO MANY CAPES", "table"], ["LICENSE PLATES", "STAMP LICENSE PLATES", "KA-CHUNK", "table"],
	["THE BIG POT", "SCRUB THE BIG POT", "SCRUB SCRUB", "bucket"], ["APOLOGY LETTER", "WRITE \"SORRY ABOUT THE BUS\"", "SORRY ABOUT THE BUS", "table"],
	["WARDEN'S CAT", "BRUSH THE WARDEN'S CAT", "HSSSS!", "table"], ["GROUP THERAPY", "SHARE YOUR FEELINGS", "I BREAK WALLS WHEN I'M SAD", "table"],
]

## What you're there to do. The title and orders in Rpg come from the same keys.
const KINDS := ["boss", "hostages", "bombs", "escape"]
const REACH := 2.8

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
var kind := "boss"
var gang := "red_hand"
## Room positions on a grid, in the order you walk through them.
var cells: Array[Vector2i] = []
## What's left to do: {type, node, pos, need, hold, done, label}.
var goals: Array[Dictionary] = []
## Seconds left on the bombs, or until the building comes down. 0 when nothing's ticking.
var clock := 0.0
var clock_full := 0.0
## The getaway is on.
var collapsing := false
var prompt := ""
var prompt_frac := 0.0
var _chunk_t := 0.0
var _beep := 0.0
var _hurt_hp := 0.0
var _back := Vector3.ZERO
var _rng := RandomNumberGenerator.new()


func open(h: Hero, d: District, m: Dictionary) -> void:
	hero = h
	district = d
	mission = m
	_rng.seed = hash(str(m.get("id", "site")))
	theme = JAIL if m.get("kind", "") == "jail" else THEMES.get(m.get("theme", ""), THEMES["museum"])
	rooms = 3 if Game.level < 6 or m.get("kind", "") == "jail" else 4
	deposit = int(m.get("deposit", 250000))
	kind = m.get("kind", "boss")
	gang = theme["gang"]
	global_position = AT
	_back = hero.global_position
	exit_pos = AT + Vector3(-ROOM.x * 0.5 + 1.0, 0.0, 0.0)
	_plan()
	for i in rooms:
		_room(i)
	_goals()
	_hurt_hp = hero.hp
	entry = AT + Vector3(-ROOM.x * 0.5 + 7.8, 0.2, 0.0)
	_door_frame(Vector3(-ROOM.x * 0.5 + 0.42, 0, 0), Color(0.45, 1.0, 0.6), "WAY OUT" if kind != "jail" else "LOCKED (MOSTLY)")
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


## Lays the rooms out: always starting to the right, then turning wherever it likes.
func _plan() -> void:
	cells = [Vector2i.ZERO]
	while cells.size() < rooms:
		var c := cells[-1]
		var ways: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		var w := ways[_rng.randi_range(0, 2)]
		if not cells.has(c + w):
			cells.append(c + w)


func center(i: int) -> Vector3:
	return Vector3(cells[i].x * ROOM.x, 0, cells[i].y * ROOM.z)


## Whether room i has a doorway on this side.
func _open_side(i: int, side: Vector2i) -> bool:
	return (i > 0 and cells[i - 1] == cells[i] + side) or (i < rooms - 1 and cells[i + 1] == cells[i] + side)


func _room(i: int) -> void:
	var c := center(i)
	var x := c.x
	var wall: Color = theme["wall"]
	var trim: Color = theme["trim"]
	var h := ROOM.y
	_solid(Vector3(ROOM.x, 1.0, ROOM.z), c + Vector3(0, -0.5, 0), theme["floor"], 2)
	_solid(Vector3(ROOM.x, 1.0, ROOM.z), c + Vector3(0, h + 0.5, 0), wall.darkened(0.3))
	for side in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		# A wall shared with the room before this one is already standing.
		if i > 0 and cells[i - 1] == cells[i] + side:
			continue
		_wall(c, side, _open_side(i, side), wall)
	var bits: Array = []
	for s in [-1.0, 1.0]:
		if not _open_side(i, Vector2i(0, int(s))):
			bits.append({"size": Vector3(ROOM.x - 0.8, 0.35, 0.12), "pos": c + Vector3(0, 0.18, s * (ROOM.z * 0.5 - 0.46)), "color": trim.darkened(0.3)})
		bits.append({"size": Vector3(ROOM.x - 0.8, 0.22, 0.12), "pos": c + Vector3(0, h - 1.4, s * (ROOM.z * 0.5 - 0.46)), "color": trim})
		for k in 2:
			var px := (k - 0.5) * ROOM.x * 0.5
			bits.append({"size": Vector3(4.5, 0.18, 0.5), "pos": c + Vector3(px, h - 0.12, s * 4.2), "color": theme["light"], "glow": 1.3})
	Comic.merged(self, bits, false)
	for k in 2:
		var l := OmniLight3D.new()
		l.position = c + Vector3((k - 0.5) * ROOM.x * 0.5, h - 1.6, 0)
		l.light_color = theme["light"]
		l.light_energy = 1.25
		l.omni_range = 16.0
		l.omni_attenuation = 0.9
		add_child(l)
	_shape(i)
	_stuff(i)
	_crew(i)


## One wall, with a doorway in the middle if there's a room behind it.
func _wall(c: Vector3, side: Vector2i, door: bool, color: Color) -> void:
	var h := ROOM.y
	var along := ROOM.z if side.x != 0 else ROOM.x
	var at := c + Vector3(side.x * ROOM.x * 0.5, 0, side.y * ROOM.z * 0.5)
	var dir := Vector3(0, 0, 1) if side.x != 0 else Vector3(1, 0, 0)
	var thick := Vector3.ONE * 0.8 - dir * 0.8
	thick.y = 0.0
	if not door:
		_solid(thick + dir * along + Vector3(0, h, 0), at + Vector3(0, h * 0.5, 0), color, 1)
		return
	var part := (along - DOOR) * 0.5
	for s in [-1.0, 1.0]:
		_solid(thick + dir * part + Vector3(0, h, 0), at + dir * s * (DOOR * 0.5 + part * 0.5) + Vector3(0, h * 0.5, 0), color, 1)
	_solid(thick + dir * DOOR + Vector3(0, h - 4.4, 0), at + Vector3(0, 4.4 + (h - 4.4) * 0.5, 0), color, 1)
	Comic.merged(self, [
		{"size": thick * 1.25 + dir * 0.3 + Vector3(0, 4.4, 0), "pos": at - dir * DOOR * 0.5 + Vector3(0, 2.2, 0), "color": theme["trim"]},
		{"size": thick * 1.25 + dir * 0.3 + Vector3(0, 4.4, 0), "pos": at + dir * DOOR * 0.5 + Vector3(0, 2.2, 0), "color": theme["trim"]},
		{"size": thick * 1.25 + dir * (DOOR + 0.3) + Vector3(0, 0.3, 0), "pos": at + Vector3(0, 4.4, 0), "color": theme["trim"]}], false)


## What breaks up the middle of the room: pillars, counters, or nothing.
func _shape(i: int) -> void:
	var c := center(i)
	var col: Color = (theme["wall"] as Color).lightened(0.14)
	match _rng.randi_range(0, 3):
		0:
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					_solid(Vector3(1.1, ROOM.y, 1.1), c + Vector3(sx * 5.6, ROOM.y * 0.5, sz * 5.0), col, 1)
		1:
			for sz in [-1.0, 1.0]:
				_solid(Vector3(3.6, 1.05, 0.8), c + Vector3(0.5, 0.52, sz * 4.8), theme["trim"], 0)
		2:
			for sz in [-1.0, 1.0]:
				_solid(Vector3(0.7, ROOM.y, 4.2), c + Vector3(0.8, ROOM.y * 0.5, sz * (ROOM.z * 0.5 - 2.3)), col, 1)


## Expensive things, mostly along the walls, with a couple right where the fighting happens.
func _stuff(i: int) -> void:
	var c := center(i)
	var list: Array = theme["items"]
	var spots: Array[Vector3] = []
	for s in [-1.0, 1.0]:
		for k in 5:
			if k == 2 and _open_side(i, Vector2i(0, int(s))):
				continue
			spots.append(Vector3((k - 2) * 4.2, 0, s * (ROOM.z * 0.5 - 1.6)))
	spots.append(Vector3(-3.0, 0, -3.0))
	spots.append(Vector3(4.0, 0, 2.6))
	for p in spots:
		if _rng.randf() < 0.22:
			continue
		var it: Array = list[_rng.randi_range(0, list.size() - 1)]
		var b := Breakable.new()
		add_child(b)
		b.position = c + p
		b.set_meta("room", i)
		b.rotation.y = 0.0 if p.z < 0.0 else PI
		b.setup(it[0], it[1], it[2], it[3], it[4], it[5])
		b.smashed.connect(_on_smashed.bind(b))
		items.append(b)


## The other guests. Most of them mind their own business. Somebody in each room doesn't.
func _inmates(i: int) -> void:
	var known: Array = Rpg.jail.duplicate()
	for k in 4:
		var e := Enemy.new()
		e.gang = Gangs.LIST.keys()[_rng.randi_range(0, Gangs.LIST.size() - 1)]
		e.setup("brute" if k == 3 and i == rooms - 1 else "thug", hero, district)
		e.loiter = true
		e.local_only = true
		e.aggro = false
		# Only one holds a grudge, and only if you get close.
		e.notice = 6.0 if k == 0 else 0.0
		add_child(e)
		var p := AT + center(i) + Vector3(-1.0 + k * 2.6, 0.3, (k % 2 - 0.5) * 6.4)
		e.global_position = p
		e._home = p
		if k == 0 and i < known.size():
			e.display_name = "%s's Cellmate" % known[i]
		e.crew = [e]
		enemies.append(e)


func _chore(i: int) -> void:
	var used := goals.map(func(g: Dictionary) -> int: return int(g.get("chore", -1)))
	var free: Array = range(CHORES.size()).filter(func(k: int) -> bool: return not used.has(k))
	var which: int = free[_rng.randi_range(0, free.size() - 1)] if not free.is_empty() else 0
	var n := Node3D.new()
	add_child(n)
	# Somewhere in the room that isn't on top of another chore.
	var spots := [Vector3(9.0, 0, 4.9), Vector3(9.0, 0, -4.9), Vector3(-6.0, 0, 4.6), Vector3(-6.0, 0, -4.6), Vector3(2.0, 0, 6.3), Vector3(2.0, 0, -6.3)]
	for q in spots:
		n.position = center(i) + q
		var at := n.global_position
		if goals.all(func(g: Dictionary) -> bool: return (g["pos"] as Vector3).distance_to(at) > 4.0):
			break
	var wood := Color(0.55, 0.4, 0.28)
	if CHORES[which][3] == "bucket":
		Comic.merged(n, [{"size": Vector3(0.8, 0.7, 0.8), "pos": Vector3(0, 0.35, 0), "color": Color(0.35, 0.6, 0.85)}, {"size": Vector3(0.66, 0.04, 0.66), "pos": Vector3(0, 0.71, 0), "color": Color(0.7, 0.9, 1.0)},
			{"size": Vector3(0.09, 1.7, 0.09), "pos": Vector3(0.3, 1.0, 0.1), "color": wood, "rot": Vector3(0.1, 0, -0.18)}], false)
	else:
		Comic.merged(n, [{"size": Vector3(1.9, 0.12, 1.0), "pos": Vector3(0, 0.95, 0), "color": wood}, {"size": Vector3(0.14, 0.9, 0.8), "pos": Vector3(-0.8, 0.45, 0), "color": wood.darkened(0.3)},
			{"size": Vector3(0.14, 0.9, 0.8), "pos": Vector3(0.8, 0.45, 0), "color": wood.darkened(0.3)}, {"size": Vector3(0.6, 0.3, 0.5), "pos": Vector3(-0.35, 1.15, 0), "color": Color(1.0, 0.6, 0.2)},
			{"size": Vector3(0.5, 0.18, 0.4), "pos": Vector3(0.4, 1.1, 0), "color": Color(0.95, 0.93, 0.85)}], false)
	_add_goal("chore", n, 3.2, "CHORE: " + str(CHORES[which][0]), Color(1.0, 0.75, 0.35), 2.4)
	goals[-1]["chore"] = which
	goals[-1]["room"] = i


## Goals that have to be done. (Breaking out is more of a suggestion.)
func _must() -> Array:
	return goals.filter(func(g: Dictionary) -> bool: return g["type"] != "breakout")


## Through the front wall, then. You'll be paying for that wall.
func _break_out() -> void:
	done = true
	Game.career["sentence"] = 0
	Game.save_career()
	Sound.play("collapse")
	Comic.burst(get_tree(), exit_pos + Vector3.UP * 2.0, theme["wall"], 60, 12.0, 0.7, 1.0)
	leave()
	hero.shake(1.0)
	Comic.sfx(get_tree(), hero.global_position + Vector3.UP * 3.0, "KRAAASH!", Color(1.0, 0.6, 0.3), 190)
	var y := YearBook.year()
	y["damage"] = int(y["damage"]) + 2000000
	Game.cause_damage(500000, 40.0, hero.global_position, "jail wall")
	Game.headline.emit("GAZETTE: HERO ESCAPES JAIL THROUGH JAIL")


func _crew(i: int) -> void:
	if kind == "jail":
		_inmates(i)
		return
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
		e.gang = gang
		e.setup(kinds[k], hero, district, 2.4 if is_boss else 1.0)
		e.loiter = true
		e.local_only = true
		e.aggro = false
		e.notice = 9.5
		add_child(e)
		var p := AT + center(i) + Vector3(5.5 + (k % 2) * 3.0, 0.3, (k - kinds.size() * 0.5 + 0.5) * 2.4)
		e.global_position = p
		e._home = p
		if is_boss:
			boss = e
			e.display_name = theme["boss"]
			if kind == "boss":
				e.died.connect(func(_e: Enemy) -> void: _win())
		crew.append(e)
		enemies.append(e)
	for e in crew:
		e.crew = crew


# --- Things to do -----------------------------------------------------------------------

func _goals() -> void:
	match kind:
		"hostages":
			for i in rooms:
				_hostage(i)
		"bombs":
			for i in rooms:
				_bomb(i)
			clock = 30.0 + 26.0 * rooms
			clock_full = clock
		"escape":
			_loot()
		"jail":
			for k in int(mission.get("chores", 5)):
				_chore(k % rooms)
			var n := Node3D.new()
			add_child(n)
			n.global_position = exit_pos
			_add_goal("breakout", n, 4.0, "", Color(1.0, 0.5, 0.4), 3.4)


func _add_goal(type: String, node: Node3D, need: float, text: String, color: Color, high: float) -> void:
	var l := Label3D.new()
	l.text = text
	l.font = Comic.font()
	l.font_size = 72
	l.outline_size = 20
	l.outline_modulate = Comic.INK
	l.modulate = color
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.pixel_size = 0.008
	l.position.y = high
	node.add_child(l)
	goals.append({"type": type, "node": node, "pos": node.global_position, "need": need, "hold": 0.0, "done": false, "label": l})


func _corner(i: int) -> Vector3:
	return center(i) + Vector3(9.0, 0, (1.0 if _rng.randf() < 0.5 else -1.0) * 4.9)


func _hostage(i: int) -> void:
	var c := Civilian.new()
	add_child(c)
	c.global_position = AT + _corner(i) + Vector3.UP * 0.05
	c.setup(_rng, false)
	c.tied = true
	c.avatar.play("idle", 0.0)
	c.avatar.rotation.y = -PI * 0.5
	var ropes: Array = []
	for k in 3:
		ropes.append({"size": Vector3(0.62, 0.07, 0.46), "pos": Vector3(0, 0.98 + k * 0.16, 0), "color": Color(0.85, 0.68, 0.4)})
	var r := Comic.merged(c, ropes, false)
	c.rescued.connect(func() -> void:
		if is_instance_valid(r):
			r.queue_free())
	c.struck.connect(_on_hostage_hit.bind(c))
	_add_goal("hostage", c, 1.8, "HOSTAGE", Color(1.0, 0.95, 0.6), 2.5)


## You hit the person you came to save. There's a price for that too.
func _on_hostage_hit(c: Civilian) -> void:
	if done or c.saved:
		return
	spent += 40000
	Rpg._since_broke = 0.0
	Comic.sfx(get_tree(), c.global_position + Vector3.UP * 2.8, "-%s  THE HOSTAGE" % Game.money(40000), Color(1.0, 0.45, 0.35), 72)
	deposit_changed.emit(spent, deposit)


func _bomb(i: int) -> void:
	var n := Node3D.new()
	add_child(n)
	n.position = _corner(i)
	n.set_meta("room", i)
	Comic.merged(n, [
		{"size": Vector3(1.1, 0.7, 0.8), "pos": Vector3(0, 0.35, 0), "color": Color(0.24, 0.24, 0.32)},
		{"size": Vector3(0.28, 0.9, 0.28), "pos": Vector3(-0.32, 0.95, 0), "color": Color(0.95, 0.25, 0.2)},
		{"size": Vector3(0.28, 0.9, 0.28), "pos": Vector3(0, 0.95, 0), "color": Color(0.95, 0.25, 0.2)},
		{"size": Vector3(0.28, 0.9, 0.28), "pos": Vector3(0.32, 0.95, 0), "color": Color(0.95, 0.25, 0.2)},
		{"size": Vector3(1.0, 0.14, 0.36), "pos": Vector3(0, 0.95, 0), "color": Color(0.95, 0.85, 0.3)},
		{"size": Vector3(0.6, 0.3, 0.06), "pos": Vector3(0, 0.4, 0.42), "color": Color(1.0, 0.3, 0.2), "glow": 1.6}], false)
	_add_goal("bomb", n, 2.4, "BOMB", Color(1.0, 0.45, 0.3), 2.1)


func _loot() -> void:
	var n := Node3D.new()
	add_child(n)
	n.position = center(rooms - 1) + Vector3(9.4, 0, 0)
	Comic.merged(n, [
		{"size": Vector3(1.2, 1.0, 1.2), "pos": Vector3(0, 0.5, 0), "color": theme["trim"]},
		{"size": Vector3(1.4, 0.12, 1.4), "pos": Vector3(0, 1.05, 0), "color": (theme["trim"] as Color).lightened(0.3)}], false)
	var it := Comic.merged(n, [
		{"size": Vector3(0.6, 0.6, 0.6), "pos": Vector3(0, 1.5, 0), "color": Color(1.0, 0.85, 0.3), "glow": 0.9, "rot": Vector3(0, 0.7, 0)}], false)
	n.set_meta("item", it)
	_add_goal("loot", n, 1.2, theme["loot"], Color(1.0, 0.85, 0.35), 2.6)


func goals_left() -> int:
	return _must().filter(func(g: Dictionary) -> bool: return not g["done"]).size()


## The closest thing still to do ({} when there's nothing).
func next_goal() -> Dictionary:
	var best := {}
	for g in goals:
		if g["type"] == "breakout" and (g["pos"] as Vector3).distance_to(hero.global_position) > REACH:
			continue
		if not g["done"] and (best.is_empty() or (g["pos"] as Vector3).distance_to(hero.global_position) < (best["pos"] as Vector3).distance_to(hero.global_position)):
			best = g
	return best


## Your orders in one line, for the box in the corner.
func orders() -> String:
	if done:
		return "All done. Find the way out."
	if collapsing:
		return "GET OUT! GET OUT! GET OUT!"
	match kind:
		"hostages":
			return "Untie the hostages: %d left" % goals_left()
		"bombs":
			return "Defuse the bombs: %d left" % goals_left()
		"escape":
			return "Grab %s" % String(theme["loot"]).capitalize()
		"jail":
			return "Do your chores: %d left" % goals_left()
	return "Beat %s" % theme["boss"]


## Where to go next, or ZERO.
func waypoint() -> Vector3:
	if collapsing:
		return exit_pos
	if done:
		return exit_pos if _failed or kind == "escape" else boss_room_exit()
	if kind == "boss":
		return boss.global_position if is_instance_valid(boss) else Vector3.ZERO
	var g := next_goal()
	return g["pos"] if not g.is_empty() else Vector3.ZERO


var _failed := false


func _work(delta: float) -> void:
	prompt = ""
	prompt_frac = 0.0
	# A hit breaks your concentration: clear the room first, or be quick.
	if hero.hp < _hurt_hp - 0.5:
		for g in goals:
			if not g["done"] and g["hold"] > 0.3:
				g["hold"] = 0.0
				Comic.sfx(get_tree(), hero.global_position + Vector3.UP * 2.6, "INTERRUPTED!", Color(1.0, 0.6, 0.5), 80)
	_hurt_hp = hero.hp
	var g := next_goal()
	if done or g.is_empty() or hero.tumbling or hero.downed or (g["pos"] as Vector3).distance_to(hero.global_position) > REACH:
		hero.busy = false
		hero.work = ""
		for o in goals:
			o["hold"] = maxf(0.0, float(o["hold"]) - delta)
		return
	var holding := hero._ctl() and Input.is_action_pressed("interact")
	hero.busy = holding
	hero.work = "rescue" if holding else ""
	hero.work_pos = g["pos"]
	g["hold"] = float(g["hold"]) + delta if holding else maxf(0.0, float(g["hold"]) - delta * 2.0)
	prompt = "HOLD E: " + str({"hostage": "UNTIE THEM", "bomb": "CUT THE RIGHT WIRE", "loot": "GRAB IT", "chore": CHORES[int(g.get("chore", 0))][1], "breakout": "BREAK OUT (COSTS A FORTUNE)"}[g["type"]])
	prompt_frac = clampf(float(g["hold"]) / float(g["need"]), 0.0, 1.0)
	if g["hold"] >= g["need"]:
		complete(g)


func complete(g: Dictionary) -> void:
	if g["done"] or done:
		return
	g["done"] = true
	hero.busy = false
	hero.work = ""
	var at: Vector3 = g["pos"]
	(g["label"] as Label3D).visible = false
	match g["type"]:
		"hostage":
			(g["node"] as Civilian).tied = false
			(g["node"] as Civilian).rescue()
			Rpg.tally("hostages", 1)
			Game.bump("rescued")
			Sound.at("cheer", at, -6.0)
			Comic.sfx(get_tree(), at + Vector3.UP * 3.2, "FREE!", Color(0.55, 1.0, 0.65), 110)
		"bomb":
			Sound.at("fixed", at)
			Comic.sfx(get_tree(), at + Vector3.UP * 2.6, "SNIP!", Color(0.55, 1.0, 0.65), 120)
			Rpg.tally("bombs", 1)
		"chore":
			Sound.at("fixed", at)
			Comic.sfx(get_tree(), at + Vector3.UP * 2.6, str(CHORES[int(g["chore"])][2]), Color(1.0, 0.85, 0.4), 90)
			Game.career["sentence"] = goals_left()
			Game.save_career()
		"breakout":
			_break_out()
			return
		"loot":
			((g["node"] as Node3D).get_meta("item") as Node3D).visible = false
			_start_collapse()
			return
	if goals_left() == 0:
		clock = 0.0
		_win()


# --- The clock --------------------------------------------------------------------------

func _start_collapse() -> void:
	collapsing = true
	clock = 14.0 + 11.0 * rooms
	clock_full = clock
	Sound.play("alert")
	Comic.sfx(get_tree(), hero.global_position + Vector3.UP * 3.0, "UH OH!", Color(1.0, 0.5, 0.3), 150)
	# Everyone still standing comes for you, plus a few who were waiting by the door.
	for k in 2 + int(Game.level >= 8):
		var e := Enemy.new()
		e.gang = gang
		e.setup("thug", hero, district)
		e.local_only = true
		add_child(e)
		e.global_position = AT + center(0) + Vector3(-2.0, 0.3, (k - 1) * 3.0)
		enemies.append(e)
	for e in enemies:
		if is_instance_valid(e) and not e.dead:
			e.aggro = true
			e.loiter = false


func _tick(delta: float) -> void:
	if clock <= 0.0 or done:
		return
	clock -= delta
	_beep -= delta
	if _beep <= 0.0 and kind == "bombs":
		_beep = clampf(clock / clock_full, 0.12, 1.0)
		Sound.play("beep", -12.0, 1.0 if clock > 15.0 else 1.35)
	for g in goals:
		if g["type"] == "bomb" and not g["done"]:
			(g["label"] as Label3D).text = "BOMB %d:%02d" % [int(ceil(clock)) / 60, int(ceil(clock)) % 60]
	if collapsing:
		_chunk_t -= delta
		if _chunk_t <= 0.0:
			_chunk_t = lerpf(0.16, 0.6, clock / clock_full)
			var i := room_of(hero.global_position)
			var c := AT + center(i)
			var p := hero.global_position + hero.velocity * 0.45 + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))
			_drop(Vector3(clampf(p.x, c.x - 10.5, c.x + 10.5), 0.0, clampf(p.z, c.z - 8.0, c.z + 8.0)))
			hero.shake(0.12 + 0.2 * (1.0 - clock / clock_full))
	if clock <= 0.0:
		clock = 0.0
		if collapsing:
			_buried()
		else:
			_blow_up()


func room_of(p: Vector3) -> int:
	var best := 0
	for i in rooms:
		if (AT + center(i)).distance_to(p) < (AT + center(best)).distance_to(p):
			best = i
	return best


## A piece of ceiling. The ring on the floor is your warning.
func _drop(at: Vector3) -> void:
	var size := randf_range(0.9, 1.9)
	Comic.ring(get_tree(), at + Vector3.UP * 0.08, size * 1.5, Color(1.0, 0.45, 0.25, 0.8), 0.6)
	var b := Comic.box(self, Vector3(size, size * 0.6, size * 0.9), (theme["wall"] as Color).lightened(0.1), at - AT + Vector3.UP * (ROOM.y - 0.4))
	b.rotation = Vector3(randf(), randf() * TAU, randf())
	var tw := b.create_tween()
	tw.tween_property(b, "position:y", size * 0.25, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(_landed.bind(at, size))
	tw.tween_interval(5.0)
	tw.tween_property(b, "scale", Vector3.ONE * 0.05, 0.3)
	tw.tween_callback(b.queue_free)


func _landed(at: Vector3, size: float) -> void:
	Sound.at("crumble", at, -6.0)
	Comic.burst(get_tree(), at + Vector3.UP * 0.4, Color(0.75, 0.7, 0.72), 10, 4.0, 0.3, 0.5)
	var reach := size * 0.9 + 0.5
	if hero.global_position.distance_to(at) < reach:
		hero.take_hit({"damage": 9.0 + size * 5.0, "knockback": Vector3.UP * 2.0, "source": self})
	for e in enemies:
		if is_instance_valid(e) and not e.dead and e.global_position.distance_to(at) < reach:
			e.take_hit({"damage": 60.0, "source": self, "knockback": Vector3.UP * 3.0})
	for b in items:
		if is_instance_valid(b) and not b.broken and b.global_position.distance_to(at) < reach + 0.6:
			b.take_hit({"damage": 99.0, "source": self})


## Time's up: every bomb you didn't get to takes its room with it, and guess who pays.
func _blow_up() -> void:
	for g in goals:
		if g["done"]:
			continue
		var at: Vector3 = g["pos"]
		var i := int((g["node"] as Node3D).get_meta("room"))
		(g["label"] as Label3D).visible = false
		(g["node"] as Node3D).visible = false
		Comic.flash(get_tree(), at + Vector3.UP * 2.0, Color(1.0, 0.7, 0.3), 6.0, 20.0, 0.5)
		Comic.ring(get_tree(), at + Vector3.UP * 0.2, 12.0, Color(1.0, 0.6, 0.2), 0.5)
		Comic.burst(get_tree(), at + Vector3.UP * 1.5, Color(1.0, 0.55, 0.2), 50, 14.0, 0.6, 1.0)
		for b in items:
			if is_instance_valid(b) and not b.broken and int(b.get_meta("room")) == i:
				b.quiet = true
				b.take_hit({"damage": 999.0, "source": self})
		for e in enemies:
			if is_instance_valid(e) and not e.dead and room_of(e.global_position) == i:
				e.take_hit({"damage": 120.0, "source": self, "knockback": (e.global_position - at).normalized() * 14.0 + Vector3.UP * 7.0})
		if room_of(hero.global_position) == i:
			hero.take_hit({"damage": hero.max_hp * 0.45, "source": self, "knockback": (hero.global_position - at).normalized() * 16.0 + Vector3.UP * 8.0})
	# The whole deposit's gone, and then some for every bomb you missed.
	spent = maxi(spent, deposit) + 60000 * goals_left()
	deposit_changed.emit(spent, deposit)
	Sound.play("boom")
	hero.shake(1.0)
	Comic.sfx(get_tree(), hero.global_position + Vector3.UP * 3.0, "KABOOOOM!", Color(1.0, 0.5, 0.2), 190)
	_fail("THE BOMB WENT OFF")


func _buried() -> void:
	Sound.play("collapse")
	hero.shake(1.0)
	hero.hp = maxf(1.0, hero.hp * 0.3)
	hero.health_changed.emit(hero.hp, hero.max_hp)
	_fail("BURIED WITH THE LOOT")
	# They dig you out onto the sidewalk.
	leave()


func _fail(why: String) -> void:
	if done:
		return
	done = true
	_failed = true
	var over := maxi(0, spent - deposit)
	if over > 0:
		Rpg.add_debt(over, "damages at %s" % String(theme["name"]).capitalize())
	Rpg.lose_site(mission, why)
	finished.emit({"grade": "F", "text": why, "spent": spent, "deposit": deposit, "over": over, "left": 0.0, "failed": true})


func _door_frame(pos: Vector3, color: Color, text: String) -> void:
	SiteDoor.frame(self, pos, PI * 0.5, color, text)


func _on_smashed(cost: int, item: String, mine: bool, b: Breakable) -> void:
	var at := b.global_position + Vector3.UP * 2.6
	if b.quiet:
		return
	if not mine:
		Comic.sfx(get_tree(), at, "THAT ONE'S ON THEM", Color(0.7, 0.9, 1.0), 60)
		return
	if kind == "jail":
		# Nobody bills you in here. They just add to the list.
		if done:
			return
		Comic.sfx(get_tree(), at, "THAT'S ANOTHER CHORE", Color(1.0, 0.5, 0.35), 76)
		if _must().size() < CHORES.size() + 2:
			_chore(room_of(b.global_position))
			Game.career["sentence"] = goals_left()
			Game.save_career()
		deposit_changed.emit(0, 0)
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
	if kind == "jail":
		return 1.0 - goals_left() / maxf(1.0, _must().size())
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
	if kind == "jail":
		_released()
		return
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


func _released() -> void:
	Game.career["sentence"] = 0
	Game.save_career()
	Rpg.tally("time_served")
	for e in enemies:
		if is_instance_valid(e) and not e.dead:
			e.aggro = false
			e.notice = 0.0
	Sound.play("win")
	finished.emit({"grade": "FREE", "text": "YOU'RE FREE!", "jail": true})


## Back out onto the street.
func leave() -> void:
	if not done and spent > 0:
		# Walking out early: you still pay for what you broke.
		Rpg.add_debt(spent, "a job you walked out on")
	set_physics_process(false)
	hero.busy = false
	hero.work = ""
	_go(_back + Vector3.UP * 0.3, hero._yaw)
	left.emit()
	queue_free()


func _physics_process(delta: float) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	_work(delta)
	_tick(delta)
	if done and _failed and kind == "escape":
		return
	if collapsing and not done and hero.global_position.distance_to(exit_pos) < 3.6:
		collapsing = false
		clock = 0.0
		_win()
	if hero.tumbling:
		return
	# Blinked through a wall? Come back in.
	var p := hero.global_position - AT
	for i in rooms:
		var c := center(i)
		if absf(p.x - c.x) < ROOM.x * 0.5 + 0.9 and absf(p.z - c.z) < ROOM.z * 0.5 + 0.9 and p.y > -1.5 and p.y < ROOM.y + 0.8:
			return
	_go(entry, -PI * 0.5)


func at_exit() -> bool:
	return hero.global_position.distance_to(exit_pos) < 4.0 or (done and kind != "escape" and boss_room_exit().distance_to(hero.global_position) < 4.0)


## Once the job's done, a second way out opens at the back.
func boss_room_exit() -> Vector3:
	return AT + center(rooms - 1) + Vector3(ROOM.x * 0.5 - 1.0, 0, 0)


func open_back_door() -> void:
	if kind != "escape":
		SiteDoor.frame(self, center(rooms - 1) + Vector3(ROOM.x * 0.5 - 0.42, 0, 0), -PI * 0.5, Color(0.45, 1.0, 0.6), "WAY OUT")
