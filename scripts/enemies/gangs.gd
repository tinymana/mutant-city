class_name Gangs
extends RefCounted
## The villain groups. Same three jobs in each (a fighter, a shooter, a heavy) plus a boss,
## but every group has its own look, its own mouth and one trick you have to learn.

const LIST := {
	"red_hand": {
		"name": "Red Hand", "tag": "RED HAND", "color": Color(1.0, 0.35, 0.3), "shot": Color(1.0, 0.3, 0.25),
		"units": {"thug": "Red Hand thug", "gunner": "Red Hand gunner", "brute": "Red Hand brute", "boss": "Big Mo"},
		"shouts": ["HEY!", "GET 'IM!", "IT'S A HERO!", "RED HAND!"], "raid": "RED HAND RAID",
		"trick": "Plain old muscle. Lots of it."},
	"moles": {
		"name": "Local 88", "tag": "LOCAL 88", "color": Color(1.0, 0.75, 0.25), "shot": Color(1.0, 0.8, 0.35),
		"units": {"thug": "Local 88 digger", "gunner": "Local 88 rivet man", "brute": "Local 88 driller", "boss": "The Foreman"},
		"shouts": ["BREAK'S OVER!", "HARD HATS ON!", "THAT'S OVERTIME!", "SCAB!"], "raid": "UNAUTHORIZED DIG",
		"trick": "They tunnel. If one vanishes, move."},
	"static": {
		"name": "The Static", "tag": "THE STATIC", "color": Color(0.45, 0.95, 1.0), "shot": Color(0.5, 0.95, 1.0),
		"units": {"thug": "Static rerun", "gunner": "Static antenna", "brute": "Static big screen", "boss": "Channel Zero"},
		"shouts": ["STAY TUNED!", "WE INTERRUPT THIS HERO!", "BZZZT!", "NO SIGNAL!"], "raid": "SIGNAL HIJACK",
		"trick": "They explode when they go down. Their shots drain endurance."},
	"encore": {
		"name": "The Encore", "tag": "THE ENCORE", "color": Color(1.0, 0.55, 0.9), "shot": Color(1.0, 0.7, 0.95),
		"units": {"thug": "Encore understudy", "gunner": "Encore spotlight", "brute": "Encore diva", "boss": "The Prima Donna"},
		"shouts": ["PLACES!", "FIVE, SIX, SEVEN, EIGHT!", "YOU'RE NOT ON THE LIST!", "BOO! BOOOO!"], "raid": "SURPRISE MATINEE",
		"trick": "Spotlights heal the others. Understudies get stronger when a friend falls."},
	"repo": {
		"name": "The Repo Men", "tag": "REPO MEN", "color": Color(0.55, 1.0, 0.55), "shot": Color(0.7, 1.0, 0.6),
		"units": {"thug": "Repo collector", "gunner": "Repo tow man", "brute": "Repo bouncer", "boss": "The Bailiff"},
		"shouts": ["PAST DUE!", "WE CALLED FIRST!", "NOTHING PERSONAL!", "SIGN HERE!"], "raid": "MASS REPOSSESSION",
		"trick": "They hook you and take your Clout. Knock them out to get it back."},
	# From out of town. They only turn up with a mothership (and, now and then, in jail).
	"visitors": {
		"name": "Zorble Vacation Club", "tag": "ZORBLE", "color": Color(0.5, 1.0, 0.85), "shot": Color(0.5, 1.0, 0.85),
		"units": {"thug": "Zorble greeter", "gunner": "Zorble photographer", "brute": "Zorble closer", "boss": "The Regional Manager", "saucer": "Tour saucer", "mothership": "The Mothership"},
		"shouts": ["GREETINGS!", "FREE GIFT!", "ONLY 90 MINUTES!", "SAY CHEESE!", "NO OBLIGATION!"], "raid": "GUIDED TOUR",
		"trick": "Their shots make you weightless for a moment."},
}

## Who works where. The first is the usual crowd.
const TURF := {
	"docks": ["red_hand", "red_hand", "moles"],
	"oldquarter": ["red_hand", "moles", "encore"],
	"midtown": ["static", "encore", "red_hand"],
	"uptown": ["encore", "repo", "static"],
	"financial": ["repo", "static", "repo"],
}


static func get_gang(id: String) -> Dictionary:
	return LIST.get(id, LIST["red_hand"])


static func pick(style: String) -> String:
	return (TURF.get(style, ["red_hand"]) as Array).pick_random()


## Dresses a body for its group.
static func dress(look: Dictionary, gang: String, kind: String, rng: RandomNumberGenerator) -> void:
	if gang == "red_hand":
		return
	var c: Dictionary = look["costume"]
	var p := {}
	var main := Color.WHITE
	var second := Color.WHITE
	match gang:
		"moles":
			main = Color(0.95, 0.55, 0.12).darkened(rng.randf() * 0.15)
			second = Color(0.24, 0.27, 0.4)
			p = {"boots": Color(0.4, 0.26, 0.14), "gloves": Color(0.75, 0.6, 0.35), "belt": Color(0.4, 0.26, 0.14)}
			look["hair_style"] = "none"
			look["accent"] = Color(0.95, 0.95, 0.5)
		"static":
			main = Color(0.36, 0.4, 0.48).lightened(rng.randf() * 0.12)
			second = Color(0.17, 0.18, 0.24)
			p = {"boots": second, "gloves": second, "shoulders": Color(0.55, 0.6, 0.7)}
			look["skin"] = Color(0.5, 0.55, 0.62)
			look["hair_style"] = "none"
			look["accent"] = Color(0.45, 0.95, 1.0)
		"encore":
			main = [Color(0.55, 0.12, 0.42), Color(0.2, 0.14, 0.32), Color(0.75, 0.62, 0.2)][rng.randi_range(0, 2)]
			second = Color(0.12, 0.09, 0.14)
			p = {"boots": second, "gloves": Color(0.95, 0.93, 0.9), "cape": Color(0.7, 0.1, 0.2)}
			look["accent"] = Color(1.0, 0.85, 0.4)
		"visitors":
			main = [Color(0.62, 0.34, 0.72), Color(0.9, 0.46, 0.62), Color(0.26, 0.5, 0.75)][rng.randi_range(0, 2)]
			second = Color(0.93, 0.9, 0.82)
			look["skin"] = Color(0.45, 0.85, 0.4).lightened(rng.randf() * 0.2)
			p = {"boots": Color(0.95, 0.8, 0.3), "gloves": look["skin"], "belt": Color(0.95, 0.8, 0.3)}
			look["hair_style"] = "none"
			look["accent"] = Color(0.95, 0.8, 0.3)
		"repo":
			main = Color(0.2, 0.34, 0.27).lightened(rng.randf() * 0.08)
			second = Color(0.16, 0.16, 0.18)
			p = {"boots": second, "belt": Color(0.8, 0.65, 0.2), "gloves": second}
			look["accent"] = Color(0.55, 1.0, 0.55)
	for k in ["torso", "upperarm", "forearm"]:
		c[k] = main
	for k in ["hips", "thighs", "shins"]:
		c[k] = second
	c["mask"] = look["skin"] if gang == "visitors" else (second if gang != "encore" else Color(0.97, 0.95, 0.9))
	if kind == "brute" or kind == "boss":
		p["shoulders"] = look["accent"]
	look["pieces"] = p
	if kind == "boss":
		look["emblem_color"] = look["accent"]


## Hats, helmets and television heads.
static func headgear(avatar: Avatar, gang: String, kind: String) -> void:
	var head := avatar.bone_node("Head")
	match gang:
		"moles":
			var hat := Color(1.0, 0.85, 0.15) if kind != "boss" else Color(0.96, 0.96, 0.96)
			Comic.merged(head, [
				{"size": Vector3(0.27, 0.12, 0.3), "pos": Vector3(0, 0.2, 0.01), "color": hat},
				{"size": Vector3(0.31, 0.03, 0.38), "pos": Vector3(0, 0.145, 0.03), "color": hat.darkened(0.1)},
				{"size": Vector3(0.08, 0.07, 0.05), "pos": Vector3(0, 0.2, 0.18), "color": Color(1.0, 0.98, 0.8), "glow": 1.8},
			])
		"static":
			var s := 1.0 if kind != "brute" else 1.35
			Comic.merged(head, [
				{"size": Vector3(0.4, 0.34, 0.32) * s, "pos": Vector3(0, 0.11, 0.0), "color": Color(0.3, 0.22, 0.2)},
				{"size": Vector3(0.3, 0.24, 0.05) * s, "pos": Vector3(0, 0.11, 0.155 * s), "color": Color(0.5, 0.95, 1.0), "glow": 1.1},
				{"size": Vector3(0.05, 0.05, 0.03), "pos": Vector3(-0.06, 0.14, 0.185 * s), "color": Color(0.05, 0.08, 0.12)},
				{"size": Vector3(0.05, 0.05, 0.03), "pos": Vector3(0.06, 0.14, 0.185 * s), "color": Color(0.05, 0.08, 0.12)},
				{"size": Vector3(0.02, 0.26, 0.02), "pos": Vector3(-0.07, 0.38 * s, 0), "color": Color(0.7, 0.72, 0.78), "rot": Vector3(0, 0, 0.45)},
				{"size": Vector3(0.02, 0.26, 0.02), "pos": Vector3(0.07, 0.38 * s, 0), "color": Color(0.7, 0.72, 0.78), "rot": Vector3(0, 0, -0.45)},
			])
		"encore":
			if kind == "brute" or kind == "boss":
				Comic.merged(head, [
					{"size": Vector3(0.2, 0.05, 0.2), "pos": Vector3(0, 0.23, 0), "color": Color(1.0, 0.82, 0.3)},
					{"size": Vector3(0.04, 0.12, 0.04), "pos": Vector3(-0.08, 0.3, 0.08), "color": Color(1.0, 0.82, 0.3)},
					{"size": Vector3(0.04, 0.16, 0.04), "pos": Vector3(0, 0.32, 0.09), "color": Color(1.0, 0.82, 0.3), "glow": 0.5},
					{"size": Vector3(0.04, 0.12, 0.04), "pos": Vector3(0.08, 0.3, 0.08), "color": Color(1.0, 0.82, 0.3)},
				])
			else:
				Comic.merged(head, [
					{"size": Vector3(0.24, 0.26, 0.22), "pos": Vector3(0, 0.33, -0.01), "color": Color(0.12, 0.09, 0.14)},
					{"size": Vector3(0.36, 0.03, 0.36), "pos": Vector3(0, 0.2, 0), "color": Color(0.12, 0.09, 0.14)},
					{"size": Vector3(0.25, 0.05, 0.23), "pos": Vector3(0, 0.23, -0.01), "color": Color(0.8, 0.15, 0.3)},
				])
		"visitors":
			# A big green head, bigger eyes, and a tour guide's visor.
			var s := 1.0 if kind != "brute" else 1.25
			var skin := Color(0.5, 0.87, 0.44)
			Comic.sphere(head, 0.25 * s, skin, Vector3(0, 0.17, -0.02))
			for x in [-0.1, 0.1]:
				var eye := Comic.sphere(head, 0.085 * s, Color(0.04, 0.05, 0.09), Vector3(x * s, 0.13, 0.17 * s))
				eye.scale = Vector3(0.8, 1.35, 0.6)
				eye.rotation.z = x * 3.5
				var stalk := Comic.box(head, Vector3(0.018, 0.2, 0.018), skin.darkened(0.2), Vector3(x * s, 0.46 * s, 0))
				stalk.rotation.z = -x * 3.0
				Comic.sphere(head, 0.045, Color.WHITE, Vector3(x * 1.35 * s, 0.57 * s, 0)).material_override = Comic.glow_material(Color(1.0, 0.45, 0.75))
			var visor := Comic.box(head, Vector3(0.36 * s, 0.03, 0.2), Color(1.0, 0.85, 0.3), Vector3(0, 0.285 * s, 0.2 * s))
			visor.rotation.x = 0.15
		"repo":
			Comic.merged(head, [
				{"size": Vector3(0.25, 0.1, 0.27), "pos": Vector3(0, 0.2, -0.01), "color": Color(0.16, 0.42, 0.26)},
				{"size": Vector3(0.22, 0.03, 0.16), "pos": Vector3(0, 0.165, 0.18), "color": Color(0.12, 0.3, 0.2)},
				{"size": Vector3(0.24, 0.06, 0.05), "pos": Vector3(0, 0.08, 0.13), "color": Color(0.05, 0.05, 0.07)},
			])
