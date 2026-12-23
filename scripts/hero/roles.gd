class_name Roles
extends RefCounted
## Hero roles, in the spirit of City of Heroes archetypes, except that each one is also a
## different deal with the city about property damage. Numbers are read by hero.gd (health,
## damage), power_set.gd (crits, holds, wall damage) and city_jobs.gd (repair speed).

const LIST := {
	"blaster": {"name": "Blaster", "color": Color(1.0, 0.5, 0.2),
		"text": "Hits harder than anyone. So does the bill.",
		"good": "+25% damage", "cost": "Everything you hit breaks 35% faster",
		"damage": 1.25, "health": 0.9, "walls": 1.35},
	"scrapper": {"name": "Scrapper", "color": Color(1.0, 0.85, 0.25),
		"text": "Up close and precise. The insurance company's favorite.",
		"good": "+12% critical chance", "cost": "You do 60% less damage to the city",
		"crit": 0.12, "walls": 0.4},
	"tanker": {"name": "Tanker", "color": Color(0.45, 0.75, 1.0),
		"text": "Better you than the building.",
		"good": "+50% health, take 20% less damage", "cost": "Villains near you leave the city alone. Hospital visits are free. -15% damage",
		"damage": 0.85, "health": 1.5, "armor": 0.8},
	"defender": {"name": "Defender", "color": Color(0.45, 1.0, 0.6),
		"text": "Patches people up. Patches walls up too.",
		"good": "You heal all the time", "cost": "Repairs go 60% faster and pay off double the debt",
		"regen": 0.018, "repair": 1.6},
	"controller": {"name": "Controller", "color": Color(0.8, 0.5, 1.0),
		"text": "Nothing gets broken if nobody can move.",
		"good": "1 in 4 hits locks the target down", "cost": "Locked-down villains can't smash anything. -10% damage",
		"damage": 0.9, "hold": 0.25},
}


static func get_role(id: String) -> Dictionary:
	return LIST.get(id, {})


## One number from your role, or the fallback if it doesn't have that trait.
static func trait_of(key: String, fallback := 1.0) -> float:
	return float(get_role(Rpg.role).get(key, fallback))
