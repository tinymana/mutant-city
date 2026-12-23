class_name CityPulse
extends Node
## Makes the district remember. Every building has a shop that can close, every floor has
## people who lose their home, and the block's mood moves with how it's being treated.
## Damage you leave behind is still there tomorrow. City crews fix a little each night, the
## rest waits for you. Mood changes who's on the street, what things cost and how bold the
## Red Hand gets.

signal changed

## How long somebody can lie hurt in the street before an ambulance takes them instead.
var hospital_time := 95.0
const PER_FLOOR := 3
const NIGHT_CREWS := 0.35
const GRID := "island"

var district: District
var hero: Hero
var jobs: CityJobs
var director: ThreatDirector
var mood := 70.0
var closed: Array[String] = []
var displaced := 0
var hospital := 0
var _was_closed := {}
var _tents: Array[Node3D] = []
var _t := 2.0
var _chat := 6.0
var _heard := {}
var _heard_t := 99.0
var _saved := false
## In a friend's city: it goes in their save, not yours.
var visiting := false


func start() -> void:
	visiting = Net.client()
	enter(district)
	Game.collateral.connect(func(_a: int, what: String, pos: Vector3) -> void:
		_heard = {"what": what, "pos": pos}
		_heard_t = 0.0)
	jobs.job_done.connect(func(type: String, _xp: int) -> void:
		mood = minf(100.0, mood + (1.2 if type in ["rescue", "help", "fire"] else 0.6)))


## How each district felt when you last saw it: {mood, hospital, tents}.
var _felt := {}


## You're in a new part of town: read the room.
func enter(d: District) -> void:
	district = d
	var f: Dictionary = _felt.get(d.style_id, {})
	mood = float(f.get("mood", 70.0))
	hospital = int(f.get("hospital", 0))
	_tents.assign((f.get("tents", []) as Array).filter(func(t: Variant) -> bool: return is_instance_valid(t)))
	_measure(true)


func leave() -> void:
	if not visiting and Game.day_ends:
		remember(district)
	_felt[district.style_id] = {"mood": mood, "hospital": hospital, "tents": _tents.duplicate()}


func move_out(d: District) -> void:
	if not visiting and Game.day_ends:
		remember(d)
	if _felt.has(d.style_id):
		_felt[d.style_id]["tents"] = []
	for b in d.buildings:
		_was_closed.erase(b)


## Damage from earlier days, dogs and pigeons.
func move_in(d: District) -> void:
	if not Net.client() and not City.now.ledger.has(d.style_id):
		_restore(d)
	_animals(d)


func _animals(district: District) -> void:
	for i in 4:
		var d := StreetDog.new()
		district.add_child(d)
		var walkers := district.civilians.filter(func(c: Civilian) -> bool: return is_instance_valid(c))
		if walkers.is_empty():
			break
		d.setup(walkers[(i * 7) % walkers.size()], hero)
	for i in 5:
		var p := Pigeons.new()
		district.add_child(p)
		p.global_position = district.block_centers[(district.plaza_index + i * 3) % district.block_centers.size()] + (Vector3(4, 0.42, 6) if i == 0 else Vector3(randf_range(-12, 12), 0.3, District.BLOCK * 0.5 - 1.4))
		p.setup(hero)


# --- Remembering ------------------------------------------------------------------

func _restore(district: District) -> void:
	var c: Dictionary = Rpg.city.get(district.style_id, {})
	if c.is_empty() or int(c.get("seed", 0)) != Game.district_seed or str(c.get("grid", "")) != GRID:
		return
	_felt[district.style_id] = {"mood": float(c.get("mood", 70.0))}
	var nights := maxi(0, int(Game.career.get("day", 0)) - int(c.get("day", 0)))
	var fixed := 0
	var ruins: Dictionary = c.get("ruins", {})
	for k in ruins:
		var bi := int(k)
		if bi >= district.buildings.size():
			continue
		var b := district.buildings[bi]
		var from := int(ruins[k][0])
		var lost := b.floors.size() - from
		# The night shift gets to some of it. Not all of it.
		for n in nights:
			var done := int(ceil(lost * NIGHT_CREWS)) if lost > 0 else 0
			lost -= done
			fixed += done
		if lost > 0:
			b.ruin_from(b.floors.size() - lost)
		for h in ruins[k][1]:
			if nights == 0 and int(h[0]) < b.floors.size() - lost:
				var f := b.floors[int(h[0])]
				b.scar(f.index, int(h[1]), f.global_position + Vector3(f.size.x * 0.5, 0, 0))
	if fixed > 0:
		Rpg.feed.emit("City crews rebuilt %d floor%s overnight." % [fixed, "" if fixed == 1 else "s"], Color(0.6, 0.88, 1.0))
	if not ruins.is_empty() and fixed == 0 and _ruined(district) > 0:
		Rpg.feed.emit("%s is still the way you left it." % district.district_name, Color(1.0, 0.7, 0.5))


func _ruined(district: District) -> int:
	var n := 0
	for b in district.buildings:
		n += b.floors.size() - b.intact_floors()
	return n


## Writes the state of the block into your save.
func remember(d := district) -> void:
	var ruins := {}
	var shut: Array[String] = []
	for i in d.buildings.size():
		var b := d.buildings[i]
		if b.shop and b.floors[0].state >= 2:
			shut.append(b.shop.shop_name)
		var from := b.floors.size()
		var holes: Array = []
		for f in b.floors:
			if f.state >= 3:
				from = mini(from, f.index)
			elif f.crumble and f.hp < f.max_hp * 0.9:
				holes.append([f.index, int((1.0 - f.hp / f.max_hp) * 60.0)])
		if from < b.floors.size() or not holes.is_empty():
			ruins[str(i)] = [from, holes]
	var feel: float = mood if d == district else float((_felt.get(d.style_id, {}) as Dictionary).get("mood", 70.0))
	Rpg.city[d.style_id] = {"grid": GRID, "seed": Game.district_seed, "day": int(Game.career.get("day", 0)), "mood": feel, "ruins": ruins, "closed": shut, "displaced": displaced if d == district else 0}
	Rpg._dirty = true


func _exit_tree() -> void:
	if district and is_instance_valid(district) and Game.day_ends and not _saved and not visiting:
		_saved = true
		for d in City.built():
			remember(d)
		Rpg.save_character()


# --- The living part --------------------------------------------------------------

func _process(delta: float) -> void:
	if district == null or hero == null:
		return
	_heard_t += delta
	_t -= delta
	_chat -= delta
	if _t <= 0.0:
		_t = 1.0
		_measure(false)
		_ambulances()
		# Mood drifts toward how things actually are.
		var want := clampf(82.0 - closed.size() * 5.0 - displaced * 0.25 - hospital * 4.0 + (Game.trust - 80.0) * 0.4, 0.0, 100.0)
		mood = move_toward(mood, want, 0.35)
		_crowd()
	if _chat <= 0.0:
		_chat = randf_range(2.5, 5.5)
		_somebody_talks()


func _measure(first: bool) -> void:
	var now: Array[String] = []
	var homeless := 0
	for b in district.buildings:
		if b.shop:
			var shut: bool = b.floors[0].state >= 2
			var was: bool = _was_closed.get(b, false)
			if shut:
				now.append(b.shop.shop_name)
			if shut != was:
				_was_closed[b] = shut
				b.shop.set_closed(shut)
				if not first:
					_shop_news(b, shut)
		for f in b.floors:
			if f.index > 0 and f.state >= 2:
				homeless += PER_FLOOR * (b.stories if f.state >= 3 else 1)
	var moved := homeless != displaced or now.size() != closed.size()
	closed = now
	displaced = homeless
	Game.stats["shops_closed"] = closed.duplicate()
	Game.stats["displaced"] = displaced
	Game.stats["hospital"] = hospital
	if moved or first:
		_shelter()
		changed.emit()


func _shop_news(b: Building, shut: bool) -> void:
	var nm: String = b.shop.shop_name.capitalize()
	if shut:
		mood = maxf(0.0, mood - 3.0)
		Rpg.feed.emit("%s is closed. The owner is standing outside, looking at it." % nm, Color(1.0, 0.6, 0.5))
	else:
		mood = minf(100.0, mood + 4.0)
		Rpg.feed.emit("%s is open again! \"On the house, hero.\"" % nm, Color(0.55, 1.0, 0.65))
		Comic.sfx(get_tree(), b.site_position() + Vector3.UP * 4.0, "WE'RE OPEN!", Color(0.55, 1.0, 0.65), 110)
		Rpg.add_clout(8 + Game.level)
		Rpg.give_pickup()


## Tents by the relief shelter: one for every ten people with nowhere to sleep.
func _shelter() -> void:
	var want := mini(9, int(ceil(displaced / 10.0)))
	while _tents.size() > want:
		(_tents.pop_back() as Node3D).queue_free()
	while _tents.size() < want:
		var i := _tents.size()
		var t := Node3D.new()
		district.add_child(t)
		t.global_position = district.shelter_pos + Vector3(-7.0 + (i % 3) * 3.4, 0.12, -7.5 + (i / 3) * 3.2)
		t.rotation.y = 0.2 * (i % 3 - 1)
		var c: Color = [Color(0.95, 0.55, 0.2), Color(0.3, 0.6, 0.85), Color(0.45, 0.7, 0.4)][i % 3]
		Comic.merged(t, [
			{"size": Vector3(1.7, 0.08, 2.4), "pos": Vector3(-0.55, 0.7, 0), "rot": Vector3(0, 0, 0.92), "color": c},
			{"size": Vector3(1.7, 0.08, 2.4), "pos": Vector3(0.55, 0.7, 0), "rot": Vector3(0, 0, -0.92), "color": c.darkened(0.15)},
			{"size": Vector3(1.7, 0.06, 2.3), "pos": Vector3(0, 0.03, 0), "color": Color(0.4, 0.36, 0.34)},
		])
		_tents.append(t)
	if want > 0 and jobs._job_for(null, "serve").is_empty() and randf() < 0.5:
		jobs._add_job("serve", null, district.shelter_pos + Vector3(0, 0, 3.0), 3)


## Nobody helped them in time: they go to the hospital, and the bill stands.
func _ambulances() -> void:
	for c in district.civilians:
		if not is_instance_valid(c) or not c.trapped or c.saved:
			continue
		var w := float(c.get_meta("waiting", 0.0)) + 1.0
		c.set_meta("waiting", w)
		if w < hospital_time or hero.global_position.distance_to(c.global_position) < 12.0:
			continue
		hospital += 1
		mood = maxf(0.0, mood - 5.0)
		var yours: bool = c.has_meta("blame")
		c.saved = true
		Comic.sfx(get_tree(), c.global_position + Vector3.UP * 3.0, "WEE-OO! WEE-OO!", Color(1.0, 0.4, 0.4), 110)
		Rpg.feed.emit("An ambulance picked up somebody nobody helped.%s" % (" That bill can't be undone." if yours else ""), Color(1.0, 0.55, 0.5))
		c.queue_free()


## A happy block is a busy one. An unhappy one stays inside.
func _crowd() -> void:
	var share := clampf(0.45 + mood / 125.0, 0.4, 1.0)
	var i := 0
	var people: Array = []
	for d in City.built():
		people.append_array(d.civilians)
	for c in people:
		i += 1
		if not is_instance_valid(c) or c.trapped or c.saved or c.held or c.avatar.ragdolling:
			continue
		var far: float = c.global_position.distance_to(hero.global_position)
		var out := float(i % 20) / 20.0 < share and far < 115.0
		if c.visible != out and (far > 30.0):
			c.visible = out
			c.process_mode = Node.PROCESS_MODE_INHERIT if out else Node.PROCESS_MODE_DISABLED
			c.collision_layer = Combat.CIVILIANS if out else 0
	for d in City.built():
		if d.traffic:
			d.traffic.target_count = int(round(d.traffic.base_count * share))


## Shops charge more when the block is hurting.
func prices() -> float:
	return clampf(1.0 + (60.0 - mood) / 80.0, 0.85, 1.75)


func mood_word() -> String:
	return "THRIVING" if mood >= 80.0 else ("DOING FINE" if mood >= 60.0 else ("ON EDGE" if mood >= 40.0 else ("STRUGGLING" if mood >= 20.0 else "BROKEN")))


func line() -> String:
	var s := "%s %d%%" % [mood_word(), int(mood)]
	if not closed.is_empty():
		s += " · %d shop%s closed" % [closed.size(), "" if closed.size() == 1 else "s"]
	if displaced > 0:
		s += " · %d homeless" % displaced
	return s


# --- What people say --------------------------------------------------------------

func _somebody_talks() -> void:
	var near: Array[Civilian] = []
	for c in district.civilians:
		if is_instance_valid(c) and c.visible and not c.trapped and not c.saved and not c.held and c.global_position.distance_to(hero.global_position) < 20.0:
			near.append(c)
	if near.is_empty():
		return
	var who: Civilian = near.pick_random()
	var l := pick_line(who.global_position)
	who.say(l[0], l[1])
	if l[2] and not who.avatar.ragdolling and who._flee_time <= 0.0:
		who.avatar.play_once("cheer", "idle", 0.2, 1.2)
		who._pause = 2.0


## [line, color, cheers]
func pick_line(at: Vector3) -> Array:
	var red := Color(1.0, 0.7, 0.62)
	var white := Color(1, 1, 1)
	var gold := Color(1.0, 0.88, 0.45)
	if _heard_t < 9.0 and (_heard["pos"] as Vector3).distance_to(at) < 45.0:
		var what: String = _heard["what"]
		if what in ["car", "bus", "framed"]:
			return [["MY CAR!!", "I had two payments left!", "That was a rental!", "My lunch was in there!"].pick_random(), red, false]
		if what == "floor":
			return [["That was my APARTMENT!", "My cat better be okay!", "I just hung the curtains!", "Where am I sleeping tonight?"].pick_random(), red, false]
		if what.begins_with("resident"):
			return [["Somebody help them!", "Watch where you throw that!", "You HIT somebody!"].pick_random(), red, false]
		if what in ["wall", "street", "roof"]:
			return [["Hey! People LIVE there!", "That wall was historic!", "Who's paying for that?", "Again?! They just fixed it!"].pick_random(), red, false]
		return [["That was a good bench!", "Taxpayers bought that!", "Every. Single. Week."].pick_random(), red, false]
	if director and director.stage == "nemesis":
		return [["Is that the invoice person?", "They tried to bill my dog!", "Don't sign anything!"].pick_random(), white, false]
	var nm := Game.hero_name() if Game.hero_name() != "" else "the hero"
	if Game.trust < 35.0:
		return [["Hide the car. HIDE THE CAR.", "Oh great, it's %s." % nm, "Keep walking. No eye contact.", "Can we get a different hero?"].pick_random(), red, false]
	if displaced > 20 and randf() < 0.35:
		return [["I live in a tent now.", "My whole building's gone.", "Third night at the shelter."].pick_random(), red, false]
	if not closed.is_empty() and randf() < 0.4:
		return [["%s is STILL closed?" % String(closed.pick_random()).capitalize(), "I miss %s." % String(closed.pick_random()).capitalize()].pick_random(), white, false]
	if mood < 45.0:
		return [["Rent went up again.", "I'm moving to the suburbs.", "This used to be a nice block."].pick_random(), white, false]
	if Game.trust > 80.0 and mood > 60.0 and randf() < 0.6:
		return [["It's %s!" % nm, "Thanks for fixing my roof!", "My kid has your poster!", "We love you, %s!" % nm, "Looking good up there!"].pick_random(), gold, true]
	return [["Nice night, huh?", "Late again. So late.", "Did you try the dumplings?", "I'm not lost. You're lost.", "Is it going to rain?", "Five dollars for a coffee!"].pick_random(), white, false]
