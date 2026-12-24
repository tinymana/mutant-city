class_name Enemy
extends CharacterBody3D
## A Red Hand gang member: thug (melee), gunner (ranged), brute (shielded elite) or the boss,
## Big Mo. They chase the hero, smash the city when the hero is far away, and react to every
## power: burning, slowing, freezing, stuns and knockback.

signal died(enemy: Enemy)
signal phase_changed(phase: int)

const KINDS := {
	"thug": {"hp": 60.0, "speed": 6.8, "dmg": 7.0, "range": 2.3, "cd": 1.2, "xp": 10, "scale": 1.0, "jacket": Color(0.25, 0.27, 0.3), "skin": Color(0.55, 0.75, 0.45), "resist": 1.0},
	"gunner": {"hp": 45.0, "speed": 5.4, "dmg": 5.0, "range": 22.0, "cd": 1.6, "xp": 12, "scale": 0.95, "jacket": Color(0.42, 0.2, 0.5), "skin": Color(0.7, 0.62, 0.85), "resist": 1.0},
	"brute": {"hp": 240.0, "speed": 4.8, "dmg": 16.0, "range": 3.6, "cd": 2.6, "xp": 45, "scale": 1.5, "jacket": Color(0.5, 0.15, 0.12), "skin": Color(0.6, 0.6, 0.66), "resist": 0.45},
	"boss": {"hp": 1600.0, "speed": 5.6, "dmg": 24.0, "range": 5.0, "cd": 1.6, "xp": 300, "scale": 2.5, "jacket": Color(0.75, 0.12, 0.12), "skin": Color(0.5, 0.45, 0.62), "resist": 0.12},
	"saucer": {"hp": 230.0, "speed": 8.0, "dmg": 8.0, "range": 42.0, "cd": 3.4, "xp": 55, "scale": 2.2, "jacket": Color(0.7, 0.75, 0.85), "skin": Color(0.45, 0.85, 0.4), "resist": 0.6},
	"mothership": {"hp": 1500.0, "speed": 3.0, "dmg": 13.0, "range": 75.0, "cd": 2.4, "xp": 260, "scale": 7.0, "jacket": Color(0.7, 0.75, 0.85), "skin": Color(0.45, 0.85, 0.4), "resist": 0.0},
	"nemesis": {"hp": 620.0, "speed": 7.4, "dmg": 15.0, "range": 20.0, "cd": 1.9, "xp": 180, "scale": 1.12, "jacket": Color(0.4, 0.2, 0.5), "skin": Color(0.8, 0.6, 0.5), "resist": 0.4},
}

var kind := "thug"
var cfg: Dictionary
var max_hp := 45.0
var hp := 45.0
var dead := false
var target: Hero
var district: District
var phase := 1
var display_name := ""
## Which villain group (see gangs.gd). Set before setup().
var gang := "red_hand"
var _trick_t := 3.0
var _taken := 0
var _under := false
var level := 1
## The hero power that hit last (-1: a teammate, a car, the city).
var last_slot := -1
## Co-op. A puppet is a villain the host's machine is running; ours just shows it.
var puppet := false
var net_id := 0
## Lives only on this machine (indoor jobs).
var local_only := false
var look_seed := 0
var my_hit := 0
var _net_pos := Vector3.ZERO
var _net_yaw := 0.0
var _retarget := 0.0

var _attack_cd := 1.0
var _busy := 0.0
var _burn := 0.0
var _burn_t := 0.0
var _slow := 0.0
var _slow_t := 0.0
var _freeze_t := 0.0
var _stun_t := 0.0
var _knock := Vector3.ZERO
var _model: Node3D
var avatar: Avatar
var _flash := 0.0
var _swing_t := 0.0
var tumbling := false
var held := false
## A street crew hanging around a corner: idle until the hero comes close or attacks,
## then the whole crew fights; they give up the chase if the hero gets far away.
var loiter := false
## How close the hero gets before an idle crew notices.
var notice := 17.0
var aggro := true
var crew: Array = []
var _home := Vector3.ZERO
var _leash_t := 0.0
var _tumble_t := 0.0
var _last_kb := Vector3.ZERO
## Held up in the air by somebody's mind, and what happens when they let go.
var _float_t := 0.0
var _float_to := Vector3.ZERO
var _fling_t := 0.0
var _fling_vel := Vector3.ZERO
var _fling_dmg := 0.0
var _fling_slot := 0
var _fling_by: Variant = null
var _fling_hit: Array = []
var _adrift := false
var _mind_t := 0.0
var _swing_dir := Vector3.ZERO
var _swing_both := false
var _vandal: Node3D
var _think := 0.0
var _avoid := 0.0
var _avoid_dir := Vector3.ZERO
var _boss_step := 0
var _summon_t := 14.0
var _charge_t := 0.0
var _charge_dir := Vector3.ZERO
var _charge_hit_hero := false
var _ice: MeshInstance3D


## Enemies are a level near yours, inside the district's level range (Island.level_range).
func setup(k: String, hero: Hero, d: District, hp_scale := 1.0, lvl := 0) -> void:
	kind = k
	cfg = KINDS[k].duplicate()
	target = hero
	district = d
	level = lvl if lvl > 0 else Island.enemy_level(d.style_id if d else "docks", Game.level)
	cfg["dmg"] = float(cfg["dmg"]) * (1.0 + (level - 1) * 0.05)
	max_hp = float(cfg["hp"]) * hp_scale * (1.0 + (level - 1) * 0.1)
	hp = max_hp
	display_name = str(Gangs.get_gang(gang)["units"].get(k, "Arch-nemesis"))
	if k == "boss":
		display_name = display_name.to_upper()
	_trick_t = randf_range(2.0, 6.0)


func _ready() -> void:
	if look_seed == 0:
		look_seed = randi() % 16000000 + 1
	add_to_group("enemies")
	collision_layer = Combat.ENEMIES
	collision_mask = Combat.WORLD | Combat.PROPS | Combat.ENEMIES | Combat.HERO
	var s := float(cfg["scale"])
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42 * s
	cap.height = 1.85 * s
	cs.shape = cap
	cs.position.y = 0.92 * s
	add_child(cs)
	_build_model()
	_attack_cd = randf_range(0.5, 1.5)
	Net.register(self)


func _physics_process(delta: float) -> void:
	if dead:
		return
	if puppet:
		_puppet_step(delta)
		return
	if Net.hosting:
		_retarget -= delta
		if _retarget <= 0.0:
			_retarget = 0.8
			_nearest_hero()
	_tick_status(delta)
	if dead:
		return
	# Thugs keep their eyes (and gunners their shoulders) on the hero.
	if avatar and not avatar.ragdolling:
		if aggro and target and is_instance_valid(target) and target.global_position.distance_to(global_position) < 35.0:
			avatar.look_at_point(target.global_position + Vector3.UP * 1.4, 0.35 if kind == "gunner" else 0.15, 1.0)
		else:
			avatar.look_at_point(global_position, 0.0, 0.0)
	if held or _under:
		return
	if tumbling:
		_tumble_step(delta)
		return
	_attack_cd -= delta
	_busy = maxf(0.0, _busy - delta)
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			_tint()
	var frozen := _freeze_t > 0.0 or _stun_t > 0.0
	var move := Vector3.ZERO
	if kind == "boss" and _charge_t > 0.0:
		_charge_step(delta)
		move = _charge_dir * 27.0
	elif not frozen and _busy <= 0.0:
		move = _decide(delta)
	var slow_mult := 1.0 - (_slow if _slow_t > 0.0 else 0.0)
	velocity.x = move.x * slow_mult + _knock.x
	velocity.z = move.z * slow_mult + _knock.z
	if is_on_floor() and velocity.y < 0.0:
		velocity.y = -1.0
	velocity.y -= 24.0 * delta
	_knock = _knock.lerp(Vector3.ZERO, 5.0 * delta)
	move_and_slide()
	if global_position.y < -10.0:
		_die(false)
		return
	var flat := Vector2(move.x, move.z)
	if flat.length() > 0.3 and not frozen:
		_model.rotation.y = lerp_angle(_model.rotation.y, atan2(move.x, move.z), 10.0 * delta)
	_animate(delta, flat.length() * slow_mult, frozen)


## In co-op they go for whoever is closest and still standing.
func _nearest_hero() -> void:
	var best_d := 1e9
	for h in get_tree().get_nodes_in_group("heroes"):
		var hr := h as Hero
		if hr == null or hr.downed:
			continue
		var d := hr.global_position.distance_to(global_position)
		if hr == target:
			d *= 0.75
		if d < best_d:
			best_d = d
			target = hr


func hear(pos: Vector3, yaw: float, frac: float, flags: int) -> void:
	_net_pos = pos
	_net_yaw = yaw
	hp = maxf(1.0, max_hp * frac)
	aggro = (flags & 8) != 0
	held = (flags & 16) != 0
	if avatar:
		avatar.visible = (flags & 32) == 0
	_stun_t = 0.3 if (flags & 4) != 0 else 0.0
	var ice := (flags & 2) != 0
	if ice != (_freeze_t > 0.0):
		_freeze_t = 1.0 if ice else 0.0
		_show_ice(ice)
	_adrift = (flags & 64) != 0
	var limp := (flags & 1) != 0
	if limp and not avatar.ragdolling:
		avatar.ragdoll(_last_kb * 0.9 + Vector3.UP * 2.0)
	elif not limp and avatar.ragdolling:
		avatar.end_ragdoll()
		avatar.play_once("get_up", "idle", 0.1, 1.6)
	tumbling = limp


## Anything extra a friend's machine needs to build the same villain.
func net_extra() -> Dictionary:
	return {}


func _puppet_step(delta: float) -> void:
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			_tint()
	var before := global_position
	if global_position.distance_to(_net_pos) > 9.0:
		global_position = _net_pos
	else:
		global_position = global_position.lerp(_net_pos, 1.0 - exp(-11.0 * delta))
	_mind_t = maxf(0.0, _mind_t - delta)
	if tumbling:
		# In the air on the host's say-so: the body goes where theirs goes.
		if _adrift:
			var to := _net_pos + Vector3.UP * 0.95 * float(cfg["scale"]) - avatar.hips_position()
			avatar.steer((to * 7.0).limit_length(36.0), 14.0 * delta)
		return
	_model.rotation.y = lerp_angle(_model.rotation.y, _net_yaw, 12.0 * delta)
	var v := (global_position - before) / maxf(delta, 0.001)
	_animate(delta, Vector2(v.x, v.z).length(), _freeze_t > 0.0 or _stun_t > 0.0)


## The host says this villain just did something.
func perform(act: String, a: Vector3, b: float) -> void:
	match act:
		"swing":
			_swing(a, b, false)
		"swing2":
			_swing(a, b, true)
		"alert":
			_telegraph(b)
		"shot":
			Projectile.launch(get_tree().current_scene, global_position + Vector3.UP * 1.4, a, Gangs.get_gang(gang)["shot"], 0.18, Combat.HERO | Combat.WORLD, func(_p: Vector3, _c: Object) -> void: pass, 0.0, [get_rid()])
		"slam":
			var w := _warning_disc(b)
			get_tree().create_timer(a.x).timeout.connect(func() -> void:
				if is_instance_valid(w):
					w.queue_free()
					Comic.ring(w.get_tree(), w.global_position, b, Color(1.0, 0.35, 0.25), 0.3))


func _decide(delta: float) -> Vector3:
	if target == null or not is_instance_valid(target):
		return Vector3.ZERO
	var goal := target.global_position
	var range_needed := float(cfg["range"])
	var hero_dist := global_position.distance_to(goal)
	if loiter:
		if not aggro:
			if hero_dist < notice and not target.downed and not target.tumbling:
				alert_crew()
			else:
				# Hang around the corner, drifting back to their spot.
				var back := _home - global_position
				back.y = 0.0
				return back.normalized() * 1.2 if back.length() > 1.5 else Vector3.ZERO
		elif hero_dist > 55.0 or target.downed:
			_leash_t += delta
			if _leash_t > 6.0:
				for m in crew:
					if is_instance_valid(m) and not m.dead:
						m.aggro = false
						m._leash_t = 0.0
				return Vector3.ZERO
		else:
			_leash_t = 0.0
	_think -= delta
	if _think <= 0.0:
		_think = 1.0
		if (target.downed or hero_dist > 42.0) and kind != "boss" and not loiter and Rpg.role != "tanker":
			_vandal = _pick_vandal_target()
		else:
			_vandal = null
	var attacking_city := _vandal != null and is_instance_valid(_vandal)
	if attacking_city:
		goal = _vandal.global_position
		range_needed = 3.0
	var to := goal - global_position
	to.y = 0.0
	var dist := to.length()
	_trick_t -= delta
	if _trick_t <= 0.0 and not attacking_city and kind != "nemesis":
		_trick_t = randf_range(5.0, 8.0)
		if _trick(dist):
			return Vector3.ZERO
	if kind == "boss":
		_boss_think(dist, to)
	elif dist <= range_needed and _attack_cd <= 0.0:
		_attack(attacking_city)
	var dir := to.normalized() if dist > 0.01 else Vector3.ZERO
	if kind == "gunner" and not attacking_city:
		if dist < 11.0:
			dir = -dir
		elif dist < range_needed:
			dir = dir.rotated(Vector3.UP, PI * 0.5) * 0.4
	elif dist < range_needed * 0.8:
		return Vector3.ZERO
	return _avoid_walls(dir, delta) * float(cfg["speed"]) * (1.2 if phase == 2 else 1.0)


func _avoid_walls(dir: Vector3, delta: float) -> Vector3:
	if dir == Vector3.ZERO:
		return dir
	if _avoid > 0.0:
		_avoid -= delta
		return _avoid_dir
	var s := float(cfg["scale"])
	var from := global_position + Vector3.UP * 0.8 * s
	var hit := Combat.ray(self, from, from + dir * (2.4 * s), Combat.WORLD, [get_rid()])
	if hit.is_empty():
		return dir
	for angle in [0.9, -0.9, 1.6, -1.6]:
		var d := dir.rotated(Vector3.UP, angle)
		if Combat.ray(self, from, from + d * (3.0 * s), Combat.WORLD, [get_rid()]).is_empty():
			_avoid_dir = d
			_avoid = 0.6
			return d
	return dir


func _pick_vandal_target() -> Node3D:
	if district == null:
		return null
	var best: Node3D = null
	var best_d := 30.0
	for c in district.cars:
		if is_instance_valid(c) and not c.is_wreck and global_position.distance_to(c.global_position) < best_d:
			best = c
			best_d = global_position.distance_to(c.global_position)
	for b in district.buildings:
		var f: FloorChunk = b.floors[0]
		if f.state < 3:
			var p := f.hit_point(global_position)
			var d := global_position.distance_to(p)
			if d < best_d:
				best = f
				best_d = d
	return best


func _attack(at_city: bool) -> void:
	_attack_cd = float(cfg["cd"]) * randf_range(0.85, 1.2)
	match kind:
		"thug":
			_busy = 0.5
			_telegraph(0.42)
			await get_tree().create_timer(0.15).timeout
			if dead or not is_inside_tree():
				return
			_swing(Vector3(sin(_model.rotation.y), 0.1, cos(_model.rotation.y)), 0.45, false)
			await get_tree().create_timer(0.3).timeout
			if dead or not is_inside_tree():
				return
			var fwd := Vector3(sin(_model.rotation.y), 0, cos(_model.rotation.y))
			var center := global_position + Vector3.UP * 1.0 + fwd * 1.4
			var hits := Combat.hit_sphere(self, center, 1.5, {"damage": float(cfg["dmg"]), "source": self, "push": 5.0, "pop": 2.0, "building": 1.6 if at_city else 0.4}, Combat.ENEMY_TARGETS)
			if gang == "repo" and hits > 0 and target and target.global_position.distance_to(center) < 2.6:
				_repossess()
			if hits > 0 and at_city:
				Comic.sfx(get_tree(), center, ["SMASH!", "KRAK!", "CRUNCH!"].pick_random(), Color(0.9, 0.3, 0.3), 70)
		"gunner":
			if at_city:
				return
			_busy = 0.75
			# A laser sight tracks you for a moment before the shot: move or dodge.
			var laser := _laser()
			var t := 0.0
			while t < 0.5:
				await get_tree().physics_frame
				if dead or not is_inside_tree() or target == null:
					laser.queue_free()
					return
				t += get_physics_process_delta_time()
				var a := global_position + Vector3.UP * 1.4
				var b := target.global_position + Vector3.UP * 1.1
				_swing(b - a, 0.5, false)
				laser.global_position = (a + b) * 0.5
				laser.look_at(b, Vector3.UP if absf((b - a).normalized().y) < 0.95 else Vector3.RIGHT)
				(laser.mesh as BoxMesh).size = Vector3(0.03 + t * 0.04, 0.03 + t * 0.04, a.distance_to(b))
			laser.queue_free()
			var from := global_position + Vector3.UP * 1.4
			var aim := target.global_position + Vector3.UP * 1.1 - from
			aim = aim.normalized().rotated(Vector3.UP, randf_range(-0.05, 0.05))
			Net.foe_act(self, "shot", aim * 30.0)
			Projectile.launch(get_tree().current_scene, from, aim * 30.0, Gangs.get_gang(gang)["shot"], 0.18, Combat.HERO | Combat.WORLD, func(p: Vector3, c: Object) -> void:
				var r := Combat.receiver_of(c)
				if r is Hero and is_instance_valid(self):
					_shot_lands(r, aim), 0.0, [get_rid()])
		"brute":
			_slam(4.2, 0.75, float(cfg["dmg"]), 1.6)


## One trick per group, every few seconds. True if it takes over this turn.
func _trick(dist: float) -> bool:
	match gang:
		"moles":
			if kind != "gunner" and kind != "boss" and dist > 9.0 and dist < 45.0 and target.global_position.y < 3.0 and is_on_floor() and global_position.x < 2000.0:
				_burrow()
				return true
		"encore":
			if kind == "gunner":
				var worst: Enemy = null
				for e in get_tree().get_nodes_in_group("enemies"):
					var en := e as Enemy
					if en and en != self and not en.dead and en.gang == gang and en.hp < en.max_hp * 0.85 and en.global_position.distance_to(global_position) < 18.0:
						if worst == null or en.hp / en.max_hp < worst.hp / worst.max_hp:
							worst = en
				if worst:
					worst.hp = minf(worst.max_hp, worst.hp + worst.max_hp * 0.3)
					_busy = 0.6
					_swing(worst.global_position - global_position, 0.6, true)
					Comic.sfx(get_tree(), worst.global_position + Vector3.UP * 2.6, "BRAVO!", Color(1.0, 0.85, 0.4), 80)
					Comic.burst(get_tree(), worst.global_position + Vector3.UP * 1.4, Color(1.0, 0.9, 0.5), 16, 3.0, 0.2)
					Sound.at("heal", worst.global_position)
					return true
	return false


## Down into the street and up again right beside you.
func _burrow() -> void:
	_under = true
	velocity = Vector3.ZERO
	collision_layer = 0
	Sound.at("dig", global_position)
	Comic.burst(get_tree(), global_position + Vector3.UP * 0.3, Color(0.5, 0.38, 0.28), 18, 5.0, 0.35)
	avatar.visible = false
	await get_tree().create_timer(1.0).timeout
	if dead or not is_inside_tree() or not is_instance_valid(target):
		return
	var spot := target.global_position + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * 2.4
	var hit := Combat.ray(self, spot + Vector3.UP * 1.5, spot + Vector3.DOWN * 8.0, Combat.WORLD)
	if not hit.is_empty() and target.global_position.y < 6.0:
		var warn := _warning_disc(1.6)
		warn.global_position = hit["position"] + Vector3.UP * 0.1
		Comic.burst(get_tree(), hit["position"], Color(0.5, 0.38, 0.28), 10, 3.0, 0.3)
		await get_tree().create_timer(0.55).timeout
		if is_instance_valid(warn):
			warn.queue_free()
		if dead or not is_inside_tree():
			return
		global_position = hit["position"] + Vector3.UP * 0.1
		Comic.sfx(get_tree(), global_position + Vector3.UP * 2.4, "SURPRISE!", Color(1.0, 0.75, 0.25), 90)
		Comic.burst(get_tree(), global_position, Color(0.5, 0.38, 0.28), 22, 7.0, 0.4)
		Sound.at("crumble", global_position)
		if kind == "brute" and district:
			Crater.make(district, global_position, 2.0, false)
		Combat.hit_sphere(self, global_position + Vector3.UP, 1.9, {"damage": float(cfg["dmg"]), "source": self, "push": 6.0, "pop": 5.0, "building": 0.3}, Combat.ENEMY_TARGETS)
	_under = false
	avatar.visible = true
	collision_layer = Combat.ENEMIES
	_busy = 0.5


func _shot_lands(h: Hero, aim: Vector3) -> void:
	var hit := {"damage": float(cfg["dmg"]), "source": self, "knockback": aim * 2.0}
	match gang:
		"visitors":
			# Weightless for a second. It's in the brochure.
			hit["knockback"] = aim * 3.0 + Vector3.UP * 11.0
			Comic.sfx(get_tree(), h.global_position + Vector3.UP * 2.3, "WHEEE!", Color(0.5, 1.0, 0.85), 80)
		"static":
			hit["drain"] = 14.0
		"repo":
			# A tow hook: it brings you to them.
			hit["knockback"] = -aim * 17.0 + Vector3.UP * 3.0
			hit["hook"] = true
			Comic.sfx(get_tree(), h.global_position + Vector3.UP * 2.3, "YOINK!", Color(0.7, 1.0, 0.6), 90)
	h.take_hit(hit)


## Takes some Clout. Knock this one out to get it back.
func _repossess() -> void:
	if target is RemoteHero:
		return
	var n := mini(Rpg.clout, 3 + int(level / 3.0))
	if n <= 0:
		return
	Rpg.clout -= n
	Rpg.changed.emit()
	_taken += n
	Comic.sfx(get_tree(), target.global_position + Vector3.UP * 2.6, "REPOSSESSED! -%d CLOUT" % n, Color(0.55, 1.0, 0.55), 70)
	Sound.at("stamp", target.global_position)


## The Static don't go quietly: two seconds after they drop, they blow.
func _short_circuit() -> void:
	var tree := get_tree()
	Comic.sfx(tree, global_position + Vector3.UP * 2.0, "BZZZT!", Color(0.5, 0.95, 1.0), 90)
	await tree.create_timer(1.1).timeout
	if not is_inside_tree():
		return
	var p := avatar.hips_position()
	Comic.ring(tree, p, 3.6, Color(0.5, 0.95, 1.0), 0.3)
	Comic.burst(tree, p, Color(0.5, 0.95, 1.0), 30, 9.0, 0.3, 0.5)
	Comic.sfx(tree, p + Vector3.UP * 1.5, "BOOM!", Color(0.5, 0.95, 1.0), 110)
	if not puppet:
		Combat.hit_sphere(self, p, 3.6, {"damage": 14.0 + level, "source": self, "push": 9.0, "pop": 4.0, "building": 0.5, "slot": -1}, Combat.HERO | Combat.ENEMIES | Combat.WORLD | Combat.PROPS)


## An understudy's big moment.
func step_up() -> void:
	hp = max_hp
	cfg["dmg"] = float(cfg["dmg"]) * 1.35
	cfg["speed"] = float(cfg["speed"]) * 1.15
	avatar.set_glow(0.5, Color(1.0, 0.8, 0.3))
	Comic.sfx(get_tree(), global_position + Vector3.UP * 2.6, "MY TURN!", Color(1.0, 0.85, 0.4), 100)


func _slam(radius: float, windup: float, damage: float, building: float) -> void:
	_busy = windup + 0.3
	_swing(Vector3.UP, windup, true)
	var warn := _warning_disc(radius)
	Net.foe_act(self, "slam", Vector3(windup, 0, 0), radius)
	await get_tree().create_timer(windup).timeout
	if is_instance_valid(warn):
		warn.queue_free()
	if dead or not is_inside_tree():
		return
	_swing(Vector3(sin(_model.rotation.y), -1.2, cos(_model.rotation.y)), 0.35, true)
	Comic.ring(get_tree(), global_position, radius, Color(1.0, 0.35, 0.25), 0.3)
	Comic.burst(get_tree(), global_position, Color(0.7, 0.6, 0.55), 30, 9.0, 0.5, 0.6)
	Comic.sfx(get_tree(), global_position + Vector3.UP * 3.0, ["THOOM!", "KA-RUNCH!"].pick_random(), Color(1.0, 0.4, 0.3), 130)
	Combat.hit_sphere(self, global_position + Vector3.UP, radius, {"damage": damage, "source": self, "push": 12.0, "pop": 6.0, "building": building}, Combat.ENEMY_TARGETS)


## A red "!" over the head: an attack is coming.
func _telegraph(time: float) -> void:
	if not puppet:
		Net.foe_act(self, "alert", Vector3.ZERO, time)
	var l := Label3D.new()
	l.text = "!"
	l.font = Comic.font()
	l.font_size = 120
	l.outline_size = 24
	l.outline_modulate = Comic.INK
	l.modulate = Color(1.0, 0.25, 0.2)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.pixel_size = 0.01
	l.position.y = 2.5 * float(cfg["scale"])
	add_child(l)
	var tw := l.create_tween()
	l.scale = Vector3.ONE * 0.4
	tw.tween_property(l, "scale", Vector3.ONE, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(maxf(0.0, time - 0.1))
	tw.tween_callback(l.queue_free)


func _laser() -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.03, 0.03, 1.0)
	mi.mesh = bm
	mi.material_override = Comic.glow_material(Color(1.0, 0.15, 0.1, 0.8))
	mi.top_level = true
	add_child(mi)
	return mi


func _warning_disc(radius: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 0.05
	cm.radial_segments = 32
	mi.mesh = cm
	mi.material_override = Comic.glow_material(Color(1.0, 0.2, 0.15, 0.35))
	get_tree().current_scene.add_child(mi)
	mi.global_position = global_position + Vector3.UP * 0.12
	return mi


# --- Big Mo ---------------------------------------------------------------

func _boss_think(dist: float, to: Vector3) -> void:
	if phase == 2:
		_summon_t -= get_physics_process_delta_time()
		if _summon_t <= 0.0:
			_summon_t = 18.0
			get_tree().call_group("director", "boss_summon", global_position)
	if _attack_cd > 0.0 or _busy > 0.0:
		return
	_attack_cd = float(cfg["cd"]) + (0.0 if phase == 1 else -0.4)
	var moves := ["charge", "slam"] if phase == 1 else ["charge", "slam", "throw", "throw"]
	var move: String = moves[_boss_step % moves.size()]
	_boss_step += 1
	if move == "slam" and dist > 9.0:
		move = "charge" if phase == 1 else "throw"
	match move:
		"charge":
			_start_charge(to.normalized())
		"slam":
			_slam(7.5, 0.95, float(cfg["dmg"]), 2.2)
		"throw":
			_throw()


func _start_charge(dir: Vector3) -> void:
	_busy = 1.0
	_charge_dir = dir
	var warn := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(4.0, 0.05, 30.0)
	warn.mesh = bm
	warn.material_override = Comic.glow_material(Color(1.0, 0.2, 0.15, 0.35))
	get_tree().current_scene.add_child(warn)
	warn.global_position = global_position + dir * 15.0 + Vector3.UP * 0.12
	warn.rotation.y = atan2(dir.x, dir.z)
	_model.rotation.y = atan2(dir.x, dir.z)
	Comic.sfx(get_tree(), global_position + Vector3.UP * 6.0, "RRRAAAGH!", Color(1.0, 0.3, 0.2), 150)
	await get_tree().create_timer(0.85).timeout
	if is_instance_valid(warn):
		warn.queue_free()
	if dead or not is_inside_tree():
		return
	_charge_t = 1.15
	_charge_hit_hero = false


func _charge_step(delta: float) -> void:
	_charge_t -= delta
	var center := global_position + Vector3.UP * 2.0 + _charge_dir * 2.0
	# Big Mo plows straight through buildings and cars.
	Combat.hit_sphere(self, center, 3.0, {"damage": 40.0 * delta * 6.0, "source": self, "building": 2.5, "push": 14.0, "pop": 6.0}, Combat.WORLD | Combat.PROPS)
	if not _charge_hit_hero and target and target.global_position.distance_to(center) < 3.4:
		_charge_hit_hero = true
		target.take_hit({"damage": 26.0, "source": self, "knockback": _charge_dir * 22.0 + Vector3.UP * 8.0})
		Comic.sfx(get_tree(), target.global_position + Vector3.UP * 2.0, "WHAM!", Color(1.0, 0.3, 0.2), 140)
	if _charge_t <= 0.0:
		_busy = 0.6


func _throw() -> void:
	_busy = 0.9
	_swing(Vector3.UP, 0.5, false)
	await get_tree().create_timer(0.5).timeout
	if dead or not is_inside_tree() or target == null:
		return
	_swing(target.global_position - global_position, 0.3, false)
	var from := global_position + Vector3.UP * 5.5
	var dest := target.global_position + target.velocity * 0.6
	var flat := dest - from
	var t := clampf(Vector2(flat.x, flat.z).length() / 24.0, 0.6, 1.8)
	var g := 20.0
	var vel := Vector3(flat.x / t, (flat.y + 0.5 * g * t * t) / t, flat.z / t)
	Comic.sfx(get_tree(), from, "HRRNGH!", Color(1.0, 0.4, 0.3), 110)
	Projectile.launch(get_tree().current_scene, from, vel, Color(0.6, 0.55, 0.5), 1.1, Combat.HERO | Combat.WORLD | Combat.PROPS, func(p: Vector3, _c: Object) -> void:
		Comic.ring(get_tree(), p, 4.0, Color(1.0, 0.4, 0.25), 0.3)
		Comic.burst(get_tree(), p, Color(0.6, 0.55, 0.5), 30, 9.0, 0.6, 0.6)
		Comic.sfx(get_tree(), p + Vector3.UP * 2.0, "KA-BOOM!", Color(1.0, 0.5, 0.2), 140)
		Combat.hit_sphere(self, p, 4.0, {"damage": 22.0, "source": self, "push": 12.0, "pop": 6.0, "building": 1.6}, Combat.ENEMY_TARGETS), g, [get_rid()])


# --- Taking hits ----------------------------------------------------------

## The crew notices the hero and piles in.
func alert_crew() -> void:
	if aggro:
		return
	var first := true
	for m in crew:
		if is_instance_valid(m) and not m.dead and not m.aggro:
			m.aggro = true
			m._attack_cd = randf_range(0.4, 1.2)
			if first:
				Comic.sfx(get_tree(), m.global_position + Vector3.UP * 2.4, (Gangs.get_gang(gang)["shouts"] as Array).pick_random(), Gangs.get_gang(gang)["color"], 100)
				Sound.at("chant" if gang == "encore" else ("zap" if gang == "static" else "alert"), m.global_position)
				first = false
	aggro = true


func take_hit(info: Dictionary) -> void:
	if dead:
		return
	if puppet:
		_puppet_hit(info)
		return
	if loiter and not aggro:
		alert_crew()
	var d := float(info.get("damage", 0.0))
	if _freeze_t > 0.0:
		d *= 1.5
	if kind == "brute" and info.has("point") and not info.get("pierce", false):
		var to_hit: Vector3 = info["point"] - global_position
		to_hit.y = 0.0
		var fwd := Vector3(sin(_model.rotation.y), 0, cos(_model.rotation.y))
		if to_hit.length() > 0.1 and fwd.angle_to(to_hit.normalized()) < 1.0 and d < 45.0:
			d *= 0.4
			if randf() < 0.4:
				Comic.sfx(get_tree(), global_position + Vector3.UP * 2.5, "KLANG!", Color(0.8, 0.85, 0.95), 80)
	hp -= d
	Game.bump("damage", int(d))
	last_slot = int(info.get("slot", 0)) if Combat.by_hero(info) else -1
	if Combat.by_hero(info):
		var big := d >= 30.0 or bool(info.get("crit", false))
		Comic.number(get_tree(), global_position + Vector3.UP * (2.1 * float(cfg["scale"])), int(round(d)), big)
		if big or hp <= 0.0:
			Combat.hitstop(get_tree(), 0.07 if big else 0.04)
	var words: Array = info.get("words", [])
	if not words.is_empty() and (randf() < 0.35 or d > 30.0):
		Comic.sfx(get_tree(), global_position + Vector3.UP * 2.0 * float(cfg["scale"]), words.pick_random(), info.get("color", Color(1, 0.8, 0.1)), 90 if d < 30.0 else 120)
	var resist := float(cfg["resist"])
	var kb: Vector3 = info.get("knockback", Vector3.ZERO)
	_last_kb = kb * resist
	if kb != Vector3.ZERO:
		_knock += Vector3(kb.x, 0, kb.z) * resist
		velocity.y += kb.y * resist
	if (kb * resist).length() > 9.0 and not tumbling and hp > 0.0 and kind != "boss":
		_tumble(kb * resist)
	if info.has("burn"):
		_burn = maxf(_burn, float(info["burn"]))
		_burn_t = 2.5
	if info.has("slow"):
		_slow = maxf(_slow, float(info["slow"]))
		_slow_t = 2.0
	if info.has("freeze"):
		_freeze_t = maxf(_freeze_t, float(info["freeze"]) * (0.35 if kind == "boss" else 1.0))
		_show_ice(true)
	if info.get("held", false) and _stun_t <= 0.0 and hp > 0.0:
		Comic.sfx(get_tree(), global_position + Vector3.UP * 2.7 * float(cfg["scale"]), "HELD!", Color(0.8, 0.5, 1.0), 80)
	if info.has("stun"):
		_stun_t = maxf(_stun_t, float(info["stun"]) * (0.3 if kind == "boss" else 1.0))
	_flash = 0.08
	_tint()
	if kind == "boss" and phase == 1 and hp <= max_hp * 0.5:
		phase = 2
		phase_changed.emit(2)
		Comic.sfx(get_tree(), global_position + Vector3.UP * 6.0, "ENOUGH!", Color(1.0, 0.2, 0.15), 180)
		_tint()
	if hp <= 0.0:
		_die(true)


## We hit a villain the host is running: show it now, and let the host do the math.
func _puppet_hit(info: Dictionary) -> void:
	if not Combat.by_hero(info):
		return
	var d := float(info.get("damage", 0.0))
	last_slot = int(info.get("slot", 0))
	my_hit = Time.get_ticks_msec()
	_last_kb = info.get("knockback", Vector3.ZERO)
	Game.bump("damage", int(d))
	Comic.number(get_tree(), global_position + Vector3.UP * (2.1 * float(cfg["scale"])), int(round(d)), d >= 30.0 or bool(info.get("crit", false)))
	var words: Array = info.get("words", [])
	if not words.is_empty() and randf() < 0.35:
		Comic.sfx(get_tree(), global_position + Vector3.UP * 2.0 * float(cfg["scale"]), words.pick_random(), info.get("color", Color(1, 0.8, 0.1)), 90)
	_flash = 0.08
	_tint()
	Net.hit_foe(self, info)


func pull_toward(center: Vector3, strength: float) -> void:
	if puppet:
		return
	var to := center - global_position
	to.y = 0.0
	if to.length() < 0.8:
		return
	_knock = _knock.lerp(to.normalized() * strength * float(cfg["resist"]), 0.2)


func _tick_status(delta: float) -> void:
	if _burn_t > 0.0:
		_burn_t -= delta
		hp -= _burn * delta
		Game.bump("damage", 0)
		if randf() < delta * 6.0:
			Comic.burst(get_tree(), global_position + Vector3.UP * 1.2 * float(cfg["scale"]), Color(1.0, 0.55, 0.1), 3, 2.0, 0.25, 0.4)
		if hp <= 0.0:
			_die(true)
			return
	if _slow_t > 0.0:
		_slow_t -= delta
	if _stun_t > 0.0:
		_stun_t -= delta
	if _freeze_t > 0.0:
		_freeze_t -= delta
		if _freeze_t <= 0.0:
			_show_ice(false)


func _die(award: bool) -> void:
	if dead:
		return
	dead = true
	Net.foe_died(self)
	remove_from_group("enemies")
	collision_layer = 0
	collision_mask = Combat.WORLD
	_show_ice(false)
	if award:
		# Tougher enemies are worth more, ones far below you barely count.
		var gap := clampf(1.0 + (level - Game.level) * 0.12, 0.25, 1.6)
		Game.add_xp(int(round(float(cfg["xp"]) * Game.trust_mult() * gap * (1.0 + level * 0.06))))
		Rpg.enemy_down(kind, level, last_slot)
		var drop := Rpg.roll_drop(kind, level)
		if not drop.is_empty():
			LootDrop.spawn(self, drop)
		if randf() < {"thug": 0.16, "gunner": 0.2, "brute": 0.6, "boss": 1.0, "nemesis": 1.0}.get(kind, 0.1):
			Rpg.give_pickup()
		Game.bump("kos")
		Comic.sfx(get_tree(), global_position + Vector3.UP * 2.4 * float(cfg["scale"]), "K.O.!" if kind != "boss" else "KNOCKOUT!", Color(1, 1, 1), 110 if kind != "boss" else 200)
	if _taken > 0:
		Rpg.add_clout(_taken)
		Comic.sfx(get_tree(), global_position + Vector3.UP * 3.2, "GOT IT BACK! +%d" % _taken, Color(0.55, 1.0, 0.55), 80)
		_taken = 0
	avatar.visible = true
	if gang == "static" and award:
		_short_circuit()
	if gang == "encore" and not puppet:
		for e in get_tree().get_nodes_in_group("enemies"):
			var u := e as Enemy
			if u and u.gang == gang and u.kind == "thug" and not u.dead and u.global_position.distance_to(global_position) < 16.0:
				if randf() < 0.5:
					u.step_up()
				break
	died.emit(self)
	avatar.freeze(false)
	avatar.set_glow(0.0, Color.BLACK)
	avatar.set_flash(false)
	# Knocked out cold: limp, flying the way the last hit sent them.
	if not avatar.ragdolling:
		avatar.ragdoll(_last_kb * 0.9 + Vector3.UP * 2.5)
	var tw := create_tween()
	tw.tween_interval(3.0 if kind != "boss" else 6.0)
	tw.tween_callback(func() -> void:
		Comic.burst(get_tree(), avatar.hips_position(), Color(0.8, 0.8, 0.85), 14, 4.0, 0.6, 0.6)
		queue_free())


# --- Look -----------------------------------------------------------------

func _build_model() -> void:
	var s := float(cfg["scale"])
	var rng := RandomNumberGenerator.new()
	rng.seed = look_seed
	var gender := "male"
	if (kind == "thug" or kind == "gunner") and rng.randf() < 0.35:
		gender = "female"
	avatar = Avatar.new()
	avatar.scale = Vector3.ONE * s
	add_child(avatar)
	var look := Avatar.gang_look(kind, rng)
	Gangs.dress(look, gang, kind, rng)
	avatar.build(gender, look)
	Gangs.headgear(avatar, gang, kind)
	_model = avatar
	match kind:
		"gunner":
			var gun := Comic.box(avatar.bone_node("RightHand"), Vector3(0.07, 0.12, 0.42), Comic.INK.lightened(0.15), Vector3(0, 0.08, 0.12))
			gun.rotation.x = PI * 0.5
		"brute":
			var shield := Comic.box(avatar.bone_node("LeftLowerArm"), Vector3(0.8, 0.95, 0.1), Color(0.62, 0.66, 0.72), Vector3(0.12, 0.12, 0.0))
			shield.rotation.y = PI * 0.5
			Comic.box(shield, Vector3(0.34, 0.34, 0.06), Gangs.get_gang(gang)["color"].darkened(0.15), Vector3(0, 0.05, 0.07))
		"boss":
			var label := Label3D.new()
			label.text = display_name
			label.font = Comic.font()
			label.font_size = 64
			label.outline_size = 16
			label.outline_modulate = Comic.INK
			label.modulate = Gangs.get_gang(gang)["color"]
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.pixel_size = 0.01
			label.position.y = 2.25
			avatar.add_child(label)


## Snatched by a titan (it isn't picky).
func grab() -> void:
	held = true
	velocity = Vector3.ZERO
	avatar.play("fall", 0.1)


func drop(vel: Vector3) -> void:
	held = false
	_tumble(vel)


func eaten() -> void:
	avatar.visible = false
	_die(false)


## Knocked flying by a big hit; gets back up where the body lands.
func _tumble(kb: Vector3) -> void:
	tumbling = true
	_tumble_t = 0.0
	_knock = Vector3.ZERO
	velocity = Vector3.ZERO
	avatar.ragdoll(kb * 0.9 + Vector3.UP * 2.0)


func _tumble_step(delta: float) -> void:
	_tumble_t += delta
	var hips := avatar.hips_position()
	if _float_t > 0.0:
		_float_t -= delta
		_tumble_t = 0.0
		avatar.steer(((_float_to - hips) * 4.5).limit_length(17.0 if kind != "boss" else 11.0), 9.0 * delta)
	elif _fling_t > 0.0:
		_flying(delta, hips)
	global_position = Vector3(hips.x, hips.y - 0.95 * float(cfg["scale"]), hips.z)
	if _tumble_t > 0.7 and (avatar.ragdoll_settled() or _tumble_t > 2.2):
		var at := avatar.end_ragdoll()
		var hit := Combat.ray(self, at + Vector3.UP * 2.0, at + Vector3.DOWN * 8.0, Combat.WORLD, [get_rid()])
		global_position = (hit["position"] if not hit.is_empty() else at) + Vector3.UP * 0.05
		tumbling = false
		_busy = 1.3
		avatar.play_once("get_up", "idle", 0.1, 1.6)


## The middle of the body, wherever it's got to.
func middle() -> Vector3:
	return avatar.hips_position() if avatar and avatar.ragdolling else global_position + Vector3.UP * 0.95 * float(cfg["scale"])


## Lifted off the ground, limp, by somebody thinking hard. Works on anybody, however big.
func levitate(to: Vector3, time: float, by: Hero) -> void:
	if dead or held or _under:
		return
	if puppet:
		if _mind_t <= 0.0:
			_mind_t = 0.12
			Net.mind(self, to, time, false, 0.0, 0)
		return
	if loiter and not aggro:
		alert_crew()
	if not tumbling:
		_freeze_t = 0.0
		_show_ice(false)
		avatar.freeze(false)
		_charge_t = 0.0
		_tumble(Vector3.UP * 5.0)
	_float_to = to
	_float_t = time
	_fling_t = 0.0
	_fling_by = by


## Thrown. Whatever they hit gets hit by them.
func fling(vel: Vector3, by: Hero, d := 0.0, slot := 0) -> void:
	if dead or held:
		return
	if puppet:
		Net.mind(self, vel, 0.0, true, d, slot)
		return
	if not tumbling:
		_tumble(Vector3.UP)
	_float_t = 0.0
	_tumble_t = 0.0
	_fling_t = 1.8
	_fling_vel = vel
	_fling_dmg = d
	_fling_slot = slot
	_fling_by = by
	_fling_hit = [self]
	avatar.steer(vel, 1.0)


func _flying(delta: float, hips: Vector3) -> void:
	_fling_t -= delta
	var s := float(cfg["scale"])
	var speed := _fling_vel.length()
	# Bowling.
	for n in get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or _fling_hit.has(e) or e.dead or e.held or e.middle().distance_to(hips) > 1.5 * s + 0.6:
			continue
		_fling_hit.append(e)
		if e._fling_t <= 0.0:
			_mind_hit(e, _fling_dmg * 0.6, _fling_vel.normalized() * minf(speed, 20.0) * 0.8 + Vector3.UP * 4.0)
	var ahead := Combat.ray(self, hips, hips + _fling_vel * maxf(delta, 0.016) + _fling_vel.normalized() * 0.55 * s, Combat.WORLD | Combat.PROPS, [get_rid()])
	if not ahead.is_empty() and speed > 6.0:
		_splat(ahead["position"], speed)
		return
	_fling_vel.y -= 13.0 * delta
	if speed > 1.0:
		avatar.steer(_fling_vel, 16.0 * delta)


## Found something solid.
func _splat(p: Vector3, speed: float) -> void:
	_fling_t = 0.0
	var tree := get_tree()
	Comic.ring(tree, p, 2.6, Color(1.0, 0.9, 0.5), 0.25)
	Comic.burst(tree, p, Color(0.8, 0.76, 0.7), 16, 7.0, 0.35, 0.5)
	Comic.sfx(tree, p + Vector3.UP * 1.6, ["SPLAT!", "WHUMP!", "THUD!", "BONK!"].pick_random(), Color(1.0, 0.9, 0.4), 120)
	Sound.at("punch_big", p)
	var by: Variant = _fling_by
	if is_instance_valid(by) and by is Hero and (by as Hero).is_local:
		# People make a smaller hole than cars do. They still make a hole.
		Combat.hit_sphere(self, p, 1.3, {"damage": _fling_dmg * 0.5 * float(cfg["scale"]), "source": by, "building": 0.6, "slot": _fling_slot}, Combat.WORLD | Combat.PROPS)
	_mind_hit(self, _fling_dmg * clampf(speed / 24.0, 0.6, 1.5), Vector3.ZERO)


func _mind_hit(e: Enemy, d: float, kb: Vector3) -> void:
	e.take_hit({"damage": d, "source": _fling_by if is_instance_valid(_fling_by) else null, "knockback": kb, "slot": _fling_slot, "pierce": true, "point": e.middle()})


## Swings an arm (or both) toward a world direction for a moment: punches, shots, slams, throws.
func _swing(dir: Vector3, time: float, both: bool) -> void:
	_swing_dir = dir
	if not puppet:
		Net.foe_act(self, "swing2" if both else "swing", dir, time)
	_swing_t = time
	_swing_both = both


func _tint() -> void:
	if avatar == null:
		return
	if _flash > 0.0:
		avatar.set_flash(true, Color(0.75, 0.75, 0.75))
	elif _freeze_t > 0.0:
		avatar.set_flash(true, Color(0.25, 0.45, 0.6))
	else:
		avatar.set_flash(false)
	avatar.set_glow(0.6 if phase == 2 else 0.0, Color(1.0, 0.1, 0.05))


func _show_ice(on: bool) -> void:
	if on and _ice == null:
		_ice = MeshInstance3D.new()
		var bm := BoxMesh.new()
		var s := float(cfg["scale"])
		bm.size = Vector3(1.3, 2.2, 1.3) * s
		_ice.mesh = bm
		_ice.material_override = Comic.glow_material(Color(0.7, 0.92, 1.0, 0.4))
		_ice.position.y = 1.05 * s
		add_child(_ice)
	elif not on and _ice != null:
		_ice.queue_free()
		_ice = null
		Comic.burst(get_tree(), global_position + Vector3.UP, Color(0.8, 0.95, 1.0), 12, 4.0, 0.3, 0.4)
	_tint()


func _animate(delta: float, speed: float, frozen: bool) -> void:
	avatar.freeze(frozen)
	if frozen:
		return
	_swing_t = maxf(0.0, _swing_t - delta)
	var aim := clampf(_swing_t / 0.12, 0.0, 1.0)
	avatar.aim_arm(true, _swing_dir, aim)
	avatar.aim_arm(false, _swing_dir, aim if _swing_both else 0.0)
	var real := speed / float(cfg["scale"])
	if kind == "boss" and _charge_t > 0.0:
		avatar.move_anim("run", 27.0, 0.15)
	elif real > 2.6:
		avatar.move_anim("run", speed, 0.2)
	elif real > 0.4:
		avatar.move_anim("walk", speed, 0.2)
	else:
		avatar.play("idle_fight", 0.25)
