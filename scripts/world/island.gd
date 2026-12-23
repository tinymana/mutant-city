class_name Island
extends RefCounted
## Mutant City is an island: long and narrow like Manhattan, but our own. This is its map
## and the style rules that make each district look and play differently. The district
## generator reads a style; the city map draws the outline and the district zones.

## The island outline on the map, south tip at the bottom, in 0..1 map space.
const OUTLINE := [
	Vector2(0.47, 0.97), Vector2(0.40, 0.92), Vector2(0.37, 0.84), Vector2(0.38, 0.74), Vector2(0.35, 0.64),
	Vector2(0.36, 0.52), Vector2(0.39, 0.40), Vector2(0.42, 0.28), Vector2(0.46, 0.17), Vector2(0.52, 0.08),
	Vector2(0.58, 0.04), Vector2(0.62, 0.08), Vector2(0.62, 0.18), Vector2(0.60, 0.30), Vector2(0.60, 0.42),
	Vector2(0.62, 0.54), Vector2(0.61, 0.66), Vector2(0.60, 0.78), Vector2(0.58, 0.88), Vector2(0.53, 0.96),
]

## Shared style keys:
##   floors / tall_floors: storey ranges; tall_chance: odds a lot gets a tower
##   facades: wall colors; windows: window colors; glass: curtain-wall towers
##   fire_escapes, billboards, water_towers: 0..1 odds; trees: odds a lot is a garden
##   street_trees: trees along the sidewalks; lanterns: strings of lanterns over the streets
##   harbor: water along the south edge; outfits: the resident mix (Avatar.OUTFITS keys)
##   skyscrapers: how many whole blocks hold a tower; tower_stories: their height range;
##   skyline: how tall the distant city is
const DISTRICTS := {
	"financial": {
		"name": "Financial Spire",
		"blurb": "Glass towers on the island's south tip. Banks, bonds and very tall things to fall over.",
		"zone": Vector2(0.49, 0.89),
		"color": Color(0.35, 0.75, 0.95),
		"floors": Vector2i(6, 10), "tall_floors": Vector2i(13, 18), "tall_chance": 0.45,
		"facades": [Color(0.45, 0.55, 0.65), Color(0.6, 0.66, 0.72), Color(0.35, 0.4, 0.5), Color(0.78, 0.76, 0.7)],
		"windows": [Color(0.55, 0.85, 1.0), Color(0.75, 0.92, 1.0), Color(1.0, 0.9, 0.6)],
		"glass": 0.65, "fire_escapes": 0.0, "billboards": 0.1, "water_towers": 0.05, "trees": 0.03,
		"street_trees": 0.15, "lanterns": false, "skyscrapers": Vector2i(4, 5), "tower_stories": Vector2i(36, 57), "skyline": 1.6, "harbor": true,
		"outfits": ["business", "business", "business", "casual", "courier", "jeans_tee"],
	},
	"docks": {
		"name": "The Docks",
		"blurb": "Warehouses, piers and the Red Hand's home turf along the west shore.",
		"zone": Vector2(0.40, 0.76),
		"color": Color(0.95, 0.55, 0.25),
		"floors": Vector2i(3, 8), "tall_floors": Vector2i(10, 13), "tall_chance": 0.18,
		"facades": [Color(0.72, 0.36, 0.28), Color(0.82, 0.62, 0.45), Color(0.55, 0.52, 0.62), Color(0.42, 0.5, 0.62), Color(0.86, 0.78, 0.62), Color(0.62, 0.32, 0.38), Color(0.36, 0.42, 0.5), Color(0.7, 0.55, 0.38)],
		"windows": [Color(1.0, 0.86, 0.45), Color(1.0, 0.86, 0.45), Color(0.6, 0.85, 1.0)],
		"glass": 0.0, "fire_escapes": 0.6, "billboards": 0.45, "water_towers": 0.5, "trees": 0.08,
		"street_trees": 0.0, "lanterns": false, "skyscrapers": Vector2i(0, 1), "tower_stories": Vector2i(21, 30), "skyline": 1.0, "harbor": true,
		"outfits": ["worker", "worker", "casual", "jeans_tee", "hoodie", "courier", "elder"],
	},
	"oldquarter": {
		"name": "Old Quarter",
		"blurb": "Narrow brick streets strung with lanterns, family shops and the best noodles on the island.",
		"zone": Vector2(0.55, 0.72),
		"color": Color(0.95, 0.3, 0.3),
		"floors": Vector2i(3, 6), "tall_floors": Vector2i(7, 9), "tall_chance": 0.1,
		"facades": [Color(0.66, 0.3, 0.24), Color(0.78, 0.5, 0.36), Color(0.58, 0.24, 0.22), Color(0.85, 0.72, 0.55), Color(0.5, 0.36, 0.3)],
		"windows": [Color(1.0, 0.75, 0.4), Color(1.0, 0.6, 0.35), Color(1.0, 0.86, 0.5)],
		"glass": 0.0, "fire_escapes": 0.85, "billboards": 0.2, "water_towers": 0.35, "trees": 0.0,
		"street_trees": 0.0, "lanterns": true, "skyscrapers": Vector2i(0, 0), "tower_stories": Vector2i(18, 24), "skyline": 0.9, "harbor": false,
		"outfits": ["casual", "elder", "elder", "jeans_tee", "worker", "dress", "hoodie"],
	},
	"midtown": {
		"name": "Midtown Neon",
		"blurb": "The bright, loud heart of the city: towers, giant screens and crowds that never go home.",
		"zone": Vector2(0.49, 0.52),
		"color": Color(0.95, 0.35, 0.85),
		"floors": Vector2i(7, 12), "tall_floors": Vector2i(14, 20), "tall_chance": 0.35,
		"facades": [Color(0.32, 0.3, 0.42), Color(0.45, 0.4, 0.55), Color(0.62, 0.58, 0.66), Color(0.28, 0.34, 0.45), Color(0.72, 0.62, 0.55)],
		"windows": [Color(1.0, 0.45, 0.85), Color(0.4, 0.95, 1.0), Color(1.0, 0.9, 0.5), Color(0.75, 0.5, 1.0)],
		"glass": 0.3, "fire_escapes": 0.15, "billboards": 0.9, "water_towers": 0.1, "trees": 0.0,
		"street_trees": 0.0, "lanterns": false, "skyscrapers": Vector2i(3, 4), "tower_stories": Vector2i(30, 51), "skyline": 1.5, "harbor": false,
		"outfits": ["casual", "business", "courier", "athletic", "dress", "hoodie", "jeans_tee"],
	},
	"uptown": {
		"name": "Uptown",
		"blurb": "Brownstone rows and leafy streets up north, where everyone knows everyone.",
		"zone": Vector2(0.53, 0.26),
		"color": Color(0.45, 0.85, 0.4),
		"floors": Vector2i(3, 5), "tall_floors": Vector2i(6, 8), "tall_chance": 0.08,
		"facades": [Color(0.55, 0.36, 0.28), Color(0.62, 0.42, 0.32), Color(0.48, 0.32, 0.26), Color(0.7, 0.55, 0.42), Color(0.82, 0.72, 0.6)],
		"windows": [Color(1.0, 0.86, 0.55), Color(1.0, 0.8, 0.5)],
		"glass": 0.0, "fire_escapes": 0.25, "billboards": 0.05, "water_towers": 0.2, "trees": 0.12,
		"street_trees": 0.7, "lanterns": false, "skyscrapers": Vector2i(0, 1), "tower_stories": Vector2i(18, 27), "skyline": 0.9, "harbor": false,
		"outfits": ["casual", "elder", "athletic", "jeans_tee", "dress", "hoodie", "business"],
	},
}

## Districts that are on the map but not built yet.
const COMING_SOON := {
	"greenway": {"name": "Greenway Park", "zone": Vector2(0.50, 0.38)},
	"bridgeworks": {"name": "Bridgeworks", "zone": Vector2(0.56, 0.12)},
}

const ORDER := ["financial", "docks", "oldquarter", "midtown", "uptown"]


## Enemy levels in each district, like zones in an MMO.
const LEVELS := {"docks": Vector2i(1, 8), "oldquarter": Vector2i(3, 12), "midtown": Vector2i(5, 20), "uptown": Vector2i(8, 30), "financial": Vector2i(12, 50)}


static func level_range(id: String) -> Vector2i:
	return LEVELS.get(id, Vector2i(1, 50))


static func enemy_level(id: String, hero_level: int) -> int:
	var r := level_range(id)
	return clampi(hero_level + Game.rng.randi_range(-1, 1), r.x, r.y)


static func style(id: String) -> Dictionary:
	return DISTRICTS.get(id, DISTRICTS["docks"])


## Each district keeps the same streets every visit: its seed comes from the city seed.
static func seed_for(id: String, city_seed: int) -> int:
	return hash("%s:%d" % [id, city_seed])
