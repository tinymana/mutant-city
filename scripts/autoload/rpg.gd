extends Node
## Your character, kept between sessions like an MMO character: level and XP, your power
## build, gear (with loot rarities), power ranks that grow with use, Clout (money) and
## missions. Everything lives in one save file. The game reports what happens through
## notify(), and missions, loot and power ranks react to it.

signal changed
signal gear_changed
signal item_looted(item: Dictionary)
signal power_ranked(set_id: String, slot: int, rank: int)
signal mission_updated(mission: Dictionary)
signal mission_done(mission: Dictionary)
signal feed(text: String, color: Color)
signal debt_changed(debt: int)
signal badge_earned(badge: Dictionary)
signal pickup_used(id: String)
signal sidekick_changed

## City Debt: whatever you broke and never fixed follows you home. While you owe, half of
## the XP you earn goes to the city instead of you. Repair work and Clout pay it down.
const DOLLARS_PER_XP := 3000
const DOLLARS_PER_CLOUT := 1000

## Pick-me-ups: carried in small numbers, used with 1 to 4.
const PICKUPS := {
	"hotdog": {"name": "HOT DOG", "text": "Heals 40%", "color": Color(1.0, 0.55, 0.4), "price": 12, "weight": 36.0},
	"coffee": {"name": "COFFEE", "text": "Fills your endurance", "color": Color(0.5, 0.75, 1.0), "price": 10, "weight": 32.0},
	"pep": {"name": "PEP TALK", "text": "+35% damage for 20 seconds", "color": Color(1.0, 0.82, 0.25), "price": 20, "weight": 20.0},
	"umbrella": {"name": "INSURANCE", "text": "Break anything for 20 seconds, the city pays", "color": Color(0.7, 0.95, 1.0), "price": 60, "weight": 12.0},
}
const PICKUP_ORDER := ["hotdog", "coffee", "pep", "umbrella"]
const PICKUP_MAX := 5

## Badges: [counter, how many]. Each one is also a title you can wear.
const BADGES := [
	{"id": "b_first", "name": "Rookie of the Day", "text": "Knock out 25 villains", "key": "ko", "need": 25},
	{"id": "b_ko", "name": "Crime Stopper", "text": "Knock out 300 villains", "key": "ko", "need": 300},
	{"id": "b_clean", "name": "Light-Footed", "text": "50 K.O.s without breaking anything", "key": "clean_ko", "need": 50},
	{"id": "b_broke1", "name": "Bull in a China Shop", "text": "Cause $1M in damage", "key": "broke", "need": 1000000},
	{"id": "b_broke2", "name": "Natural Disaster", "text": "Cause $50M in damage", "key": "broke", "need": 50000000},
	{"id": "b_fix", "name": "Handy Hero", "text": "Finish 50 city jobs", "key": "job", "need": 50},
	{"id": "b_fix2", "name": "Union Member", "text": "Finish 400 city jobs", "key": "job", "need": 400},
	{"id": "b_debt", "name": "Paid in Full", "text": "Pay off $1M of City Debt", "key": "debt_paid", "need": 1000000},
	{"id": "b_spotless", "name": "Not a Scratch", "text": "Finish an indoor job with nothing broken", "key": "spotless", "need": 1},
	{"id": "b_site", "name": "House Guest", "text": "Finish 15 indoor jobs", "key": "site", "need": 15},
	{"id": "b_smash", "name": "You Break It, You Buy It", "text": "Break 40 things that weren't yours", "key": "smashed", "need": 40},
	{"id": "b_foil", "name": "Read the Fine Print", "text": "Foil 10 frame-ups", "key": "foiled", "need": 10},
	{"id": "b_nem", "name": "Return to Sender", "text": "Put an arch-nemesis in jail", "key": "jailed", "need": 1},
	{"id": "b_year", "name": "Hero of the Year", "text": "Get an A on the mayor's report card", "key": "year_a", "need": 1},
	{"id": "b_time", "name": "Good Behavior", "text": "Serve a whole jail sentence", "key": "time_served", "need": 1},
	{"id": "b_event", "name": "Always On Call", "text": "Win 20 events", "key": "event_won", "need": 20},
]

const SLOTS := ["mask", "suit", "gloves", "belt", "boots", "gizmo"]
const SLOT_NAMES := {"mask": "MASK", "suit": "SUIT", "gloves": "GLOVES", "belt": "BELT", "boots": "BOOTS", "gizmo": "GIZMO"}
const BAG_SIZE := 24
const MAX_LEVEL := 50
const MAX_RANK := 10
## The rank at which a power gets its bonus effect.
const PERK_RANK := 5
const MAX_MISSIONS := 5

## color, how many stats, how strong they roll, drop weight, sale price multiplier.
const RARITY := {
	"common": {"name": "Common", "color": Color(0.82, 0.82, 0.86), "stats": 1, "power": 1.0, "weight": 60.0, "price": 1.0},
	"uncommon": {"name": "Uncommon", "color": Color(0.4, 0.9, 0.4), "stats": 2, "power": 1.1, "weight": 27.0, "price": 2.0},
	"rare": {"name": "Rare", "color": Color(0.35, 0.65, 1.0), "stats": 3, "power": 1.25, "weight": 9.5, "price": 4.5},
	"epic": {"name": "Epic", "color": Color(0.78, 0.42, 1.0), "stats": 4, "power": 1.45, "weight": 3.0, "price": 10.0},
	"legendary": {"name": "Legendary", "color": Color(1.0, 0.62, 0.12), "stats": 5, "power": 1.75, "weight": 0.5, "price": 25.0},
}
const RARITY_ORDER := ["common", "uncommon", "rare", "epic", "legendary"]

## stat: [label, base roll at item level 1, growth per item level, is a percentage]
const STATS := {
	"damage": ["damage", 2.5, 0.28, true],
	"health": ["health", 9.0, 2.6, false],
	"cooldown": ["faster recharge", 1.6, 0.1, true],
	"endurance": ["endurance", 5.0, 0.8, false],
	"crit": ["critical chance", 1.3, 0.1, true],
	"clout": ["Clout found", 4.0, 0.4, true],
}
## What each slot leans toward (its first stat).
const SLOT_STAT := {"mask": "crit", "suit": "health", "gloves": "damage", "belt": "endurance", "boots": "cooldown", "gizmo": "clout"}

const ITEM_BASE := {
	"mask": ["Domino Mask", "Cowl", "Goggles", "Visor", "Ski Mask", "Paper Bag"],
	"suit": ["Spandex", "Unitard", "Trench Coat", "Body Armor", "Bathrobe", "Leotard"],
	"gloves": ["Gloves", "Gauntlets", "Oven Mitts", "Knuckle Wraps", "Mittens"],
	"belt": ["Utility Belt", "Championship Belt", "Fanny Pack", "Sash", "Tool Belt"],
	"boots": ["Boots", "Moon Boots", "Sneakers", "Galoshes", "Roller Skates"],
	"gizmo": ["Pager", "Grapple Gun", "Police Scanner", "Lucky Coin", "Mystery Button", "Decoder Ring"],
}
const ITEM_PREFIX := {
	"common": ["Used", "Slightly Singed", "Thrift Store", "Hand-Me-Down", "Scuffed"],
	"uncommon": ["Reinforced", "Neighborhood", "Freshly Laundered", "Sidekick's"],
	"rare": ["Midnight", "Titanproof", "Electric", "Vigilante's"],
	"epic": ["Cosmic", "Thunderous", "Skyline", "Unstoppable"],
	"legendary": ["The Mayor's Missing", "Doctor Kaboom's", "The Original", "World-Famous"],
}
const ITEM_SUFFIX := {
	"damage": "of Kapow", "health": "of Not Dying", "cooldown": "of Again, Again!", "endurance": "of the Long Shift",
	"crit": "of the Cheap Shot", "clout": "of Shameless Promotion",
}

## Who hangs around each part of town: [name, job, hello, body].
const CONTACTS := {
	"docks": [["Dottie Marlowe", "Insurance Adjuster", "You break it, I file it. Got a minute?", "female"], ["Salty Pete", "Harbor Boss", "Pier's crawling with Red Hand again.", "male"]],
	"oldquarter": [["Mama Quan", "Noodle Shop Owner", "You look skinny. Work first, noodles after.", "female"], ["Father Bram", "Shelter Director", "Bless you. We're short on hands.", "male"]],
	"midtown": [["Roxy Volt", "Gossip Columnist", "Give me a headline, hero. A good one.", "female"], ["Sgt. Ortega", "Beat Cop", "Off the record? We could use you.", "male"]],
	"uptown": [["Mrs. Applewhite", "Block Association", "This block has standards, dear.", "female"], ["Coach Dunbar", "Rec Center Coach", "Kids are watching. Make it look good.", "male"]],
	"financial": [["Preston Vane III", "Very Rich Man", "I'd do it myself, but these shoes…", "male"], ["Agent Ito", "Audit Bureau", "Somebody is making money off all this damage.", "female"]],
}

## Repeatable jobs any contact can hand out. event/filter say what counts (see notify()).
const TEMPLATES := [
	{"title": "Sweep the Streets", "event": "ko", "filter": "", "count": 10, "text": "Knock out %d villains anywhere in the city."},
	{"title": "Gun Control", "event": "ko", "filter": "gunner", "count": 4, "text": "Take %d gunners off the street."},
	{"title": "Bigger They Are", "event": "ko", "filter": "brute", "count": 2, "text": "Bring down %d brutes. Bring friends."},
	{"title": "Break Up the Party", "event": "crew", "filter": "", "count": 2, "text": "Clear out %d whole street crews."},
	{"title": "Good Neighbor", "event": "job", "filter": "", "count": 6, "text": "Finish %d city jobs of any kind."},
	{"title": "Bob the Rebuilder", "event": "job", "filter": "rebuild", "count": 5, "text": "Rebuild %d floors. Somebody has to."},
	{"title": "Hearts and Minds", "event": "job", "filter": "serve,help,rescue", "count": 3, "text": "Serve, help or rescue residents %d times."},
	{"title": "Answer the Call", "event": "event_won", "filter": "", "count": 1, "text": "Events won when the radio goes off: %d. Press R to find one."},
	{"title": "Light Touch", "event": "clean_ko", "filter": "", "count": 5, "text": "Knock out %d enemies without breaking anything."},
	{"title": "Combo Breaker", "event": "ko_heavy", "filter": "", "count": 5, "text": "Finish %d enemies with your heavy or area power."},
]

## The main story. Each chapter opens at a level, from the contact named.
const STORY := [
	{"id": "s1", "level": 1, "contact": "Dottie Marlowe", "style": "docks", "title": "Who's Paying For This?", "event": "ko", "filter": "", "count": 6,
		"text": "Every time a hero fights, a bill lands on my desk. Lately the bills are… bigger than the damage. Knock out %d Red Hand and see what they're carrying.",
		"done": "Receipts? The Red Hand keep RECEIPTS? Stamped by City Hall?"},
	{"id": "s2", "level": 3, "contact": "Mama Quan", "style": "oldquarter", "title": "Noodles and Shakedowns", "event": "job", "filter": "", "count": 6,
		"text": "They break my window, a city man fixes it, and he bills ME. Same day, every week! Do %d city jobs so nobody has to pay that man.",
		"done": "The repair man knew my window was broken BEFORE it broke. You eat, then you think about that."},
	{"id": "s3", "level": 5, "contact": "Roxy Volt", "style": "midtown", "title": "Follow the Money", "event": "crew", "filter": "", "count": 3,
		"text": "My source says the crews get a schedule: which block, which day. Break up %d crews and find me one.",
		"done": "It's a calendar. With little gold stars. Who gives gangsters gold stars?"},
	{"id": "s4", "level": 8, "contact": "Mrs. Applewhite", "style": "uptown", "title": "The Block Association Knows", "event": "clean_ko", "filter": "", "count": 8,
		"text": "Dear, I taught half of City Hall to read. I know that handwriting. Stop %d of those hooligans WITHOUT breaking anything, and I'll tell you whose it is.",
		"done": "Lovely work, not one flowerpot. The handwriting belongs to the Mayor's office. He never could cross a T."},
	{"id": "s5", "level": 11, "contact": "Agent Ito", "style": "financial", "title": "Municipal Bonds", "event": "event_won", "filter": "", "count": 3,
		"text": "The repair fund is worth more than the police budget. It only pays out when heroes break things. Win %d events and keep every receipt.",
		"done": "So the city sends the villains, you stop them, and you pay for the damage. It's the perfect crime. It even has a ribbon-cutting."},
	{"id": "s6", "level": 15, "contact": "Dottie Marlowe", "style": "docks", "title": "The Mayor's Favorite Hero", "event": "ko", "filter": "brute", "count": 6,
		"text": "He's sent bigger ones, with your name on the paperwork. Put down %d brutes. Then we go see the Mayor.",
		"done": "He says he'd like to give you a medal. He also says he has never met your nemesis. You never told him you HAD a nemesis. To be continued…"},
]

var file := "user://character.json"
var role := ""
var debt := 0
## The two extra powers you've learned (see pool_powers.gd).
var pool: Array = ["", ""]
var pickups := {}
var badges: Array = []
var title := ""
var tallies := {}
## Your arch-nemeses (see nemesis.gd), the ones in jail, and clues about who hires them.
## Your sidekick (SidekickRoll.roll makes one).
var sidekick := {}
var nemeses: Array = []
var jail: Array = []
var memos := 0
## What each district looks like after you (see city_pulse.gd).
var city := {}
## Seconds left on a pep talk and on the insurance.
var pep_t := 0.0
var insured_t := 0.0
var clout := 0
var gear := {}
var bag: Array = []
## "fire_0" -> {"xp": 0.0, "rank": 1}
var powers := {}
var missions: Array = []
var story_done: Array = []
var standing := {}
var missions_finished := 0
var rng := RandomNumberGenerator.new()
var _since_broke := 99.0
var _next_id := 1
var _dirty := false
var _save_t := 0.0
var _offers := {}


func _ready() -> void:
	rng.randomize()
	load_character()
	Game.build_changed.connect(func() -> void: _dirty = true)
	Game.xp_changed.connect(func(_x: int, _l: int, _n: int) -> void: _dirty = true)
	Game.leveled_up.connect(func(l: int) -> void:
		_offers.clear()
		feed.emit("You are now level %d." % l, Color(1.0, 0.85, 0.2))
		var ch := next_chapter()
		if not ch.is_empty() and int(ch["level"]) == l:
			feed.emit("New story mission from %s in %s." % [ch["contact"], Island.style(ch["style"])["name"]], Color(1.0, 0.85, 0.2)))
	Game.collateral.connect(func(_a: int, _w: String, _p: Vector3) -> void: _since_broke = 0.0)


func _process(delta: float) -> void:
	pep_t = maxf(0.0, pep_t - delta)
	insured_t = maxf(0.0, insured_t - delta)
	_since_broke += delta
	_save_t -= delta
	if _dirty and _save_t <= 0.0:
		_save_t = 5.0
		save_character()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		if _dirty:
			save_character()


# --- Saving -----------------------------------------------------------------------

## Tests and screenshot tools (Game.day_ends off) never touch your real character.
func save_character(force := false) -> void:
	_dirty = false
	if not Game.day_ends and not force:
		return
	var b := {}
	for k in ["origin", "primary", "movement", "quirk"]:
		b[k] = Game.build.get(k, "")
	var d := {
		"version": 1, "level": Game.level, "xp": Game.xp, "build": b, "city": Game.district_seed,
		"clout": clout, "gear": gear, "bag": bag, "powers": powers, "missions": missions,
		"story_done": story_done, "standing": standing, "missions_finished": missions_finished, "next_id": _next_id,
		"role": role, "debt": debt, "pool": pool, "pickups": pickups, "badges": badges, "title": title, "tallies": tallies,
		"nemeses": nemeses, "jail": jail, "memos": memos, "blocks": city, "sidekick": sidekick,
	}
	# Write beside the save and swap it in, so a crash mid-write can't eat your character.
	var tmp := file + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(d, "  "))
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(file))


func reset() -> void:
	role = ""
	debt = 0
	pool = ["", ""]
	pickups = {}
	badges = []
	title = ""
	tallies = {}
	nemeses = []
	jail = []
	memos = 0
	city = {}
	sidekick = {}
	pep_t = 0.0
	insured_t = 0.0
	clout = 0
	gear = {}
	bag = []
	powers = {}
	missions = []
	story_done = []
	standing = {}
	missions_finished = 0
	_next_id = 1
	_offers.clear()
	Game.level = 1
	Game.xp = 0


func load_character() -> void:
	if not FileAccess.file_exists(file):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
	if not d is Dictionary:
		return
	Game.level = clampi(int(d.get("level", 1)), 1, MAX_LEVEL)
	Game.xp = int(d.get("xp", 0))
	Game.district_seed = int(d.get("city", 0))
	var b: Dictionary = d.get("build", {})
	if Game.POWER_SETS.has(b.get("primary", "")) and Game.MOVEMENTS.has(b.get("movement", "")) and Game.ORIGINS.has(b.get("origin", "")) and Game.QUIRKS.has(b.get("quirk", "")):
		for k in ["origin", "primary", "movement", "quirk"]:
			Game.build[k] = b[k]
	clout = int(d.get("clout", 0))
	gear = d.get("gear", {})
	bag = d.get("bag", [])
	powers = d.get("powers", {})
	missions = d.get("missions", [])
	story_done = d.get("story_done", [])
	standing = d.get("standing", {})
	missions_finished = int(d.get("missions_finished", 0))
	_next_id = int(d.get("next_id", 1))
	role = str(d.get("role", ""))
	if not Roles.LIST.has(role):
		role = ""
	debt = maxi(0, int(d.get("debt", 0)))
	pool = ["", ""]
	var pl: Array = d.get("pool", [])
	for i in mini(2, pl.size()):
		pool[i] = str(pl[i]) if PoolPowers.LIST.has(str(pl[i])) else ""
	pickups = d.get("pickups", {})
	badges = d.get("badges", [])
	title = str(d.get("title", ""))
	tallies = d.get("tallies", {})
	nemeses = d.get("nemeses", [])
	jail = d.get("jail", [])
	memos = int(d.get("memos", 0))
	city = d.get("blocks", {})
	sidekick = SidekickRoll.checked(d.get("sidekick", {}))


## A new game: a new city, new powers and a new sidekick. The old hero's files are set
## aside with today's date on them, not erased.
func new_game() -> void:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	for f in [file, Game.hero_file, Game.career_file]:
		if FileAccess.file_exists(f):
			DirAccess.rename_absolute(ProjectSettings.globalize_path(f), ProjectSettings.globalize_path("%s.%s.old" % [f, stamp]))
	reset()
	Game.fresh_start()
	ensure_sidekick()
	save_character()
	changed.emit()


## Everybody gets a sidekick. Nobody gets to pick.
func ensure_sidekick() -> Dictionary:
	if sidekick.is_empty():
		sidekick = SidekickRoll.roll(rng)
		_dirty = true
	return sidekick


func swap_price() -> int:
	return 60 + Game.level * 25


## Let this one go and see who answers the ad.
func swap_sidekick() -> bool:
	if clout < swap_price():
		return false
	clout -= swap_price()
	var was: String = sidekick.get("kind", "")
	for k in 12:
		sidekick = SidekickRoll.roll(rng)
		if sidekick["kind"] != was:
			break
	_dirty = true
	sidekick_changed.emit()
	changed.emit()
	return true


# --- Gear -------------------------------------------------------------------------

func roll_rarity(luck := 1.0) -> String:
	var total := 0.0
	for r in RARITY_ORDER:
		total += float(RARITY[r]["weight"]) * (1.0 if r == "common" else luck)
	var x := rng.randf() * total
	for r in RARITY_ORDER:
		x -= float(RARITY[r]["weight"]) * (1.0 if r == "common" else luck)
		if x <= 0.0:
			return r
	return "common"


func make_item(ilvl: int, rarity := "", slot := "") -> Dictionary:
	ilvl = maxi(1, ilvl)
	if rarity == "":
		rarity = roll_rarity()
	if slot == "":
		slot = SLOTS[rng.randi_range(0, SLOTS.size() - 1)]
	var pool: Array = STATS.keys()
	pool.erase(SLOT_STAT[slot])
	var picked: Array = [SLOT_STAT[slot]]
	while picked.size() < int(RARITY[rarity]["stats"]) and not pool.is_empty():
		var s: String = pool[rng.randi_range(0, pool.size() - 1)]
		pool.erase(s)
		picked.append(s)
	var stats := {}
	for s in picked:
		stats[s] = snappedf(_stat_at(s, ilvl, rarity) * rng.randf_range(0.85, 1.15), 0.1)
	var pre: Array = ITEM_PREFIX[rarity]
	var base: Array = ITEM_BASE[slot]
	var nm := "%s %s" % [pre[rng.randi_range(0, pre.size() - 1)], base[rng.randi_range(0, base.size() - 1)]]
	if picked.size() > 1:
		nm += " " + ITEM_SUFFIX[picked[1]]
	var it := {"id": _next_id, "name": nm, "slot": slot, "rarity": rarity, "ilvl": ilvl, "stats": stats, "up": 0}
	_next_id += 1
	return it


static func _stat_at(stat: String, ilvl: int, rarity: String) -> float:
	return (float(STATS[stat][1]) + float(STATS[stat][2]) * (ilvl - 1)) * float(RARITY[rarity]["power"])


## Puts loot in your bag. A full bag sells the item instead. Returns true if it was kept.
func give_item(it: Dictionary) -> bool:
	var r: Dictionary = RARITY[it["rarity"]]
	if bag.size() >= BAG_SIZE:
		var c := sale_price(it)
		add_clout(c)
		feed.emit("Bag full: sold %s for %d Clout." % [it["name"], c], Color(0.8, 0.8, 0.85))
		return false
	bag.append(it)
	_dirty = true
	feed.emit("Loot: %s%s" % [it["name"], "  (upgrade!)" if is_upgrade(it) else ""], r["color"])
	item_looted.emit(it)
	changed.emit()
	return true


func item_score(it: Dictionary) -> float:
	var s := 0.0
	for k in it.get("stats", {}):
		s += float(it["stats"][k]) / float(STATS[k][1])
	return s


func is_upgrade(it: Dictionary) -> bool:
	return not gear.has(it["slot"]) or item_score(it) > item_score(gear[it["slot"]]) + 0.05


func equip(it: Dictionary) -> void:
	if not bag.has(it):
		return
	bag.erase(it)
	if gear.has(it["slot"]):
		bag.append(gear[it["slot"]])
	gear[it["slot"]] = it
	_gear_dirty()


func equip_best() -> int:
	var n := 0
	for s in SLOTS:
		var best: Dictionary = {}
		for it in bag:
			if it["slot"] == s and is_upgrade(it) and (best.is_empty() or item_score(it) > item_score(best)):
				best = it
		if not best.is_empty():
			equip(best)
			n += 1
	return n


func sale_price(it: Dictionary) -> int:
	return int(round((4.0 + float(it["ilvl"]) * 2.0) * float(RARITY[it["rarity"]]["price"])))


func sell(it: Dictionary) -> void:
	if bag.has(it):
		bag.erase(it)
		add_clout(sale_price(it))
		changed.emit()


## Sells everything in the bag that isn't better than what you're wearing.
func sell_junk() -> int:
	var total := 0
	for it in bag.duplicate():
		if not is_upgrade(it) and it["rarity"] in ["common", "uncommon", "rare"]:
			total += sale_price(it)
			bag.erase(it)
	if total > 0:
		add_clout(total)
	changed.emit()
	return total


func upgrade_cost(it: Dictionary) -> int:
	return int(round(sale_price(it) * 3.0 * (1.0 + int(it.get("up", 0)) * 0.6)))


## Spend Clout to make a worn item 8% stronger, up to five times.
func upgrade(slot: String) -> bool:
	if not gear.has(slot):
		return false
	var it: Dictionary = gear[slot]
	var cost := upgrade_cost(it)
	if int(it.get("up", 0)) >= 5 or clout < cost:
		return false
	clout -= cost
	it["up"] = int(it.get("up", 0)) + 1
	for k in it["stats"]:
		it["stats"][k] = snappedf(float(it["stats"][k]) * 1.08, 0.1)
	_gear_dirty()
	return true


func _gear_dirty() -> void:
	_dirty = true
	gear_changed.emit()
	changed.emit()


## Total of one stat over everything you're wearing.
func stat(s: String) -> float:
	var t := 0.0
	for slot in gear:
		t += float(gear[slot]["stats"].get(s, 0.0))
	return t


static func stat_line(s: String, v: float) -> String:
	return "+%s%s %s" % [String.num(v, 1) if bool(STATS[s][3]) else str(int(round(v))), "%" if bool(STATS[s][3]) else "", STATS[s][0]]


func add_clout(n: int) -> int:
	clout += n
	_dirty = true
	changed.emit()
	return n


# --- Powers -----------------------------------------------------------------------

func power_state(set_id: String, slot: int) -> Dictionary:
	var k := "%s_%d" % [set_id, slot]
	if not powers.has(k):
		powers[k] = {"xp": 0.0, "rank": 1}
	return powers[k]


func power_rank(set_id: String, slot: int) -> int:
	var k := "%s_%d" % [set_id, slot]
	return int(powers[k]["rank"]) if powers.has(k) else 1


static func rank_needed(rank: int) -> float:
	return 8.0 + (rank - 1) * 10.0


## Learn an extra power in slot 0 (X) or 1 (Z). Free to swap whenever you like.
func set_pool(i: int, id: String) -> bool:
	if Game.level < PoolPowers.slot_level(i) or not PoolPowers.LIST.has(id):
		return false
	if pool[1 - i] == id:
		pool[1 - i] = pool[i]
	pool[i] = id
	_dirty = true
	var h := get_tree().get_first_node_in_group("heroes") as Hero
	if h and h.powers:
		h.powers.learn(pool)
	changed.emit()
	return true


func train_power(set_id: String, slot: int, amount: float) -> void:
	if slot > 2:
		return
	var p := power_state(set_id, slot)
	if int(p["rank"]) >= MAX_RANK:
		return
	p["xp"] = float(p["xp"]) + amount
	_dirty = true
	while int(p["rank"]) < MAX_RANK and float(p["xp"]) >= rank_needed(int(p["rank"])):
		p["xp"] = float(p["xp"]) - rank_needed(int(p["rank"]))
		p["rank"] = int(p["rank"]) + 1
		power_ranked.emit(set_id, slot, int(p["rank"]))
	changed.emit()


## Each rank: +5% damage and 2% faster recharge.
func rank_damage(set_id: String, slot: int) -> float:
	return 1.0 + (power_rank(set_id, slot) - 1) * 0.05


func rank_cooldown(set_id: String, slot: int) -> float:
	return 1.0 - (power_rank(set_id, slot) - 1) * 0.02


static func perk_text(slot: int) -> String:
	return "Every 4th use fires triple" if slot == 0 else "1 in 4 chance to recharge instantly"


# --- What happens in the game -----------------------------------------------------

## An enemy went down. slot is the power that finished it (-1 = a teammate or the city).
func enemy_down(kind: String, enemy_level: int, slot: int) -> void:
	var clean := _since_broke > 4.0
	var worth: float = {"thug": 1.0, "gunner": 1.2, "brute": 4.0, "boss": 20.0, "nemesis": 14.0, "saucer": 5.0, "mothership": 18.0}.get(kind, 1.0)
	if slot >= 0:
		train_power(Game.build["primary"], slot, worth * (1.5 if clean else 1.0))
	add_clout(int(round((2.0 + enemy_level * 0.8) * worth * (1.0 + stat("clout") / 100.0))))
	notify("ko", kind)
	if clean and slot >= 0:
		notify("clean_ko", kind)
	if slot >= 1:
		notify("ko_heavy", kind)


## Rolls what an enemy drops; {} for nothing.
func roll_drop(kind: String, enemy_level: int) -> Dictionary:
	var chance: float = {"thug": 0.13, "gunner": 0.16, "brute": 0.6, "boss": 1.0, "nemesis": 1.0}.get(kind, 0.1)
	if rng.randf() > chance:
		return {}
	var rarity := roll_rarity({"brute": 2.0, "boss": 6.0, "nemesis": 6.0}.get(kind, 1.0))
	if kind in ["boss", "nemesis"] and rarity in ["common", "uncommon"]:
		rarity = "rare"
	return make_item(enemy_level, rarity)


## Tells every active mission that something happened.
func notify(event: String, what := "", amount := 1) -> void:
	tally(event, amount)
	for m in missions.duplicate():
		if m["event"] != event or bool(m.get("ready", false)):
			continue
		var filter: String = m.get("filter", "")
		if filter != "" and not filter.split(",").has(what):
			continue
		m["have"] = mini(int(m["count"]), int(m["have"]) + amount)
		_dirty = true
		if int(m["have"]) >= int(m["count"]):
			finish_mission(m)
		else:
			mission_updated.emit(m)


# --- Arch-nemeses -----------------------------------------------------------------

## One nemesis from level 5, a second from level 12. New ones apply for the job right away.
func ensure_nemeses() -> void:
	var want := 0 if Game.level < Nemesis.UNLOCK else (1 if Game.level < Nemesis.SECOND else 2)
	while nemeses.size() < want:
		var taken: Array = jail.duplicate()
		for n in nemeses:
			taken.append(n["name"])
		nemeses.append(Nemesis.roll(taken, rng))
		_dirty = true


## Who shows up next: someone you haven't met first, then whoever you've seen least.
func next_nemesis() -> Dictionary:
	ensure_nemeses()
	var best := {}
	for n in nemeses:
		if best.is_empty() or int(n["met"]) < int(best["met"]):
			best = n
	return best


## Beaten: they learn from it and come back different. The third time, it's jail.
func nemesis_beaten(n: Dictionary, slot: int) -> bool:
	n["beaten"] = int(n["beaten"]) + 1
	n["learned"] = slot if slot < 3 else -1
	n["learned_set"] = Game.build["primary"] if slot >= 0 else ""
	memos += 1
	tally("nemesis")
	_dirty = true
	if int(n["beaten"]) >= Nemesis.STRIKES:
		nemeses.erase(n)
		jail.append(n["name"])
		tally("jailed")
		ensure_nemeses()
		return true
	var left: Array = Nemesis.GADGETS.keys()
	for g in n["gadgets"]:
		left.erase(g)
	if not left.is_empty():
		(n["gadgets"] as Array).append(left[rng.randi_range(0, left.size() - 1)])
	return false


# --- Your role, your debt, your pockets, your badges --------------------------------

## First pick is free; changing your mind costs Clout.
func role_cost() -> int:
	return 0 if role == "" else 60 + Game.level * 30


func set_role(id: String) -> bool:
	if id == role or not Roles.LIST.has(id) or clout < role_cost():
		return false
	clout -= role_cost()
	role = id
	feed.emit("You're a %s now." % Roles.LIST[id]["name"], Roles.LIST[id]["color"])
	_gear_dirty()
	return true


## The city never asks for more than about three quarters of a level's worth of work.
func debt_cap() -> int:
	return int(Game.xp_needed() * 0.75) * DOLLARS_PER_XP


func add_debt(amount: int, why := "") -> int:
	var before := debt
	debt = clampi(debt + amount, 0, maxi(debt, debt_cap()))
	var added := debt - before
	if added > 0:
		_dirty = true
		feed.emit("City Debt +%s%s" % [Game.money(added), (" for " + why) if why != "" else ""], Color(1.0, 0.5, 0.4))
		debt_changed.emit(debt)
		changed.emit()
	return added


func pay_debt(amount: int) -> int:
	var paid := mini(debt, maxi(0, amount))
	if paid <= 0:
		return 0
	debt -= paid
	_dirty = true
	tally("debt_paid", paid)
	if debt == 0:
		feed.emit("Debt free! All your XP is yours again.", Color(0.45, 1.0, 0.55))
	debt_changed.emit(debt)
	changed.emit()
	return paid


## Takes the city's half of some XP. Returns what's left for you.
func garnish(xp: int) -> int:
	if debt <= 0 or xp <= 1:
		return xp
	var share := mini(int(xp / 2.0), int(ceil(debt / float(DOLLARS_PER_XP))))
	pay_debt(share * DOLLARS_PER_XP)
	return xp - share


func debt_price() -> int:
	return int(ceil(debt / float(DOLLARS_PER_CLOUT)))


## Spend all the Clout it takes (or all you have) on your debt.
func buy_out_debt() -> int:
	var c := mini(clout, debt_price())
	if c <= 0:
		return 0
	clout -= c
	return pay_debt(c * DOLLARS_PER_CLOUT)


func give_pickup(id := "") -> bool:
	if id == "":
		var x := rng.randf() * 100.0
		for k in PICKUP_ORDER:
			x -= float(PICKUPS[k]["weight"])
			if x <= 0.0:
				id = k
				break
		if id == "":
			id = "hotdog"
	if int(pickups.get(id, 0)) >= PICKUP_MAX:
		return false
	pickups[id] = int(pickups.get(id, 0)) + 1
	_dirty = true
	feed.emit("Picked up: %s (%s)" % [String(PICKUPS[id]["name"]).capitalize(), PICKUPS[id]["text"]], PICKUPS[id]["color"])
	changed.emit()
	return true


## Prices follow the mood of the block you're standing on.
func pickup_price(id: String) -> int:
	var m := 1.0
	var s := get_tree().current_scene
	if s and s.get("pulse"):
		m = s.pulse.prices()
	return int(round((int(PICKUPS[id]["price"]) + Game.level) * m))


func buy_pickup(id: String) -> bool:
	var p := pickup_price(id)
	if clout < p or int(pickups.get(id, 0)) >= PICKUP_MAX:
		return false
	clout -= p
	return give_pickup(id)


func use_pickup(id: String, hero: Hero) -> bool:
	if int(pickups.get(id, 0)) <= 0 or hero.downed:
		return false
	match id:
		"hotdog":
			if hero.hp >= hero.max_hp:
				return false
			hero.heal(hero.max_hp * 0.4)
		"coffee":
			if hero.endurance >= hero.max_endurance - 1.0:
				return false
			hero.endurance = hero.max_endurance
		"pep":
			pep_t = 20.0
		"umbrella":
			insured_t = 20.0
	pickups[id] = int(pickups[id]) - 1
	_dirty = true
	pickup_used.emit(id)
	changed.emit()
	return true


func tally(key: String, n := 1) -> void:
	tallies[key] = int(tallies.get(key, 0)) + n
	_dirty = true
	for b in BADGES:
		if b["key"] == key and not badges.has(b["id"]) and int(tallies[key]) >= int(b["need"]):
			badges.append(b["id"])
			feed.emit("Badge earned: %s" % b["name"], Color(1.0, 0.82, 0.25))
			badge_earned.emit(b)
			if title == "":
				title = b["name"]


## The indoor job is done: pays out even if you were wearing a different mission.
func notify_site(m: Dictionary) -> void:
	tally("site")
	for k in missions.duplicate():
		if k["id"] == m["id"]:
			k["have"] = k["count"]
			finish_mission(k)


## It went wrong in there: no pay, and the contact remembers.
func lose_site(m: Dictionary, why: String) -> void:
	for k in missions.duplicate():
		if k["id"] == m["id"]:
			missions.erase(k)
	standing[m["contact"]] = maxi(0, int(standing.get(m["contact"], 0)) - 1)
	Sound.play("lose")
	feed.emit("Mission failed: %s. %s." % [m["title"], why.capitalize()], Color(1.0, 0.5, 0.4))
	_dirty = true
	changed.emit()


# --- Missions ---------------------------------------------------------------------

## The next story chapter you haven't finished ({} when the story is caught up).
func next_chapter() -> Dictionary:
	for ch in STORY:
		if not story_done.has(ch["id"]):
			return ch
	return {}


func has_mission(id: String) -> bool:
	for m in missions:
		if m["id"] == id:
			return true
	return false


## What a contact has for you right now: their story chapter first, then two odd jobs.
## Offers stay put until you take one or level up.
func offers_for(contact: String) -> Array:
	var out: Array = []
	var ch := next_chapter()
	if not ch.is_empty() and ch["contact"] == contact and not has_mission(ch["id"]) and Game.level >= int(ch["level"]):
		out.append(_from_chapter(ch))
	if not _offers.has(contact):
		var picks: Array = [_site_job(contact)]
		var pool := TEMPLATES.duplicate()
		while picks.size() < 2 and not pool.is_empty():
			var t: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
			pool.erase(t)
			picks.append(_from_template(t, contact))
		_offers[contact] = picks
	return out + _offers[contact]


func _from_chapter(ch: Dictionary) -> Dictionary:
	var n := int(ch["count"])
	return {"id": ch["id"], "story": true, "title": ch["title"], "contact": ch["contact"], "event": ch["event"], "filter": ch["filter"], "count": n, "have": 0,
		"text": String(ch["text"]) % n, "done": ch["done"], "xp": 160 + int(ch["level"]) * 60, "clout": 80 + int(ch["level"]) * 25, "rarity": "rare" if int(ch["level"]) < 10 else "epic"}


func _from_template(t: Dictionary, contact: String) -> Dictionary:
	var size: float = [0.75, 1.0, 1.5][rng.randi_range(0, 2)]
	var n := maxi(1, int(round(int(t["count"]) * size)))
	var id := "j%d" % _next_id
	_next_id += 1
	return {"id": id, "story": false, "title": t["title"], "contact": contact, "event": t["event"], "filter": t["filter"], "count": n, "have": 0,
		"text": String(t["text"]) % n, "done": "", "xp": int((55 + Game.level * 16) * (0.6 + size * 0.5)), "clout": int((25 + Game.level * 7) * size), "rarity": "uncommon" if size >= 1.0 else ""}


const SITE_TITLES := {"museum": "Night at the Museum", "china": "Bull Market", "startup": "Hostile Takeover", "warehouse": "Special Delivery", "bank": "Early Withdrawal", "lab": "Side Effects"}
const SITE_TEXTS := {
	"museum": "The Encore are 'performing' at the museum. Nobody bought a ticket. Everything in there is priceless, and they gave me the prices.",
	"china": "The Repo Men are shaking down Grandma at the china shop. Please, PLEASE watch your elbows.",
	"startup": "The Static are 'acquiring' a tech company. The fish is named Kevin and he is load-bearing for morale.",
	"warehouse": "The Red Hand have a shipment at Pier 13 nobody will admit to. Try to keep the evidence in one piece.",
	"bank": "Local 88 tunneled into the bank and came up in the lobby. They say it's a permit issue.",
	"lab": "The Static took over the laboratory. It's called Definitely Safe, so you can imagine.",
}
## The four kinds of indoor job: what's added to the title, and what to do.
const SITE_KINDS := {
	"boss": ["", "Go in and flatten whoever's in charge."],
	"hostages": [", With Hostages", "They've got people tied up in there. Untie every one. Fight or sneak, but a hit breaks your concentration, and don't you dare blast a hostage."],
	"bombs": [", But It's Ticking", "They left a bomb in every room, all on one timer. Defuse them all. If they go off, somebody has to pay for it, and it's you."],
	"escape": [", Then Run", "Grab one thing from the last room. The building won't like it. Be out the front door before the roof comes down."],
}


## An indoor job with a security deposit: keep the damage down and keep the bonus.
func _site_job(contact: String) -> Dictionary:
	var keys: Array = SITE_TITLES.keys()
	var th: String = keys[rng.randi_range(0, keys.size() - 1)]
	var id := "d%d" % _next_id
	_next_id += 1
	var kd: String = JobSite.KINDS[rng.randi_range(0, JobSite.KINDS.size() - 1)]
	var pay := {"boss": 1.0, "hostages": 1.2, "bombs": 1.35, "escape": 1.3}[kd] as float
	return {"id": id, "story": false, "kind": kd, "title": SITE_TITLES[th] + str(SITE_KINDS[kd][0]), "contact": contact, "event": "site", "filter": "", "count": 1, "have": 0,
		"text": "%s %s" % [SITE_TEXTS[th], SITE_KINDS[kd][1]], "done": "", "theme": th, "deposit": 250000,
		"xp": int((90 + Game.level * 24) * pay), "clout": int((40 + Game.level * 10) * pay), "rarity": "uncommon"}


## The indoor job you've taken on, if any.
func site_mission() -> Dictionary:
	for m in missions:
		if m["event"] == "site":
			return m
	return {}


func accept(m: Dictionary) -> bool:
	if missions.size() >= MAX_MISSIONS or has_mission(m["id"]) or (m["event"] == "site" and not site_mission().is_empty()):
		return false
	missions.append(m)
	if _offers.has(m["contact"]):
		(_offers[m["contact"]] as Array).erase(m)
		if (_offers[m["contact"]] as Array).is_empty():
			_offers.erase(m["contact"])
	_dirty = true
	feed.emit("Mission accepted: %s" % m["title"], Color(0.55, 0.9, 1.0))
	mission_updated.emit(m)
	changed.emit()
	return true


func abandon(m: Dictionary) -> void:
	missions.erase(m)
	_dirty = true
	changed.emit()


func finish_mission(m: Dictionary) -> void:
	missions.erase(m)
	missions_finished += 1
	standing[m["contact"]] = int(standing.get(m["contact"], 0)) + (3 if m["story"] else 1)
	if m["story"] and not story_done.has(m["id"]):
		story_done.append(m["id"])
	add_clout(int(m["clout"]))
	Sound.play("cashout")
	if String(m["rarity"]) != "":
		give_item(make_item(Game.level + 1, m["rarity"]))
	feed.emit("Mission complete: %s  (+%d XP, +%d Clout)" % [m["title"], int(m["xp"]), int(m["clout"])], Color(0.45, 1.0, 0.55))
	_dirty = true
	mission_done.emit(m)
	changed.emit()
	Game.add_xp(int(m["xp"]))


## How well a contact knows you.
func standing_name(contact: String) -> String:
	var s := int(standing.get(contact, 0))
	return "Best friend" if s >= 12 else ("Trusted" if s >= 6 else ("Friendly" if s >= 2 else "Stranger"))
