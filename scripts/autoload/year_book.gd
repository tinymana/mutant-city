class_name YearBook
extends RefCounted
## The mayor's yearly report card. Every day you play is a month; after December, Mayor
## Biff Grandstand grades you in six subjects. A good year gets you a statue. A terrible
## one gets you jail (JobSite, kind "jail"). Everything lives in Game.career["year"].

const MAYOR := "Mayor Biff Grandstand"
const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
const LENGTH := 12
const LETTERS := ["A", "B", "C", "D", "F"]
const COLORS := {"A": Color(0.16, 0.62, 0.3), "B": Color(0.2, 0.5, 0.85), "C": Color(0.85, 0.6, 0.05), "D": Color(0.9, 0.42, 0.1), "F": Color(0.85, 0.16, 0.14)}
## [id, name, weight, limits for A B C D (per month), higher is better, the mayor's notes A..F]
const SUBJECTS := [
	["damage", "Other People's Property", 1.5, [100000.0, 300000.0, 750000.0, 1600000.0], false,
		["I can still find my office. Thank you.", "A few holes. I've seen worse. I've seen YOU do worse.", "My street is now a pond.", "We've stopped printing maps.", "What do you have against walls?"]],
	["hurt", "Not Hurting People", 2.0, [0.25, 0.8, 2.0, 4.0], false,
		["Nobody got squashed. Gold star.", "Mostly gentle.", "\"They walked into it\" is not a defense.", "The hospital named a wing after you. Not as a compliment.", "People duck when you wave."]],
	["helped", "Helping", 1.0, [6.0, 4.0, 2.0, 0.8], true,
		["My mother asked if you're single.", "Very neighborly.", "You held one door. I have the footage.", "Helping yourself doesn't count.", "Do you know what a citizen is?"]],
	["crime", "Villain Removal", 1.0, [55.0, 35.0, 18.0, 7.0], true,
		["The villains have formed a support group.", "Solid punching.", "You got some of them.", "They send you a holiday card.", "They voted you Employee of the Month."]],
	["trust", "Playing Well With Others", 1.0, [90.0, 75.0, 55.0, 35.0], true,
		["You're polling higher than me. Stop it.", "People like you. I asked twice.", "Mixed reviews. Two stars. \"Loud.\"", "Kids dress up as you to scare each other.", "I've denied knowing you. Four times."]],
	["debt", "Paying For Things", 1.0, [1.0, 250000.0, 800000.0, 1800000.0], false,
		["All paid up. I framed the check.", "A small tab. We'll allow it.", "You owe us a bridge.", "The accountant cries at lunch.", "I sold the good fountain because of you."]],
]
const FINAL := {
	"A": ["HERO OF THE YEAR!", "I'm putting up a statue. It was going to be of me, so I hope you're happy."],
	"B": ["PRETTY GOOD!", "Good year. Not statue good. Lunch good."],
	"C": ["PASSABLE", "You did save the city. You also sat on it. Try sitting less."],
	"D": ["ON PROBATION", "Three months' probation. Everything you break costs 25% extra."],
	"F": ["GO TO JAIL", "I have never written this on a report card before. I had to ask how to spell it."],
}


static func blank(num: int) -> Dictionary:
	return {"num": num, "months": 0, "damage": 0, "hurt": 0, "helped": 0.0, "crime": 0.0, "trust": 0.0}


static func year() -> Dictionary:
	if Game.career.is_empty():
		Game.load_career()
	if not Game.career.get("year") is Dictionary:
		Game.career["year"] = blank(1)
	return Game.career["year"]


## Writes a day into the year. A day you walked out on still counts for what you broke and
## who you hurt; it just doesn't turn the calendar.
static func add_day(stats: Dictionary, trust: float, owed: int, full := true) -> void:
	var y := year()
	y["damage"] = int(y["damage"]) + owed
	y["hurt"] = int(y["hurt"]) + int(stats.get("residents_hurt", 0))
	y["helped"] = float(y["helped"]) + int(stats.get("rescued", 0)) + int(stats.get("helped", 0)) + int(stats.get("served", 0)) * 0.34
	y["crime"] = float(y["crime"]) + int(stats.get("kos", 0)) + int(stats.get("events_won", 0)) * 8.0 - int(stats.get("events_lost", 0)) * 4.0 \
		+ int(stats.get("titan_kills", 0)) * 30.0 + int(stats.get("nemesis_beaten", 0)) * 10.0
	if full:
		y["months"] = int(y["months"]) + 1
		y["trust"] = float(y["trust"]) + trust


static func month_name(n: int) -> String:
	return MONTHS[clampi(n - 1, 0, LENGTH - 1)]


static func points(letter: String) -> int:
	return 4 - LETTERS.find(letter)


## Grades a year (finished or not).
static func grade(y: Dictionary, debt: int) -> Dictionary:
	var n := maxf(1.0, float(y["months"]))
	var out := {"num": int(y["num"]), "months": int(y["months"]), "subjects": []}
	var sum := 0.0
	var weight := 0.0
	var by := {}
	for s in SUBJECTS:
		var id: String = s[0]
		var v := float(debt) if id == "debt" else float(y[id]) / n
		var k := 0
		while k < 4 and (v < float(s[3][k]) if s[4] else v > float(s[3][k])):
			k += 1
		var letter: String = LETTERS[k]
		by[id] = letter
		sum += points(letter) * float(s[2])
		weight += float(s[2])
		var fact := ""
		match id:
			"damage":
				fact = "%s left broken" % Game.money(int(y["damage"]))
			"hurt":
				fact = "%d hurt" % int(y["hurt"])
			"helped":
				fact = "%d helped" % int(y["helped"])
			"crime":
				fact = "%d crime points" % maxi(0, int(y["crime"]))
			"trust":
				fact = "%d%% trust" % int(round(v))
			"debt":
				fact = "%s owed" % Game.money(debt)
		out["subjects"].append({"name": s[1], "grade": letter, "note": s[5][k], "fact": fact})
	var gpa := sum / weight
	var all := "A" if gpa >= 3.4 else "B" if gpa >= 2.6 else "C" if gpa >= 1.7 else "D" if gpa >= 0.95 else "F"
	# Flattening the city and the people in it is a fail, however many villains you caught.
	if by["damage"] == "F" and by["hurt"] == "F":
		all = "F"
	# Nobody gets a statue for squashing people.
	elif all == "A" and points(by["hurt"]) < 3:
		all = "B"
	out["gpa"] = gpa
	out["grade"] = all
	out["title"] = FINAL[all][0]
	out["comment"] = FINAL[all][1]
	return out


## December is over: grade it, hand out what you've got coming, start a new year.
static func finish() -> Dictionary:
	var c := Game.career
	var r := grade(year(), Rpg.debt)
	var got: Array[String] = []
	match r["grade"]:
		"A":
			var cl := 200 + Game.level * 20
			Rpg.add_clout(cl)
			got.append("+%d Clout" % cl)
			got.append("A statue of you, downtown")
			if Rpg.debt > 0:
				got.append("Half your City Debt forgiven (%s)" % Game.money(Rpg.pay_debt(int(Rpg.debt * 0.5))))
			c["statue"] = int(r["num"])
			Rpg.tally("year_a")
		"B":
			var cl := 100 + Game.level * 10
			Rpg.add_clout(cl)
			got.append("+%d Clout" % cl)
		"C":
			got.append("Nothing. That's what a C gets you.")
		"D":
			c["probation"] = 3
			got.append("3 months' probation: damage costs 25% extra")
		"F":
			c["sentence"] = clampi(5 + int(year()["hurt"]) / 20, 5, 8)
			got.append("%d jail chores, with people you put there" % int(c["sentence"]))
	r["got"] = got
	r["bail"] = bail()
	c["report"] = r
	var past: Array = c.get("reports", [])
	past.append({"year": r["num"], "grade": r["grade"]})
	while past.size() > 10:
		past.pop_front()
	c["reports"] = past
	c["year"] = blank(int(r["num"]) + 1)
	return r


static func bail() -> int:
	return 150 + Game.level * 40


static func jailed() -> bool:
	return int(Game.career.get("sentence", 0)) > 0


static func pay_bail() -> bool:
	if not jailed() or Rpg.clout < bail():
		return false
	Rpg.clout -= bail()
	Game.career["sentence"] = 0
	Rpg._dirty = true
	Rpg.save_character()
	Game.save_career()
	return true


## Halfway through the year he sends a note, so December isn't a surprise.
static func midyear() -> String:
	var r := grade(year(), Rpg.debt)
	var worst := {}
	for s in r["subjects"]:
		if worst.is_empty() or points(s["grade"]) < points(worst["grade"]):
			worst = s
	if points(worst["grade"]) >= 3:
		return "MAYOR'S MID-YEAR NOTE: ON TRACK FOR %s. KEEP GOING!" % _a(r["grade"])
	return "MAYOR'S MID-YEAR NOTE: ON TRACK FOR %s. WORK ON \"%s\"." % [_a(r["grade"]), String(worst["name"]).to_upper()]


static func _a(letter: String) -> String:
	return ("AN " if letter in ["A", "F"] else "A ") + letter
