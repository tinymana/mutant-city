class_name SonicPowers
extends PowerSet
## Sound: Pulse (basic, goes through everyone in a line), Power Chord (heavy, a wall of noise
## that shatters shields and every window nearby), Bass Drop (area, up they go, down they come).


func _setup() -> void:
	slots = [
		{"name": "Pulse", "cooldown": 0.42},
		{"name": "Power Chord", "cooldown": 4.0},
		{"name": "Bass Drop", "cooldown": 10.0},
	]
	hit_words = ["WOMP!", "BWAAAM!", "DOOF!", "TWANG!"]


func _basic() -> void:
	var from := hero.hand_pos()
	var dir := hero.aim_dir(from).rotated(Vector3.UP, _fan)
	for k in 5:
		var p := from + dir * (2.0 + k * 3.4)
		hero.get_tree().create_timer(k * 0.035).timeout.connect(func() -> void: hoop(p, dir, 0.5 + k * 0.32))
	Combat.hit_sphere(hero, from, 19.0, info(14.0, {"building": 0.5, "push": 4.0, "pop": 1.5}), Combat.HERO_TARGETS, dir, 9.0)


func _heavy() -> void:
	var from := hero.global_position + Vector3.UP * 1.3
	var dir := hero.aim_dir(from)
	for k in 7:
		var p := from + dir * (1.5 + k * 2.2)
		hero.get_tree().create_timer(k * 0.03).timeout.connect(func() -> void: hoop(p, dir, 1.0 + k * 0.75))
	Comic.sfx(hero.get_tree(), from + dir * 6.0 + Vector3.UP, "BWAAAAAM!", color, 150)
	Sound.at("glass", from + dir * 8.0)
	Combat.hit_sphere(hero, from, 17.0, info(38.0, {"push": 14.0, "pop": 5.0, "building": 1.6, "stun": 0.8, "pierce": true}), Combat.HERO_TARGETS, dir, 32.0)


func _area() -> void:
	var c := hero.global_position
	hoop(c + Vector3.UP * 0.4, Vector3.UP, 9.0)
	Comic.sfx(hero.get_tree(), c + Vector3.UP * 3.0, "WUB WUB WUB…", color, 130)
	Combat.hit_sphere(hero, c + Vector3.UP, 10.0, info(20.0, {"knockback": Vector3.UP * 17.0, "building": 0.3}), Combat.HERO_TARGETS)
	await hero.get_tree().create_timer(0.75).timeout
	if not is_inside_tree():
		return
	using = 2
	Sound.at("sonicboom", c)
	hero._crack_street(3.2)
	Comic.ring(hero.get_tree(), c, 10.0, color, 0.35)
	Comic.sfx(hero.get_tree(), c + Vector3.UP * 3.0, "DROP!", color, 190)
	Comic.burst(hero.get_tree(), c, color, 50, 13.0, 0.5, 0.6)
	Combat.hit_sphere(hero, c + Vector3.UP * 2.0, 11.0, info(52.0, {"knockback": Vector3.DOWN * 12.0, "building": 1.4, "stun": 1.2}), Combat.HERO_TARGETS)


## A ring of sound, facing the way it travels.
func hoop(p: Vector3, dir: Vector3, r: float) -> void:
	if not is_inside_tree() or hero == null:
		return
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = r * 0.86
	tm.outer_radius = r
	tm.rings = 24
	tm.ring_segments = 5
	mi.mesh = tm
	mi.material_override = Comic.glow_material(Color(color.r, color.g, color.b, 0.75))
	hero.get_tree().current_scene.add_child(mi)
	mi.global_position = p
	mi.quaternion = Quaternion(Vector3.UP, dir.normalized()) if absf(dir.normalized().y) < 0.999 else Quaternion.IDENTITY
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * 1.5, 0.22)
	tw.tween_callback(mi.queue_free)
