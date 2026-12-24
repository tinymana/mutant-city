class_name NightlyNews
extends RefCounted
## Writes the nightly news about your day: good press, mixed reviews or bad press, a
## headline built from the biggest story of the day, a few lines of coverage, and the
## anchor's sign-off. Same numbers as the patrol report, told the way the city saw it.

const ANCHOR := "Dana Brightwell"


## stats: Game.stats for the day. Returns {tone, headline, stories, signoff, score, lines}.
static func report(stats: Dictionary, trust: float, owed: int, district: String, jobs_done: int, hero_name: String) -> Dictionary:
	var kos := int(stats.get("kos", 0))
	var won := int(stats.get("events_won", 0))
	var lost := int(stats.get("events_lost", 0))
	var titans := int(stats.get("titan_kills", 0))
	var saved := int(stats.get("rescued", 0)) + int(stats.get("helped", 0))
	var fires := int(stats.get("fires_out", 0))
	var hurt := int(stats.get("residents_hurt", 0))
	var caused := int(stats.get("collateral", 0))
	var fixed := int(stats.get("repaired", 0))
	var wreck := int(stats.get("biggest_wreck", 0))
	var vols := int(stats.get("volunteer_fixes", 0))
	var score := kos * 1.0 + won * 6.0 - lost * 6.0 + titans * 25.0 + jobs_done * 1.5 + saved * 2.0 + fires * 3.0 \
		- hurt * 5.0 - int(stats.get("displaced", 0)) * 0.15 - int(stats.get("hospital", 0)) * 4.0 - int(stats.get("abducted", 0)) * 3.0 - owed / 150000.0 + (trust - 70.0) * 0.3
	var tone := "neutral"
	if score >= 18.0 and hurt <= 2 and trust >= 60.0:
		tone = "good"
	elif score < 0.0 or trust < 45.0 or hurt >= 6:
		tone = "bad"
	var hero := hero_name.to_upper() if hero_name != "" else "OUR HERO"
	var place := district.to_upper()
	var tlist: Array = stats.get("titans_list", [])
	var headline := ""
	var nem := str(stats.get("nemesis_name", "")).to_upper()
	# Lead with the biggest story of the day.
	if titans > 0:
		var tn: String = str(tlist[tlist.size() - 1]).to_upper() if not tlist.is_empty() else "THE TITAN"
		headline = {"good": "%s TOPPLES %s!" % [hero, tn], "neutral": "%s DOWN, BUT AT WHAT COST?" % tn, "bad": "TITAN BEATEN, %s BEATEN WORSE" % place}[tone]
	elif int(stats.get("invasions_beaten", 0)) > 0:
		headline = {"good": "%s CANCELS ALIEN VACATION" % hero, "neutral": "ALIENS LEAVE %s, GIVE IT TWO STARS" % place, "bad": "ALIENS LEAVE %s, CITING THE HERO" % place}[tone]
	elif int(stats.get("abducted", 0)) > 0:
		headline = "%d RESIDENT%s TAKEN TO 90-MINUTE PRESENTATION" % [int(stats["abducted"]), "" if int(stats["abducted"]) == 1 else "S"]
	elif int(stats.get("nemesis_beaten", 0)) > 0:
		headline = {"good": "%s TEARS UP %s'S PHONY BILLS" % [hero, nem], "neutral": "%s BEATEN; CITY ASKS WHO HIRED THEM" % nem, "bad": "%s BEATEN, REAL DAMAGE STILL VERY REAL" % nem}[tone]
	elif hurt >= 3:
		headline = "%d RESIDENTS HURT IN HERO'S FIGHT IN %s" % [hurt, place] if tone == "bad" else "HERO SAVES THE DAY, %d RESIDENTS HURT" % hurt
	elif wreck >= 1000000 or owed >= 1000000:
		headline = {"good": "%s FIGHT LEVELS A BLOCK, HERO HELPS REBUILD" % place, "neutral": "%s IN DAMAGE AS HERO BATTLES IN %s" % [Game.money(maxi(wreck, caused)), place], "bad": "HERO'S %s RAMPAGE LEAVES %s IN RUINS" % [Game.money(maxi(wreck, caused)), place]}[tone]
	elif won > 0:
		headline = {"good": "%s STOPS THE RED HAND IN %s" % [hero, place], "neutral": "RED HAND ROUTED IN %s; RESIDENTS SWEEP UP" % place, "bad": "HERO WINS FIGHT, LOSES THE NEIGHBORHOOD"}[tone]
	elif jobs_done >= 5 or saved >= 3:
		headline = {"good": "HERO SPENDS THE DAY HELPING %s" % place, "neutral": "BUSY DAY FOR %s IN %s" % [hero, place], "bad": "HERO BUSY, CITY STILL UNIMPRESSED"}[tone]
	else:
		headline = {"good": "QUIET DAY IN %s, AND THAT'S A GOOD THING" % place, "neutral": "QUIET DAY IN %s" % place, "bad": "WHERE WAS OUR HERO?"}[tone]
	var stories: Array[String] = []
	if kos > 0:
		stories.append("Street crews broken up across %s: %d villains knocked out." % [district, kos])
	if lost > 0:
		stories.append("%d call%s for help went unanswered." % [lost, "" if lost == 1 else "s"])
	if saved + fires > 0:
		stories.append("%d resident%s helped and %d fire%s put out." % [saved, "" if saved == 1 else "s", fires, "" if fires == 1 else "s"])
	if caused > 0:
		stories.append("Damage blamed on the hero: %s. Fixed so far: %s. Still owed: %s." % [Game.money(caused), Game.money(fixed), Game.money(owed)])
	if int(stats.get("nemesis_escaped", 0)) > 0:
		stories.append("%s got away, waving a stack of bills with our hero's name on them." % str(stats.get("nemesis_name", "A villain")))
	if int(stats.get("abducted", 0)) > 0:
		stories.push_front("%d taken by aliens. Families have received a postcard and a payment plan." % int(stats["abducted"]))
	if hurt > 0:
		stories.append("%d resident%s hurt in the crossfire." % [hurt, " was" if hurt == 1 else "s were"])
	var shut: Array = stats.get("shops_closed", [])
	if not shut.is_empty():
		stories.push_front("Closed tonight: %s%s." % [", ".join(shut.slice(0, 3)).capitalize(), " and %d more" % (shut.size() - 3) if shut.size() > 3 else ""])
	if int(stats.get("displaced", 0)) > 0:
		stories.push_front("%d residents have no home to go back to tonight." % int(stats["displaced"]))
	if int(stats.get("hospital", 0)) > 0:
		stories.append("%d taken to the hospital after waiting too long for help." % int(stats["hospital"]))
	if vols > 0:
		stories.append("Neighbors pitched in %d time%s to fix things up." % [vols, "" if vols == 1 else "s"])
	stories.append("Gazette poll: %d%% of residents trust their hero." % int(round(trust)))
	var signoff: String = {"good": "Sleep easy, Mutant City.", "neutral": "We'll be watching.", "bad": "The mayor's office has questions."}[tone]
	var lines := [
		["Villain K.O.s", str(kos)],
		["Events won / missed", "%d / %d" % [won, lost]],
		["City jobs done", str(jobs_done)],
		["Residents helped", str(saved)],
		["Damage YOU caused", Game.money(caused)],
		["Still owed", Game.money(owed)],
		["Residents YOU hurt", str(hurt)],
		["Biggest wreck", WreckMeter.commas(wreck)],
		["City trust", "%d%%" % int(round(trust))],
		["XP earned", "+%d" % int(stats.get("xp", 0))],
	]
	return {"tone": tone, "headline": headline, "stories": stories.slice(0, 5), "signoff": signoff, "score": score, "lines": lines, "district": district}
