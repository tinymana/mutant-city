class_name GravityPowers
extends PowerSet
## Gravity: Gravity Bolt (basic), Crush (heavy, at the crosshair), Singularity (area: a black
## hole that drags enemies and cars in, then implodes).


func _setup() -> void:
	slots = [
		{"name": "Gravity Bolt", "cooldown": 0.34},
		{"name": "Crush", "cooldown": 4.0},
		{"name": "Singularity", "cooldown": 10.0},
	]
	hit_words = ["KRUNCH!", "WHUMP!", "VWOOM!", "SQUASH!"]


func _basic() -> void:
	shoot(40.0, 0.3, func(p: Vector3, _c: Object) -> void:
		Combat.hit_sphere(hero, p, 1.5, info(13.0, {"slow": 0.3, "building": 0.7, "push": 1.0, "pop": 4.0}), Combat.HERO_TARGETS)
		Comic.burst(hero.get_tree(), p, color, 12, 4.0, 0.3, 0.35))


func _aim_spot(max_range: float) -> Vector3:
	var p := hero.aim_point()
	var flat := p - hero.global_position
	if flat.length() > max_range:
		p = hero.global_position + flat.normalized() * max_range
	return p


func _heavy() -> void:
	var p := _aim_spot(35.0)
	Comic.ring(hero.get_tree(), p, 4.5, color, 0.3)
	Comic.burst(hero.get_tree(), p + Vector3.UP * 4.0, color, 30, 10.0, 0.5, 0.4)
	Comic.sfx(hero.get_tree(), p + Vector3.UP * 2.0, "KRUNCH!", color, 140)
	Combat.hit_sphere(hero, p, 4.0, info(42.0, {"stun": 1.4, "building": 2.3, "knockback": Vector3.DOWN * 6.0}), Combat.HERO_TARGETS)


func _area() -> void:
	var center := _aim_spot(30.0) + Vector3.UP * 2.0
	var hole := Comic.sphere(hero.get_tree().current_scene, 0.6, Comic.INK, center)
	var halo := Comic.sphere(hole, 1.0, color)
	halo.material_override = Comic.glow_material(Color(color.r, color.g, color.b, 0.45))
	Comic.sfx(hero.get_tree(), center + Vector3.UP * 2.0, "VWOOOOM!", color, 150)
	var t := 0.0
	while t < 2.0:
		await hero.get_tree().physics_frame
		if not is_inside_tree() or not is_instance_valid(hole):
			return
		var dt := get_physics_process_delta_time()
		t += dt
		hole.scale = Vector3.ONE * (1.0 + t * 1.2)
		for e in hero.get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(e) and e.has_method("pull_toward") and (e as Node3D).global_position.distance_to(center) < 13.0:
				e.pull_toward(center, 14.0)
		for c in hero.get_tree().get_nodes_in_group("cars"):
			var car := c as Car
			if is_instance_valid(car) and not car.cleared and car.global_position.distance_to(center) < 11.0:
				car.freeze = false
				car.apply_central_force((center - car.global_position).normalized() * car.mass * 30.0)
	hole.queue_free()
	Comic.burst(hero.get_tree(), center, color, 70, 16.0, 0.6, 0.6)
	Comic.ring(hero.get_tree(), center - Vector3.UP * 2.0, 7.0, color, 0.3)
	Comic.sfx(hero.get_tree(), center + Vector3.UP * 2.0, "KA-VOOM!", color, 170)
	Combat.hit_sphere(hero, center, 6.5, info(70.0, {"push": 13.0, "pop": 7.0, "building": 1.8}), Combat.HERO_TARGETS)
