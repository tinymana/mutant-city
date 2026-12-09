class_name FirePowers
extends PowerSet
## Fire: Fireball (basic), Flame Cone (heavy), Fire Nova (area). Everything it touches burns.


func _setup() -> void:
	slots = [
		{"name": "Fireball", "cooldown": 0.32},
		{"name": "Flame Cone", "cooldown": 3.0},
		{"name": "Fire Nova", "cooldown": 9.0},
	]
	hit_words = ["FWOOSH!", "SIZZLE!", "FOOM!", "SCORCH!"]


func _basic() -> void:
	shoot(44.0, 0.3, func(p: Vector3, _c: Object) -> void:
		Combat.hit_sphere(hero, p, 1.7, info(14.0, {"burn": 6.0, "building": 0.8, "push": 2.0, "pop": 1.0}), Combat.HERO_TARGETS)
		Comic.burst(hero.get_tree(), p, color, 14, 5.0, 0.35, 0.4))


func _heavy() -> void:
	var from := hero.global_position + Vector3.UP * 1.3
	var dir := hero.aim_dir(from)
	spray(from + dir * 0.8, dir, 9.0, color, 90, 0.55)
	spray(from + dir * 0.8, dir, 7.0, Color(1.0, 0.85, 0.2), 40, 0.4)
	Combat.hit_sphere(hero, from, 10.0, info(32.0, {"burn": 9.0, "building": 1.3, "push": 6.0}), Combat.HERO_TARGETS, dir, 55.0)


func _area() -> void:
	var pos := hero.global_position
	Comic.ring(hero.get_tree(), pos, 9.0, color, 0.4)
	Comic.ring(hero.get_tree(), pos, 6.0, Color(1.0, 0.85, 0.2), 0.3)
	Comic.burst(hero.get_tree(), pos + Vector3.UP, color, 60, 14.0, 0.7, 0.7)
	Comic.sfx(hero.get_tree(), pos + Vector3.UP * 3.0, "FWOOOM!", color, 170)
	Combat.hit_sphere(hero, pos + Vector3.UP, 8.5, info(55.0, {"burn": 12.0, "building": 2.0, "push": 13.0, "pop": 6.0}), Combat.HERO_TARGETS)
