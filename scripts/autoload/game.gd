extends Node
## Global state for Mutant City: the rolled hero build, XP and level, session stats,
## and the input map (registered in code so it is easy to read and change).

signal xp_changed(xp: int, level: int, needed: int)
signal leveled_up(level: int)
signal build_changed

const POWER_SETS := {
	"fire": {"name": "Fire", "suit": Color(0.86, 0.18, 0.14), "trim": Color(1.0, 0.78, 0.1), "glow": Color(1.0, 0.55, 0.12)},
	"kinetic": {"name": "Kinetic", "suit": Color(0.16, 0.38, 0.86), "trim": Color(0.85, 0.88, 0.95), "glow": Color(0.5, 0.85, 1.0)},
	"gravity": {"name": "Gravity", "suit": Color(0.32, 0.12, 0.55), "trim": Color(0.08, 0.06, 0.12), "glow": Color(0.72, 0.36, 1.0)},
	"hydro": {"name": "Ice/Water", "suit": Color(0.1, 0.62, 0.78), "trim": Color(0.92, 0.97, 1.0), "glow": Color(0.55, 0.92, 1.0)},
	"storm": {"name": "Lightning", "suit": Color(0.24, 0.22, 0.44), "trim": Color(1.0, 0.9, 0.25), "glow": Color(0.75, 0.78, 1.0)},
	"sonic": {"name": "Sound", "suit": Color(0.85, 0.2, 0.5), "trim": Color(0.16, 0.14, 0.2), "glow": Color(1.0, 0.55, 0.8)},
	"psychic": {"name": "Mind", "suit": Color(0.05, 0.4, 0.36), "trim": Color(0.96, 0.9, 0.62), "glow": Color(0.72, 1.0, 0.3)},
}

const MOVEMENTS := {
	"flight": {"name": "Flight", "hint": "F to take off; fly where you look. Shift is the afterburner."},
	"super_leap": {"name": "Super leap", "hint": "Giant jumps, a triple jump and a ground pound. F leaps forward."},
	"super_speed": {"name": "Super speed", "hint": "Hold Shift to blaze along, even straight up walls."},
	"teleport": {"name": "Teleport", "hint": "Hold to aim, let go to blink (rooftops too)."},
	"none": {"name": "None yet", "hint": "Earn a travel power at level 2."},
}

const TRAVEL_POWERS := ["flight", "super_leap", "super_speed", "teleport"]
const TRAVEL_LEVEL := 2

const ORIGINS := {
	"lab_accident": {"name": "Lab accident", "text": "Powers recharge 10% faster."},
	"cosmic": {"name": "Cosmic", "text": "15% more health."},
	"ancient_bloodline": {"name": "Ancient bloodline", "text": "25% more damage below half health."},
	"tech_fused": {"name": "Tech-fused", "text": "Area power recharges 25% faster."},
	"street_mutation": {"name": "Street mutation", "text": "25% more XP from repair work."},
}

const QUIRKS := {
	"glass_cannon": {"name": "Glass cannon", "text": "40% more damage, 30% less health."},
	"unstable": {"name": "Unstable", "text": "Powers sometimes surge for double damage."},
	"heavy": {"name": "Heavy", "text": "Hard landings crush nearby enemies. A little slower."},
	"magnetic": {"name": "Magnetic", "text": "Debris armor: take 15% less damage."},
}

var rng := RandomNumberGenerator.new()
var build: Dictionary = {}
var xp := 0
var level := 1
var stats: Dictionary = {}
## The city's trust in you (0..100). Damage YOU cause (floors, cars, street furniture,
## residents caught in a blast) costs trust and goes on your collateral bill; villain damage
## doesn't count. City jobs (rebuilding above all) win it back. Trust scales combat XP.
var trust := 100.0
signal trust_changed(trust: float)
signal collateral(amount: int, what: String, pos: Vector3)
signal headline(text: String)
signal covered(amount: int, what: String, pos: Vector3)
signal repaid(amount: int, pos: Vector3)
## Dollars of damage you caused that hasn't been fixed yet.
var owed := 0
## True while volunteers (not you) are fixing something: they clear the bill, but the
## city only gives you back half the trust.
var volunteer_fix := false
var district_seed := 0
## "street" = gang fight then Big Mo; "titan" = a titan attack (the roster rotates).
var mode := "street"
## Which district of the island to build (Island.DISTRICTS key).
var district_style := "docks"
var titan_index := 0


## Your hero from the character creator: name, gender and look. Kept between sessions.
var hero: Dictionary = {}
## Tests point this elsewhere so they never overwrite your saved hero.
var hero_file := "user://hero.json"
## Your hero's career across days: trophies, clippings, records. Shown at your base.
var career_file := "user://career.json"
var career: Dictionary = {}
## The nightly news report for the day that just ended (read by the base).
var last_day: Dictionary = {}
## Tests and screenshot tools turn this off so the day never ends under them.
var day_ends := true


## Playing on a phone or tablet. (`-- --phone` on the command line tries it on a computer.)
var touch := false
## Tests pretend there's a notch this wide on each side.
var notch := -1.0


func _ready() -> void:
	rng.randomize()
	touch = OS.has_feature("mobile") or OS.has_feature("web_ios") or OS.has_feature("web_android") or "--phone" in OS.get_cmdline_user_args()
	_setup_input()
	if touch:
		use_touch()
	roll_build()
	reset_stats()
	load_hero()


## Fingers instead of a mouse: a tap must never count as a mouse click attack.
func use_touch() -> void:
	touch = true
	for a in ["attack", "heavy"]:
		for ev in InputMap.action_get_events(a):
			if ev is InputEventMouseButton:
				InputMap.action_erase_event(a, ev)
	# A slow moment should slow the game down for a beat, not pile up work.
	Engine.max_physics_steps_per_frame = 3
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## Hide the pointer and let it turn the camera (there's no pointer on a phone).
func grab_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if touch else Input.MOUSE_MODE_CAPTURED


## The same instruction, worded for a keyboard or for thumbs.
func say(keys: String, thumbs: String) -> String:
	return thumbs if touch else keys


## How far to stay from the left and right edges (notches, round corners), in menu units.
func edge() -> float:
	if notch >= 0.0:
		return notch
	if not touch:
		return 0.0
	var win := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if win.x <= 0 or safe.size.x <= 0:
		return 0.0
	var k := get_viewport().get_visible_rect().size.x / float(win.x)
	return maxf(maxf(safe.position.x, win.x - safe.end.x), 0.0) * k


## Menus are drawn this much bigger on a phone. Each screen picks what it has room for.
func fit(bigger: float) -> void:
	get_tree().root.content_scale_factor = bigger if touch else 1.0


func load_career() -> void:
	career = {"day": 0, "titans": [], "clippings": [], "best_wreck": 0, "keys": false, "good": 0, "neutral": 0, "bad": 0, "year": YearBook.blank(1)}
	if FileAccess.file_exists(career_file):
		var f := FileAccess.open(career_file, FileAccess.READ)
		var d: Variant = JSON.parse_string(f.get_as_text())
		if d is Dictionary:
			career.merge(d, true)


func save_career() -> void:
	var f := FileAccess.open(career_file, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(career, "  "))


## The day is over: write the nightly news, add it to your career, save.
func end_day(district: String, jobs_done: int) -> Dictionary:
	if career.is_empty():
		load_career()
	var r := NightlyNews.report(stats, trust, owed, district, jobs_done, str(hero.get("name", "")))
	career["day"] = int(career["day"]) + 1
	r["day"] = career["day"]
	var titans: Array = career["titans"]
	for t in stats.get("titans_list", []):
		if not titans.has(t):
			titans.append(t)
	career["best_wreck"] = maxi(int(career["best_wreck"]), int(stats.get("biggest_wreck", 0)))
	var clips: Array = career["clippings"]
	clips.append({"day": r["day"], "text": r["headline"], "tone": r["tone"]})
	while clips.size() > 12:
		clips.pop_front()
	if r["tone"] == "good" and trust >= 95.0 and not career["keys"]:
		career["keys"] = true
		r["keys"] = true
	career[r["tone"]] = int(career.get(r["tone"], 0)) + 1
	# The calendar turns: a day is a month, and the mayor is keeping notes.
	YearBook.add_day(stats, trust, owed)
	stats["filed"] = true
	career["probation"] = maxi(0, int(career.get("probation", 0)) - 1)
	var months := int(YearBook.year()["months"])
	r["month"] = YearBook.month_name(months)
	r["year"] = int(YearBook.year()["num"])
	r["debt_added"] = settle_up()
	if months == YearBook.LENGTH / 2:
		r["memo"] = YearBook.midyear()
	elif months >= YearBook.LENGTH:
		r["report"] = true
		YearBook.finish()
	r["debt"] = Rpg.debt
	(r["lines"] as Array).append(["City Debt", money(Rpg.debt)])
	save_career()
	last_day = r
	return r


func has_hero() -> bool:
	return hero.has("look")


func hero_name() -> String:
	return String(hero.get("name", ""))


func save_hero(data: Dictionary) -> void:
	hero = data.duplicate(true)
	var f := FileAccess.open(hero_file, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_to_json(hero), "  "))


func load_hero() -> void:
	if not FileAccess.file_exists(hero_file):
		return
	var f := FileAccess.open(hero_file, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		hero = _from_json(parsed)


## Colors become "#rrggbbaa" strings with a marker so the file stays plain JSON.
static func _to_json(v: Variant) -> Variant:
	if v is Color:
		return "color:" + (v as Color).to_html(true)
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _to_json(v[k])
		return d
	if v is Array:
		return (v as Array).map(func(x: Variant) -> Variant: return _to_json(x))
	return v


static func _from_json(v: Variant) -> Variant:
	if v is String and (v as String).begins_with("color:"):
		return Color.html((v as String).substr(6))
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _from_json(v[k])
		return d
	if v is Array:
		return (v as Array).map(func(x: Variant) -> Variant: return _from_json(x))
	return v


## Rolls a fresh random mutation. `keep_primary` lets the title screen test one power set.
func roll_build(primary := "") -> void:
	build = {
		"origin": _pick(ORIGINS.keys()),
		"primary": primary if primary != "" else _pick(POWER_SETS.keys()),
		# Half of heroes inherit a travel power with their mutation; the rest earn one at level 2.
		"movement": _pick(TRAVEL_POWERS) if rng.randf() < 0.5 else "none",
		"quirk": _pick(QUIRKS.keys()),
	}
	build_changed.emit()


func set_primary(primary: String) -> void:
	build["primary"] = primary
	build_changed.emit()


func set_movement(movement: String) -> void:
	build["movement"] = movement
	build_changed.emit()


func needs_travel_power() -> bool:
	return build.get("movement", "none") == "none" and level >= TRAVEL_LEVEL


func power_info() -> Dictionary:
	return POWER_SETS[build["primary"]]


func build_line() -> String:
	var who := (hero_name().to_upper() + " · ") if hero_name() != "" else ""
	return who + "%s · %s · %s · %s" % [
		POWER_SETS[build["primary"]]["name"], MOVEMENTS[build["movement"]]["name"],
		ORIGINS[build["origin"]]["name"], QUIRKS[build["quirk"]]["name"]]


func has_quirk(q: String) -> bool:
	return build.get("quirk", "") == q


func has_origin(o: String) -> bool:
	return build.get("origin", "") == o


func xp_needed(for_level: int = -1) -> int:
	var l := level if for_level < 0 else for_level
	return 120 + (l - 1) * 80


func add_xp(amount: int, from_repair := false) -> int:
	if from_repair and has_origin("street_mutation"):
		amount = int(round(amount * 1.25))
	if not from_repair:
		amount = Rpg.garnish(amount)
	xp += amount
	stats["xp"] = stats.get("xp", 0) + amount
	while level < Rpg.MAX_LEVEL and xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		leveled_up.emit(level)
	if level >= Rpg.MAX_LEVEL:
		xp = 0
	xp_changed.emit(xp, level, xp_needed())
	return amount


## The patrol is over: whatever you broke and nobody fixed becomes City Debt.
func settle_up() -> int:
	var left := owed
	owed = 0
	return Rpg.add_debt(left, "damage you left behind") if left > 0 else 0


func reset_stats() -> void:
	# A patrol you quit in the middle still goes in the mayor's notebook.
	if day_ends and not stats.is_empty() and not stats.has("filed") and (owed > 0 or int(stats.get("residents_hurt", 0)) > 0 or int(stats.get("kos", 0)) > 0):
		YearBook.add_day(stats, trust, owed, false)
		save_career()
	# Each patrol is a fresh page: the city's trust and your tab start clean.
	settle_up()
	trust = 100.0
	stats = {"collateral": 0, "repaired": 0, "xp": 0, "kos": 0, "damage": 0, "floors_rebuilt": 0, "rescued": 0, "cleared": 0, "served": 0, "floors_lost": 0, "titan_kills": 0, "level_start": level}


## You broke something. amount is the repair bill in dollars. The blame sticks to the
## thing you broke (`on`) until that exact thing is repaired: only then does the city
## forgive the trust and take it off what you owe.
func cause_damage(amount: int, trust_loss: float, pos: Vector3, what := "", on: Object = null) -> void:
	if amount <= 0 and trust_loss <= 0.0:
		return
	# Insured: the wreck still counts for show, but not against you. People aren't property.
	if Rpg.insured_t > 0.0 and not what.begins_with("resident"):
		covered.emit(amount, what, pos)
		return
	if int(career.get("probation", 0)) > 0 and not what in ["invoice", "framed"]:
		amount = int(amount * 1.25)
	stats["collateral"] = stats.get("collateral", 0) + amount
	if not what in ["invoice", "framed"]:
		Rpg.tally("broke", amount)
	owed += amount
	var before := trust
	trust = clampf(trust - trust_loss, 0.0, 100.0)
	if on != null and is_instance_valid(on):
		var bl: Array = on.get_meta("blame", [0, 0.0])
		on.set_meta("blame", [int(bl[0]) + amount, float(bl[1]) + (before - trust)])
	collateral.emit(amount, what, pos)
	trust_changed.emit(trust)
	for t in [75.0, 50.0, 25.0]:
		if before >= t and trust < t:
			headline.emit({75.0: "GAZETTE: HERO SAVES THE DAY… BUT WHO PAYS FOR THE DAMAGE?", 50.0: "GAZETTE: CITY ASKS HERO TO 'PLEASE BE CAREFUL'", 25.0: "GAZETTE: HERO OR MENACE? RESIDENTS FLEE"}[t])


## Residents a hero hurt (their own count, apart from property damage).
## The city is disappointed. Nothing to pay for, nothing to fix.
func let_down(loss: float) -> void:
	trust = clampf(trust - loss, 0.0, 100.0)
	trust_changed.emit(trust)


func hurt_residents(n: int) -> void:
	stats["residents_hurt"] = int(stats.get("residents_hurt", 0)) + n


## Something got fixed. If it was something YOU broke, the debt is paid: the trust comes
## back and it's off the bill. Returns the dollars repaid (0 if it wasn't yours).
func repair_blame(on: Object, pos := Vector3.ZERO) -> int:
	if on == null or not is_instance_valid(on) or not on.has_meta("blame"):
		return 0
	var bl: Array = on.get_meta("blame")
	on.remove_meta("blame")
	var amount := int(bl[0])
	var before := trust
	trust = clampf(trust + float(bl[1]) * (0.5 if volunteer_fix else 1.0), 0.0, 100.0)
	owed = maxi(0, owed - amount)
	stats["repaired"] = stats.get("repaired", 0) + amount
	repaid.emit(amount, pos)
	trust_changed.emit(trust)
	for t in [50.0, 75.0, 95.0]:
		if before < t and trust >= t:
			headline.emit({50.0: "GAZETTE: HERO SEEN FIXING WHAT THEY BROKE", 75.0: "GAZETTE: 'OUR HERO' — CITY BACKS ITS DEFENDER", 95.0: "GAZETTE: KEYS TO THE CITY FOR CAREFUL HERO"}[t])
	return amount


## Combat XP scales with trust: 50% at zero trust, 100% at full.
func trust_mult() -> float:
	return 0.5 + trust / 200.0


static func money(amount: int) -> String:
	if amount >= 1000000:
		return "$%.1fM" % (amount / 1000000.0)
	if amount >= 1000:
		return "$%dK" % int(round(amount / 1000.0))
	return "$%d" % amount


func bump(stat: String, amount := 1) -> void:
	stats[stat] = stats.get(stat, 0) + amount


## A brand-new hero in a brand-new city.
func fresh_start() -> void:
	hero = {}
	career = {}
	load_career()
	owed = 0
	trust = 100.0
	last_day = {}
	roll_build()
	new_district()


func new_district() -> void:
	district_seed = rng.randi()


func _pick(items: Array) -> String:
	return items[rng.randi_range(0, items.size() - 1)]


func _setup_input() -> void:
	_keys("move_forward", [KEY_W, KEY_UP])
	_keys("move_back", [KEY_S, KEY_DOWN])
	_keys("move_left", [KEY_A, KEY_LEFT])
	_keys("move_right", [KEY_D, KEY_RIGHT])
	_keys("jump", [KEY_SPACE])
	_keys("sprint", [KEY_SHIFT])
	_keys("descend", [KEY_C])
	_keys("dodge", [KEY_CTRL, KEY_V])
	_keys("movement_power", [KEY_F])
	_keys("power_area", [KEY_Q])
	_keys("interact", [KEY_E])
	_keys("radio", [KEY_R])
	_keys("target", [KEY_TAB])
	_keys("sheet", [KEY_I])
	_keys("pool_1", [KEY_X])
	_keys("pool_2", [KEY_Z])
	_keys("team", [KEY_G])
	_keys("sidekick", [KEY_T])
	_keys("pickup_1", [KEY_1])
	_keys("pickup_2", [KEY_2])
	_keys("pickup_3", [KEY_3])
	_keys("pickup_4", [KEY_4])
	_keys("pause", [KEY_ESCAPE, KEY_P])
	_mouse("attack", MOUSE_BUTTON_LEFT)
	_mouse("heavy", MOUSE_BUTTON_RIGHT)
	# Controller: left stick moves, right stick looks (read in hero.gd), A jump, X interact,
	# RT basic, LT heavy, RB area, LB movement power, Start pause.
	_axis("move_left", JOY_AXIS_LEFT_X, -1.0)
	_axis("move_right", JOY_AXIS_LEFT_X, 1.0)
	_axis("move_forward", JOY_AXIS_LEFT_Y, -1.0)
	_axis("move_back", JOY_AXIS_LEFT_Y, 1.0)
	_axis("attack", JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_axis("heavy", JOY_AXIS_TRIGGER_LEFT, 1.0)
	_button("jump", JOY_BUTTON_A)
	_button("interact", JOY_BUTTON_X)
	_button("power_area", JOY_BUTTON_RIGHT_SHOULDER)
	_button("movement_power", JOY_BUTTON_LEFT_SHOULDER)
	_button("sprint", JOY_BUTTON_LEFT_STICK)
	_button("descend", JOY_BUTTON_RIGHT_STICK)
	_button("dodge", JOY_BUTTON_B)
	_button("pause", JOY_BUTTON_START)
	_button("radio", JOY_BUTTON_Y)
	_button("target", JOY_BUTTON_DPAD_UP)
	_button("sheet", JOY_BUTTON_BACK)
	_button("pool_1", JOY_BUTTON_DPAD_LEFT)
	_button("pool_2", JOY_BUTTON_DPAD_RIGHT)
	_button("team", JOY_BUTTON_DPAD_DOWN)


func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.3)


func _keys(action: String, keys: Array) -> void:
	_ensure(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _mouse(action: String, button: MouseButton) -> void:
	_ensure(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _axis(action: String, axis: JoyAxis, value: float) -> void:
	_ensure(action)
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)


func _button(action: String, button: JoyButton) -> void:
	_ensure(action)
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)
