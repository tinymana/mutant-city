class_name CityLife
extends Node
## The city's social side: contacts with missions, other heroes on patrol, and your team.
## E talks to a contact, G invites the nearest hero to your team (or lets them go).

signal talk(contact: Contact)
signal team_changed
signal site_opened(site: JobSite)
signal site_closed

const HEROES := 8
const TEAM_MAX := 3
const TEAM_REACH := 14.0

var district: District
var hero: Hero
var jobs: CityJobs
var contacts: Array[Contact] = []
var heroes: Array[AllyHero] = []
var team: Array[AllyHero] = []
var sidekick: Sidekick
var hint := ""
## The door of the indoor job you took, and the job itself once you walk in.
var door: SiteDoor
var site: JobSite
var _door_for := ""
var _chat_t := 12.0
var _mark_t := 1.0


func start() -> void:
	_hire()
	Rpg.sidekick_changed.connect(_hire)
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


## Your sidekick turns up (or the new one does).
func _hire() -> void:
	if is_instance_valid(sidekick):
		Comic.sfx(get_tree(), sidekick.global_position + Vector3.UP * 3.0, "BYE!", Color(1.0, 0.85, 0.4), 90)
		Comic.burst(get_tree(), sidekick.global_position + Vector3.UP, Color(1.0, 0.85, 0.4), 20, 6.0)
		sidekick.queue_free()
	sidekick = Sidekick.new()
	add_child(sidekick)
	sidekick.global_position = hero.global_position + Vector3(3.5, 0.5, -1.5)
	sidekick.begin(hero, district, Rpg.ensure_sidekick())
	Net.news()
	team_changed.emit()


## Contacts live in their own district.
func move_in(d: District) -> void:
	_place_contacts(d)


func move_out(d: District) -> void:
	contacts.assign(contacts.filter(func(c: Variant) -> bool: return is_instance_valid(c) and not d.is_ancestor_of(c)))
	if door and d.is_ancestor_of(door):
		# The job moves to a door near you.
		door = null
		_door_for = ""
	if is_instance_valid(sidekick) and sidekick.district == d:
		sidekick.district = district
	for a in heroes:
		if a.district == d:
			a.district = district


## Other heroes work the whole city: the ones you left behind turn up where you are.
func settle(d: District) -> void:
	if is_instance_valid(sidekick):
		sidekick.district = d
	for a in heroes:
		a.district = d
		if not a.teamed and a.global_position.distance_to(hero.global_position) > 160.0:
			var p := d.random_street_point()
			if p.distance_to(hero.global_position) > 60.0:
				a.global_position = p + Vector3.UP * 0.6


func _place_contacts(district: District) -> void:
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


## Keeps one glowing door in the district for the indoor job you've taken on.
func refresh_door() -> void:
	var m := Rpg.site_mission()
	var id := str(m.get("id", ""))
	if id == _door_for:
		return
	_door_for = id
	if door:
		door.queue_free()
		door = null
	if id == "":
		return
	var r := RandomNumberGenerator.new()
	r.seed = hash(id)
	var best := Vector3.INF
	var want := 60.0
	for k in 14:
		var c: Vector3 = district.block_centers[r.randi_range(0, district.block_centers.size() - 1)]
		var side := 1.0 if r.randf() < 0.5 else -1.0
		var p := c + Vector3(r.randf_range(-9.0, 9.0), 0.3, side * (District.BLOCK * 0.5 - 0.5))
		if not district._spawn_clear(p) or not district._spawn_clear(p - Vector3(0, 0, 7)):
			continue
		if best == Vector3.INF or absf(p.distance_to(hero.global_position) - want) < absf(best.distance_to(hero.global_position) - want):
			best = p
	if best == Vector3.INF:
		best = district.random_street_point()
	door = SiteDoor.place(district, best, 0.0, String(JobSite.THEMES[m["theme"]]["name"]))


func enter_site() -> JobSite:
	return _open_site(Rpg.site_mission())


## You failed the year. Chores first, city second.
func go_to_jail() -> JobSite:
	var st := _open_site({"id": "jail%d" % int(YearBook.year()["num"]), "kind": "jail", "chores": int(Game.career.get("sentence", 5))})
	if st and is_instance_valid(sidekick):
		# Sidekicks wait outside.
		sidekick.process_mode = Node.PROCESS_MODE_DISABLED
		st.left.connect(func() -> void:
			sidekick.process_mode = Node.PROCESS_MODE_INHERIT
			sidekick.shout("I WAITED THE WHOLE TIME!", 90))
	return st


func _open_site(m: Dictionary) -> JobSite:
	if m.is_empty() or site != null:
		return null
	site = JobSite.new()
	site.name = "JobSite"
	add_child(site)
	site.open(hero, district, m)
	if site.kind != "jail":
		if is_instance_valid(sidekick):
			sidekick._drop_in()
		for a in team:
			a._drop_in()
	site.finished.connect(func(_r: Dictionary) -> void: site.open_back_door())
	site.left.connect(func() -> void:
		site = null
		site_closed.emit()
		if is_instance_valid(sidekick):
			sidekick._drop_in()
		for a in team:
			a._drop_in())
	site_opened.emit(site)
	return site


func _process(delta: float) -> void:
	if hero == null:
		return
	hint = ""
	if Net.menu:
		return
	if Input.is_action_just_pressed("sidekick") and is_instance_valid(sidekick):
		if not sidekick.fastball(hero.target_point(hero.target) if hero.target_ok(hero.target) else hero.aim_point()):
			Sound.play("deny")
	if site:
		if site.at_exit() and not hero.downed:
			var locked: bool = site.collapsing or (site.kind == "jail" and not site.done)
			hint = "" if locked else "E: LEAVE" if site.done else "E: WALK OUT (YOU PAY FOR WHAT YOU BROKE)"
			if Input.is_action_just_pressed("interact") and not locked:
				site.leave()
		return
	refresh_door()
	if door and door.global_position.distance_to(hero.global_position) < SiteDoor.REACH and jobs._current.is_empty() and not hero.downed:
		hint = "E: GO INSIDE"
		if Input.is_action_just_pressed("interact"):
			enter_site()
			return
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
