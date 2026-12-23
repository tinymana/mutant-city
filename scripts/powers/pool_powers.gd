class_name PoolPowers
extends RefCounted
## Extra powers any hero can learn, whatever their main set. Two slots: X from level 3, Z
## from level 7. Swap them any time in the hero sheet. Several are about the bill, not the
## fight: fixing things, hitting without breaking, or throwing somebody's car.

const X_LEVEL := 3
const Z_LEVEL := 7
const LIST := {
	"wind": {"name": "Second Wind", "text": "Heals you 35%, and friends around you", "cooldown": 20.0, "cost": 20.0, "sound": "heal", "color": Color(0.45, 1.0, 0.6)},
	"bubble": {"name": "Force Bubble", "text": "Nothing can hurt you for 5 seconds", "cooldown": 26.0, "cost": 25.0, "sound": "shield", "color": Color(0.55, 0.85, 1.0)},
	"chain": {"name": "Chain Lightning", "text": "Jumps between up to 7 villains. Never touches a wall", "cooldown": 9.0, "cost": 18.0, "sound": "zap", "color": Color(0.7, 0.75, 1.0)},
	"toss": {"name": "Car Toss", "text": "Throws the nearest car. Huge damage. It's still somebody's car", "cooldown": 8.0, "cost": 16.0, "sound": "creak", "color": Color(1.0, 0.7, 0.3)},
	"timeout": {"name": "Time Out", "text": "Everyone near you freezes in place for 4 seconds", "cooldown": 24.0, "cost": 28.0, "sound": "gravity", "color": Color(0.8, 0.6, 1.0)},
	"rewind": {"name": "Rewind", "text": "Un-breaks everything within 16 meters, and the bill with it", "cooldown": 30.0, "cost": 40.0, "sound": "fixed", "color": Color(1.0, 0.9, 0.5)},
	"gloves": {"name": "Kid Gloves", "text": "For 12 seconds your powers can't damage the city", "cooldown": 32.0, "cost": 15.0, "sound": "pickup", "color": Color(1.0, 0.65, 0.8)},
	"skyfall": {"name": "Skyfall", "text": "A meteor where you're aiming. There will be paperwork", "cooldown": 34.0, "cost": 45.0, "sound": "leap", "color": Color(1.0, 0.45, 0.2)},
	"shout": {"name": "Big Shout", "text": "Sends everyone in front of you flying", "cooldown": 10.0, "cost": 16.0, "sound": "sonic", "color": Color(1.0, 0.85, 0.35)},
}


static func slot_level(i: int) -> int:
	return X_LEVEL if i == 0 else Z_LEVEL


static func fire(ps: PowerSet, id: String) -> void:
	var hero := ps.hero
	var tree := hero.get_tree()
	var c: Color = LIST[id]["color"]
	var pos := hero.global_position
	match id:
		"wind":
			Comic.burst(tree, pos + Vector3.UP, c, 40, 6.0, 0.3, 0.8)
			Comic.ring(tree, pos, 9.0, c, 0.5)
			Comic.sfx(tree, pos + Vector3.UP * 2.8, "AAAH, BETTER!", c, 100)
			for h in tree.get_nodes_in_group("heroes"):
				# In co-op each machine heals its own hero, so a friend's breath reaches you too.
				if h is Hero and (h as Hero).is_local and not (h as Hero).downed and (h as Hero).global_position.distance_to(pos) < 14.0:
					(h as Hero).heal((h as Hero).max_hp * 0.35)
			for a in tree.get_nodes_in_group("ally_heroes"):
				if a.get("hp") != null and a.global_position.distance_to(pos) < 14.0:
					a.hp = minf(a.max_hp, a.hp + a.max_hp * 0.35)
		"bubble":
			hero.bubble_t = 5.0
			var b := Comic.sphere(hero, 1.5, c, Vector3(0, 1.0, 0))
			b.material_override = Comic.glow_material(Color(c.r, c.g, c.b, 0.22))
			b.create_tween().tween_property(b, "scale", Vector3.ONE, 0.2).from(Vector3.ONE * 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tree.create_timer(5.0).timeout.connect(func() -> void:
				if is_instance_valid(b):
					b.queue_free())
		"chain":
			var from := hero.hand_pos()
			var hit: Array = []
			var cur: Node3D = hero.target if hero.target_ok(hero.target) and hero.target is Enemy else ps.nearest_to(pos, 26.0, null)
			while cur and hit.size() < 7:
				var p := cur.global_position + Vector3.UP * 1.2
				ps.bolt(from, p, 0.12)
				hit.append(cur)
				if hero.is_local:
					cur.take_hit(ps.info(30.0 - hit.size() * 2.0, {"building": 0.0, "stun": 0.4, "point": p}))
				from = p
				cur = ps.nearest_to(p, 12.0, null, hit)
			if hit.is_empty():
				ps.bolt(from, hero.aim_point().limit_length(9999.0), 0.08)
		"toss":
			_toss(ps, c)
		"timeout":
			Comic.ring(tree, pos, 13.0, c, 0.6)
			Comic.sfx(tree, pos + Vector3.UP * 3.0, "TIME OUT!", c, 150)
			Combat.hit_sphere(hero, pos + Vector3.UP, 13.0, ps.info(6.0, {"stun": 4.0, "slow": 0.8, "building": 0.0}), Combat.ENEMIES)
		"rewind":
			_rewind(ps, c)
		"gloves":
			hero.gloves_t = 12.0
			Comic.sfx(tree, pos + Vector3.UP * 2.8, "GENTLY NOW…", c, 100)
			Comic.burst(tree, pos + Vector3.UP, c, 20, 3.0, 0.25, 0.6)
		"skyfall":
			_skyfall(ps, c)
		"shout":
			var from := pos + Vector3.UP * 1.4
			var dir := hero.aim_dir(from)
			ps.spray(from + dir, dir, 14.0, c, 90, 0.4)
			Comic.sfx(tree, from + dir * 4.0 + Vector3.UP, ["AND STAY OUT!", "NOT TODAY!", "HEEEEY!"].pick_random(), c, 150)
			Combat.hit_sphere(hero, from, 15.0, ps.info(18.0, {"push": 24.0, "pop": 8.0, "building": 0.4}), Combat.HERO_TARGETS, dir, 40.0)


static func _toss(ps: PowerSet, c: Color) -> void:
	var hero := ps.hero
	var car: Car = null
	var best := 17.0
	for n in hero.get_tree().get_nodes_in_group("cars"):
		var k := n as Car
		if is_instance_valid(k) and not k.cleared and k.global_position.distance_to(hero.global_position) < best:
			best = k.global_position.distance_to(hero.global_position)
			car = k
	if car == null:
		ps.refund()
		Comic.sfx(hero.get_tree(), hero.global_position + Vector3.UP * 2.6, "NO CARS HERE", c, 80)
		return
	if not hero.is_local:
		return
	Comic.sfx(hero.get_tree(), car.global_position + Vector3.UP * 2.5, "SORRY ABOUT YOUR CAR!", c, 90)
	var aim := hero.aim_point()
	car.freeze = false
	car.global_position += Vector3.UP * 1.2
	var to := aim - car.global_position
	var t := clampf(to.length() / 34.0, 0.25, 1.4)
	car.linear_velocity = to / t + Vector3.UP * 4.9 * t
	car.angular_velocity = Vector3(randf_range(-5, 5), randf_range(-3, 3), randf_range(-5, 5))
	await hero.get_tree().create_timer(t).timeout
	if not is_instance_valid(car) or not is_instance_valid(hero):
		return
	ps.using = 3
	var p := car.global_position
	Comic.ring(hero.get_tree(), p, 6.0, c, 0.35)
	Comic.sfx(hero.get_tree(), p + Vector3.UP * 2.5, "KRASH!", c, 170)
	car.take_hit({"damage": 9999.0, "source": hero, "point": p, "knockback": Vector3.UP * 3.0})
	Combat.hit_sphere(hero, p, 5.5, ps.info(75.0, {"push": 15.0, "pop": 7.0, "building": 1.4}), Combat.HERO_TARGETS)


static func _rewind(ps: PowerSet, c: Color) -> void:
	var hero := ps.hero
	var pos := hero.global_position
	Comic.ring(hero.get_tree(), pos, 16.0, c, 0.7)
	Comic.sfx(hero.get_tree(), pos + Vector3.UP * 3.0, "LET'S TRY THAT AGAIN!", c, 120)
	var m := hero.get_tree().current_scene
	if not hero.is_local or m == null or not m.get("district"):
		return
	var d: District = m.district
	for b in d.buildings:
		var off := (b.global_position - pos).abs()
		if maxf(off.x - b.footprint.x * 0.5, off.z - b.footprint.y * 0.5) < 14.0:
			for k in 3:
				if b.needs_repair():
					b.repair_step()
	for k in d.cars:
		if is_instance_valid(k) and k.is_wreck and not k.cleared and k.global_position.distance_to(pos) < 16.0:
			k.clear_wreck()
	for p in d.props:
		if p.broken and p._home.origin.distance_to(pos) < 16.0:
			p.restore()
	for k in d.craters.duplicate():
		if is_instance_valid(k) and not k.fixed and k.global_position.distance_to(pos) < 16.0:
			k.fill()


static func _skyfall(ps: PowerSet, c: Color) -> void:
	var hero := ps.hero
	var tree := hero.get_tree()
	var p := ps.aim_spot(60.0)
	var warn := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 8.0
	cm.bottom_radius = 8.0
	cm.height = 0.06
	warn.mesh = cm
	warn.material_override = Comic.glow_material(Color(c.r, c.g, c.b, 0.35))
	tree.current_scene.add_child(warn)
	warn.global_position = p + Vector3.UP * 0.15
	var rock := Comic.sphere(tree.current_scene, 2.2, Color(0.3, 0.2, 0.18), p + Vector3(-22, 60, -14))
	Comic.sphere(rock, 2.6, c).material_override = Comic.glow_material(Color(c.r, c.g, c.b, 0.4))
	rock.create_tween().tween_property(rock, "global_position", p, 1.1).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	await tree.create_timer(1.1).timeout
	if is_instance_valid(warn):
		warn.queue_free()
	if is_instance_valid(rock):
		rock.queue_free()
	if not is_instance_valid(hero) or not hero.is_inside_tree():
		return
	ps.using = 4
	Comic.ring(tree, p, 9.0, c, 0.45)
	Comic.burst(tree, p, c, 80, 18.0, 0.8, 0.9)
	Comic.sfx(tree, p + Vector3.UP * 4.0, "KRA-THOOOOOM!", c, 220)
	hero.shake(1.2)
	if hero.is_local and tree.current_scene.get("district"):
		Crater.make(tree.current_scene.district, p, 5.0 * Roles.trait_of("walls") if hero.gloves_t <= 0.0 else 0.0, true)
	Combat.hit_sphere(hero, p, 8.5, ps.info(130.0, {"push": 18.0, "pop": 10.0, "building": 2.6}), Combat.HERO_TARGETS)
