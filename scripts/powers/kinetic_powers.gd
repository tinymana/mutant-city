class_name KineticPowers
extends PowerSet
## Kinetic: Power Punch combo (basic), Shockwave (heavy), Ground Slam (area). Big hits, big knockback.

var _combo := 0
var _combo_timer := 0.0


func _setup() -> void:
	slots = [
		{"name": "Power Punch", "cooldown": 0.4},
		{"name": "Shockwave", "cooldown": 3.2},
		{"name": "Ground Slam", "cooldown": 9.0},
	]
	hit_words = ["POW!", "WHAM!", "THWAK!", "BIFF!", "KRAK!"]


func _process(delta: float) -> void:
	super._process(delta)
	_combo_timer = maxf(0.0, _combo_timer - delta)
	if _combo_timer <= 0.0:
		_combo = 0


func _basic() -> void:
	_combo = (_combo % 3) + 1
	_combo_timer = 1.0
	var target := enemy_ahead(7.0)
	var fwd := hero.forward_flat()
	if target:
		var to := target.global_position - hero.global_position
		to.y = 0.0
		fwd = to.normalized()
		if to.length() > 2.4:
			hero.velocity += fwd * minf(22.0, to.length() * 4.0)
	var center := hero.global_position + Vector3.UP * 1.2 + fwd * 1.7
	var big := _combo == 3
	Comic.burst(hero.get_tree(), center, color, 10 if not big else 22, 4.0 if not big else 8.0, 0.3)
	Combat.hit_sphere(hero, center, 2.1 if not big else 2.6, info(34.0 if big else 20.0, {"push": 15.0 if big else 6.0, "pop": 6.0 if big else 2.0, "building": 1.1 if big else 0.7}), Combat.HERO_TARGETS)


func _heavy() -> void:
	var fwd := hero.forward_flat()
	var start := hero.global_position
	for k in 6:
		var p := start + fwd * (2.0 + k * 2.4)
		hero.get_tree().create_timer(k * 0.05).timeout.connect(func() -> void:
			Comic.burst(hero.get_tree(), p + Vector3.UP * 0.3, color, 10, 6.0, 0.5, 0.4))
	Comic.sfx(hero.get_tree(), start + fwd * 6.0 + Vector3.UP * 2.0, "KRA-THOOM!", color, 130)
	Combat.hit_sphere(hero, start + Vector3.UP, 15.0, info(35.0, {"push": 16.0, "pop": 5.0, "building": 1.5, "stun": 0.4}), Combat.HERO_TARGETS, fwd, 34.0)


func _area() -> void:
	hero.velocity.y = 13.0
	hero.flying = false
	await hero.get_tree().create_timer(0.45).timeout
	if not is_inside_tree():
		return
	hero.velocity.y = -30.0
	await hero.get_tree().create_timer(0.12).timeout
	if not is_inside_tree():
		return
	var pos := hero.global_position
	Comic.ring(hero.get_tree(), pos, 8.0, color, 0.35)
	hero._crack_street(3.6)
	Comic.burst(hero.get_tree(), pos, Color(0.75, 0.7, 0.65), 50, 12.0, 0.7, 0.8)
	Comic.sfx(hero.get_tree(), pos + Vector3.UP * 2.0, "KA-THOOM!", color, 170)
	Combat.hit_sphere(hero, pos + Vector3.UP, 7.5, info(60.0, {"push": 11.0, "pop": 9.0, "building": 2.0, "stun": 0.8}), Combat.HERO_TARGETS)
