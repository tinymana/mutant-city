class_name StormPowers
extends PowerSet
## Lightning: Arc (basic, jumps to a second target), Thunderbolt (heavy, straight down from
## the sky), Storm Front (area, a cloud that keeps striking). Lightning goes for people, not
## walls: it's the tidiest set in the city.


func _setup() -> void:
	slots = [
		{"name": "Arc", "cooldown": 0.36},
		{"name": "Thunderbolt", "cooldown": 3.6},
		{"name": "Storm Front", "cooldown": 11.0},
	]
	hit_words = ["ZAP!", "KZZZT!", "CRACKLE!", "TZING!"]


func _basic() -> void:
	var from := hero.hand_pos()
	var dir := hero.aim_dir(from).rotated(Vector3.UP, _fan)
	var hit := Combat.ray(hero, from, from + dir * 45.0, Combat.HERO_TARGETS, [hero.get_rid()])
	var at: Vector3 = hit["position"] if not hit.is_empty() else from + dir * 45.0
	bolt(from, at)
	if hit.is_empty():
		return
	Combat.hit_sphere(hero, at, 1.1, info(12.5, {"building": 0.35, "push": 1.0, "stun": 0.12}), Combat.HERO_TARGETS)
	var next := nearest_to(at, 9.0, Combat.receiver_of(hit.get("collider")))
	if next and hero.is_local:
		var p := next.global_position + Vector3.UP * 1.2
		bolt(at, p)
		next.take_hit(info(7.0, {"building": 0.0, "point": p}))


func _heavy() -> void:
	var p := aim_spot(45.0)
	if hero.target_ok(hero.target):
		p = hero.target_point(hero.target)
	strike(p)
	Comic.sfx(hero.get_tree(), p + Vector3.UP * 3.0, "KRA-KOOM!", color, 150)
	Combat.hit_sphere(hero, p, 3.4, info(48.0, {"stun": 1.0, "building": 0.8, "push": 6.0, "pop": 6.0}), Combat.HERO_TARGETS)


func _area() -> void:
	var c := hero.global_position
	Comic.sfx(hero.get_tree(), c + Vector3.UP * 4.0, "RRUMBLE…", color, 150)
	var cloud := Node3D.new()
	hero.get_tree().current_scene.add_child(cloud)
	cloud.global_position = c + Vector3.UP * 13.0
	for k in 7:
		Comic.sphere(cloud, randf_range(1.8, 3.2), Color(0.32, 0.32, 0.44), Vector3(randf_range(-5, 5), randf_range(-0.6, 0.8), randf_range(-5, 5)))
	for k in 9:
		await hero.get_tree().create_timer(0.42).timeout
		if not is_inside_tree() or not is_instance_valid(cloud):
			return
		cloud.global_position = cloud.global_position.lerp(hero.global_position + Vector3.UP * 13.0, 0.5)
		var under := cloud.global_position - Vector3.UP * 12.0
		var t: Node3D = null
		var near: Array[Node3D] = []
		for e in hero.get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(e) and not e.dead and Vector2(e.global_position.x - under.x, e.global_position.z - under.z).length() < 14.0:
				near.append(e)
		if not near.is_empty():
			t = near.pick_random()
		var p := t.global_position if t else under + Vector3(randf_range(-8, 8), 0, randf_range(-8, 8))
		using = 2
		bolt(cloud.global_position, p)
		Sound.at("zap", p)
		Combat.hit_sphere(hero, p + Vector3.UP, 2.4, info(24.0, {"building": 0.3, "stun": 0.5, "push": 4.0, "pop": 3.0}), Combat.HERO_TARGETS)
	cloud.queue_free()


func strike(p: Vector3) -> void:
	bolt(p + Vector3(randf_range(-3, 3), 34.0, randf_range(-3, 3)), p, 0.22)
	Comic.ring(hero.get_tree(), p, 4.0, color, 0.25)
	Comic.burst(hero.get_tree(), p, color, 34, 10.0, 0.3, 0.4)
