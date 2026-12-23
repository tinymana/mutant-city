class_name PowerSet
extends Node
## Base for a hero's power set: three powers on Left click (basic), Right click (heavy)
## and Q (area). Each set fills in _basic, _heavy and _area. City of Heroes style: a set
## is themed, and later levels unlock more of its powers.

var hero: Hero
var color := Color.WHITE
var set_id := ""
var slots: Array[Dictionary] = []
var hit_words: Array = ["POW!"]
## Which power is hitting right now (so K.O.s train the right one).
var using := 0
var _fan := 0.0
var _uses := 0
var _crit := false


static func create(id: String, owner_hero: Hero) -> PowerSet:
	var p: PowerSet
	match id:
		"fire":
			p = FirePowers.new()
		"kinetic":
			p = KineticPowers.new()
		"gravity":
			p = GravityPowers.new()
		_:
			p = HydroPowers.new()
	p.hero = owner_hero
	p.set_id = id
	p.color = Game.POWER_SETS[id]["glow"]
	p.name = "Powers"
	p._setup()
	return p


## Override: fill `slots` with {name, cooldown} and set hit_words.
func _setup() -> void:
	pass


func _process(delta: float) -> void:
	for s in slots:
		s["timer"] = maxf(0.0, float(s.get("timer", 0.0)) - delta)


func ready_fraction(i: int) -> float:
	var s := slots[i]
	var cd := _cooldown(i)
	return 1.0 - clampf(float(s.get("timer", 0.0)) / maxf(cd, 0.01), 0.0, 1.0)


func _cooldown(i: int) -> float:
	var cd := float(slots[i]["cooldown"]) * hero.cooldown_mult * Rpg.rank_cooldown(set_id, i)
	if i == 2:
		cd *= hero.area_cooldown_mult
	return cd


func use(i: int) -> bool:
	if i >= slots.size() or hero == null or hero.downed:
		return false
	if float(slots[i].get("timer", 0.0)) > 0.0:
		return false
	slots[i]["timer"] = _cooldown(i)
	using = i
	var perk := Rpg.power_rank(set_id, i) >= Rpg.PERK_RANK
	if perk and i > 0 and Game.rng.randf() < 0.25:
		slots[i]["timer"] = 0.4
		Comic.sfx(get_tree(), hero.global_position + Vector3.UP * 2.8, "AGAIN!", color, 90)
	match i:
		0:
			_uses += 1
			_basic()
			if perk and _uses % 4 == 0:
				for f in [-0.1, 0.1]:
					_fan = f
					_basic()
				_fan = 0.0
		1:
			_heavy()
		2:
			_area()
	return true


func _basic() -> void:
	pass


func _heavy() -> void:
	pass


func _area() -> void:
	pass


## Damage after level, quirks and origin. Unstable heroes sometimes surge.
func dmg(base: float) -> float:
	var d := base * hero.damage_mult() * Rpg.rank_damage(set_id, using)
	if Game.rng.randf() < 0.03 + Rpg.stat("crit") / 100.0 + Roles.trait_of("crit", 0.0):
		d *= 2.0
		_crit = true
	if Game.has_quirk("unstable") and Game.rng.randf() < 0.15:
		d *= 2.0
		Comic.sfx(get_tree(), hero.global_position + Vector3.UP * 2.6, "SURGE!", color, 90)
	return d


func info(base_damage: float, extra := {}) -> Dictionary:
	_crit = false
	var i := {"damage": dmg(base_damage), "source": hero, "kind": set_id, "words": hit_words, "color": color, "slot": using}
	i["crit"] = _crit
	i.merge(extra, true)
	i["building"] = float(i.get("building", 1.0)) * Roles.trait_of("walls")
	if Game.rng.randf() < Roles.trait_of("hold", 0.0):
		i["stun"] = maxf(float(i.get("stun", 0.0)), 2.5)
		i["held"] = true
	return i


func shoot(speed: float, radius: float, on_hit: Callable, grav := 0.0) -> Projectile:
	var from := hero.hand_pos()
	var vel := (hero.aim_dir(from) * speed).rotated(Vector3.UP, _fan)
	var slot := using
	var landed := func(p: Vector3, c: Object) -> void:
		using = slot
		on_hit.call(p, c)
	return Projectile.launch(hero.get_tree().current_scene, from, vel, color, radius, Combat.HERO_TARGETS, landed, grav, [hero.get_rid()])


## The nearest enemy roughly in front of the camera, for melee lunges.
func enemy_ahead(max_dist: float, max_deg := 50.0) -> Node3D:
	var best: Node3D = null
	var best_d := max_dist
	var fwd := hero.forward_flat()
	for e in hero.get_tree().get_nodes_in_group("enemies"):
		var n := e as Node3D
		if n == null or not n.is_inside_tree() or n.get("dead"):
			continue
		var to := n.global_position - hero.global_position
		to.y = 0.0
		var d := to.length()
		if d < best_d and (d < 1.5 or rad_to_deg(fwd.angle_to(to.normalized())) < max_deg):
			best = n
			best_d = d
	return best


## A directed spray of particles: flame cones, water jets, shockwaves.
func spray(from: Vector3, dir: Vector3, length: float, fx_color: Color, amount := 60, size := 0.4) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = 0.45
	p.explosiveness = 0.85
	p.local_coords = false
	p.spread = 14.0
	p.initial_velocity_min = length * 1.6
	p.initial_velocity_max = length * 2.4
	p.gravity = Vector3.ZERO
	p.damping_min = 2.0
	p.damping_max = 4.0
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	mesh.material = Comic.glow_material(fx_color)
	p.mesh = mesh
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(0.4, 1.4))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	hero.get_tree().current_scene.add_child(p)
	p.global_position = from
	p.direction = dir.normalized()
	p.emitting = true
	hero.get_tree().create_timer(1.0).timeout.connect(p.queue_free)
