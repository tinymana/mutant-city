class_name HydroPowers
extends PowerSet
## Ice/Water: Ice Shard (basic, slows), Water Jet (heavy, blasts enemies back and puts out
## fires), Flash Freeze (area: freezes everything nearby; frozen enemies take extra damage).


func _setup() -> void:
	slots = [
		{"name": "Ice Shard", "cooldown": 0.28},
		{"name": "Water Jet", "cooldown": 3.0},
		{"name": "Flash Freeze", "cooldown": 10.0},
	]
	hit_words = ["KRSSH!", "SPLASH!", "TINK!", "FRZZT!"]


func _basic() -> void:
	shoot(50.0, 0.24, func(p: Vector3, _c: Object) -> void:
		Combat.hit_sphere(hero, p, 1.3, info(12.0, {"slow": 0.4, "building": 0.6, "push": 1.5}), Combat.HERO_TARGETS)
		Comic.burst(hero.get_tree(), p, Color(0.85, 0.97, 1.0), 12, 4.0, 0.25, 0.35))


func _heavy() -> void:
	var from := hero.global_position + Vector3.UP * 1.3
	var dir := hero.aim_dir(from)
	spray(from + dir * 0.8, dir, 12.0, Color(0.25, 0.6, 1.0), 110, 0.45)
	spray(from + dir * 0.8, dir, 10.0, Color(0.85, 0.97, 1.0), 40, 0.3)
	Comic.sfx(hero.get_tree(), from + dir * 5.0 + Vector3.UP, "SPLOOSH!", color, 120)
	Combat.hit_sphere(hero, from, 13.0, info(22.0, {"push": 18.0, "pop": 4.0, "building": 0.8, "extinguish": true}), Combat.HERO_TARGETS, dir, 36.0)


func _area() -> void:
	var pos := hero.global_position
	Comic.ring(hero.get_tree(), pos, 10.0, Color(0.85, 0.97, 1.0), 0.45)
	Comic.burst(hero.get_tree(), pos + Vector3.UP, Color(0.85, 0.97, 1.0), 70, 12.0, 0.45, 0.9)
	Comic.sfx(hero.get_tree(), pos + Vector3.UP * 3.0, "FRZZZT!", color, 170)
	Combat.hit_sphere(hero, pos + Vector3.UP, 9.5, info(35.0, {"freeze": 3.0, "building": 0.6}), Combat.HERO_TARGETS)
