class_name SidekickRoll
extends RefCounted
## Rolls a sidekick: a creature, a size, a name, a power and one bad habit. Every new hero
## gets their own. This is also where each creature's head and tail are built.

## feet: how tall they can come. fly: gets around in the air. voice: things they say.
const CREATURES := {
	"yeti": {"name": "Yeti", "fur": [Color(0.93, 0.96, 1.0), Color(0.72, 0.85, 1.0), Color(1.0, 0.86, 0.93)], "feet": Vector2(5.0, 11.0), "body": {"Huge": 0.9, "Muscle": 0.4},
		"voice": ["IS IT COLD IN HERE OR IS IT ME?", "SNACKS?", "I MELTED A LITTLE."]},
	"toad": {"name": "Toad", "fur": [Color(0.4, 0.68, 0.3), Color(0.6, 0.62, 0.25), Color(0.75, 0.42, 0.25)], "feet": Vector2(2.6, 9.0), "body": {"Heavy": 0.9},
		"voice": ["RIBBIT. I MEAN, JUSTICE.", "DON'T LICK ME.", "I ATE A BUG. HE WAS EVIL."]},
	"pigeon": {"name": "Pigeon", "fur": [Color(0.55, 0.6, 0.7), Color(0.8, 0.8, 0.84), Color(0.42, 0.44, 0.55)], "feet": Vector2(2.6, 7.0), "body": {"Slim": 0.7}, "fly": true,
		"voice": ["COO. THAT'S A THREAT.", "THIS IS MY CITY TOO.", "ANYONE EATING THAT?"]},
	"raccoon": {"name": "Raccoon", "fur": [Color(0.5, 0.5, 0.55), Color(0.42, 0.38, 0.36)], "feet": Vector2(2.6, 6.5), "body": {"Slim": 0.3},
		"voice": ["I FOUND THIS. IT WAS LOCKED.", "TRASH NIGHT!", "I KNOW A GUY."]},
	"lobster": {"name": "Lobster", "fur": [Color(0.9, 0.22, 0.16), Color(0.25, 0.4, 0.85)], "feet": Vector2(3.0, 9.0), "body": {"Muscle": 0.8},
		"voice": ["NO BUTTER. EVER.", "SNIP SNIP.", "I'VE SEEN THE TANK."]},
	"hamster": {"name": "Hamster", "fur": [Color(0.92, 0.7, 0.42), Color(0.95, 0.88, 0.78)], "feet": Vector2(2.4, 8.0), "body": {"Heavy": 0.8},
		"voice": ["MY CHEEKS ARE FULL OF EVIDENCE.", "I RAN ALL NIGHT. WENT NOWHERE.", "MMF MMMF!"]},
	"goose": {"name": "Goose", "fur": [Color(0.97, 0.97, 0.95), Color(0.62, 0.55, 0.45)], "feet": Vector2(3.0, 8.5), "body": {"Heavy": 0.4}, "fly": true,
		"voice": ["HONK.", "HONK!", "I CHOOSE VIOLENCE. HONK."]},
	"cactus": {"name": "Cactus", "fur": [Color(0.3, 0.6, 0.35), Color(0.42, 0.66, 0.3)], "feet": Vector2(3.0, 9.0), "body": {"Muscle": 0.3},
		"voice": ["FREE HUGS. FINAL OFFER.", "I'M NOT ANGRY. THIS IS MY FACE.", "DON'T NEED WATER. NEED RESPECT."]},
	"toaster": {"name": "Toaster", "fur": [Color(0.78, 0.8, 0.86), Color(0.95, 0.5, 0.45)], "feet": Vector2(2.6, 8.0), "body": {"Muscle": 0.6},
		"voice": ["DING!", "THEY'RE TOAST. GET IT?", "WARMING UP."]},
	"squid": {"name": "Squid", "fur": [Color(0.95, 0.5, 0.7), Color(0.55, 0.4, 0.85)], "feet": Vector2(3.0, 9.5), "body": {"Slim": 0.5},
		"voice": ["I HAVE THREE HEARTS. ALL FOR YOU.", "INK YOU VERY MUCH.", "LAND IS WEIRD."]},
	"moose": {"name": "Moose", "fur": [Color(0.45, 0.3, 0.2), Color(0.58, 0.42, 0.28)], "feet": Vector2(5.0, 11.0), "body": {"Huge": 0.8},
		"voice": ["SORRY! SORRY.", "WHERE'S THE SYRUP?", "I DON'T FIT IN CABS."]},
	"shark": {"name": "Shark", "fur": [Color(0.42, 0.55, 0.68), Color(0.35, 0.4, 0.5)], "feet": Vector2(3.0, 10.0), "body": {"Muscle": 0.9},
		"voice": ["I'M A VEGETARIAN. MOSTLY.", "DUN DUN. DUN DUN.", "IT'S THE TEETH, ISN'T IT?"]},
	"hotdog": {"name": "Hot Dog", "fur": [Color(0.85, 0.35, 0.22)], "feet": Vector2(3.0, 9.0), "body": {"Slim": 0.2},
		"voice": ["PLEASE DON'T ASK WHAT'S IN ME.", "RELISH THIS MOMENT.", "IT'S NOT A COSTUME."]},
}
const FRONT := ["Super", "Super", "Captain", "Mighty", "Kid", "Doctor", "Turbo", "Mega", "Danger", "The Incredible", "Agent", "Ultra", "Lil'", "Sir", "Professor", "Disco"]
const BACK := ["Boy", "Girl", "Jr.", "Pal", "3000", "Kid", "", "", "", "of Justice", "the Third", "PhD"]
## near: fights with their hands. Everything else is thrown from a distance.
const POWERS := {
	"smash": {"name": "Ground Pound", "text": "Jumps in and hits the street until everybody falls over.", "near": true, "color": Color(1.0, 0.65, 0.25)},
	"toss": {"name": "Heave Ho", "text": "Picks villains up and throws them. Up.", "near": true, "color": Color(1.0, 0.85, 0.3)},
	"roar": {"name": "Big Yell", "text": "So loud that villains forget what they were doing.", "near": true, "color": Color(1.0, 0.6, 0.9)},
	"blast": {"name": "Eye Beams", "text": "Nobody taught them this. They just started.", "near": false, "color": Color(1.0, 0.35, 0.3)},
	"chill": {"name": "Snowballs", "text": "Freezes villains solid, one at a time.", "near": false, "color": Color(0.6, 0.92, 1.0)},
	"nurse": {"name": "Field Medic", "text": "Patches you up when you're hurt. Throws bandages at everyone else.", "near": false, "color": Color(0.5, 1.0, 0.6)},
}
const HABITS := {
	"clumsy": {"name": "Clumsy", "text": "Bumps into things. Things you pay for."},
	"hugger": {"name": "Hugs cars", "text": "Loves cars. Loves them too hard."},
	"hungry": {"name": "Always hungry", "text": "Eats your hot dogs. When those run out, eats mailboxes."},
	"selfie": {"name": "Selfies", "text": "Stops mid-fight for a photo. It does get you a little Clout."},
	"narrator": {"name": "Narrates everything", "text": "Harmless. Endless."},
	"finder": {"name": "Finds things", "text": "Finds Clout on the ground. Don't ask whose."},
	"weepy": {"name": "Cries easily", "text": "Sobs so hard it puts out nearby fires."},
	"sleepy": {"name": "Naps", "text": "Falls asleep standing up, whenever, wherever."},
	"cannonball": {"name": "Cannonball!", "text": "Yells it. Does it. Leaves a hole in the street."},
}
const ORIGINS := [
	"Followed you home once. You said \"just for tonight.\"", "Won you in a raffle.", "Was already in your apartment when you moved in.",
	"Answered an ad you don't remember placing.", "Says you saved their life. You've never met.", "Court-ordered.",
	"Your mom said you had to bring them.", "Fell out of a truck. Got back up. Saluted.", "Is technically your boss's nephew.",
	"You left a window open.",
]


static func roll(r: RandomNumberGenerator) -> Dictionary:
	var kinds: Array = CREATURES.keys()
	var k: String = kinds[r.randi_range(0, kinds.size() - 1)]
	var c: Dictionary = CREATURES[k]
	var span: Vector2 = c["feet"]
	# Tiny or enormous is funnier than medium.
	var t := r.randf()
	t = t * 0.35 if r.randf() < 0.45 else (1.0 - t * 0.3 if r.randf() < 0.65 else t)
	var back: String = BACK[r.randi_range(0, BACK.size() - 1)]
	var nm := "%s %s %s" % [FRONT[r.randi_range(0, FRONT.size() - 1)], c["name"], back]
	return {"kind": k, "name": nm.strip_edges(), "feet": snappedf(lerpf(span.x, span.y, t), 0.5), "power": POWERS.keys()[r.randi_range(0, POWERS.size() - 1)],
		"habit": HABITS.keys()[r.randi_range(0, HABITS.size() - 1)], "origin": ORIGINS[r.randi_range(0, ORIGINS.size() - 1)],
		"seed": r.randi_range(1, 999999), "xp": 0, "met": 0}


## A sidekick from a save file or a friend's machine, or {} if it isn't one.
static func checked(d: Variant) -> Dictionary:
	if not d is Dictionary or not CREATURES.has(d.get("kind", "")) or not POWERS.has(d.get("power", "")) or not HABITS.has(d.get("habit", "")):
		return {}
	return {"kind": d["kind"], "name": str(d.get("name", "Sidekick")).left(40), "feet": clampf(float(d.get("feet", 6.0)), 2.0, 12.0), "power": d["power"], "habit": d["habit"],
		"origin": str(d.get("origin", "")), "seed": int(d.get("seed", 1)), "xp": maxi(0, int(d.get("xp", 0))), "met": int(d.get("met", 0))}


static func size_word(feet: float) -> String:
	var whole := int(feet)
	return "%d foot %d" % [whole, int(round((feet - whole) * 12.0))] if feet - whole > 0.1 else "%d feet tall" % whole


# --- What they look like ------------------------------------------------------------

static func look(d: Dictionary) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = int(d["seed"])
	var c: Dictionary = CREATURES[d["kind"]]
	var fur: Color = (c["fur"] as Array)[r.randi_range(0, (c["fur"] as Array).size() - 1)]
	var suit := Color.from_hsv(r.randf(), r.randf_range(0.65, 0.95), r.randf_range(0.5, 0.95))
	var trim := Color.from_hsv(fmod(suit.h + r.randf_range(0.3, 0.6), 1.0), 0.75, 0.98)
	var l := Avatar.hero_look("kinetic")
	# Bare fur on the arms and legs, a proper costume in the middle.
	for k in l["costume"]:
		l["costume"][k] = fur
	for k in ["torso", "upperarm"]:
		l["costume"][k] = suit
	l["costume"]["hips"] = trim
	l["skin"] = fur
	l["hair"] = fur
	l["hair_style"] = "none"
	l["accent"] = trim
	l["emblem"] = true
	l["emblem_color"] = trim
	l["body"] = (c["body"] as Dictionary).duplicate()
	var p := {"belt": trim, "boots": trim}
	if r.randf() < 0.75:
		p["cape"] = trim.darkened(0.12)
	if r.randf() < 0.5:
		p["gloves"] = trim
	l["pieces"] = p
	return l


static func _ball(to: Node3D, pos: Vector3, size: Vector3, color: Color, rot := Vector3.ZERO) -> void:
	var mi := Comic.sphere(to, 0.5, color, pos)
	mi.scale = size
	mi.rotation = rot
	mi.material_override = Comic.material(color, true, false, 0.03)


## Small hard-edged parts: teeth, beaks, antlers. Too little for an ink outline.
static func _bits(to: Node3D, pieces: Array) -> void:
	Comic.merged(to, pieces, false)


static func _eyes(to: Node3D, at: Vector3, gap: float, size: float, white := Color(1, 1, 1)) -> void:
	for s in [-1.0, 1.0]:
		_ball(to, at + Vector3(s * gap, 0, 0), Vector3(size, size, size * 0.6), white)
		_ball(to, at + Vector3(s * gap * 0.92, -0.004, size * 0.24), Vector3(size, size, size * 0.5) * 0.5, Color(0.06, 0.05, 0.09))


## Builds the head over the human one (it sits at about y 0.1, looking along +z), plus a
## tail or claws where they belong.
static func dress(a: Avatar, d: Dictionary) -> void:
	var h := a.bone_node("Head")
	var fur: Color = a.look["skin"]
	var dark := fur.darkened(0.35)
	var black := Color(0.08, 0.07, 0.1)
	match d["kind"]:
		"yeti":
			_ball(h, Vector3(0, 0.14, -0.02), Vector3(0.5, 0.56, 0.44), fur)
			for s in [-1.0, 1.0]:
				_ball(h, Vector3(s * 0.2, 0.02, 0.02), Vector3(0.2, 0.34, 0.24), fur)
				_ball(h, Vector3(s * 0.17, 0.4, 0), Vector3(0.09, 0.22, 0.09), Color(0.92, 0.85, 0.65), Vector3(0, 0, -s * 0.5))
			_ball(h, Vector3(0, 0.1, 0.13), Vector3(0.32, 0.34, 0.2), Color(0.4, 0.6, 0.85))
			_eyes(h, Vector3(0, 0.17, 0.21), 0.075, 0.1)
			_ball(h, Vector3(0, 0.1, 0.24), Vector3(0.08, 0.06, 0.06), Color(0.2, 0.3, 0.5))
			_bits(h, [{"size": Vector3(0.18, 0.05, 0.05), "pos": Vector3(0, 0.01, 0.215), "color": black}, {"size": Vector3(0.035, 0.07, 0.04), "pos": Vector3(-0.06, 0.03, 0.235), "color": Color.WHITE},
				{"size": Vector3(0.035, 0.07, 0.04), "pos": Vector3(0.06, 0.03, 0.235), "color": Color.WHITE}, {"size": Vector3(0.26, 0.05, 0.06), "pos": Vector3(0, 0.25, 0.2), "color": fur}])
		"toad":
			_ball(h, Vector3(0, 0.1, 0.03), Vector3(0.52, 0.34, 0.46), fur)
			_ball(h, Vector3(0, -0.02, 0.05), Vector3(0.42, 0.22, 0.38), fur.lightened(0.45))
			for s in [-1.0, 1.0]:
				_ball(h, Vector3(s * 0.15, 0.27, 0.06), Vector3(0.19, 0.19, 0.19), fur)
			_eyes(h, Vector3(0, 0.285, 0.13), 0.15, 0.14, Color(1.0, 0.85, 0.3))
			_bits(h, [{"size": Vector3(0.4, 0.022, 0.05), "pos": Vector3(0, 0.06, 0.25), "color": black}])
			for p in [Vector3(-0.2, 0.16, 0.12), Vector3(0.21, 0.13, 0.1), Vector3(0.05, 0.27, -0.05), Vector3(-0.1, 0.25, -0.1)]:
				_ball(h, p, Vector3.ONE * 0.06, dark)
		"pigeon":
			_ball(h, Vector3(0, 0.02, 0), Vector3(0.28, 0.24, 0.28), Color(0.25, 0.6, 0.5))
			_ball(h, Vector3(0, 0.16, 0.01), Vector3(0.34, 0.34, 0.36), fur)
			_eyes(h, Vector3(0, 0.2, 0.15), 0.11, 0.11, Color(1.0, 0.6, 0.2))
			_bits(h, [{"size": Vector3(0.09, 0.05, 0.2), "pos": Vector3(0, 0.14, 0.25), "color": Color(0.95, 0.7, 0.35)}, {"size": Vector3(0.11, 0.04, 0.06), "pos": Vector3(0, 0.18, 0.18), "color": Color.WHITE}])
			_wings(a, fur)
		"goose":
			_ball(h, Vector3(0, 0.06, -0.01), Vector3(0.3, 0.32, 0.3), fur)
			_ball(h, Vector3(0, 0.36, 0.0), Vector3(0.17, 0.56, 0.17), fur)
			_ball(h, Vector3(0, 0.66, 0.05), Vector3(0.24, 0.22, 0.3), fur)
			_eyes(h, Vector3(0, 0.7, 0.15), 0.08, 0.07)
			_bits(h, [{"size": Vector3(0.12, 0.05, 0.2), "pos": Vector3(0, 0.65, 0.27), "color": Color(1.0, 0.55, 0.15)}, {"size": Vector3(0.11, 0.03, 0.16), "pos": Vector3(0, 0.6, 0.25), "color": Color(0.9, 0.42, 0.1)},
				{"size": Vector3(0.09, 0.025, 0.05), "pos": Vector3(-0.07, 0.755, 0.15), "color": black, "rot": Vector3(0, 0, -0.45)}, {"size": Vector3(0.09, 0.025, 0.05), "pos": Vector3(0.07, 0.755, 0.15), "color": black, "rot": Vector3(0, 0, 0.45)}])
			_wings(a, fur)
		"raccoon":
			_ball(h, Vector3(0, 0.12, 0.0), Vector3(0.42, 0.36, 0.38), fur)
			for s in [-1.0, 1.0]:
				_ball(h, Vector3(s * 0.15, 0.3, -0.02), Vector3(0.13, 0.16, 0.07), fur)
				_ball(h, Vector3(s * 0.15, 0.3, 0.012), Vector3(0.07, 0.09, 0.04), Color(0.95, 0.9, 0.88))
				_ball(h, Vector3(s * 0.1, 0.14, 0.14), Vector3(0.18, 0.11, 0.12), black, Vector3(0, 0, -s * 0.35))
			_ball(h, Vector3(0, 0.05, 0.17), Vector3(0.18, 0.13, 0.2), Color(0.95, 0.93, 0.9))
			_ball(h, Vector3(0, 0.08, 0.27), Vector3(0.06, 0.05, 0.05), black)
			_eyes(h, Vector3(0, 0.15, 0.2), 0.09, 0.07)
			_tail(a, [fur, black, fur, black, fur], 0.17)
		"lobster":
			_ball(h, Vector3(0, 0.12, 0.0), Vector3(0.36, 0.38, 0.4), fur)
			for s in [-1.0, 1.0]:
				_ball(h, Vector3(s * 0.1, 0.33, 0.12), Vector3(0.05, 0.14, 0.05), fur)
				_bits(h, [{"size": Vector3(0.022, 0.5, 0.022), "pos": Vector3(s * 0.16, 0.5, 0.06), "color": dark, "rot": Vector3(-0.5, 0, -s * 0.5)}])
				var hand := a.bone_node("LeftHand" if s < 0.0 else "RightHand")
				_ball(hand, Vector3(-0.045, 0.16, 0), Vector3(0.17, 0.36, 0.13), fur, Vector3(0, 0, 0.2))
				_ball(hand, Vector3(0.1, 0.14, 0), Vector3(0.1, 0.26, 0.11), fur.lightened(0.12), Vector3(0, 0, -0.35))
			_eyes(h, Vector3(0, 0.4, 0.14), 0.1, 0.1)
			_bits(h, [{"size": Vector3(0.2, 0.03, 0.04), "pos": Vector3(0, 0.04, 0.19), "color": black}])
		"hamster":
			_ball(h, Vector3(0, 0.12, 0.0), Vector3(0.46, 0.4, 0.4), fur)
			for s in [-1.0, 1.0]:
				_ball(h, Vector3(s * 0.16, 0.02, 0.12), Vector3(0.24, 0.22, 0.24), Color(1.0, 0.96, 0.9))
				_ball(h, Vector3(s * 0.17, 0.3, -0.01), Vector3(0.14, 0.13, 0.06), fur)
				_ball(h, Vector3(s * 0.17, 0.3, 0.02), Vector3(0.08, 0.07, 0.04), Color(1.0, 0.65, 0.7))
			_eyes(h, Vector3(0, 0.16, 0.18), 0.11, 0.09, black.lightened(0.1))
			_ball(h, Vector3(0, 0.1, 0.22), Vector3(0.06, 0.045, 0.05), Color(1.0, 0.55, 0.6))
			_bits(h, [{"size": Vector3(0.07, 0.08, 0.03), "pos": Vector3(0, 0.0, 0.225), "color": Color.WHITE}])
		"cactus":
			_ball(h, Vector3(0, 0.2, 0.0), Vector3(0.36, 0.66, 0.34), fur)
			_ball(h, Vector3(0.24, 0.28, 0), Vector3(0.12, 0.3, 0.12), fur)
			_ball(h, Vector3(-0.23, 0.18, 0), Vector3(0.11, 0.24, 0.11), fur)
			var spikes: Array = []
			for k in 16:
				var ang := k * 2.4
				var y := -0.02 + k * 0.034
				spikes.append({"size": Vector3(0.014, 0.014, 0.07), "pos": Vector3(sin(ang) * 0.185, y, cos(ang) * 0.175), "color": Color(1.0, 0.97, 0.8), "rot": Vector3(0, ang, 0)})
			_bits(h, spikes)
			_eyes(h, Vector3(0, 0.2, 0.16), 0.075, 0.08)
			_bits(h, [{"size": Vector3(0.13, 0.025, 0.04), "pos": Vector3(0, 0.08, 0.17), "color": black}])
			for k in 5:
				_ball(h, Vector3(sin(k * TAU / 5.0) * 0.07, 0.55, cos(k * TAU / 5.0) * 0.07), Vector3(0.1, 0.05, 0.1), Color(1.0, 0.45, 0.7))
			_ball(h, Vector3(0, 0.57, 0), Vector3.ONE * 0.06, Color(1.0, 0.85, 0.3))
		"toaster":
			_bits(h, [
				{"size": Vector3(0.56, 0.38, 0.32), "pos": Vector3(0, 0.12, 0), "color": fur},
				{"size": Vector3(0.6, 0.05, 0.36), "pos": Vector3(0, -0.07, 0), "color": black.lightened(0.15)},
				{"size": Vector3(0.44, 0.02, 0.07), "pos": Vector3(0, 0.315, 0.07), "color": Color(1.0, 0.45, 0.15), "glow": 1.4},
				{"size": Vector3(0.44, 0.02, 0.07), "pos": Vector3(0, 0.315, -0.07), "color": Color(1.0, 0.45, 0.15), "glow": 1.4},
				{"size": Vector3(0.3, 0.2, 0.05), "pos": Vector3(-0.02, 0.4, 0.07), "color": Color(0.85, 0.6, 0.32)},
				{"size": Vector3(0.24, 0.14, 0.055), "pos": Vector3(-0.02, 0.4, 0.07), "color": Color(0.97, 0.84, 0.6)},
				{"size": Vector3(0.05, 0.09, 0.08), "pos": Vector3(0.31, 0.16, 0), "color": black.lightened(0.1)},
				{"size": Vector3(0.24, 0.03, 0.03), "pos": Vector3(0, 0.03, 0.165), "color": black},
			])
			_eyes(h, Vector3(0, 0.16, 0.165), 0.11, 0.12)
		"squid":
			_ball(h, Vector3(0, 0.36, -0.02), Vector3(0.36, 0.76, 0.34), fur)
			_ball(h, Vector3(0, 0.1, 0.02), Vector3(0.4, 0.34, 0.38), fur)
			for s in [-1.0, 1.0]:
				_ball(h, Vector3(s * 0.18, 0.6, -0.02), Vector3(0.24, 0.24, 0.05), fur.lightened(0.15), Vector3(0, 0, s * 0.7))
			for k in 6:
				var x := -0.15 + k * 0.06
				_ball(h, Vector3(x, -0.1, 0.13 - absf(x) * 0.3), Vector3(0.055, 0.26, 0.055), fur.lightened(0.12), Vector3(0.15, 0, x * 1.2))
			_eyes(h, Vector3(0, 0.15, 0.18), 0.12, 0.14)
		"moose":
			_ball(h, Vector3(0, 0.14, -0.02), Vector3(0.34, 0.38, 0.34), fur)
			_ball(h, Vector3(0, 0.03, 0.2), Vector3(0.26, 0.24, 0.38), fur.lightened(0.08))
			for s in [-1.0, 1.0]:
				_ball(h, Vector3(s * 0.05, 0.07, 0.38), Vector3(0.05, 0.05, 0.03), black)
				_ball(h, Vector3(s * 0.21, 0.24, -0.04), Vector3(0.18, 0.08, 0.06), fur, Vector3(0, 0, s * 0.3))
				var bone := Color(0.88, 0.76, 0.52)
				_bits(h, [
					{"size": Vector3(0.24, 0.06, 0.06), "pos": Vector3(s * 0.22, 0.36, -0.04), "color": bone, "rot": Vector3(0, 0, s * 0.45)},
					{"size": Vector3(0.26, 0.28, 0.05), "pos": Vector3(s * 0.42, 0.52, -0.04), "color": bone, "rot": Vector3(0, 0, -s * 0.25)},
					{"size": Vector3(0.05, 0.16, 0.05), "pos": Vector3(s * 0.36, 0.72, -0.04), "color": bone, "rot": Vector3(0, 0, -s * 0.1)},
					{"size": Vector3(0.05, 0.16, 0.05), "pos": Vector3(s * 0.48, 0.7, -0.04), "color": bone, "rot": Vector3(0, 0, -s * 0.35)},
					{"size": Vector3(0.05, 0.14, 0.05), "pos": Vector3(s * 0.57, 0.6, -0.04), "color": bone, "rot": Vector3(0, 0, -s * 0.8)}])
			_eyes(h, Vector3(0, 0.22, 0.13), 0.1, 0.09)
		"shark":
			_ball(h, Vector3(0, 0.14, 0.05), Vector3(0.38, 0.38, 0.62), fur)
			_ball(h, Vector3(0, 0.03, 0.06), Vector3(0.34, 0.24, 0.5), Color(0.95, 0.96, 0.98))
			_ball(h, Vector3(0, 0.38, -0.05), Vector3(0.05, 0.34, 0.2), fur, Vector3(-0.35, 0, 0))
			var teeth: Array = [{"size": Vector3(0.26, 0.07, 0.05), "pos": Vector3(0, 0.02, 0.29), "color": Color(0.5, 0.12, 0.18)}]
			for k in 6:
				teeth.append({"size": Vector3(0.026, 0.045, 0.03), "pos": Vector3(-0.1 + k * 0.04, 0.04, 0.315), "color": Color.WHITE, "rot": Vector3(0, 0, 0.78)})
			_bits(h, teeth)
			_eyes(h, Vector3(0, 0.2, 0.22), 0.13, 0.08)
			_tail(a, [fur, fur, fur], 0.16)
		"hotdog":
			_ball(h, Vector3(0, 0.22, 0.02), Vector3(0.27, 0.84, 0.27), fur)
			for s in [-1.0, 1.0]:
				_ball(h, Vector3(s * 0.15, 0.17, -0.05), Vector3(0.2, 0.7, 0.32), Color(0.93, 0.72, 0.4))
			var zig: Array = []
			for k in 7:
				zig.append({"size": Vector3(0.13, 0.035, 0.03), "pos": Vector3(0, 0.3 + k * 0.045, 0.15 - k * 0.008), "color": Color(1.0, 0.82, 0.15), "rot": Vector3(-0.15, 0, 0.6 if k % 2 == 0 else -0.6)})
			_bits(h, zig)
			_eyes(h, Vector3(0, 0.18, 0.15), 0.065, 0.085)
			_bits(h, [{"size": Vector3(0.1, 0.03, 0.03), "pos": Vector3(0, 0.08, 0.158), "color": black}])


static func _tail(a: Avatar, colors: Array, thick: float) -> void:
	var hip := a.bone_node("Hips")
	for k in colors.size():
		_ball(hip, Vector3(0, -0.02 + k * k * 0.018, -0.18 - k * 0.12), Vector3(thick, thick, 0.17), colors[k])


## Little wings that ride on the back.
static func _wings(a: Avatar, fur: Color) -> void:
	var back := a.bone_node("UpperChest")
	for s in [-1.0, 1.0]:
		_ball(back, Vector3(s * 0.26, 0.05, -0.16), Vector3(0.14, 0.5, 0.26), fur.darkened(0.12), Vector3(0.3, 0, s * 0.55))
		_ball(back, Vector3(s * 0.34, -0.12, -0.2), Vector3(0.1, 0.36, 0.18), fur.darkened(0.28), Vector3(0.4, 0, s * 0.75))
