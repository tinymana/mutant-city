class_name ReptileTitan
extends Titan
## TYRANNOX and its kin: a 26 m reptile that rises from the harbor, stomps through blocks,
## swipes its tail through buildings, stamps shockwaves and, when its back plates light up,
## sweeps a breath beam down the street. Every move is posed in code on its own skeleton.

const X := Vector3(1, 0, 0)
const Y := Vector3(0, 1, 0)
const Z := Vector3(0, 0, 1)

var state := "rise"
var state_t := 0.0
var _phase := 0.0
var _walk := 0.0
var _head_pitch := 0.0
var _head_yaw := 0.0
var _jaw := 0.0
var _tail := 0.0
var _spread := 0.0
var _lean := 0.0
var _lift := 0.0
var _charge := 0.0
var _yaw_kick := 0.0
var _move_cd := 6.0
var _hit_t := 0.0
var _hurt_total := 0.0
var _beam: Node3D
var _beam_mesh: MeshInstance3D
var _sweep := 0.0
var _goal := Vector3.ZERO
var _t := 0.0
var _rise_from := -48.0


func _ready() -> void:
	super._ready()
	weak_bones = ["head", "snout"]
	_beam = Node3D.new()
	add_child(_beam)
	_beam.top_level = true
	_beam_mesh = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.3
	cm.bottom_radius = 1.3
	cm.height = 1.0
	cm.radial_segments = 12
	_beam_mesh.mesh = cm
	_beam_mesh.material_override = Comic.glow_material(info.get("glow", Color(0.3, 0.9, 1.0)))
	_beam_mesh.rotation.x = PI * 0.5
	_beam.add_child(_beam_mesh)
	_beam.visible = false
	model.position.y = _rise_from
	_beam_mesh.scale = Vector3.ONE * float(info.get("scale", 1.0))


func hitbox_list() -> Array:
	return [
		["spine1", "chest", 4.2], ["chest", "neck1", 3.0], ["neck1", "head", 2.4], ["head", "snout", 2.0],
		["tail1", "tail3", 2.8], ["tail3", "tail5", 1.6],
		["thigh_L", "shin_L", 2.4], ["shin_L", "foot_L", 1.7], ["thigh_R", "shin_R", 2.4], ["shin_R", "foot_R", 1.7],
	]


func _physics_process(delta: float) -> void:
	_t += delta
	state_t += delta
	var target := _target_pos()
	match state:
		"rise":
			_do_rise(delta)
		"walk":
			_do_walk(delta, target)
		"roar":
			_do_roar(delta)
		"swipe":
			_do_swipe(delta)
		"stomp":
			_do_stomp(delta)
		"breath":
			_do_breath(delta, target)
		"dying":
			_do_dying(delta)
	_aim_head(target, delta)
	_apply_pose(delta)
	super._physics_process(delta)


func _target_pos() -> Vector3:
	if hero and is_instance_valid(hero):
		return hero.global_position
	return global_position + forward() * 20.0


func _set_state(s: String) -> void:
	state = s
	state_t = 0.0
	_hit_t = 0.0


# --- Moves -----------------------------------------------------------------

func _do_rise(delta: float) -> void:
	var k := clampf(state_t / 5.0, 0.0, 1.0)
	model.position.y = lerpf(_rise_from, 0.0, 1.0 - pow(1.0 - k, 3.0))
	_walk = 0.0
	_head_pitch = lerpf(_head_pitch, -0.45, 2.0 * delta)
	_jaw = lerpf(_jaw, 0.65 if state_t > 2.5 else 0.1, 3.0 * delta)
	_spread = lerpf(_spread, 1.0, 2.0 * delta)
	if randf() < delta * 10.0 and k < 1.0:
		Comic.burst(get_tree(), global_position + Vector3(randf_range(-10, 10), 0.5, randf_range(-10, 10)), Color(0.6, 0.55, 0.5), 8, 8.0, 1.2, 0.8)
	shake(global_position, 0.6 * (1.0 - k) + 0.2)
	if state_t > 2.6 and state_t - delta <= 2.6:
		_roar_fx()
	if state_t > 5.5:
		_set_state("walk")


func _do_walk(delta: float, target: Vector3) -> void:
	var dist := Vector2(target.x - global_position.x, target.z - global_position.z).length()
	var off := turn_toward(target, 0.45, delta)
	_walk = lerpf(_walk, 1.0 if dist > 16.0 else 0.25, 2.0 * delta)
	_head_pitch = lerpf(_head_pitch, 0.1, 2.0 * delta)
	_jaw = lerpf(_jaw, 0.08, 3.0 * delta)
	_spread = lerpf(_spread, 0.0, 2.0 * delta)
	_lean = lerpf(_lean, 0.12 * _walk, 2.0 * delta)
	var speed := float(info.get("speed", 3.4)) * _walk * (1.0 - clampf(absf(off) / 1.6, 0.0, 0.7))
	global_position += forward() * speed * delta
	_keep_in_city()
	plow(delta, [bone_pos("chest") + forward() * 3.0, bone_pos("shin_L"), bone_pos("shin_R"), bone_pos("spine1") + forward() * 4.0, bone_pos("tail2")], 6.0)
	_move_cd -= delta
	if _move_cd <= 0.0:
		var behind := absf(off) > 1.9
		if dist < 18.0 and behind:
			_begin("swipe")
		elif dist < 22.0:
			_begin("stomp" if randf() < 0.6 else "swipe")
		elif dist < 95.0 and randf() < 0.65:
			_begin("breath")
		else:
			_begin("roar")


func _begin(s: String) -> void:
	_set_state(s)
	_move_cd = randf_range(5.0, 8.0)
	match s:
		"breath":
			caption.emit("Its back is glowing! Get out of the beam's path!")
			Comic.sfx(get_tree(), bone_pos("head") + Vector3.UP * 4.0, "VRRRMMMMM…", info.get("glow", Color(0.3, 0.9, 1.0)), 130)
			_sweep = randf_range(-0.5, -0.35) * (1.0 if randf() < 0.5 else -1.0)
		"stomp":
			caption.emit("It's rearing up! Get clear of the stomp!")
		"swipe":
			pass


func _do_roar(delta: float) -> void:
	_walk = lerpf(_walk, 0.0, 3.0 * delta)
	_head_pitch = lerpf(_head_pitch, -0.6, 3.0 * delta)
	_jaw = lerpf(_jaw, 0.75, 4.0 * delta)
	_spread = lerpf(_spread, 1.0, 3.0 * delta)
	_lean = lerpf(_lean, -0.08, 3.0 * delta)
	if state_t > 0.5 and state_t - delta <= 0.5:
		_roar_fx()
	if state_t > 2.6:
		_set_state("walk")


func _roar_fx() -> void:
	Comic.sfx(get_tree(), bone_pos("head") + Vector3.UP * 5.0, ["SKRRRAAAONK!", "GRAAAWWRR!", "RRRAAAAAWNK!"].pick_random(), Color(1.0, 0.85, 0.3), 220)
	Comic.ring(get_tree(), bone_pos("head"), 16.0, Color(1.0, 0.85, 0.5), 0.6)
	shake(global_position, 1.0)
	if district:
		district.panic(global_position, 90.0)


func _do_swipe(delta: float) -> void:
	var T := 2.2
	var k := clampf(state_t / T, 0.0, 1.0)
	_walk = lerpf(_walk, 0.0, 4.0 * delta)
	var swing := sin(k * PI)
	_yaw_kick = swing * 1.5
	_tail = -sin(k * PI - 0.5) * 0.9
	_lean = lerpf(_lean, 0.2, 3.0 * delta)
	if k > 0.2 and k < 0.8:
		_hit_t -= delta
		if _hit_t <= 0.0:
			_hit_t = 0.08
			for b in ["tail2", "tail3", "tail4", "tail5", "tail6"]:
				Combat.hit_sphere(self, bone_pos(b), 4.8, {"damage": 55.0, "source": self, "building": 3.5, "push": 24.0, "pop": 8.0}, Combat.ENEMY_TARGETS)
	if state_t > 0.55 and state_t - delta <= 0.55:
		Comic.sfx(get_tree(), bone_pos("tail4") + Vector3.UP * 4.0, "WHOOOSH!", Color(0.9, 0.95, 1.0), 140)
	if state_t > T:
		_yaw_kick = 0.0
		_set_state("walk")


func _do_stomp(delta: float) -> void:
	_walk = lerpf(_walk, 0.0, 5.0 * delta)
	if state_t < 1.0:
		_lift = lerpf(_lift, 1.0, 4.0 * delta)
		_lean = lerpf(_lean, -0.18, 3.0 * delta)
		_spread = lerpf(_spread, 0.7, 3.0 * delta)
		_head_pitch = lerpf(_head_pitch, -0.3, 3.0 * delta)
		_jaw = lerpf(_jaw, 0.5, 3.0 * delta)
	elif state_t < 1.25:
		_lift = lerpf(_lift, 0.0, 20.0 * delta)
		_lean = lerpf(_lean, 0.25, 12.0 * delta)
	else:
		_lift = 0.0
		_spread = lerpf(_spread, 0.0, 3.0 * delta)
	if state_t > 1.2 and state_t - delta <= 1.2:
		var p := bone_pos("toe_L")
		p.y = 0.2
		Comic.ring(get_tree(), p, 16.0, Color(1.0, 0.45, 0.25), 0.5)
		Comic.ring(get_tree(), p, 9.0, Color(1.0, 0.85, 0.5), 0.35)
		Comic.burst(get_tree(), p, Color(0.62, 0.56, 0.5), 40, 14.0, 1.6, 1.0)
		Comic.sfx(get_tree(), p + Vector3.UP * 6.0, "KA-THOOOOM!", Color(1.0, 0.45, 0.25), 200)
		Combat.hit_sphere(self, p, 13.0, {"damage": 45.0, "source": self, "building": 3.0, "push": 26.0, "pop": 11.0}, Combat.ENEMY_TARGETS)
		shake(p, 1.6)
	if state_t > 2.1:
		_set_state("walk")


func _do_breath(delta: float, target: Vector3) -> void:
	_walk = lerpf(_walk, 0.0, 3.0 * delta)
	turn_toward(target, 0.35, delta)
	var glow: Color = info.get("glow", Color(0.3, 0.9, 1.0))
	if state_t < 2.2:
		_charge = clampf(state_t / 2.0, 0.0, 1.0)
		_jaw = lerpf(_jaw, 0.2, 3.0 * delta)
		_lean = lerpf(_lean, -0.1, 2.0 * delta)
		if randf() < delta * 12.0:
			Comic.burst(get_tree(), bone_pos(["chest", "spine1", "tail1", "tail2"].pick_random()) + Vector3.UP * 4.0, glow, 3, 3.0, 0.6, 0.5)
	elif state_t < 5.0:
		_charge = 1.0
		_jaw = lerpf(_jaw, 0.7, 8.0 * delta)
		_lean = lerpf(_lean, 0.15, 4.0 * delta)
		var k := (state_t - 2.2) / 2.8
		var mouth := bone_pos("snout")
		var to := target - mouth
		var flat := Vector3(to.x, 0, to.z)
		var dist := clampf(flat.length(), 20.0, 120.0)
		var dir := flat.normalized().rotated(Vector3.UP, lerpf(_sweep, -_sweep, k))
		var end := Vector3(mouth.x, 0.6, mouth.z) + dir * (dist + 25.0)
		_show_beam(mouth, end)
		_hit_t -= delta
		if _hit_t <= 0.0:
			_hit_t = 0.07
			var steps := int(mouth.distance_to(end) / 6.0)
			for i in range(2, steps + 1):
				var p := mouth.lerp(end, float(i) / steps)
				Combat.hit_sphere(self, p, 3.2, {"damage": 22.0, "source": self, "building": 2.5, "burn": 6.0, "push": 6.0}, Combat.ENEMY_TARGETS)
			Comic.burst(get_tree(), end, glow, 6, 7.0, 0.8, 0.5)
		if state_t - delta <= 2.2:
			Comic.sfx(get_tree(), mouth + Vector3.UP * 4.0, "VWOOOOOOSH!", glow, 200)
			shake(mouth, 0.8)
		shake(end, 0.25)
	else:
		_beam.visible = false
		_charge = lerpf(_charge, 0.0, 3.0 * delta)
		_jaw = lerpf(_jaw, 0.1, 3.0 * delta)
	mat.set_shader_parameter("charge", _charge)
	if state_t > 6.0:
		_charge = 0.0
		mat.set_shader_parameter("charge", 0.0)
		_set_state("walk")


func _show_beam(from: Vector3, to: Vector3) -> void:
	_beam.visible = true
	var len := from.distance_to(to)
	_beam.global_position = (from + to) * 0.5
	_beam.look_at((from + to) * 0.5 + (to - from), Vector3.UP)
	var w := float(info.get("scale", 1.0)) * (1.0 + sin(_t * 40.0) * 0.12)
	_beam_mesh.scale = Vector3(w, len, w)


func _do_dying(delta: float) -> void:
	_walk = 0.0
	_beam.visible = false
	mat.set_shader_parameter("charge", 0.0)
	_jaw = lerpf(_jaw, 0.6, 2.0 * delta)
	_head_pitch = lerpf(_head_pitch, -0.2, 2.0 * delta)
	var k := clampf((state_t - 1.2) / 2.0, 0.0, 1.0)
	model.rotation.z = lerpf(0.0, 1.45, k * k)
	if state_t > 3.2 and state_t - delta <= 3.2:
		for b in ["head", "neck1", "chest", "spine1", "tail1", "tail3", "tail5"]:
			var p := bone_pos(b)
			Combat.hit_sphere(self, p, 9.0, {"damage": 80.0, "source": self, "building": 6.0, "push": 12.0, "pop": 4.0}, Combat.WORLD | Combat.PROPS)
			Comic.burst(get_tree(), Vector3(p.x, 0.5, p.z), Color(0.62, 0.56, 0.5), 20, 12.0, 1.5, 1.0)
		Comic.ring(get_tree(), global_position, 40.0, Color(1.0, 0.85, 0.5), 0.8)
		Comic.sfx(get_tree(), bone_pos("chest") + Vector3.UP * 8.0, "KRA-THOOOOOM!", Color(1.0, 0.85, 0.3), 240)
		shake(global_position, 2.0)
	if state_t > 9.0:
		model.position.y -= delta * 3.0
		for h in _hitboxes:
			(h[0] as StaticBody3D).collision_layer = 0
	if state_t > 18.0:
		queue_free()


func on_hurt(damage: float) -> void:
	_hurt_total += damage
	# Big hits make it flinch and roar back.
	if _hurt_total > max_hp * 0.22 and state == "walk":
		_hurt_total = 0.0
		_begin("roar")


func on_death() -> void:
	_set_state("dying")
	_roar_fx()


func _keep_in_city() -> void:
	if district == null:
		return
	var w := District.COLS * (District.BLOCK + District.STREET) * 0.5 + 10.0
	var h := District.ROWS * (District.BLOCK + District.STREET) * 0.5 + 10.0
	var c := district.global_position
	global_position.x = clampf(global_position.x, c.x - w, c.x + w)
	global_position.z = clampf(global_position.z, c.z - h, c.z + h)


# --- Posing ------------------------------------------------------------------

func _aim_head(target: Vector3, delta: float) -> void:
	var local := global_transform.basis.inverse() * (target - bone_pos("head"))
	var yaw := clampf(atan2(local.x, local.z), -0.9, 0.9)
	_head_yaw = lerpf(_head_yaw, yaw if state != "dying" else 0.0, 2.0 * delta)
	if state == "walk" or state == "breath":
		var horiz := Vector2(local.x, local.z).length()
		var pitch := clampf(atan2(-local.y, maxf(horiz, 1.0)) * 0.8, -0.3, 0.7)
		_head_pitch = lerpf(_head_pitch, pitch, 1.5 * delta)


func _apply_pose(delta: float) -> void:
	var prev := _phase
	_phase += delta * 1.15 * _walk
	# A foot lands each time its stride passes the front.
	for leg in [["L", 0.0], ["R", PI]]:
		var a := wrapf(prev + leg[1] - PI * 0.5, 0.0, TAU)
		var b := wrapf(_phase + leg[1] - PI * 0.5, 0.0, TAU)
		if _walk > 0.3 and b < a:
			_footfall(leg[0])
	model.position.y = minf(model.position.y, 0.0) if state == "rise" or state == "dying" else -absf(sin(_phase)) * 0.6 * _walk
	model.rotation.y = _yaw_kick
	pose("spine1", [[X, _lean], [Z, sin(_phase) * 0.05 * _walk]])
	pose("spine2", [[X, _lean * 0.6 - _spread * 0.06], [Y, _head_yaw * 0.15]])
	pose("chest", [[X, -_spread * 0.1], [Y, _head_yaw * 0.2]])
	pose("neck1", [[X, _head_pitch * 0.35], [Y, _head_yaw * 0.3]])
	pose("neck2", [[X, _head_pitch * 0.35], [Y, _head_yaw * 0.3]])
	pose("head", [[X, _head_pitch * 0.3 + sin(_phase * 2.0) * 0.03 * _walk], [Y, _head_yaw * 0.25]])
	pose("jaw_hinge", [[X, _jaw * 0.7]])
	pose("jaw", [[X, _jaw * 0.3]])
	for i in 6:
		var k := float(i + 1)
		var sway := sin(_t * 1.3 - k * 0.55) * 0.07 * (1.0 + k * 0.25) + sin(_phase) * 0.06 * _walk
		pose("tail%d" % (i + 1), [[Y, sway + _tail * (0.15 + k * 0.05)], [X, -0.03 + (0.04 if state == "dying" else 0.0)]])
	for leg in [["L", 0.0, 1.0], ["R", PI, -1.0]]:
		var n: String = leg[0]
		var s := sin(_phase + leg[1]) * _walk
		var c := cos(_phase + leg[1])
		var lift := _lift if n == "L" else 0.0
		var bend := maxf(0.0, c) * 0.55 * _walk + lift * 1.15
		pose("thigh_" + n, [[X, -0.4 * s - lift * 0.95]])
		pose("shin_" + n, [[X, bend]])
		pose("foot_" + n, [[X, 0.4 * s - bend * 0.65 + lift * 0.2]])
	for arm in [["L", 1.0, 0.0], ["R", -1.0, PI]]:
		var n: String = arm[0]
		var sd: float = arm[1]
		pose("upperarm_" + n, [[X, -0.15 * sin(_phase + arm[2]) * _walk - _spread * 0.7], [Z, sd * _spread * 0.6]])
		pose("forearm_" + n, [[X, 0.25 + _spread * 0.3]])
		pose("hand_" + n, [[X, 0.2]])


func _footfall(leg: String) -> void:
	var p := bone_pos("toe_" + leg)
	p.y = 0.2
	Comic.ring(get_tree(), p, 8.0, Color(0.85, 0.78, 0.65), 0.35)
	Comic.burst(get_tree(), p, Color(0.62, 0.56, 0.5), 14, 7.0, 1.0, 0.7)
	if randf() < 0.35:
		Comic.sfx(get_tree(), p + Vector3.UP * 4.0, ["BOOM!", "THOOM!", "KRUNCH!"].pick_random(), Color(0.95, 0.8, 0.6), 120)
	Combat.hit_sphere(self, p, 6.0, {"damage": 25.0, "source": self, "building": 2.5, "push": 14.0, "pop": 6.0}, Combat.ENEMY_TARGETS)
	shake(p, 0.55)
