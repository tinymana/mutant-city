class_name TitanRoster
extends RefCounted
## Every titan that can rise over Mutant City. The roster rotates: each titan attack picks
## the next one in line, so the city meets them all. To add a titan: build its model in
## Blender (art/mc_characters.blend, scene MC_Titans), export it to assets/titans/, write a
## Titan subclass for how it moves and fights, and add an entry here.

const TITANS := {
	"tyrannox": {
		"name": "TYRANNOX",
		"title": "The Scale King",
		"kind": "reptile",
		"model": "res://assets/titans/titan_reptile.glb",
		"hp": 4200.0,
		"scale": 1.45,
		"speed": 4.8,
		"xp": 600,
		"scales": Color(0.22, 0.3, 0.26),
		"scales_dark": Color(0.12, 0.17, 0.15),
		"belly": Color(0.62, 0.58, 0.44),
		"plates": Color(0.82, 0.86, 0.9),
		"glow": Color(0.3, 0.9, 1.0),
		"intro": "TYRANNOX has risen from the harbor!",
	},
}

const ORDER := ["tyrannox"]


## The next titan in the rotation.
static func next_id() -> String:
	var id: String = ORDER[Game.titan_index % ORDER.size()]
	Game.titan_index += 1
	return id


static func create(id: String) -> Titan:
	var info: Dictionary = TITANS[id]
	var t: Titan
	match info["kind"]:
		"reptile":
			t = ReptileTitan.new()
		_:
			t = ReptileTitan.new()
	t.setup(id, info)
	return t
