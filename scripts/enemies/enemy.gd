class_name Enemy
extends CharacterBody3D
## A Red Hand gang member: thug (melee), gunner (ranged), brute (shielded elite) or the boss,
## Big Mo. They chase the hero, smash the city when the hero is far away, and react to every
## power: burning, slowing, freezing, stuns and knockback.

signal died(enemy: Enemy)
signal phase_changed(phase: int)

const KINDS := {
	"thug": {"hp": 45.0, "speed": 6.4, "dmg": 8.0, "range": 2.3, "cd": 1.1, "xp": 10, "scale": 1.0, "jacket": Color(0.25, 0.27, 0.3), "skin": Color(0.55, 0.75, 0.45), "resist": 1.0},
	"gunner": {"hp": 32.0, "speed": 5.2, "dmg": 6.0, "range": 20.0, "cd": 1.5, "xp": 12, "scale": 0.95, "jacket": Color(0.42, 0.2, 0.5), "skin": Color(0.7, 0.62, 0.85), "resist": 1.0},
	"brute": {"hp": 200.0, "speed": 4.6, "dmg": 18.0, "range": 3.6, "cd": 2.6, "xp": 45, "scale": 1.5, "jacket": Color(0.5, 0.15, 0.12), "skin": Color(0.6, 0.6, 0.66), "resist": 0.45},
	"boss": {"hp": 1600.0, "speed": 5.6, "dmg": 24.0, "range": 5.0, "cd": 1.6, "xp": 300, "scale": 2.5, "jacket": Color(0.75, 0.12, 0.12), "skin": Color(0.5, 0.45, 0.62), "resist": 0.12},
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
var _limbs := {}
var _mats: Array[ShaderMaterial] = []
var _anim := 0.0
var _flash := 0.0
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


func setup(k: String, hero: Hero, d: District, hp_scale := 1.0) -> void:
	kind = k
	cfg = KINDS[k]
	target = hero
	district = d
	max_hp = float(cfg["hp"]) * hp_scale
	hp = max_hp
	display_name = {"thug": "Red Hand thug", "gunner": "Red Hand gunner", "brute": "Red Hand brute", "boss": "BIG MO"}[k]


func _ready() -> void:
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


func _physics_process(delta: float) -> void:
	if dead:
		return
	_tick_status(delta)
	if dead:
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


func _decide(delta: float) -> Vector3:
	if target == null or not is_instance_valid(target):
		return Vector3.ZERO
	var goal := target.global_position
	var range_needed := float(cfg["range"])
	var hero_dist := global_position.distance_to(goal)
	_think -= delta
	if _think <= 0.0:
		_think = 1.0
		if (target.downed or hero_dist > 42.0) and kind != "boss":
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
			_busy = 0.35
			_limbs["arm1"].rotation.x = -2.4
			await get_tree().create_timer(0.3).timeout
			if dead or not is_inside_tree():
				return
			var fwd := Vector3(sin(_model.rotation.y), 0, cos(_model.rotation.y))
			var center := global_position + Vector3.UP * 1.0 + fwd * 1.4
			var hits := Combat.hit_sphere(self, center, 1.5, {"damage": float(cfg["dmg"]), "source": self, "push": 5.0, "pop": 2.0, "building": 1.6 if at_city else 0.4}, Combat.ENEMY_TARGETS)
			if hits > 0 and at_city:
				Comic.sfx(get_tree(), center, ["SMASH!", "KRAK!", "CRUNCH!"].pick_random(), Color(0.9, 0.3, 0.3), 70)
		"gunner":
			if at_city:
				return
			_busy = 0.25
			var from := global_position + Vector3.UP * 1.4
			var aim := target.global_position + Vector3.UP * 1.1 - from
			aim = aim.normalized().rotated(Vector3.UP, randf_range(-0.05, 0.05))
			Projectile.launch(get_tree().current_scene, from, aim * 30.0, Color(1.0, 0.3, 0.25), 0.18, Combat.HERO | Combat.WORLD, func(p: Vector3, c: Object) -> void:
				var r := Combat.receiver_of(c)
				if r is Hero:
					r.take_hit({"damage": float(cfg["dmg"]), "source": self, "knockback": aim * 2.0}), 0.0, [get_rid()])
		"brute":
			_slam(4.2, 0.75, float(cfg["dmg"]), 1.6)


func _slam(radius: float, windup: float, damage: float, building: float) -> void:
	_busy = windup + 0.3
	_limbs["arm1"].rotation.x = -2.8
	_limbs["arm-1"].rotation.x = -2.8
	var warn := _warning_disc(radius)
	await get_tree().create_timer(windup).timeout
	if is_instance_valid(warn):
		warn.queue_free()
	if dead or not is_inside_tree():
		return
	Comic.ring(get_tree(), global_position, radius, Color(1.0, 0.35, 0.25), 0.3)
	Comic.burst(get_tree(), global_position, Color(0.7, 0.6, 0.55), 30, 9.0, 0.5, 0.6)
	Comic.sfx(get_tree(), global_position + Vector3.UP * 3.0, ["THOOM!", "KA-RUNCH!"].pick_random(), Color(1.0, 0.4, 0.3), 130)
	Combat.hit_sphere(self, global_position + Vector3.UP, radius, {"damage": damage, "source": self, "push": 12.0, "pop": 6.0, "building": building}, Combat.ENEMY_TARGETS)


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
	_limbs["arm1"].rotation.x = -3.0
	await get_tree().create_timer(0.5).timeout
	if dead or not is_inside_tree() or target == null:
		return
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

func take_hit(info: Dictionary) -> void:
	if dead:
		return
	var d := float(info.get("damage", 0.0))
	if _freeze_t > 0.0:
		d *= 1.5
	if kind == "brute" and info.has("point"):
		var to_hit: Vector3 = info["point"] - global_position
		to_hit.y = 0.0
		var fwd := Vector3(sin(_model.rotation.y), 0, cos(_model.rotation.y))
		if to_hit.length() > 0.1 and fwd.angle_to(to_hit.normalized()) < 1.0 and d < 45.0:
			d *= 0.4
			if randf() < 0.4:
				Comic.sfx(get_tree(), global_position + Vector3.UP * 2.5, "KLANG!", Color(0.8, 0.85, 0.95), 80)
	hp -= d
	Game.bump("damage", int(d))
	var words: Array = info.get("words", [])
	if not words.is_empty() and (randf() < 0.35 or d > 30.0):
		Comic.sfx(get_tree(), global_position + Vector3.UP * 2.0 * float(cfg["scale"]), words.pick_random(), info.get("color", Color(1, 0.8, 0.1)), 90 if d < 30.0 else 120)
	var resist := float(cfg["resist"])
	var kb: Vector3 = info.get("knockback", Vector3.ZERO)
	if kb != Vector3.ZERO:
		_knock += Vector3(kb.x, 0, kb.z) * resist
		velocity.y += kb.y * resist
	if info.has("burn"):
		_burn = maxf(_burn, float(info["burn"]))
		_burn_t = 2.5
	if info.has("slow"):
		_slow = maxf(_slow, float(info["slow"]))
		_slow_t = 2.0
	if info.has("freeze"):
		_freeze_t = maxf(_freeze_t, float(info["freeze"]) * (0.35 if kind == "boss" else 1.0))
		_show_ice(true)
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


func pull_toward(center: Vector3, strength: float) -> void:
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
	remove_from_group("enemies")
	collision_layer = 0
	collision_mask = Combat.WORLD
	_show_ice(false)
	if award:
		Game.add_xp(int(cfg["xp"]))
		Game.bump("kos")
		Comic.sfx(get_tree(), global_position + Vector3.UP * 2.4 * float(cfg["scale"]), "K.O.!" if kind != "boss" else "KNOCKOUT!", Color(1, 1, 1), 110 if kind != "boss" else 200)
	died.emit(self)
	var tw := create_tween()
	tw.tween_property(_model, "rotation:x", -PI * 0.5, 0.35).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.8)
	tw.tween_property(_model, "scale", Vector3(0.05, 0.05, 0.05), 0.3)
	tw.tween_callback(queue_free)


# --- Look -----------------------------------------------------------------

func _build_model() -> void:
	var s := float(cfg["scale"])
	var jacket: Color = cfg["jacket"]
	var skin: Color = cfg["skin"]
	var red := Color(0.86, 0.14, 0.14)
	_model = Node3D.new()
	_model.scale = Vector3.ONE * s
	add_child(_model)
	for side in [-1, 1]:
		var hip := Node3D.new()
		hip.position = Vector3(0.2 * side, 0.92, 0)
		_model.add_child(hip)
		_own(Comic.capsule(hip, 0.16, 0.92, Color(0.18, 0.18, 0.24), Vector3(0, -0.44, 0)))
		_limbs["leg%d" % side] = hip
		var shoulder := Node3D.new()
		shoulder.position = Vector3(0.45 * side, 1.55, 0)
		_model.add_child(shoulder)
		_own(Comic.capsule(shoulder, 0.14 if kind != "brute" else 0.2, 0.8, jacket, Vector3(0, -0.36, 0)))
		_own(Comic.sphere(shoulder, 0.15, skin, Vector3(0, -0.8, 0)))
		_limbs["arm%d" % side] = shoulder
	_own(Comic.box(_model, Vector3(0.82, 0.75, 0.46), jacket, Vector3(0, 1.3, 0)))
	_own(Comic.sphere(_model, 0.27, skin, Vector3(0, 1.92, 0)))
	Comic.box(_model, Vector3(0.5, 0.16, 0.1), red, Vector3(0, 1.84, 0.23))
	Comic.box(_model, Vector3(0.84, 0.14, 0.48), red, Vector3(0, 1.6, 0))
	match kind:
		"gunner":
			Comic.box(_limbs["arm1"], Vector3(0.14, 0.2, 0.7), Comic.INK.lightened(0.15), Vector3(0, -0.78, 0.3))
		"brute":
			var shield := Comic.box(_model, Vector3(1.2, 1.4, 0.16), Color(0.62, 0.66, 0.72), Vector3(0, 1.2, 0.55))
			Comic.box(shield, Vector3(0.5, 0.5, 0.06), red, Vector3(0, 0.1, 0.1))
		"boss":
			for k in 5:
				var spike := Comic.box(_model, Vector3(0.12, 0.35, 0.12), Color(0.85, 0.85, 0.9), Vector3(-0.3 + k * 0.15, 1.75, -0.2))
				spike.rotation.x = -0.4
			var eyes := Comic.box(_model, Vector3(0.36, 0.07, 0.04), Color(1.0, 0.85, 0.2), Vector3(0, 1.97, 0.27), false)
			eyes.material_override = Comic.glow_material(Color(1.0, 0.85, 0.2))
			Comic.box(_model, Vector3(1.1, 0.4, 0.6), Color(0.2, 0.18, 0.22), Vector3(0, 1.62, -0.05))
			var label := Label3D.new()
			label.text = "BIG MO"
			label.font = Comic.font()
			label.font_size = 64
			label.outline_size = 16
			label.outline_modulate = Comic.INK
			label.modulate = Color(1.0, 0.3, 0.25)
			label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			label.pixel_size = 0.01
			label.position.y = 2.7
			_model.add_child(label)


func _own(mi: MeshInstance3D) -> void:
	var m: ShaderMaterial = (mi.material_override as ShaderMaterial).duplicate(true)
	m.set_meta("base", m.get_shader_parameter("albedo"))
	mi.material_override = m
	_mats.append(m)


func _tint() -> void:
	for m in _mats:
		var base: Color = m.get_meta("base")
		if _flash > 0.0:
			m.set_shader_parameter("emission_color", Color(0.8, 0.8, 0.8))
		else:
			m.set_shader_parameter("emission_color", Color(0.35, 0.0, 0.0) if phase == 2 else Color.BLACK)
		m.set_shader_parameter("albedo", base.lerp(Color(0.7, 0.9, 1.0), 0.6) if _freeze_t > 0.0 else base)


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
	if frozen:
		return
	_anim += delta * (3.0 + speed * 1.2)
	var swing := sin(_anim) * 0.7 * clampf(speed / 5.0, 0.0, 1.0)
	_limbs["leg-1"].rotation.x = swing
	_limbs["leg1"].rotation.x = -swing
	if _busy <= 0.0:
		_limbs["arm-1"].rotation.x = lerpf(_limbs["arm-1"].rotation.x, -swing * 0.7, 10.0 * delta)
		_limbs["arm1"].rotation.x = lerpf(_limbs["arm1"].rotation.x, swing * 0.7, 10.0 * delta)
