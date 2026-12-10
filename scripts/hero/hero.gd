class_name Hero
extends CharacterBody3D
## The player's hero: third-person movement, the rolled movement power, the power set,
## health, and the hero's body: an Avatar in the power set's colors.
## Co-op ready: only a hero with is_local = true reads input.

signal health_changed(hp: float, max_hp: float)
signal knocked_out
signal revived
signal power_used(slot: int)
signal blink_used

const WALK := 8.5
const SPRINT := 13.5
const SPEEDSTER := 28.0
const JUMP := 9.5
const LEAP := 21.0
const FLY := 17.0
const GRAVITY := 24.0
const MOUSE_SENS := 0.0025

var is_local := true
var max_hp := 100.0
var hp := 100.0
var cooldown_mult := 1.0
var area_cooldown_mult := 1.0
var powers: PowerSet
var movement := "flight"
var flying := false
var blink_cd := 0.0
var downed := false
var busy := false
var spawn_point := Vector3.ZERO
var pivot: Node3D
var arm: SpringArm3D
var camera: Camera3D
var model: Node3D
var avatar: Avatar
var right_hand: Node3D
## Set by the repair phase while the hero holds E on a job.
var work := ""
var work_pos := Vector3.ZERO

var _yaw := 0.0
var _pitch := -0.22
var _since_hurt := 99.0
var _since_attack := 99.0
var _punch := 0.0
var _air := 0.0
var _two_hand := false
var _last_safe := Vector3.ZERO
var _peak_fall := 0.0
var _flash := 0.0
var _shake := 0.0
## Knocked flying: the body is a ragdoll until it settles, then the hero gets up.
var tumbling := false
var _tumble_t := 0.0
var _recover := 0.0
var _last_kb := Vector3.ZERO
## Knockback (m/s) above this sends the hero flying.
const TUMBLE_AT := 13.0


func _ready() -> void:
	add_to_group("heroes")
	collision_layer = Combat.HERO
	collision_mask = Combat.WORLD | Combat.PROPS | Combat.ENEMIES
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cap.height = 1.9
	cs.shape = cap
	cs.position.y = 0.95
	add_child(cs)
	_apply_build()
	_build_model()
	_build_camera()
	powers = PowerSet.create(Game.build["primary"], self)
	add_child(powers)
	spawn_point = global_position
	_last_safe = global_position
	if is_local:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _apply_build() -> void:
	movement = Game.build["movement"]
	max_hp = 100.0
	if Game.has_origin("cosmic"):
		max_hp *= 1.15
	if Game.has_quirk("glass_cannon"):
		max_hp *= 0.7
	if Game.has_origin("lab_accident"):
		cooldown_mult = 0.9
	if Game.has_origin("tech_fused"):
		area_cooldown_mult = 0.75
	max_hp += (Game.level - 1) * 6.0
	hp = max_hp


func damage_mult() -> float:
	var m := 1.0 + (Game.level - 1) * 0.04
	if Game.has_quirk("glass_cannon"):
		m *= 1.4
	if Game.has_origin("ancient_bloodline") and hp < max_hp * 0.5:
		m *= 1.25
	return m


func _unhandled_input(event: InputEvent) -> void:
	if not is_local:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * MOUSE_SENS
		_pitch = clampf(_pitch - mm.relative.y * MOUSE_SENS, -1.25, 0.85)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	_since_hurt += delta
	_since_attack += delta
	_punch = maxf(0.0, _punch - delta)
	blink_cd = maxf(0.0, blink_cd - delta)
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			_set_flash(false)
	if is_local:
		_yaw -= Input.get_joy_axis(0, JOY_AXIS_RIGHT_X) * 2.6 * delta * float(absf(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)) > 0.15)
		_pitch = clampf(_pitch - Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y) * 1.8 * delta * float(absf(Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)) > 0.15), -1.25, 0.85)
	pivot.rotation.y = _yaw
	arm.rotation.x = _pitch
	_shake = maxf(0.0, _shake - delta * 2.2)
	camera.h_offset = randf_range(-1.0, 1.0) * _shake * 0.5
	camera.v_offset = randf_range(-1.0, 1.0) * _shake * 0.5
	if tumbling:
		_tumble_step(delta)
		return
	_recover = maxf(0.0, _recover - delta)
	if downed:
		velocity.x = move_toward(velocity.x, 0.0, 30.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 30.0 * delta)
		velocity.y -= GRAVITY * delta
		move_and_slide()
		return
	var input := Vector2.ZERO
	if is_local:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (Basis(Vector3.UP, _yaw) * Vector3(input.x, 0, input.y))
	if dir.length() > 1.0:
		dir = dir.normalized()
	var sprinting := is_local and Input.is_action_pressed("sprint")
	var speed := WALK
	if sprinting:
		speed = SPEEDSTER if movement == "super_speed" else SPRINT
	if Game.has_quirk("heavy"):
		speed *= 0.92
	if busy:
		speed *= 0.35
	if _recover > 0.0:
		speed = 0.0
	if is_local and Input.is_action_just_pressed("movement_power"):
		_use_movement_power(dir)
	if flying:
		var vy := 0.0
		if is_local and Input.is_action_pressed("jump"):
			vy = 11.0
		elif is_local and Input.is_action_pressed("descend"):
			vy = -11.0
		var fly_speed := FLY * (1.6 if sprinting else 1.0)
		velocity = velocity.lerp(dir * fly_speed + Vector3.UP * vy, 6.0 * delta)
		if is_on_floor() and vy < 0.0:
			flying = false
	else:
		var accel := 14.0 if is_on_floor() else 5.0
		velocity.x = lerpf(velocity.x, dir.x * speed, accel * delta)
		velocity.z = lerpf(velocity.z, dir.z * speed, accel * delta)
		velocity.y -= GRAVITY * delta
		if is_on_floor():
			if is_local and Input.is_action_just_pressed("jump"):
				velocity.y = LEAP if movement == "super_leap" else JUMP
		elif movement == "super_leap" and is_local and Input.is_action_pressed("jump") and velocity.y < 0.0:
			velocity.y = maxf(velocity.y, -3.5)
		_peak_fall = minf(_peak_fall, velocity.y)
	var was_air := not is_on_floor()
	move_and_slide()
	if was_air and is_on_floor():
		_landed()
	if is_on_floor():
		_last_safe = global_position
	if global_position.y < -15.0:
		global_position = spawn_point
		velocity = Vector3.ZERO
	_attack_input()
	if _since_hurt > 5.0 and hp < max_hp:
		hp = minf(max_hp, hp + 7.0 * delta)
		health_changed.emit(hp, max_hp)
	_animate(delta, Vector2(velocity.x, velocity.z).length())


func _attack_input() -> void:
	if not is_local or busy or powers == null:
		return
	if Input.is_action_pressed("attack") and powers.use(0):
		_after_attack(0)
	if Input.is_action_just_pressed("heavy") and powers.use(1):
		_after_attack(1)
	if Input.is_action_just_pressed("power_area") and powers.use(2):
		_after_attack(2)


func _after_attack(slot: int) -> void:
	_since_attack = 0.0
	_punch = 0.18
	_two_hand = slot != 0
	model.rotation.y = _yaw + PI
	power_used.emit(slot)


func _use_movement_power(dir: Vector3) -> void:
	match movement:
		"flight":
			flying = not flying
			if flying:
				velocity.y = 8.0
				Comic.sfx(get_tree(), global_position + Vector3.UP * 2.0, "WHOOSH!", Game.power_info()["glow"], 90)
		"teleport":
			if blink_cd > 0.0:
				return
			var d := dir if dir.length() > 0.1 else -pivot.global_transform.basis.z
			d.y = 0.0
			d = d.normalized()
			var target := global_position + d * 14.0
			var hit := Combat.ray(self, global_position + Vector3.UP, target + Vector3.UP, Combat.WORLD, [get_rid()])
			if not hit.is_empty():
				target = hit["position"] - d * 1.0 - Vector3.UP
			Comic.burst(get_tree(), global_position + Vector3.UP, Game.power_info()["glow"], 20, 4.0)
			global_position = target
			Comic.burst(get_tree(), global_position + Vector3.UP, Game.power_info()["glow"], 20, 4.0)
			Comic.sfx(get_tree(), global_position + Vector3.UP * 2.0, "BAMF!", Game.power_info()["glow"], 90)
			blink_cd = 1.4
			blink_used.emit()
		"super_leap":
			if is_on_floor():
				velocity.y = LEAP * 1.25
				velocity += (dir if dir.length() > 0.1 else -pivot.global_transform.basis.z) * 10.0
				Comic.sfx(get_tree(), global_position + Vector3.UP, "BOING!", Game.power_info()["glow"], 90)
		"super_speed":
			velocity += (dir if dir.length() > 0.1 else -pivot.global_transform.basis.z) * 30.0
			Comic.burst(get_tree(), global_position + Vector3.UP, Game.power_info()["glow"], 16, 3.0)
			Comic.sfx(get_tree(), global_position + Vector3.UP * 2.0, "ZOOM!", Game.power_info()["glow"], 90)


func _landed() -> void:
	if Game.has_quirk("heavy") and _peak_fall < -16.0:
		Comic.ring(get_tree(), global_position, 6.0, Color(0.9, 0.8, 0.6))
		Comic.sfx(get_tree(), global_position + Vector3.UP, "THOOM!", Color(1.0, 0.8, 0.3), 120)
		Combat.hit_sphere(self, global_position, 5.0, {"damage": 25.0 * damage_mult(), "source": self, "push": 9.0, "building": 0.5, "kind": "heavy"}, Combat.ENEMIES | Combat.PROPS)
	_peak_fall = 0.0


func take_hit(info: Dictionary) -> void:
	if downed:
		return
	var dmg := float(info.get("damage", 0.0))
	if Game.has_quirk("magnetic"):
		dmg *= 0.85
	hp -= dmg
	_since_hurt = 0.0
	var kb: Vector3 = info.get("knockback", Vector3.ZERO)
	_last_kb = kb
	velocity += kb * 0.6
	_set_flash(true)
	_flash = 0.12
	health_changed.emit(hp, max_hp)
	if hp <= 0.0:
		_knock_out()
	elif kb.length() > TUMBLE_AT and not tumbling:
		_tumble(kb)


## Sent flying by a big hit (titan swipes and stomps, Big Mo's charge, brute slams).
func _tumble(kb: Vector3) -> void:
	tumbling = true
	_tumble_t = 0.0
	flying = false
	velocity = Vector3.ZERO
	avatar.ragdoll(kb * 0.85 + Vector3.UP * 2.0)
	Comic.sfx(get_tree(), global_position + Vector3.UP * 2.0, ["OOF!", "WHUMP!", "AAARGH!"].pick_random(), Color(1, 1, 1), 100)


func _tumble_step(delta: float) -> void:
	_tumble_t += delta
	# The hero (camera, collider) rides along with the flying body.
	var hips := avatar.hips_position()
	global_position = Vector3(hips.x, hips.y - 0.95, hips.z)
	if not downed and _tumble_t > 0.8 and (avatar.ragdoll_settled() or _tumble_t > 2.6):
		_stand_up()


func _stand_up() -> void:
	var at := avatar.end_ragdoll()
	var hit := Combat.ray(self, at + Vector3.UP * 2.0, at + Vector3.DOWN * 8.0, Combat.WORLD, [get_rid()])
	global_position = (hit["position"] if not hit.is_empty() else at - Vector3.UP * 0.95) + Vector3.UP * 0.05
	velocity = Vector3.ZERO
	tumbling = false
	_recover = 1.4
	avatar.play_once("get_up", "idle", 0.1, 1.5)


func _knock_out() -> void:
	downed = true
	flying = false
	hp = 0.0
	Comic.sfx(get_tree(), global_position + Vector3.UP * 2.5, "K.O.!", Color(1, 1, 1), 160)
	model.rotation.x = 0.0
	if not tumbling:
		tumbling = true
		_tumble_t = 0.0
		avatar.ragdoll(_last_kb * 0.85 + Vector3.UP * 2.0)
	knocked_out.emit()
	await get_tree().create_timer(3.0).timeout
	if not is_inside_tree():
		return
	downed = false
	hp = max_hp
	if avatar.ragdolling:
		avatar.end_ragdoll()
	tumbling = false
	_recover = 1.4
	global_position = _last_safe + Vector3.UP * 0.5
	avatar.play_once("get_up", "idle_fight", 0.1, 1.5)
	health_changed.emit(hp, max_hp)
	Comic.sfx(get_tree(), global_position + Vector3.UP * 2.5, "BACK IN IT!", Game.power_info()["glow"], 100)
	revived.emit()


## Camera shake from stomps and roars; strength about 0..2.
func shake(strength: float) -> void:
	_shake = clampf(maxf(_shake, strength), 0.0, 2.0)


func heal(amount: float) -> void:
	hp = minf(max_hp, hp + amount)
	health_changed.emit(hp, max_hp)


## Where the camera's crosshair points in the world.
func aim_point() -> Vector3:
	var from := camera.global_position
	var forward := -camera.global_transform.basis.z
	var hit := Combat.ray(self, from, from + forward * 300.0, Combat.WORLD | Combat.ENEMIES | Combat.PROPS, [get_rid()])
	if hit.is_empty():
		return from + forward * 300.0
	return hit["position"]


func aim_dir(from: Vector3) -> Vector3:
	return (aim_point() - from).normalized()


func hand_pos() -> Vector3:
	return right_hand.global_position


func forward_flat() -> Vector3:
	var f := -pivot.global_transform.basis.z
	f.y = 0.0
	return f.normalized()


func _build_camera() -> void:
	pivot = Node3D.new()
	pivot.position = Vector3(0, 1.75, 0)
	add_child(pivot)
	arm = SpringArm3D.new()
	arm.spring_length = 6.5
	arm.collision_mask = Combat.WORLD
	arm.margin = 0.3
	arm.position = Vector3(0.85, 0, 0)
	arm.add_excluded_object(get_rid())
	pivot.add_child(arm)
	camera = Camera3D.new()
	camera.fov = 70.0
	camera.far = 900.0
	arm.add_child(camera)
	camera.current = is_local


func _build_model() -> void:
	var info := Game.power_info()
	var glow: Color = info["glow"]
	# Your own hero from the creator wins; otherwise a look is rolled once per build and kept.
	if Game.has_hero():
		Game.build["look"] = Game.hero["look"]
		Game.build["gender"] = Game.hero.get("gender", "male")
		Game.build["look_power"] = Game.build["primary"]
	elif not Game.build.has("look") or Game.build.get("look_power", "") != Game.build["primary"]:
		var l := Avatar.hero_look(Game.build["primary"])
		if Game.rng.randf() < 0.35:
			(l["pieces"] as Dictionary).erase("cape")
		Game.build["look"] = l
		Game.build["look_power"] = Game.build["primary"]
		if not Game.build.has("gender"):
			Game.build["gender"] = "male" if Game.rng.randf() < 0.5 else "female"
	avatar = Avatar.new()
	add_child(avatar)
	avatar.build(Game.build.get("gender", "male"), Game.build["look"])
	model = avatar
	right_hand = avatar.bone_node("RightHand")
	for bone in ["RightHand", "LeftHand"]:
		var g := Comic.sphere(avatar.bone_node(bone), 0.075, glow, Vector3(0, 0.08, 0))
		g.material_override = Comic.glow_material(glow)


func _animate(delta: float, speed: float) -> void:
	if downed:
		return
	if speed > 0.5 and _since_attack > 0.6:
		model.rotation.y = lerp_angle(model.rotation.y, atan2(velocity.x, velocity.z), 10.0 * delta)
	elif _since_attack <= 0.6:
		model.rotation.y = lerp_angle(model.rotation.y, _yaw + PI, 16.0 * delta)
	_air = 0.0 if is_on_floor() else _air + delta
	var lean := 0.0
	var fly_aim := 0.0
	if flying:
		avatar.play("idle_fight", 0.3)
		lean = clampf(speed / FLY, 0.0, 1.0) * 1.2
		fly_aim = clampf((speed - 4.0) / 8.0, 0.0, 1.0)
	elif not is_on_floor():
		if velocity.y > 2.0 and _air < 0.6:
			avatar.play("jump", 0.12)
		elif _air > 0.45:
			avatar.play("fall", 0.35)
	elif busy:
		match work:
			"rescue", "cleanup":
				avatar.play("rescue", 0.3)
			"serve":
				avatar.play("thumbs_up", 0.3)
			_:
				avatar.play("idle_fight", 0.3)
	elif speed < 0.6:
		avatar.play("idle_fight" if _since_attack < 4.0 else "idle", 0.3)
	elif speed < 2.6:
		avatar.move_anim("walk", speed, 0.25)
	else:
		avatar.move_anim("run", speed, 0.2)
	model.rotation.x = lerpf(model.rotation.x, lean, 5.0 * delta)
	# Arms: blasts point at the crosshair, flying punches through the air, repair beams at the job.
	var blast := clampf(1.0 - (_since_attack - 0.3) / 0.25, 0.0, 1.0)
	if blast > 0.0:
		var from := right_hand.global_position
		avatar.aim_arm(true, aim_point() - from, blast)
		avatar.aim_arm(false, aim_point() - from, blast if _two_hand else 0.0)
	elif fly_aim > 0.0:
		avatar.aim_arm(true, velocity.normalized(), fly_aim)
		avatar.aim_arm(false, Vector3.ZERO, 0.0)
	elif busy and (work == "rebuild" or work == "clear"):
		var to := work_pos + Vector3.UP * 2.0 - global_position - Vector3.UP * 1.4
		avatar.aim_arm(true, to, 1.0)
		avatar.aim_arm(false, to, 1.0)
	else:
		avatar.aim_arm(true, Vector3.ZERO, 0.0)
		avatar.aim_arm(false, Vector3.ZERO, 0.0)


func _set_flash(on: bool) -> void:
	if avatar:
		avatar.set_flash(on)
