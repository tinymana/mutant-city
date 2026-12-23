class_name CityLife
extends Node
## The city's social side: contacts with missions, other heroes on patrol, and your team.
## E talks to a contact, G invites the nearest hero to your team (or lets them go).

signal talk(contact: Contact)
signal team_changed

const HEROES := 5
const TEAM_MAX := 3
const TEAM_REACH := 14.0

var district: District
var hero: Hero
var jobs: CityJobs
var contacts: Array[Contact] = []
var heroes: Array[AllyHero] = []
var team: Array[AllyHero] = []
var hint := ""
var _chat_t := 12.0
var _mark_t := 1.0


func start() -> void:
	_place_contacts()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var names := AllyHero.NAMES.duplicate()
	names.shuffle()
	for i in HEROES:
		var a := AllyHero.new()
		add_child(a)
		# One hero hangs out in the plaza, so there's someone to team up with right away.
		var at := district.random_street_point()
		if i == 0:
			at = district.hero_spawn + Vector3(-5.0, 0.0, -4.0)
		a.global_position = at + Vector3.UP * 0.6
		a.setup(hero, district, names[i], rng)
		if i == 0:
			a._pause = 40.0
		heroes.append(a)


func _place_contacts() -> void:
	var list: Array = Rpg.CONTACTS.get(district.style_id, [])
	var spots: Array[Vector3] = []
	var base := district.hero_spawn
	for off in [Vector3(4.5, 0, -5), Vector3(-7, 0, -2), Vector3(7.5, 0, 1), Vector3(-4, 0, -8), Vector3(10, 0, -4), Vector3(-10, 0, -5)]:
		if district._spawn_clear(base + off):
			spots.append(base + off)
	for i in list.size():
		var c := Contact.new()
		district.add_child(c)
		var p: Vector3 = spots[i] if i < spots.size() else district.random_street_point()
		var hit := Combat.ray(hero, p + Vector3.UP * 3.0, p + Vector3.DOWN * 6.0, Combat.WORLD, [hero.get_rid()])
		c.global_position = hit["position"] if not hit.is_empty() else Vector3(p.x, 0.15, p.z)
		c.setup(list[i], district.style.get("outfits", []))
		contacts.append(c)


func nearest_contact() -> Contact:
	for c in contacts:
		if is_instance_valid(c) and c.global_position.distance_to(hero.global_position) < Contact.REACH:
			return c
	return null


func nearest_hero() -> AllyHero:
	var best: AllyHero = null
	var best_d := TEAM_REACH
	for a in heroes:
		var d := a.global_position.distance_to(hero.global_position)
		# Someone new comes before someone already on the team.
		if a.teamed:
			d += TEAM_REACH * 0.5
		if d < best_d:
			best = a
			best_d = d
	return best


func toggle_team(a: AllyHero) -> void:
	if a == null:
		return
	if a.teamed:
		team.erase(a)
		a.set_teamed(false)
		a.say(["See you out there!", "Good team. Same time tomorrow?", "My bus is here anyway."].pick_random())
	elif team.size() >= TEAM_MAX:
		Rpg.feed.emit("Your team is full (%d heroes plus you)." % TEAM_MAX, Color(1.0, 0.6, 0.5))
		return
	else:
		team.append(a)
		a.set_teamed(true)
		a.say(["I'm in!", "Let's punch something.", "Lead the way.", "Finally, a team!"].pick_random())
	for i in team.size():
		team[i]._slot = i
	team_changed.emit()


func _process(delta: float) -> void:
	if hero == null:
		return
	hint = ""
	var c := nearest_contact()
	# A city job within reach has first claim on E.
	if c and jobs._current.is_empty() and not hero.downed:
		hint = "E: TALK TO %s" % c.contact_name.to_upper()
		if Input.is_action_just_pressed("interact"):
			talk.emit(c)
	else:
		var a := nearest_hero()
		if a and not a.teamed and team.size() < TEAM_MAX and jobs._current.is_empty():
			hint = "G: TEAM UP WITH %s" % a.hero_name.to_upper()
	if Input.is_action_just_pressed("team"):
		toggle_team(nearest_hero())
	_mark_t -= delta
	if _mark_t <= 0.0:
		_mark_t = 1.0
		for k in contacts:
			k.refresh_mark()
	_chat_t -= delta
	if _chat_t <= 0.0:
		_chat_t = randf_range(25.0, 55.0)
		if not heroes.is_empty():
			(heroes.pick_random() as AllyHero).say(AllyHero.CHATTER.pick_random())
