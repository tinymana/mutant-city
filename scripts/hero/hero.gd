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
signal target_changed(target: Node3D)

const WALK := 9.0
const SPRINT := 15.0
const SPEEDSTER := 45.0
const JUMP := 10.5
const DOUBLE_JUMP := 10.0
const LEAP := 30.0
const FLY := 26.0
const FLY_FAST := 58.0
const GRAVITY := 24.0
const ACCEL := 60.0
const AIR_ACCEL := 22.0
const MOUSE_SENS := 0.0025

var is_local := true
## Endurance (City of Heroes): every power costs some; it refills fast, faster out of combat.
## The flight afterburner burns it too.
var endurance := 100.0
var max_endurance := 100.0
## Seconds left on a force bubble, and on kid gloves (no damage to the city).
var bubble_t := 0.0
var gloves_t := 0.0
const END_COST := [4.0, 14.0, 30.0]
## The locked target (Tab cycles; attacking with nothing locked grabs whoever is under the
## crosshair). Powers aim at it while it's in front of you.
var target: Node3D
var _target_ring: MeshInstance3D
var _low_end_t := 0.0
## How much you have left in you today (0..100). Patrolling wears it down slowly; big
## powers, the afterburner and getting hurt wear it down faster. At zero you head home.
var day_energy := 100.0
const DAY_SECONDS := 15.0 * 60.0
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
# Acrobatics: coyote time, jump buffer, double jump, wall jumps and runs, vaults, dodges.
var _coyote := 0.0
var _jump_buf := 0.0
var _jumps_left := 1
var _jump_cut := false
var _jump_time := 0.0
var _wallrun_t := 0.0
var _dodge_t := 0.0
var _dodge_cd := 0.0
var _iframes := 0.0
var _anim_lock := 0.0
var _bank := 0.0
var _trail_t := 0.0
var _tp_aiming := false
var _tp_marker: Node3D
var _tp_target := Vector3.ZERO
var _tumble_t := 0.0
var _recover := 0.0
var _last_kb := Vector3.ZERO
# Flight: how stretched out the body is (0 hover .. 1 cruise), the body's own yaw/pitch,
# banking, barrel rolls, and the sonic boom when the afterburner kicks in.
var _fly_cruise := 0.0
var _fly_pose := 0.0
var _m_yaw := 0.0
var _m_pitch := 0.0
var _roll := 0.0
var _lean := 0.0
var _spin := 0.0
var _spin_dir := 1.0
var _heading := 0.0
var _boomed := false
var _boosting := false
var _pre_vel := Vector3.ZERO
# Ground body language: lean into turns and into speed, look at what matters.
var _last_body_yaw := 0.0
var _gbank := 0.0
var _prev_speed := 0.0
var _interest := Vector3.ZERO
var _interest_t := 0.0
# Between physics steps: where you were, so the picture moves on every frame the screen
# draws instead of 60 times a second. `_slip` hides small jumps in position (vaults), and
# `_trail_cam` lets the camera hang back a touch when you surge.
var _was := Vector3.INF
var _slip := Vector3.ZERO
## The on-screen controls, when there are any.
var pad: TouchPad
var _trail_cam := Vector3.ZERO
var _model_at := Vector3.ZERO
var _stepped := false
const EYE := Vector3(0, 1.75, 0)
# In the air: how much of the jump pose is on, and the touchdown crouch.
var _air_w := 0.0
var _land_w := 0.0
## Knockback (m/s) above this sends the hero flying.
const TUMBLE_AT := 13.0


func _ready() -> void:
	add_to_group("heroes")
	set_process(is_local)
	if is_local:
		process_priority = -10
		get_tree().physics_frame.connect(_before_step)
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
	powers = PowerSet.create(_power_id(), self)
	add_child(powers)
	spawn_point = global_position
	_last_safe = global_position
	if is_local:
		Game.grab_mouse()


func _power_id() -> String:
	return Game.build["primary"]


## Reading the controls: only your own hero, and not while a co-op menu is open.
func _ctl() -> bool:
	return is_local and not Net.menu


func _apply_build() -> void:
	movement = Game.build["movement"]
	_apply_stats()
	hp = max_hp
	endurance = max_endurance
	if is_local:
		Rpg.gear_changed.connect(refresh_stats)
		Game.leveled_up.connect(func(_l: int) -> void:
			refresh_stats()
			heal(max_hp)
			endurance = max_endurance)


## Level or gear changed: work the numbers out again, keeping the same share of health.
func refresh_stats() -> void:
	var f := hp / maxf(1.0, max_hp)
	_apply_stats()
	if not downed:
		hp = clampf(max_hp * f, 1.0, max_hp)
	endurance = minf(endurance, max_endurance)
	health_changed.emit(hp, max_hp)


func _apply_stats() -> void:
	max_hp = 120.0
	cooldown_mult = 1.0
	area_cooldown_mult = 1.0
	if Game.has_origin("cosmic"):
		max_hp *= 1.15
	if Game.has_quirk("glass_cannon"):
		max_hp *= 0.7
	if Game.has_origin("lab_accident"):
		cooldown_mult = 0.9
	if Game.has_origin("tech_fused"):
		area_cooldown_mult = 0.75
	max_hp += (Game.level - 1) * 6.0 + Rpg.stat("health")
	max_hp *= Roles.trait_of("health")
	max_endurance = 100.0 + Rpg.stat("endurance")
	cooldown_mult *= 1.0 / (1.0 + Rpg.stat("cooldown") / 100.0)


func damage_mult() -> float:
	var m := (1.0 + (Game.level - 1) * 0.04) * (1.0 + Rpg.stat("damage") / 100.0)
	if Game.has_quirk("glass_cannon"):
		m *= 1.4
	if Game.has_origin("ancient_bloodline") and hp < max_hp * 0.5:
		m *= 1.25
	if Rpg.pep_t > 0.0:
		m *= 1.35
	return m * Roles.trait_of("damage")


func _unhandled_input(event: InputEvent) -> void:
	if not _ctl():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * MOUSE_SENS
		_pitch = clampf(_pitch - mm.relative.y * MOUSE_SENS, -1.25, 0.85)
	elif not Game.touch and event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not get_tree().paused:
		Game.grab_mouse()


## A thumb dragging the camera round.
func look(by: Vector2) -> void:
	if not _ctl():
		return
	_yaw -= by.x
	_pitch = clampf(_pitch - by.y * 0.8, -1.25, 0.85)


## Thumbs aren't mice: while you're fighting someone and not steering, the view drifts to them.
func _help_aim(delta: float) -> void:
	if not Game.touch or pad == null or pad.looking() or _since_attack > 0.9 or not target_ok(target) or tumbling or downed:
		return
	var to := target_point(target) - (global_position + EYE)
	if to.length() < 2.5:
		return
	var k := 1.0 - exp(-3.2 * delta)
	_yaw = lerp_angle(_yaw, atan2(-to.x, -to.z), k)
	_pitch = lerpf(_pitch, clampf(atan2(to.y, Vector2(to.x, to.z).length()) - 0.08, -1.0, 0.7), k * 0.6)


## Just before each physics step: put the body back where the game thinks it is.
func _before_step() -> void:
	if not is_inside_tree() or model == null:
		return
	if not _stepped:
		model.position = _model_at
	_was = global_position
	_stepped = true


## Every frame the screen draws: smooth position, and the camera turns the moment the mouse does.
func _process(delta: float) -> void:
	if model == null or pivot == null:
		return
	if _stepped:
		_model_at = model.position
		_stepped = false
	_help_aim(delta)
	pivot.rotation.y = _yaw
	arm.rotation.x = _pitch
	if _was == Vector3.INF or _was.distance_to(global_position) > 3.0:
		# Teleported (or just arrived): nothing to smooth.
		_was = global_position
		_trail_cam = Vector3.ZERO
	var off := (_was - global_position) * (1.0 - Engine.get_physics_interpolation_fraction())
	_slip = _slip.lerp(Vector3.ZERO, 1.0 - exp(-13.0 * delta))
	off += _slip
	var hang := (-velocity * 0.045).limit_length(0.75) if not tumbling else Vector3.ZERO
	hang.y *= 0.8
	_trail_cam = _trail_cam.lerp(hang, 1.0 - exp(-7.0 * delta))
	pivot.position = EYE + off + _trail_cam
	model.position = _model_at + (off if not avatar.ragdolling else Vector3.ZERO)


func _physics_process(delta: float) -> void:
	_since_hurt += delta
	_since_attack += delta
	bubble_t = maxf(0.0, bubble_t - delta)
	gloves_t = maxf(0.0, gloves_t - delta)
	_punch = maxf(0.0, _punch - delta)
	blink_cd = maxf(0.0, blink_cd - delta)
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			_set_flash(false)
	if _ctl():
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
	if _ctl():
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := (Basis(Vector3.UP, _yaw) * Vector3(input.x, 0, input.y))
	if dir.length() > 1.0:
		dir = dir.normalized()
	var sprinting := _ctl() and Input.is_action_pressed("sprint")
	var speed := WALK
	if sprinting:
		speed = SPEEDSTER if movement == "super_speed" else SPRINT
	if Game.has_quirk("heavy"):
		speed *= 0.92
	if busy:
		speed *= 0.35
	if _recover > 0.0 and _recover < 0.6 and _ctl() and (Input.is_action_just_pressed("jump") or Input.is_action_just_pressed("dodge")):
		_recover = 0.0
	if _recover > 0.0:
		speed *= clampf(1.0 - _recover * 2.0, 0.0, 1.0)
	_dodge_cd = maxf(0.0, _dodge_cd - delta)
	_iframes = maxf(0.0, _iframes - delta)
	_anim_lock = maxf(0.0, _anim_lock - delta)
	if _ctl():
		_travel_input(dir)
		if Input.is_action_just_pressed("dodge") and _dodge_cd <= 0.0 and _recover <= 0.0:
			if flying:
				_barrel_roll(input)
			else:
				_dodge(dir)
	if flying:
		_fly(delta, input, sprinting)
	else:
		_run_and_jump(delta, dir, speed, sprinting)
	var was_air := not is_on_floor()
	if not flying and is_on_floor() and _dodge_t <= 0.0:
		_hop_over(dir)
	_pre_vel = velocity
	move_and_slide()
	if flying and is_on_floor():
		if _pre_vel.y < -16.0 or (_pre_vel.y < -6.0 and _pre_vel.length() > 30.0):
			_land_from_flight(true)
		elif _ctl() and Input.is_action_pressed("descend"):
			_land_from_flight(false)
	elif was_air and is_on_floor():
		_landed()
	if is_on_floor():
		_last_safe = global_position
	if global_position.y < -15.0:
		global_position = spawn_point
		velocity = Vector3.ZERO
	_attack_input()
	day_energy = maxf(0.0, day_energy - delta * (100.0 / DAY_SECONDS + (0.08 if flying and _boosting else 0.0)))
	if not (flying and _boosting):
		endurance = minf(max_endurance, endurance + (10.0 + (10.0 if _since_attack > 2.5 else 0.0)) * delta)
	_low_end_t += delta
	var regen := Roles.trait_of("regen", 0.0)
	if regen > 0.0 and hp < max_hp and not downed:
		heal(max_hp * regen * delta)
	if _ctl():
		for i in Rpg.PICKUP_ORDER.size():
			if Input.is_action_just_pressed("pickup_%d" % (i + 1)) and Rpg.use_pickup(Rpg.PICKUP_ORDER[i], self):
				var pk: Dictionary = Rpg.PICKUPS[Rpg.PICKUP_ORDER[i]]
				Comic.sfx(get_tree(), global_position + Vector3.UP * 2.6, pk["name"] + "!", pk["color"], 90)
				Comic.burst(get_tree(), global_position + Vector3.UP, pk["color"], 16, 4.0, 0.25, 0.4)
	_update_target(delta)
	if _since_hurt > 4.0 and hp < max_hp:
		hp = minf(max_hp, hp + 8.0 * delta)
		health_changed.emit(hp, max_hp)
	_animate(delta, Vector2(velocity.x, velocity.z).length())
	_speed_feel(delta)


# --- Movement ---------------------------------------------------------------------

## On foot: snappy acceleration, coyote time and a jump buffer so jumps never get eaten,
## variable jump height, a hang at the top, then the acrobatics: double jump (flip), wall
## jumps, wall runs while sprinting, ledge vaults, and Super Speed running up walls.
func _run_and_jump(delta: float, dir: Vector3, speed: float, sprinting: bool) -> void:
	var on_floor := is_on_floor()
	if on_floor:
		_coyote = 0.12
		_jumps_left = 2 if movement == "super_leap" else 1
		_wallrun_t = 0.0
	else:
		_coyote -= delta
	var jump_pressed := _ctl() and Input.is_action_just_pressed("jump")
	var jump_held := _ctl() and Input.is_action_pressed("jump")
	_jump_buf = 0.14 if jump_pressed else _jump_buf - delta
	# Horizontal: quick to speed, quick to stop, good control in the air.
	var hv := Vector2(velocity.x, velocity.z)
	if _dodge_t > 0.0:
		_dodge_t -= delta
	else:
		var target := Vector2(dir.x, dir.z) * speed
		var accel := ACCEL if on_floor else AIR_ACCEL
		if movement == "super_speed" and sprinting:
			accel = 110.0
		if on_floor and dir == Vector3.ZERO:
			accel = 80.0
		if not on_floor and hv.length() > target.length() and target.length() > 0.1:
			# Keep momentum in the air instead of braking to walking speed.
			target = target.normalized() * hv.length()
		hv = hv.move_toward(target, accel * delta)
	velocity.x = hv.x
	velocity.z = hv.y
	# Gravity: lighter at the top of a jump, heavier on the way down.
	var g := GRAVITY
	if not on_floor and absf(velocity.y) < 2.5:
		g *= 0.55
	elif velocity.y < 0.0:
		g *= 1.2
	velocity.y -= g * delta
	_jump_time += delta
	if not jump_held and velocity.y > 4.0 and not _jump_cut and not on_floor and _jump_time > 0.12:
		velocity.y *= 0.6
		_jump_cut = true
	if movement == "super_leap" and jump_held and velocity.y < 0.0:
		velocity.y = maxf(velocity.y, -4.0)
	# Walls: sprint into one to run up it (a few steps, or all the way with Super Speed);
	# sprint alongside one in the air to run along it; jump off it to wall-jump.
	var wn := _probe_wall(dir) if (not on_floor or sprinting) else Vector3.ZERO
	var wall := wn != Vector3.ZERO
	var into := wall and dir.dot(-wn) > 0.45
	if wall and sprinting and into:
		if movement == "super_speed":
			velocity.y = maxf(velocity.y, 22.0)
			_trail(1.0)
		elif _wallrun_t < 0.55:
			_wallrun_t += delta
			velocity.y = maxf(velocity.y, 8.5)
	elif wall and not on_floor:
		if sprinting and hv.length() > 6.0 and _wallrun_t < 1.1:
			_wallrun_t += delta
			velocity.y = maxf(velocity.y, 1.5 if _wallrun_t < 0.25 else -1.0)
			var along := Vector3(velocity.x, 0, velocity.z).slide(wn)
			if along.length() > 0.1:
				var v := along.normalized() * maxf(hv.length(), SPRINT)
				velocity.x = v.x
				velocity.z = v.z
		_try_vault(wn)
	wall = wall and not on_floor
	# Jumps.
	if _jump_buf > 0.0:
		if on_floor or _coyote > 0.0:
			velocity.y = LEAP if movement == "super_leap" else JUMP
			_after_jump()
			if movement == "super_leap":
				Comic.ring(get_tree(), global_position, 2.5, Game.power_info()["glow"], 0.25)
		elif wall:
			# Wall jump: kick away from the wall with a flip.
			var away := wn * 12.0 + dir * 4.0
			velocity = Vector3(away.x, JUMP * 1.05, away.z)
			_jumps_left = maxi(_jumps_left, 1)
			_after_jump()
			_one_shot("wall_flip", 0.75, 1.6)
			Comic.burst(get_tree(), global_position + Vector3.UP - wn * 0.4, Color(0.85, 0.85, 0.9), 8, 3.0, 0.3, 0.4)
		elif _jumps_left <= 0 and movement == "flight":
			_jump_buf = 0.0
			_take_off(false)
		elif _jumps_left > 0:
			_jumps_left -= 1
			velocity.y = DOUBLE_JUMP * (1.4 if movement == "super_leap" else 1.0)
			if dir != Vector3.ZERO:
				var boost := dir * maxf(speed, Vector2(velocity.x, velocity.z).length())
				velocity.x = boost.x
				velocity.z = boost.z
			_after_jump()
			_one_shot("backflip", 0.7, 1.9)
			Comic.ring(get_tree(), global_position, 1.6, Color(1, 1, 1), 0.2)
	_peak_fall = minf(_peak_fall, velocity.y)


func _after_jump() -> void:
	_jump_buf = 0.0
	_coyote = 0.0
	_jump_cut = false
	_jump_time = 0.0


## A wall within reach (a building face, a ledge), checked around the hero so wall jumps
## and runs work without pressing into the wall. Returns its normal, or zero.
func _probe_wall(dir: Vector3) -> Vector3:
	if is_on_wall():
		return get_wall_normal()
	var from := global_position + Vector3.UP * 1.1
	var dirs: Array[Vector3] = []
	if dir != Vector3.ZERO:
		dirs.append(dir.normalized())
	var hv := Vector3(velocity.x, 0, velocity.z)
	if hv.length() > 0.5:
		dirs.append(hv.normalized())
	dirs.append_array([Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT])
	for d in dirs:
		var hit := Combat.ray(self, from, from + d * 1.05, Combat.WORLD, [get_rid()])
		if not hit.is_empty() and absf((hit["normal"] as Vector3).y) < 0.3:
			return hit["normal"]
	return Vector3.ZERO


## Pops up onto a ledge (a roof edge, a wall top) when you jump into it near the top.
func _try_vault(wall_normal: Vector3) -> void:
	if velocity.y > 9.0:
		return
	var fwd := -wall_normal
	var top := global_position + Vector3.UP * 2.6 + fwd * 0.9
	var hit := Combat.ray(self, top, top + Vector3.DOWN * 1.6, Combat.WORLD, [get_rid()])
	if hit.is_empty() or (hit["normal"] as Vector3).y < 0.7:
		return
	var clear := Combat.ray(self, global_position + Vector3.UP * 2.4, top, Combat.WORLD, [get_rid()])
	if not clear.is_empty():
		return
	var before := global_position
	global_position = (hit["position"] as Vector3) + Vector3.UP * 0.05
	_was = global_position
	_slip += before - global_position
	# Keep your speed over the edge.
	velocity = fwd * maxf(6.0, minf(_pre_vel.length(), SPRINT) * 0.85)


## Running at a car, a bench or a planter: over it, not into it. No button needed.
func _hop_over(dir: Vector3) -> void:
	var run := Vector3(velocity.x, 0, velocity.z)
	var sp := run.length()
	if sp < 6.0 or dir.dot(run.normalized()) < 0.6:
		return
	var fwd := run.normalized()
	var reach := 0.7 + sp * 0.13
	var feet := global_position + Vector3.UP * 0.35
	var hit := Combat.ray(self, feet, feet + fwd * reach, Combat.WORLD | Combat.PROPS, [get_rid()])
	if hit.is_empty() or absf((hit["normal"] as Vector3).y) > 0.5:
		return
	# Low enough to clear? Look over it at head height, then down onto it.
	var over := global_position + Vector3.UP * 2.3
	var past: Vector3 = (hit["position"] as Vector3) + fwd * 0.4
	if not Combat.ray(self, over, over + fwd * (reach + 1.2), Combat.WORLD | Combat.PROPS, [get_rid()]).is_empty():
		return
	var top := Combat.ray(self, Vector3(past.x, global_position.y + 2.3, past.z), Vector3(past.x, global_position.y + 0.1, past.z), Combat.WORLD | Combat.PROPS, [get_rid()])
	var h: float = ((top["position"] as Vector3).y if not top.is_empty() else (hit["position"] as Vector3).y + 0.5) - global_position.y
	velocity.y = sqrt(2.0 * GRAVITY * (h + 0.45))
	_after_jump()
	_coyote = 0.0
	_jump_cut = true
	_one_shot("sprint_roll", 0.42, 1.8)


## Dodge roll: a quick burst with a moment where hits miss.
func _dodge(dir: Vector3) -> void:
	Sound.at("dash", global_position)
	var d := dir if dir.length() > 0.1 else forward_flat()
	var v := d.normalized() * (17.0 if is_on_floor() else 13.0)
	velocity.x = v.x
	velocity.z = v.z
	_dodge_t = 0.32
	_iframes = 0.38
	_dodge_cd = 0.65
	model.rotation.y = atan2(d.x, d.z)
	_one_shot("sprint_roll", 0.55, 1.7)
	Comic.burst(get_tree(), global_position + Vector3.UP * 0.3, Color(0.85, 0.82, 0.9), 10, 3.0, 0.3, 0.4)


## Flight, City of Heroes meets a swooping superhero: hover in place to fight, push forward
## to stretch out and fly where you look. Turns carve in arcs that keep your speed, diving
## builds speed, sprint is the afterburner (with a sonic boom), dodge is a barrel roll.
## Jump/descend go straight up and down. Fly into the street fast for a hero landing.
func _fly(delta: float, input: Vector2, sprinting: bool) -> void:
	var cb := camera.global_transform.basis
	var cam_fwd := -cb.z
	var right := cb.x
	right.y = 0.0
	right = right.normalized()
	var fwd_in := -input.y
	var want := Vector3.ZERO
	if fwd_in > 0.0:
		want += cam_fwd * fwd_in
	elif fwd_in < 0.0:
		want += forward_flat() * fwd_in
	want += right * input.x
	var vy := 0.0
	if _ctl() and Input.is_action_pressed("jump"):
		vy = 1.0
	elif _ctl() and Input.is_action_pressed("descend"):
		vy = -1.0
	_boosting = sprinting and fwd_in > 0.2 and endurance > 1.0
	if _boosting:
		endurance = maxf(0.0, endurance - 4.0 * delta)
	var top := FLY_FAST if _boosting else FLY
	var wl := minf(want.length(), 1.0)
	var desired := Vector3.ZERO
	if wl > 0.05:
		var wd := want.normalized()
		if wd.y < -0.2:
			top *= 1.0 + 0.45 * -wd.y
		desired = wd * top * wl
	desired += Vector3.UP * vy * 16.0
	var sp := velocity.length()
	# Carve: swing the velocity toward where you want to go without bleeding speed...
	if sp > 6.0 and desired.length() > 6.0:
		var ang := velocity.angle_to(desired)
		var axis := velocity.cross(desired)
		if ang > 0.001 and axis.length() > 0.001:
			velocity = velocity.rotated(axis.normalized(), minf(ang, (1.9 if _boosting else 2.7) * delta))
	# ...then speed up or ease off toward it.
	var accel := 30.0 if _boosting else 38.0
	if wl <= 0.05 and vy == 0.0:
		accel = 20.0
	velocity += (desired - velocity).limit_length(accel * delta)
	# Banking comes from how hard you're turning (and a lean when strafing in a hover).
	var heading := atan2(velocity.x, velocity.z)
	var turn := angle_difference(_heading, heading) / maxf(delta, 0.001)
	_heading = heading
	var hs := Vector2(velocity.x, velocity.z).length()
	_roll = lerpf(_roll, clampf(-turn * 0.4 * clampf(hs / 15.0, 0.0, 1.0), -1.25, 1.25), 5.0 * delta)
	_lean = lerpf(_lean, input.x * 0.3, 6.0 * delta)
	_bank = _roll
	# Afterburner: a sonic boom once you break through, then a streak behind you.
	if _boosting and velocity.length() > 44.0 and not _boomed:
		_boomed = true
		var glow: Color = Game.power_info()["glow"]
		Comic.ring(get_tree(), global_position + Vector3.UP, 6.0, Color(1, 1, 1), 0.3)
		Comic.burst(get_tree(), global_position + Vector3.UP, glow, 26, 9.0, 0.4, 0.5)
		Comic.sfx(get_tree(), global_position + Vector3.UP * 2.5, "KA-BOOM!", glow, 130)
		shake(0.35)
	elif velocity.length() < 30.0:
		_boomed = false
	if velocity.length() > 32.0:
		_trail(0.9 if _boosting else 0.4)


## Start flying (from the ground with F, or from a jump with jump).
func _take_off(from_ground: bool) -> void:
	flying = true
	_heading = atan2(velocity.x, velocity.z)
	_m_yaw = model.rotation.y
	_m_pitch = model.rotation.x
	_spin = 0.0
	if from_ground:
		velocity.y = maxf(velocity.y, 10.0)
		Comic.ring(get_tree(), global_position, 2.5, Game.power_info()["glow"], 0.25)
	else:
		velocity.y = maxf(velocity.y, 4.0)
	Comic.sfx(get_tree(), global_position + Vector3.UP * 2.0, "WHOOSH!", Game.power_info()["glow"], 90)


func _land_from_flight(hard: bool) -> void:
	flying = false
	_boomed = false
	if not hard:
		return
	# Hero landing: crack the street, knock back anyone close.
	var glow: Color = Game.power_info()["glow"]
	velocity = Vector3.ZERO
	_recover = 0.22
	_one_shot("ground_slam", 0.45, 2.0)
	Comic.ring(get_tree(), global_position, 6.0, glow, 0.35)
	Comic.burst(get_tree(), global_position + Vector3.UP * 0.3, Color(0.75, 0.7, 0.65), 24, 8.0, 0.5, 0.6)
	Comic.sfx(get_tree(), global_position + Vector3.UP * 1.5, "THOOM!", Color(1.0, 0.8, 0.3), 130)
	_crack_street(2.4)
	Combat.hit_sphere(self, global_position, 5.0, {"damage": 14.0 * damage_mult(), "source": self, "push": 12.0, "pop": 5.0, "building": 0.2, "kind": "heavy"}, Combat.ENEMIES | Combat.PROPS)
	shake(0.6)


## Dodge while flying: a barrel roll to the side, untouchable while it lasts.
func _barrel_roll(input: Vector2) -> void:
	Sound.at("dash", global_position)
	var cb := camera.global_transform.basis
	var right := cb.x
	right.y = 0.0
	right = right.normalized()
	_spin_dir = signf(input.x) if absf(input.x) > 0.1 else (1.0 if randf() < 0.5 else -1.0)
	_spin = TAU
	velocity += right * _spin_dir * 18.0
	_iframes = 0.42
	_dodge_cd = 0.7
	Comic.burst(get_tree(), global_position + Vector3.UP, Game.power_info()["glow"], 12, 4.0, 0.3, 0.4)


func _travel_input(dir: Vector3) -> void:
	var glow: Color = Game.power_info()["glow"]
	if movement == "teleport":
		# Hold F to aim, release to blink there (rooftops included).
		if Input.is_action_pressed("movement_power"):
			_tp_aiming = true
			_aim_teleport()
		elif _tp_aiming:
			_tp_aiming = false
			if _tp_marker:
				_tp_marker.visible = false
			if blink_cd <= 0.0 and _tp_target != Vector3.ZERO:
				Comic.burst(get_tree(), global_position + Vector3.UP, glow, 20, 4.0)
				global_position = _tp_target
				velocity = Vector3.ZERO
				Comic.burst(get_tree(), global_position + Vector3.UP, glow, 20, 4.0)
				Comic.sfx(get_tree(), global_position + Vector3.UP * 2.0, "BAMF!", glow, 90)
				blink_cd = 0.6
				blink_used.emit()
		return
	if Input.is_action_just_pressed("movement_power"):
		_use_movement_power(dir)


func _aim_teleport() -> void:
	var from := camera.global_position
	var fwd := -camera.global_transform.basis.z
	var hit := Combat.ray(self, from, from + fwd * 75.0, Combat.WORLD, [get_rid()])
	var p := from + fwd * 60.0
	if not hit.is_empty():
		var n: Vector3 = hit["normal"]
		p = (hit["position"] as Vector3) + (Vector3.UP * 0.1 if n.y > 0.6 else n * 1.0)
	_tp_target = p
	if _tp_marker == null:
		_tp_marker = Node3D.new()
		_tp_marker.top_level = true
		add_child(_tp_marker)
		var mi := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.7
		tm.outer_radius = 0.95
		mi.mesh = tm
		mi.material_override = Comic.glow_material(Game.power_info()["glow"])
		_tp_marker.add_child(mi)
	_tp_marker.visible = true
	_tp_marker.global_position = p + Vector3.UP * 0.1


## Speed you can feel: the camera widens with speed, and fast movers leave a streak.
func _speed_feel(delta: float) -> void:
	var sp := velocity.length()
	camera.fov = lerpf(camera.fov, 70.0 + clampf((sp - 12.0) / 38.0, 0.0, 1.0) * 22.0, 4.0 * delta)
	if movement == "super_speed" and sp > 25.0 and is_on_floor():
		_trail(0.7)


func _trail(strength: float) -> void:
	_trail_t -= get_physics_process_delta_time()
	if _trail_t > 0.0:
		return
	_trail_t = 0.05
	Comic.burst(get_tree(), global_position + Vector3.UP * randf_range(0.3, 1.5), Game.power_info()["glow"], int(4 * strength) + 1, 1.0, 0.25, 0.35)


## Plays an acrobatic one-shot (flip, roll, vault) that locomotion won't interrupt.
## Where each flip clip's real move starts (the windup before it is skipped: the jump has
## already happened by the time it plays).
const CLIP_START := {"backflip": 0.5, "wall_flip": 0.45, "ground_slam": 0.95}

func _one_shot(key: String, lock: float, speed := 1.0) -> void:
	_anim_lock = lock
	avatar.play_once(key, "idle", 0.06, speed, float(CLIP_START.get(key, 0.0)))


func _attack_input() -> void:
	if not _ctl() or busy or powers == null:
		return
	if Input.is_action_just_pressed("target"):
		cycle_target()
	if Input.is_action_pressed("attack"):
		try_power(0)
	if Input.is_action_just_pressed("heavy"):
		try_power(1)
	if Input.is_action_just_pressed("power_area"):
		try_power(2)
	if Input.is_action_just_pressed("pool_1"):
		try_power(3)
	if Input.is_action_just_pressed("pool_2"):
		try_power(4)


## Fires power i if it's ready and you have the endurance for it.
func try_power(i: int) -> bool:
	if powers.ready_fraction(i) < 1.0 or powers.slots[i]["name"] == "":
		return false
	var cost := powers.cost(i)
	if endurance < cost:
		if _low_end_t > 0.8:
			_low_end_t = 0.0
			Comic.sfx(get_tree(), global_position + Vector3.UP * 2.4, "LOW ENDURANCE!", Color(0.45, 0.7, 1.0), 70)
		return false
	if not target_ok(target):
		_auto_target()
	if powers.use(i):
		Net.power_used(i, aim_point())
		endurance -= cost
		day_energy = maxf(0.0, day_energy - cost * 0.03)
		Sound.at(powers.sound(i), hand_pos())
		_after_attack(i)
		return true
	return false


# --- Targeting --------------------------------------------------------------------

## Rank and con color, City of Heroes style: white minions, yellow lieutenants, red bosses,
## purple titans.
static func con_of(n: Node3D) -> Dictionary:
	if n is Titan:
		return {"name": str((n as Titan).info.get("name", "TITAN")), "rank": "TITAN", "color": Color(0.78, 0.4, 1.0)}
	var e := n as Enemy
	if e == null:
		return {"name": "?", "rank": "", "color": Color(1, 1, 1)}
	var nm := "%s  LV %d" % [e.display_name if e.display_name != "" else e.kind.capitalize(), e.level]
	# City of Heroes colors: how tough they are for YOU, at a glance.
	var c := level_color(e.level - Game.level + {"brute": 1, "boss": 3, "nemesis": 2, "saucer": 1, "mothership": 3}.get(e.kind, 0))
	match e.kind:
		"brute":
			return {"name": nm, "rank": "LIEUTENANT", "color": c}
		"saucer":
			return {"name": nm, "rank": "TOUR BUS", "color": c}
		"mothership":
			return {"name": nm, "rank": "HEAD OFFICE", "color": c}
		"nemesis":
			return {"name": nm, "rank": "ARCH-NEMESIS", "color": c}
		"boss":
			return {"name": nm, "rank": "BOSS", "color": c}
	return {"name": nm, "rank": "MINION", "color": c}


## Gray and green are easy, white is even, then yellow, orange, red and purple.
static func level_color(gap: int) -> Color:
	if gap <= -4:
		return Color(0.62, 0.62, 0.66)
	if gap <= -2:
		return Color(0.45, 0.9, 0.5)
	if gap <= 0:
		return Color(0.96, 0.96, 0.96)
	return [Color(1.0, 0.9, 0.3), Color(1.0, 0.62, 0.2), Color(1.0, 0.32, 0.25), Color(0.8, 0.4, 1.0)][mini(gap - 1, 3)]


func target_ok(n: Variant) -> bool:
	return n != null and is_instance_valid(n) and n.is_inside_tree() and not n.get("dead") and n.global_position.distance_to(global_position) < 95.0


## Where powers aim on a target: chest height, or a titan's head.
func target_point(n: Node3D) -> Vector3:
	if n is Titan:
		var ti := n as Titan
		if not ti.weak_bones.is_empty():
			return ti.bone_pos(ti.weak_bones[0])
		return ti.global_position + Vector3.UP * 6.0
	if n is Saucer:
		return n.global_position
	var s := 1.0
	if n is Enemy:
		s = float((n as Enemy).cfg.get("scale", 1.0))
	return n.global_position + Vector3.UP * 1.2 * s


func _candidates() -> Array:
	var out := []
	for g in ["enemies", "titans"]:
		for n in get_tree().get_nodes_in_group(g):
			if target_ok(n as Node3D) and not (n as Node3D).get("held"):
				out.append(n)
	return out


func set_target(n: Node3D) -> void:
	if n == target:
		return
	target = n
	target_changed.emit(n)


## Tab: the next enemy in front of you, nearest the crosshair first.
func cycle_target() -> void:
	var from := camera.global_position
	var fwd := -camera.global_transform.basis.z
	var list := []
	for n in _candidates():
		var to: Vector3 = target_point(n) - from
		if to.length() > 75.0:
			continue
		var ang := fwd.angle_to(to.normalized())
		if ang < 1.4:
			list.append([ang, n])
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if list.is_empty():
		set_target(null)
		return
	var idx := 0
	for i in list.size():
		if list[i][1] == target:
			idx = (i + 1) % list.size()
			break
	set_target(list[idx][1])


## Attacking with nothing locked grabs the enemy right under the crosshair.
func _auto_target() -> void:
	var from := camera.global_position
	var fwd := -camera.global_transform.basis.z
	var best: Node3D = null
	var best_a := 0.2 if not Game.touch else 0.65
	for n in _candidates():
		var to: Vector3 = target_point(n) - from
		if to.length() > 55.0:
			continue
		var a := fwd.angle_to(to.normalized())
		if a < best_a:
			best_a = a
			best = n
	if best == null and Game.touch:
		# Nobody in front: whoever's closest will do.
		var near := 13.0
		for n in _candidates():
			if n.global_position.distance_to(global_position) < near:
				near = n.global_position.distance_to(global_position)
				best = n
	if best:
		set_target(best)


func _aim_at_target() -> bool:
	if not target_ok(target):
		return false
	var to := target_point(target) - camera.global_position
	return (-camera.global_transform.basis.z).angle_to(to.normalized()) < 1.2


func _update_target(_delta: float) -> void:
	if target != null and not target_ok(target):
		set_target(null)
	if not is_local:
		return
	if target == null:
		if _target_ring:
			_target_ring.visible = false
		return
	if _target_ring == null:
		_target_ring = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.85
		tm.outer_radius = 1.0
		tm.rings = 24
		_target_ring.mesh = tm
		_target_ring.top_level = true
		add_child(_target_ring)
	var c: Dictionary = con_of(target)
	_target_ring.material_override = Comic.glow_material(c["color"])
	var size := 1.0
	if target is Enemy:
		size = float((target as Enemy).cfg.get("scale", 1.0))
	elif target is Titan:
		size = 6.0
	_target_ring.visible = true
	_target_ring.global_position = target.global_position + Vector3.UP * 0.08
	_target_ring.scale = Vector3(size, 1.0, size) * (1.0 + sin(Time.get_ticks_msec() * 0.008) * 0.06)


func _after_attack(slot: int) -> void:
	_since_attack = 0.0
	_punch = 0.18
	_two_hand = slot != 0
	power_used.emit(slot)


func _use_movement_power(dir: Vector3) -> void:
	match movement:
		"flight":
			if flying:
				_land_from_flight(false)
			else:
				_take_off(is_on_floor())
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
			if is_on_floor() or _coyote > 0.0:
				var fwd := dir if dir.length() > 0.1 else forward_flat()
				velocity = fwd * 26.0 + Vector3.UP * LEAP * 1.05
				_after_jump()
				Comic.ring(get_tree(), global_position, 4.0, Game.power_info()["glow"], 0.3)
				Comic.sfx(get_tree(), global_position + Vector3.UP, "BOING!", Game.power_info()["glow"], 90)
		"super_speed":
			velocity += (dir if dir.length() > 0.1 else forward_flat()) * 35.0
			Comic.burst(get_tree(), global_position + Vector3.UP, Game.power_info()["glow"], 16, 3.0)
			Comic.sfx(get_tree(), global_position + Vector3.UP * 2.0, "ZOOM!", Game.power_info()["glow"], 90)


func _crack_street(r: float) -> void:
	var m := get_tree().current_scene
	if m and m.get("district"):
		Crater.make(m.district, global_position, r * Roles.trait_of("walls"), true)


func _landed() -> void:
	Sound.at("land", global_position)
	var hspeed := Vector2(velocity.x, velocity.z).length()
	if _peak_fall < -24.0 and movement == "super_leap" or (Game.has_quirk("heavy") and _peak_fall < -16.0):
		# Ground pound.
		Comic.ring(get_tree(), global_position, 7.0, Game.power_info()["glow"], 0.35)
		Comic.burst(get_tree(), global_position + Vector3.UP * 0.3, Color(0.75, 0.7, 0.65), 22, 8.0, 0.5, 0.6)
		Comic.sfx(get_tree(), global_position + Vector3.UP, "THOOM!", Color(1.0, 0.8, 0.3), 120)
		_crack_street(3.0)
		Combat.hit_sphere(self, global_position, 6.0, {"damage": 20.0 * damage_mult(), "source": self, "push": 10.0, "pop": 4.0, "building": 0.4, "kind": "heavy"}, Combat.ENEMIES | Combat.PROPS)
		shake(0.5)
	elif _peak_fall < -18.0 and hspeed > 6.0:
		_one_shot("sprint_roll", 0.45, 1.8)
	elif _peak_fall < -14.0:
		Comic.burst(get_tree(), global_position + Vector3.UP * 0.2, Color(0.8, 0.78, 0.85), 10, 4.0, 0.35, 0.45)
		shake(0.2)
	# Touchdown crouch, deeper the harder you land (not when rolling out of it).
	if _anim_lock <= 0.0 and _peak_fall < -4.0:
		_land_w = clampf(-_peak_fall / 16.0, 0.35, 1.0)
	_peak_fall = 0.0
	return
	if Game.has_quirk("heavy") and _peak_fall < -16.0:
		Comic.ring(get_tree(), global_position, 6.0, Color(0.9, 0.8, 0.6))
		Comic.sfx(get_tree(), global_position + Vector3.UP, "THOOM!", Color(1.0, 0.8, 0.3), 120)
		Combat.hit_sphere(self, global_position, 5.0, {"damage": 25.0 * damage_mult(), "source": self, "push": 9.0, "building": 0.5, "kind": "heavy"}, Combat.ENEMIES | Combat.PROPS)
	_peak_fall = 0.0


func take_hit(info: Dictionary) -> void:
	if downed:
		return
	if _iframes > 0.0:
		Comic.sfx(get_tree(), global_position + Vector3.UP * 2.2, "DODGED!", Color(0.8, 0.95, 1.0), 80)
		return
	if bubble_t > 0.0:
		Sound.at("shield", global_position, -4.0, 1.4)
		return
	var dmg := float(info.get("damage", 0.0))
	if Game.has_quirk("magnetic"):
		dmg *= 0.85
	dmg *= Roles.trait_of("armor")
	hp -= dmg
	day_energy = maxf(0.0, day_energy - dmg * 0.03)
	_since_hurt = 0.0
	endurance = maxf(0.0, endurance - float(info.get("drain", 0.0)))
	var kb: Vector3 = info.get("knockback", Vector3.ZERO)
	_last_kb = kb
	velocity += kb * 0.6
	_set_flash(true)
	_flash = 0.12
	health_changed.emit(hp, max_hp)
	if hp <= 0.0:
		_knock_out()
	elif kb.length() > TUMBLE_AT and not tumbling and not info.get("hook", false):
		_tumble(kb)


## Sent flying by a big hit (titan swipes and stomps, Big Mo's charge, brute slams).
func _tumble(kb: Vector3) -> void:
	tumbling = true
	_tumble_t = 0.0
	flying = false
	_fly_pose = 0.0
	_fly_cruise = 0.0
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
	# Back on your feet fast, and faster still if you jump or dodge out of it.
	_recover = 0.75
	model.rotation = Vector3(0.0, model.rotation.y, 0.0)
	_pivot_model()
	avatar.play_once("get_up", "idle", 0.1, 2.5)


func _knock_out() -> void:
	downed = true
	flying = false
	_fly_pose = 0.0
	_fly_cruise = 0.0
	hp = 0.0
	Comic.sfx(get_tree(), global_position + Vector3.UP * 2.5, "K.O.!", Color(1, 1, 1), 160)
	model.rotation.x = 0.0
	if not tumbling:
		tumbling = true
		_tumble_t = 0.0
		avatar.ragdoll(_last_kb * 0.85 + Vector3.UP * 2.0)
	knocked_out.emit()
	# Capes aren't covered by the city's health plan.
	if is_local and Rpg.role != "tanker":
		Rpg.add_debt(15000 + Game.level * 5000, "your hospital visit")
	await get_tree().create_timer(3.0).timeout
	if not is_inside_tree():
		return
	downed = false
	day_energy = maxf(0.0, day_energy - 15.0)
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
	if _aim_at_target():
		return target_point(target)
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
	if flying:
		_animate_flight(delta)
		return
	_fly_pose = move_toward(_fly_pose, 0.0, 4.0 * delta)
	_fly_cruise = move_toward(_fly_cruise, 0.0, 4.0 * delta)
	avatar.set_fly_pose((1.0 - _fly_cruise) * _fly_pose, _fly_cruise * _fly_pose)
	# Legs go where you're running; the upper body twists toward your aim (BodyLook).
	# Only when you shoot far behind you does the whole body turn round.
	var aim_yaw := _yaw + PI
	if speed > 0.5:
		var move_yaw := atan2(velocity.x, velocity.z)
		var yaw_to := move_yaw
		var apart := angle_difference(aim_yaw, move_yaw)
		if _since_attack <= 0.6 and absf(apart) > 2.1:
			yaw_to = aim_yaw
		elif _since_attack <= 0.6 and absf(apart) > 1.0:
			# Shooting while running sideways: the legs keep going, the waist does the rest.
			yaw_to = aim_yaw + signf(apart)
		model.rotation.y = lerp_angle(model.rotation.y, yaw_to, 1.0 - exp(-13.0 * delta))
	elif _since_attack <= 0.6:
		model.rotation.y = lerp_angle(model.rotation.y, aim_yaw, 1.0 - exp(-24.0 * delta))
	_air = 0.0 if is_on_floor() else _air + delta
	var lean := 0.0
	if _anim_lock > 0.0:
		pass
	elif not is_on_floor() and _wallrun_t > 0.0 and _wallrun_t < 1.1 and velocity.y > -2.0:
		avatar.move_anim("run", maxf(speed, 8.0), 0.15)
	elif not is_on_floor():
		avatar.play("idle", 0.15)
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
	_air_pose(delta)
	# Lean into turns and into speed (and back a little when braking).
	var turn_rate := angle_difference(_last_body_yaw, model.rotation.y) / maxf(delta, 0.001)
	_last_body_yaw = model.rotation.y
	var accel := (speed - _prev_speed) / maxf(delta, 0.001)
	_prev_speed = speed
	var bank := 0.0
	if is_on_floor() and speed > 1.0 and _anim_lock <= 0.0:
		bank = clampf(-turn_rate * speed * 0.011, -0.32, 0.32)
		lean = clampf(speed / SPRINT, 0.0, 1.0) * 0.1 + clampf(accel * 0.006, -0.07, 0.08)
	_gbank = lerpf(_gbank, bank, 6.0 * delta)
	model.rotation.x = lerpf(model.rotation.x, lean, 8.0 * delta)
	model.rotation.z = lerpf(model.rotation.z, _gbank, 8.0 * delta)
	_pivot_model()
	_look_around(delta, speed)
	var run_k := clampf(speed / SPRINT, 0.0, 1.0)
	var falling := 0.5 if (not is_on_floor() and velocity.y < -6.0) else 0.0
	avatar.set_cape(0.06 + run_k * 0.75 + falling, 0.12 + run_k * 0.6 + falling)
	# Arms: blasts point at the crosshair, flying punches through the air, repair beams at the job.
	var blast := clampf(1.0 - (_since_attack - 0.3) / 0.25, 0.0, 1.0)
	if blast > 0.0:
		var from := right_hand.global_position
		avatar.aim_arm(true, aim_point() - from, blast)
		avatar.aim_arm(false, aim_point() - from, blast if _two_hand else 0.0)
	elif busy and (work == "rebuild" or work == "clear"):
		var to := work_pos + Vector3.UP * 2.0 - global_position - Vector3.UP * 1.4
		avatar.aim_arm(true, to, 1.0)
		avatar.aim_arm(false, to, 1.0)
	else:
		avatar.aim_arm(true, Vector3.ZERO, 0.0)
		avatar.aim_arm(false, Vector3.ZERO, 0.0)


## The jump pose follows the jump: knee drive and a fist up while rising, a tuck at the top,
## legs reaching down and arms out while falling, and a crouch on touchdown.
func _air_pose(delta: float) -> void:
	var airborne := not is_on_floor() and not flying and _anim_lock <= 0.0 and not (_wallrun_t > 0.0 and _wallrun_t < 1.1 and velocity.y > -2.0)
	_air_w = move_toward(_air_w, 1.0 if (airborne and _air > 0.05) else 0.0, (7.0 if airborne else 14.0) * delta)
	_land_w = maxf(0.0, _land_w - delta * 4.0)
	var vy := velocity.y
	var rise := smoothstep(1.0, 6.0, vy)
	var fall := smoothstep(1.0, 9.0, -vy)
	var apex := clampf(1.0 - rise - fall, 0.0, 1.0)
	avatar.set_air_pose(_air_w, rise, apex, fall, _land_w * (1.0 - _air_w))


## Where the head (and, in a fight, the whole upper body) points: your aim while you're
## fighting, your locked target, someone nearby worth a glance, or where you're looking.
func _look_around(delta: float, speed: float) -> void:
	if _since_attack < 1.2:
		avatar.look_at_point(aim_point(), 1.0 if speed > 0.5 else 0.6, 1.0)
		return
	if target_ok(target):
		avatar.look_at_point(target_point(target), 0.2, 1.0)
		return
	_interest_t -= delta
	if _interest_t <= 0.0:
		_interest_t = 0.35
		_interest = Vector3.ZERO
		var best := 26.0
		for e in get_tree().get_nodes_in_group("enemies"):
			var en := e as Enemy
			if en and not en.dead and en.aggro:
				var d := en.global_position.distance_to(global_position)
				if d < best:
					best = d
					_interest = en.global_position + Vector3.UP * 1.6
		if _interest == Vector3.ZERO:
			best = 6.5
			for c in get_tree().get_nodes_in_group("civilians"):
				var d := (c as Node3D).global_position.distance_to(global_position)
				if d < best:
					best = d
					_interest = (c as Node3D).global_position + Vector3.UP * 1.6
	if _interest != Vector3.ZERO:
		avatar.look_at_point(_interest, 0.15, 0.9)
	else:
		avatar.look_at_point(camera.global_position - camera.global_transform.basis.z * 25.0, 0.0, 0.7)


## The flying body: upright in a hover (and whenever you're blasting), stretched out along
## your flight path when cruising, banked into turns, spun by barrel rolls.
func _animate_flight(delta: float) -> void:
	_air_w = 0.0
	_land_w = 0.0
	avatar.set_air_pose(0.0, 0.0, 0.0, 0.0, 0.0)
	var sp := velocity.length()
	var hs := Vector2(velocity.x, velocity.z).length()
	var attacking := _since_attack < 0.7
	var target := 0.0 if attacking else smoothstep(9.0, 18.0, sp)
	_fly_cruise = move_toward(_fly_cruise, target, (5.0 if attacking else 2.2) * delta)
	_fly_pose = move_toward(_fly_pose, 1.0, 4.0 * delta)
	if _anim_lock <= 0.0:
		avatar.play("idle", 0.3)
	var yaw_target := _m_yaw
	if attacking:
		yaw_target = _yaw + PI
	elif hs > 1.5:
		yaw_target = atan2(velocity.x, velocity.z)
	_m_yaw = lerp_angle(_m_yaw, yaw_target, (16.0 if attacking else 7.0) * delta)
	var elev := asin(clampf(velocity.y / maxf(sp, 0.001), -1.0, 1.0)) if sp > 1.0 else 0.0
	var pitch_target := clampf(PI * 0.5 - elev, 0.15, 2.7) * _fly_cruise + clampf(hs / 12.0, 0.0, 1.0) * 0.18 * (1.0 - _fly_cruise)
	_m_pitch = lerpf(_m_pitch, pitch_target, 6.0 * delta)
	if _spin > 0.0:
		_spin = maxf(0.0, _spin - delta * TAU / 0.45)
	var roll := _roll * _fly_cruise + _spin_dir * (TAU - _spin if _spin > 0.0 else 0.0)
	var b := Basis(Vector3.UP, _m_yaw) * Basis(Vector3.RIGHT, _m_pitch) * Basis(Vector3.UP, roll) * Basis(Vector3.BACK, _lean * (1.0 - _fly_cruise))
	model.transform.basis = b
	_pivot_model()
	model.position += Vector3.UP * sin(Time.get_ticks_msec() * 0.0017) * 0.08 * (1.0 - _fly_cruise)
	var boost := clampf((sp - 34.0) / 14.0, 0.0, 1.0) if _boosting else 0.0
	avatar.set_fly_pose((1.0 - _fly_cruise) * _fly_pose, _fly_cruise * _fly_pose, boost)
	avatar.set_cape(0.15 + _fly_cruise * 0.15, 0.35 + _fly_cruise * 0.35 + boost * 0.4)
	if _fly_cruise < 0.5:
		_look_around(delta, sp)
	else:
		avatar.look_at_point(global_position, 0.0, 0.0)
	# Arms: blasts go at the crosshair; cruising leads with a fist (unless boosting).
	var blast := clampf(1.0 - (_since_attack - 0.3) / 0.25, 0.0, 1.0)
	if blast > 0.0:
		var from := right_hand.global_position
		avatar.aim_arm(true, aim_point() - from, blast)
		avatar.aim_arm(false, aim_point() - from, blast if _two_hand else 0.0)
	else:
		var fist := clampf((_fly_cruise - 0.5) * 2.0, 0.0, 1.0) * (1.0 - boost)
		avatar.aim_arm(true, velocity.normalized() if sp > 1.0 else Vector3.ZERO, fist)
		avatar.aim_arm(false, Vector3.ZERO, 0.0)
	var cam_len := lerpf(6.5, 8.5, _fly_cruise)
	arm.spring_length = lerpf(arm.spring_length, cam_len, 3.0 * delta)


## The body turns around its middle, not its feet, so a flyer stretched out flat stays
## inside the hero's capsule.
func _pivot_model() -> void:
	var c := Vector3.UP * 1.0
	model.position = c - model.transform.basis.orthonormalized() * c
	if not flying:
		arm.spring_length = lerpf(arm.spring_length, 6.5, 0.05)


func _set_flash(on: bool) -> void:
	if avatar:
		avatar.set_flash(on)
