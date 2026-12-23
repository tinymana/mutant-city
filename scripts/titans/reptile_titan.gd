class_name ReptileTitan
extends Titan
## TYRANNOX and its kin: a 38 m reptile that rises from the harbor, stomps through blocks,
## swipes its tail through buildings, stamps shockwaves and, when its back plates light up,
## sweeps a breath beam down the street.
##
## The rig is driven live: feet plant on the ground and step when the body gets ahead of
## them, legs reach their feet with two-bone IK, the hips shift onto the standing leg, the
## tail swings on springs, heavy hits make it flinch, and when it dies the skeleton turns
## into a physics ragdoll that crashes down onto whatever is beside it.

const X := Vector3(1, 0, 0)
const Y := Vector3(0, 1, 0)
const Z := Vector3(0, 0, 1)
## Effects scale with the titan's size.
const FX := 1.45
const RAGDOLL := [
	["hips", 5.8, 60.0], ["spine1", 5.8, 60.0], ["spine2", 5.6, 55.0], ["chest", 4.2, 40.0], ["neck1", 3.2, 18.0],
	["neck2", 3.0, 15.0], ["head", 2.8, 14.0], ["tail1", 4.2, 30.0], ["tail2", 3.2, 20.0], ["tail3", 2.4, 12.0],
	["tail4", 1.7, 7.0], ["tail5", 1.1, 4.0], ["thigh_L", 3.4, 30.0], ["shin_L", 2.6, 18.0], ["foot_L", 1.9, 8.0],
	["thigh_R", 3.4, 30.0], ["shin_R", 2.6, 18.0], ["foot_R", 1.9, 8.0], ["upperarm_L", 1.4, 5.0], ["forearm_L", 1.1, 3.0],
	["upperarm_R", 1.4, 5.0], ["forearm_R", 1.1, 3.0],
]

var state := "rise"
var state_t := 0.0
var _speed := 0.0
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
var _t := 0.0
var _rise_from := -60.0
# Gait: each foot is planted at a world point, or swinging between two.
var _feet := {}
var _ankle_h := 3.8
var _ankle_off := {}
var _lengths := {}
var _foot_rest := {}
var _bob := 0.0
var _sway := 0.0
# Tail springs and flinch.
var _tail_yaw: Array[float] = []
var _tail_vel: Array[float] = []
var _last_yaw := 0.0
var _flinch := 0.0
var _flinch_dir := 0.0
# Grabbing: a car to throw or someone to eat, held in the jaws.
var _prey: Node3D
var _held: Node3D
var _grab_from := Vector3.ZERO
var _grab_t := 0.0
var _rescue := 0.0
var _head_shake := 0.0
const RESCUE_DAMAGE := 140.0
# Ragdoll.
var _sim: PhysicalBoneSimulator3D
var _bodies: Array[PhysicalBone3D] = []
var _ragdolling := false
var _crush_t := 0.0
var _landed := false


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
	for i in 6:
		_tail_yaw.append(0.0)
		_tail_vel.append(0.0)
	_measure_legs()
	_build_ragdoll()
	model.position.y = _rise_from
	_last_yaw = rotation.y


func hitbox_list() -> Array:
	return [
		["spine1", "chest", 6.1], ["chest", "neck1", 4.4], ["neck1", "head", 3.5], ["head", "snout", 2.9],
		["tail1", "tail3", 4.1], ["tail3", "tail5", 2.3],
		["thigh_L", "shin_L", 3.5], ["shin_L", "foot_L", 2.5], ["thigh_R", "shin_R", 3.5], ["shin_R", "foot_R", 2.5],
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
		"grab_car":
			_do_grab_car(delta, target)
		"snatch":
			_do_snatch(delta)
		"dying":
			_do_dying(delta)
	if puppet and not dead and state != "rise":
		_follow(delta)
	if not _ragdolling:
		_aim_head(target, delta)
		_apply_pose(delta)
		_carry(delta)
	else:
		_crush(delta)
	super._physics_process(delta)


func _target_pos() -> Vector3:
	if quarry and is_instance_valid(quarry):
		return quarry.global_position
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
	_speed = 0.0
	_head_pitch = lerpf(_head_pitch, -0.45, 2.0 * delta)
	_jaw = lerpf(_jaw, 0.65 if state_t > 2.5 else 0.1, 3.0 * delta)
	_spread = lerpf(_spread, 1.0, 2.0 * delta)
	if randf() < delta * 10.0 and k < 1.0:
		Comic.burst(get_tree(), global_position + Vector3(randf_range(-14, 14), 0.5, randf_range(-14, 14)), Color(0.6, 0.55, 0.5), 8, 10.0, 1.6, 0.8)
	shake(global_position, 0.6 * (1.0 - k) + 0.2)
	if state_t > 2.6 and state_t - delta <= 2.6:
		_roar_fx()
	if state_t > 5.5:
		model.position.y = 0.0
		_plant_feet()
		_set_state("walk")


func _do_walk(delta: float, target: Vector3) -> void:
	var dist := Vector2(target.x - global_position.x, target.z - global_position.z).length()
	var off := turn_toward(target, 0.4, delta)
	var want := float(info.get("speed", 4.8)) * (1.0 if dist > 22.0 else 0.25) * (1.0 - clampf(absf(off) / 1.6, 0.0, 0.7))
	_speed = lerpf(_speed, want, 1.5 * delta)
	_head_pitch = lerpf(_head_pitch, 0.1, 2.0 * delta)
	_jaw = lerpf(_jaw, 0.08, 3.0 * delta)
	_spread = lerpf(_spread, 0.0, 2.0 * delta)
	_lean = lerpf(_lean, 0.03 * _speed, 2.0 * delta)
	global_position += forward() * _speed * delta
	_keep_in_city()
	plow(delta, [bone_pos("chest") + forward() * 4.0, bone_pos("shin_L"), bone_pos("shin_R"), bone_pos("spine1") + forward() * 5.0, bone_pos("tail2")], 8.0)
	if puppet:
		return
	_move_cd -= delta
	if _move_cd <= 0.0:
		var behind := absf(off) > 1.9
		var car := _nearest_car(34.0)
		var victim := _nearest_victim(34.0)
		if dist < 26.0 and behind:
			_begin("swipe")
		elif dist < 30.0:
			_begin("stomp" if randf() < 0.6 else "swipe")
		elif car and randf() < 0.45:
			_prey = car
			_begin("grab_car")
		elif victim and randf() < 0.4:
			_prey = victim
			_begin("snatch")
		elif dist < 120.0 and randf() < 0.65:
			_begin("breath")
		else:
			_begin("roar")


func _begin(s: String) -> void:
	_set_state(s)
	_move_cd = randf_range(5.0, 8.0)
	if s != "roar":
		pick_quarry()
	match s:
		"breath":
			caption.emit("Its back is glowing! Get out of the beam's path!")
			Comic.sfx(get_tree(), bone_pos("head") + Vector3.UP * 6.0, "VRRRMMMMM…", info.get("glow", Color(0.3, 0.9, 1.0)), 130)
			_sweep = randf_range(-0.5, -0.35) * (1.0 if randf() < 0.5 else -1.0)
		"stomp":
			caption.emit("It's rearing up! Get clear of the stomp!")
		"grab_car":
			caption.emit("It's going for a car!")
		"snatch":
			_rescue = 0.0
	Net.titan_does(self, s, _sweep, _prey)


## The host's titan started a move: act it out here.
func act(s: String, sweep: float, prey: Node3D) -> void:
	if dead:
		return
	if _held and s != "roar":
		_let_go(false)
	model.position.y = 0.0
	if state == "rise":
		_plant_feet()
	_set_state(s)
	_sweep = sweep
	_prey = prey
	if s == "breath":
		Comic.sfx(get_tree(), bone_pos("head") + Vector3.UP * 6.0, "VRRRMMMMM…", info.get("glow", Color(0.3, 0.9, 1.0)), 130)


## Joining halfway through: it's already up and walking.
func already_up() -> void:
	model.position.y = 0.0
	_plant_feet()
	_set_state("walk")


func rocked(damage: float) -> void:
	_flinch = clampf(_flinch + damage / 120.0, 0.0, 1.0)


func _do_roar(delta: float) -> void:
	_speed = lerpf(_speed, 0.0, 3.0 * delta)
	_head_pitch = lerpf(_head_pitch, -0.6, 3.0 * delta)
	_jaw = lerpf(_jaw, 0.75, 4.0 * delta)
	_spread = lerpf(_spread, 1.0, 3.0 * delta)
	_lean = lerpf(_lean, -0.1, 3.0 * delta)
	if state_t > 0.5 and state_t - delta <= 0.5:
		_roar_fx()
	if state_t > 2.6:
		_set_state("walk")


func _roar_fx() -> void:
	Comic.sfx(get_tree(), bone_pos("head") + Vector3.UP * 7.0, ["SKRRRAAAONK!", "GRAAAWWRR!", "RRRAAAAAWNK!"].pick_random(), Color(1.0, 0.85, 0.3), 220)
	Comic.ring(get_tree(), bone_pos("head"), 22.0, Color(1.0, 0.85, 0.5), 0.6)
	shake(global_position, 1.0)
	if district:
		district.panic(global_position, 90.0)


func _do_swipe(delta: float) -> void:
	var T := 2.2
	var k := clampf(state_t / T, 0.0, 1.0)
	_speed = lerpf(_speed, 0.0, 4.0 * delta)
	_yaw_kick = sin(k * PI) * 1.3
	_tail = -sin(k * PI - 0.5) * 1.0
	_lean = lerpf(_lean, 0.18, 3.0 * delta)
	if k > 0.2 and k < 0.8:
		_hit_t -= delta
		if _hit_t <= 0.0:
			_hit_t = 0.08
			for b in ["tail2", "tail3", "tail4", "tail5", "tail6"]:
				smash(bone_pos(b), 6.5, {"damage": 55.0, "source": self, "building": 3.5, "push": 24.0, "pop": 8.0}, Combat.ENEMY_TARGETS)
	if state_t > 0.55 and state_t - delta <= 0.55:
		Comic.sfx(get_tree(), bone_pos("tail4") + Vector3.UP * 5.0, "WHOOOSH!", Color(0.9, 0.95, 1.0), 140)
	if state_t > T:
		_yaw_kick = 0.0
		_set_state("walk")


func _do_stomp(delta: float) -> void:
	_speed = lerpf(_speed, 0.0, 5.0 * delta)
	if state_t < 1.0:
		_lift = lerpf(_lift, 1.0, 4.0 * delta)
		_lean = lerpf(_lean, -0.2, 3.0 * delta)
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
		var p: Vector3 = _feet["L"]["plant"]
		p.y = global_position.y + 0.2
		Comic.ring(get_tree(), p, 22.0, Color(1.0, 0.45, 0.25), 0.5)
		Comic.ring(get_tree(), p, 12.0, Color(1.0, 0.85, 0.5), 0.35)
		Comic.burst(get_tree(), p, Color(0.62, 0.56, 0.5), 40, 18.0, 2.2, 1.0)
		Comic.sfx(get_tree(), p + Vector3.UP * 8.0, "KA-THOOOOM!", Color(1.0, 0.45, 0.25), 200)
		smash(p, 18.0, {"damage": 45.0, "source": self, "building": 3.0, "push": 26.0, "pop": 11.0}, Combat.ENEMY_TARGETS)
		shake(p, 1.6)
	if state_t > 2.1:
		_set_state("walk")


func _do_breath(delta: float, target: Vector3) -> void:
	_speed = lerpf(_speed, 0.0, 3.0 * delta)
	turn_toward(target, 0.35, delta)
	var glow: Color = info.get("glow", Color(0.3, 0.9, 1.0))
	if state_t < 2.2:
		_charge = clampf(state_t / 2.0, 0.0, 1.0)
		_jaw = lerpf(_jaw, 0.2, 3.0 * delta)
		_lean = lerpf(_lean, -0.12, 2.0 * delta)
		if randf() < delta * 12.0:
			Comic.burst(get_tree(), bone_pos(["chest", "spine1", "tail1", "tail2"].pick_random()) + Vector3.UP * 6.0, glow, 3, 4.0, 0.9, 0.5)
	elif state_t < 5.0:
		_charge = 1.0
		_jaw = lerpf(_jaw, 0.7, 8.0 * delta)
		_lean = lerpf(_lean, 0.15, 4.0 * delta)
		var k := (state_t - 2.2) / 2.8
		var mouth := bone_pos("snout")
		var to := target - mouth
		var flat := Vector3(to.x, 0, to.z)
		var dist := clampf(flat.length(), 25.0, 140.0)
		var dir := flat.normalized().rotated(Vector3.UP, lerpf(_sweep, -_sweep, k))
		var end := Vector3(mouth.x, 0.6, mouth.z) + dir * (dist + 30.0)
		_show_beam(mouth, end)
		_hit_t -= delta
		if _hit_t <= 0.0:
			_hit_t = 0.07
			var steps := int(mouth.distance_to(end) / 6.0)
			for i in range(2, steps + 1):
				var p := mouth.lerp(end, float(i) / steps)
				smash(p, 3.6, {"damage": 22.0, "source": self, "building": 2.5, "burn": 6.0, "push": 6.0}, Combat.ENEMY_TARGETS)
			Comic.burst(get_tree(), end, glow, 6, 8.0, 1.0, 0.5)
		if state_t - delta <= 2.2:
			Comic.sfx(get_tree(), mouth + Vector3.UP * 5.0, "VWOOOOOOSH!", glow, 200)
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


# --- Grabbing, throwing and eating -------------------------------------------------

func _nearest_car(max_d: float) -> Car:
	if district == null:
		return null
	var best: Car = null
	var best_d := max_d
	var front := global_position + forward() * 12.0
	for c in district.cars:
		if is_instance_valid(c) and not c.is_wreck and not c.thrown and not c.cleared:
			var d := Vector2(c.global_position.x - front.x, c.global_position.z - front.z).length()
			if d < best_d:
				best = c
				best_d = d
	return best


## Residents first; the Red Hand will do in a pinch.
func _nearest_victim(max_d: float) -> Node3D:
	var best: Node3D = null
	var best_d := max_d
	var front := global_position + forward() * 12.0
	var pool: Array = []
	if district:
		for c in district.civilians:
			if is_instance_valid(c) and not c.trapped and not c.saved and not c.held and not c.avatar.ragdolling:
				pool.append(c)
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and not e.kind in ["boss", "nemesis"] and not e.dead and not e.held and not e.tumbling:
			pool.append(e)
	for v in pool:
		var d := Vector2(v.global_position.x - front.x, v.global_position.z - front.z).length()
		if d < best_d:
			best = v
			best_d = d
	return best


## Lean down with the jaws open, clamp shut on the prey, and pull it up to the mouth.
func _lunge(delta: float) -> void:
	_speed = lerpf(_speed, 0.0, 4.0 * delta)
	_lean = lerpf(_lean, 0.85, 3.0 * delta)
	_head_pitch = lerpf(_head_pitch, 1.25, 3.0 * delta)
	_jaw = lerpf(_jaw, 0.75, 5.0 * delta)
	if is_instance_valid(_prey):
		turn_toward(_prey.global_position, 0.8, delta)


func _bite() -> bool:
	if not is_instance_valid(_prey):
		return false
	_held = _prey
	_prey = null
	_grab_from = _held.global_position
	_grab_t = 0.0
	if _held is Car:
		(_held as Car).hold()
	else:
		_held.grab()
	Comic.sfx(get_tree(), _mouth() + Vector3.UP * 3.0, "CHOMP!", Color(1.0, 0.9, 0.4), 140)
	return true


func _mouth() -> Vector3:
	return bone_pos("snout").lerp(bone_pos("jaw"), 0.5)


## Whatever is in the jaws rides along, pulled in quickly at first.
func _carry(delta: float) -> void:
	if _held == null:
		return
	if not is_instance_valid(_held):
		_held = null
		return
	_grab_t = minf(1.0, _grab_t + delta / 0.35)
	var hang := 0.9 if _held is Car else 1.7
	var at := _mouth() + Vector3.DOWN * hang
	var p := _grab_from.lerp(at, _grab_t * _grab_t * (3.0 - 2.0 * _grab_t))
	if _held is Car:
		_held.global_transform = Transform3D(Basis(Vector3.UP, rotation.y + PI * 0.5).rotated(forward(), 0.4), p)
	else:
		_held.global_position = p
		_held.rotation.y = rotation.y + PI + sin(_t * 9.0) * 0.4


func _do_grab_car(delta: float, target: Vector3) -> void:
	if state_t < 1.0:
		_lunge(delta)
		return
	if _held == null and state_t - delta < 1.0:
		if not _bite():
			_set_state("walk")
			return
	_jaw = lerpf(_jaw, 0.15, 10.0 * delta)
	if state_t < 2.1:
		# Rear back with the car, aiming at the hero.
		_lean = lerpf(_lean, -0.15, 3.0 * delta)
		_head_pitch = lerpf(_head_pitch, -0.5, 3.0 * delta)
		turn_toward(target, 0.6, delta)
	elif _held is Car:
		var car := _held as Car
		_held = null
		var from := car.global_position
		var aim := target
		var who: Hero = quarry if is_instance_valid(quarry) else hero
		if is_instance_valid(who):
			aim += who.velocity * 0.6
		var g := float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))
		var flat := Vector3(aim.x - from.x, 0, aim.z - from.z)
		var t := clampf(flat.length() / 34.0, 0.8, 2.4)
		var vel := flat / t + Vector3.UP * ((aim.y - from.y) + 0.5 * g * t * t) / t
		car.throw(vel, self)
		_head_pitch = 0.3
		_lean = 0.25
		_jaw = 0.7
		Comic.sfx(get_tree(), from + Vector3.UP * 4.0, "HRRRAAK!", Color(1.0, 0.6, 0.3), 160)
		shake(from, 0.5)
	if state_t > 2.9:
		_set_state("walk")


func _do_snatch(delta: float) -> void:
	if state_t < 1.0:
		_lunge(delta)
		return
	if _held == null and state_t - delta < 1.0:
		if not _bite():
			_set_state("walk")
			return
		caption.emit("TYRANNOX grabbed someone! Hit its HEAD to make it let go!")
	if _held == null:
		if state_t > 5.4:
			_set_state("walk")
		return
	if _rescue >= RESCUE_DAMAGE:
		_let_go(true)
		return
	if state_t < 4.3:
		# Holds them up high and shakes its head, deciding.
		_lean = lerpf(_lean, -0.12, 3.0 * delta)
		_head_pitch = lerpf(_head_pitch, -0.45, 3.0 * delta)
		_jaw = lerpf(_jaw, 0.15, 10.0 * delta)
		_head_shake = sin(_t * 7.0) * 0.25
	elif state_t < 4.7:
		_head_shake = 0.0
		_head_pitch = lerpf(_head_pitch, -0.9, 8.0 * delta)
		_jaw = lerpf(_jaw, 0.85, 10.0 * delta)
	else:
		var victim := _held
		_held = null
		_jaw = 0.1
		Comic.sfx(get_tree(), _mouth() + Vector3.UP * 4.0, "GULP!", Color(1.0, 0.9, 0.4), 180)
		caption.emit("Too late…")
		Game.bump("eaten")
		if is_instance_valid(victim):
			victim.eaten()


func _let_go(rescued: bool) -> void:
	var victim := _held
	_held = null
	_head_shake = 0.0
	_jaw = 0.8
	if not is_instance_valid(victim):
		return
	if victim is Car:
		(victim as Car).throw(forward() * 6.0 + Vector3.UP * 2.0, self)
	else:
		victim.drop(forward() * 3.0 + Vector3.UP * 3.0)
	if rescued:
		Comic.sfx(get_tree(), _mouth() + Vector3.UP * 4.0, "LET GO!", Color(1.0, 0.85, 0.2), 170)
		caption.emit("Saved! It dropped them!")
		if victim is Civilian:
			Game.bump("rescued")
			Game.add_xp(30)
		if not puppet:
			Net.titan_drops()
			_begin("roar")


func _show_beam(from: Vector3, to: Vector3) -> void:
	_beam.visible = true
	var len := from.distance_to(to)
	_beam.global_position = (from + to) * 0.5
	_beam.look_at((from + to) * 0.5 + (to - from), Vector3.UP)
	var w := FX * (1.0 + sin(_t * 40.0) * 0.12)
	_beam_mesh.scale = Vector3(w, len, w)


func _do_dying(delta: float) -> void:
	_beam.visible = false
	mat.set_shader_parameter("charge", 0.0)
	if not _ragdolling:
		# A last roar, then the legs give out and physics takes over.
		_speed = 0.0
		_jaw = lerpf(_jaw, 0.8, 4.0 * delta)
		_head_pitch = lerpf(_head_pitch, -0.6, 3.0 * delta)
		_lean = lerpf(_lean, -0.15, 3.0 * delta)
		if state_t > 0.9:
			_start_ragdoll()
	if state_t > 16.0:
		var tw := create_tween()
		tw.tween_property(model, "scale", Vector3(1.0, 0.02, 1.0), 1.2)
		tw.tween_callback(queue_free)
		set_physics_process(false)


## While ragdolling, bones are wherever physics has thrown them.
func bone_pos(bone: String) -> Vector3:
	if _ragdolling:
		for pb in _bodies:
			if pb.bone_name == bone:
				return pb.global_position
	return super.bone_pos(bone)


func on_hurt(damage: float) -> void:
	_hurt_total += damage
	if state == "snatch" and _held and bone_pos("head").distance_to(last_hit) < 8.0:
		_rescue += damage
		if randf() < 0.3:
			Comic.sfx(get_tree(), last_hit + Vector3.UP * 2.0, "LET THEM GO!", Color(1, 1, 1), 100)
	# Every hit rocks it a little; big ones snap it back. Enough damage and it roars back.
	_flinch = clampf(_flinch + damage / 120.0, 0.0, 1.0)
	var local := global_transform.basis.inverse() * (last_hit - global_position)
	_flinch_dir = signf(local.x) if absf(local.x) > 1.0 else 0.0
	if _hurt_total > max_hp * 0.22 and state == "walk":
		_hurt_total = 0.0
		_begin("roar")


func on_death() -> void:
	if _held:
		_let_go(false)
	_set_state("dying")
	_roar_fx()


func _keep_in_city() -> void:
	if City.now:
		global_position = City.on_island(global_position, 10.0)
		return
	if district == null:
		return
	var w := District.COLS * (District.BLOCK + District.STREET) * 0.5 + 10.0
	var h := District.ROWS * (District.BLOCK + District.STREET) * 0.5 + 10.0
	var c := district.global_position
	global_position.x = clampf(global_position.x, c.x - w, c.x + w)
	global_position.z = clampf(global_position.z, c.z - h, c.z + h)


# --- Legs: planting, stepping and IK ---------------------------------------------

## Leg lengths, the foot's resting orientation and where the ankle sits under the hip.
func _measure_legs() -> void:
	for n in ["L", "R"]:
		var ti: int = _bones["thigh_" + n]
		var si: int = _bones["shin_" + n]
		var fi: int = _bones["foot_" + n]
		var h := skeleton.get_bone_global_rest(ti).origin
		var k := skeleton.get_bone_global_rest(si).origin
		var a := skeleton.get_bone_global_rest(fi).origin
		_lengths[n] = Vector2(h.distance_to(k), k.distance_to(a))
		_foot_rest[n] = skeleton.get_bone_global_rest(fi).basis.orthonormalized()
		_ankle_off[n] = Vector3(a.x - h.x, 0.0, a.z - h.z)
		_ankle_h = a.y
		_feet[n] = {"plant": Vector3.ZERO, "from": Vector3.ZERO, "to": Vector3.ZERO, "t": 1.0}


func _plant_feet() -> void:
	for n in ["L", "R"]:
		var p := _neutral(n)
		_feet[n]["plant"] = p
		_feet[n]["to"] = p
		_feet[n]["t"] = 1.0


## Where this foot would stand right under its hip, on the ground.
func _neutral(n: String) -> Vector3:
	var sk_hip := skeleton.get_bone_global_pose(_bones["thigh_" + n]).origin
	var local: Vector3 = sk_hip + _ankle_off[n]
	var w := skeleton.global_transform * local
	return Vector3(w.x, global_position.y, w.z)


func _gait(delta: float) -> void:
	var vel := forward() * _speed
	var swinging := ""
	for n in ["L", "R"]:
		if float(_feet[n]["t"]) < 1.0:
			swinging = n
	var swing_time := 1.05
	for n in ["L", "R"]:
		var f: Dictionary = _feet[n]
		if n == "L" and state == "stomp":
			continue
		if float(f["t"]) >= 1.0:
			# Step when the body has carried the hip too far past this foot.
			var want := _neutral(n) + vel * swing_time * 0.55
			var err := Vector2(want.x - f["plant"].x, want.z - f["plant"].z).length()
			var limit := 3.2 if _speed > 0.5 else 2.2
			if err > limit and swinging == "":
				f["from"] = f["plant"]
				f["to"] = want
				f["t"] = 0.0
				swinging = n
		else:
			f["to"] = _neutral(n) + vel * swing_time * 0.55
			f["t"] = minf(1.0, float(f["t"]) + delta / swing_time)
			if float(f["t"]) >= 1.0:
				f["plant"] = f["to"]
				_footfall(n)
	# The body dips as a foot lands and rises through the step; the hips sway over the standing leg.
	var bob_target := -0.9
	var sway_target := 0.0
	if swinging != "":
		var t: float = _feet[swinging]["t"]
		bob_target = -0.9 + 0.9 * sin(t * PI)
		sway_target = 0.07 if swinging == "R" else -0.07
	_bob = lerpf(_bob, bob_target, 6.0 * delta)
	_sway = lerpf(_sway, sway_target, 3.0 * delta)


func _foot_target(n: String) -> Vector3:
	var f: Dictionary = _feet[n]
	var p: Vector3
	var t: float = f["t"]
	if t >= 1.0:
		p = f["plant"]
	else:
		var e := t * t * (3.0 - 2.0 * t)
		p = (f["from"] as Vector3).lerp(f["to"], e) + Vector3.UP * sin(t * PI) * 4.5
	if n == "L" and _lift > 0.0:
		p += Vector3.UP * _lift * 12.0 + forward() * _lift * 3.0
	return p + Vector3.UP * _ankle_h


## Two-bone IK: bends the knee forward so the ankle lands on its target, foot kept flat.
func _leg_ik(n: String, target_world: Vector3) -> void:
	var ti: int = _bones["thigh_" + n]
	var si: int = _bones["shin_" + n]
	var fi: int = _bones["foot_" + n]
	var t := skeleton.global_transform.affine_inverse() * target_world
	var h := skeleton.get_bone_global_pose(ti).origin
	var a: float = _lengths[n].x
	var b: float = _lengths[n].y
	var dv := t - h
	var d := clampf(dv.length(), absf(a - b) + 0.05, a + b - 0.05)
	var dir := dv.normalized()
	var pole := Vector3(0, 0, 1)
	var perp := (pole - dir * pole.dot(dir)).normalized()
	var alpha := acos(clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0))
	var knee := h + dir * a * cos(alpha) + perp * a * sin(alpha)
	_aim_bone(ti, si, knee)
	_aim_bone(si, fi, h + dir * d)
	_set_global_basis(fi, _foot_rest[n])


func _aim_bone(bone: int, child: int, target: Vector3) -> void:
	var g := skeleton.get_bone_global_pose(bone)
	var c := skeleton.get_bone_global_pose(child).origin
	var from := (c - g.origin).normalized()
	var to := (target - g.origin).normalized()
	if from.dot(to) > 0.99999 or from.dot(to) < -0.9999:
		return
	_set_global_basis(bone, Basis(Quaternion(from, to)) * g.basis.orthonormalized())


func _set_global_basis(bone: int, basis: Basis) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var pb := skeleton.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	skeleton.set_bone_pose_rotation(bone, (pb.inverse() * basis).get_rotation_quaternion())


func _footfall(leg: String) -> void:
	var p: Vector3 = _feet[leg]["plant"]
	p.y = global_position.y + 0.2
	Comic.ring(get_tree(), p, 11.0, Color(0.85, 0.78, 0.65), 0.35)
	Comic.burst(get_tree(), p, Color(0.62, 0.56, 0.5), 16, 9.0, 1.4, 0.7)
	if randf() < 0.35:
		Comic.sfx(get_tree(), p + Vector3.UP * 5.0, ["BOOM!", "THOOM!", "KRUNCH!"].pick_random(), Color(0.95, 0.8, 0.6), 120)
	if not puppet and get_tree().current_scene and get_tree().current_scene.get("district"):
		Crater.make(get_tree().current_scene.district, Vector3(p.x, 0.0, p.z), 4.0, false)
	smash(p, 8.5, {"damage": 25.0, "source": self, "building": 2.5, "push": 14.0, "pop": 6.0}, Combat.ENEMY_TARGETS)
	shake(p, 0.6)


# --- Upper body, head and tail -------------------------------------------------------

func _aim_head(target: Vector3, delta: float) -> void:
	var local := global_transform.basis.inverse() * (target - bone_pos("head"))
	var yaw := clampf(atan2(local.x, local.z), -0.9, 0.9)
	_head_yaw = lerpf(_head_yaw, yaw if state != "dying" else 0.0, 2.0 * delta)
	if state == "walk" or state == "breath":
		_head_shake = 0.0
		var horiz := Vector2(local.x, local.z).length()
		var pitch := clampf(atan2(-local.y, maxf(horiz, 1.0)) * 0.8, -0.3, 0.7)
		_head_pitch = lerpf(_head_pitch, pitch, 1.5 * delta)


func _apply_pose(delta: float) -> void:
	if state == "rise":
		_pose_upper(delta)
		return
	_gait(delta)
	_flinch = maxf(0.0, _flinch - delta * 1.6)
	model.position.y = _bob
	model.rotation.y = _yaw_kick
	_pose_upper(delta)
	for n in ["L", "R"]:
		_leg_ik(n, _foot_target(n))


func _pose_upper(delta: float) -> void:
	var fl := _flinch * _flinch
	pose("spine1", [[X, _lean - fl * 0.12], [Z, _sway + fl * 0.08 * _flinch_dir]])
	pose("spine2", [[X, _lean * 0.6 - _spread * 0.06 - fl * 0.1], [Y, _head_yaw * 0.15]])
	pose("chest", [[X, -_spread * 0.1 - fl * 0.1], [Y, _head_yaw * 0.2]])
	pose("neck1", [[X, _head_pitch * 0.35 - fl * 0.15], [Y, _head_yaw * 0.3]])
	pose("neck2", [[X, _head_pitch * 0.35 - fl * 0.15], [Y, _head_yaw * 0.3 - fl * 0.2 * _flinch_dir]])
	pose("head", [[X, _head_pitch * 0.3 - fl * 0.2], [Y, _head_yaw * 0.25 + _head_shake]])
	pose("jaw_hinge", [[X, (_jaw + fl * 0.4) * 0.7]])
	pose("jaw", [[X, _jaw * 0.3]])
	_tail_springs(delta)
	for i in 6:
		pose("tail%d" % (i + 1), [[Y, _tail_yaw[i] + _tail * (0.15 + i * 0.05)], [X, -0.03 - _bob * 0.01 * (i + 1)]])
	for arm in [["L", 1.0, 0.0], ["R", -1.0, PI]]:
		var n: String = arm[0]
		var sd: float = arm[1]
		var swing := sin(_t * 1.1 + arm[2]) * 0.08 * clampf(_speed / 4.0, 0.0, 1.0)
		pose("upperarm_" + n, [[X, swing - _spread * 0.7 + fl * 0.4], [Z, sd * (_spread * 0.6 + fl * 0.3)]])
		pose("forearm_" + n, [[X, 0.25 + _spread * 0.3]])
		pose("hand_" + n, [[X, 0.2]])


## Each tail segment is a spring chasing the one before it, so turns whip down the tail.
func _tail_springs(delta: float) -> void:
	var yaw_rate := wrapf(rotation.y + _yaw_kick - _last_yaw, -PI, PI) / maxf(delta, 0.001)
	_last_yaw = rotation.y + _yaw_kick
	for i in 6:
		var lead := -yaw_rate * 0.35 if i == 0 else _tail_yaw[i - 1] * 1.05
		var idle := sin(_t * 1.2 - i * 0.6) * 0.035 * (1.0 + i * 0.3)
		var target := lead + idle
		var stiff := 9.0 - i * 0.9
		_tail_vel[i] += ((target - _tail_yaw[i]) * stiff - _tail_vel[i] * 2.6) * delta
		_tail_yaw[i] = clampf(_tail_yaw[i] + _tail_vel[i] * delta, -0.6, 0.6)


# --- Ragdoll ------------------------------------------------------------------------

## Physics bodies for the big bones, idle until the titan dies.
func _build_ragdoll() -> void:
	_sim = PhysicalBoneSimulator3D.new()
	skeleton.add_child(_sim)
	for entry in RAGDOLL:
		var bone: String = entry[0]
		if not _bones.has(bone):
			continue
		var i: int = _bones[bone]
		var kids := skeleton.get_bone_children(i)
		var v := Vector3(0, 2, 0)
		if not kids.is_empty():
			v = skeleton.get_bone_rest(kids[0]).origin
		var pb := PhysicalBone3D.new()
		pb.name = "rag_" + bone
		pb.bone_name = bone
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		# Legs buckle, the neck and tail flop, the spine bends less.
		var loose := bone.begins_with("thigh") or bone.begins_with("shin") or bone.begins_with("foot") or bone.begins_with("tail") or bone.begins_with("neck")
		pb.set("joint_constraints/swing_span", 65.0 if loose else 28.0)
		pb.set("joint_constraints/twist_span", 20.0)
		pb.mass = float(entry[2])
		pb.gravity_scale = 1.8
		pb.friction = 1.0
		pb.linear_damp = 0.05
		pb.angular_damp = 0.8
		pb.collision_layer = Combat.ENEMIES
		pb.collision_mask = Combat.WORLD
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		var r: float = entry[1]
		cap.radius = r
		cap.height = maxf(v.length() + r * 2.0, r * 2.2)
		cs.shape = cap
		var y := v.normalized() if v.length() > 0.01 else Vector3.UP
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		cs.transform = Transform3D(Basis(x, y, x.cross(y)), v * 0.5)
		pb.add_child(cs)
		_sim.add_child(pb)
		_bodies.append(pb)


func _start_ragdoll() -> void:
	_ragdolling = true
	for h in _hitboxes:
		(h[0] as StaticBody3D).collision_layer = 0
	_sim.physical_bones_start_simulation()
	# Topple away from the last big hit, or to its side.
	var away := global_position - last_hit
	away.y = 0.0
	if away.length() < 1.0:
		away = global_transform.basis.x * (1.0 if randf() < 0.5 else -1.0)
	away = away.normalized()
	for pb in _bodies:
		if pb.bone_name in ["chest", "spine2", "neck1", "neck2", "head"]:
			pb.apply_central_impulse((away * 14.0 + Vector3.UP * 1.0) * pb.mass)
		elif pb.bone_name in ["hips", "spine1"]:
			pb.apply_central_impulse(-away * 4.0 * pb.mass)
	Comic.sfx(get_tree(), bone_pos("chest") + Vector3.UP * 8.0, "TIMBERRR!", Color(1.0, 0.85, 0.3), 180)


## While it falls, every fast-moving body part smashes what it hits.
func _crush(delta: float) -> void:
	_crush_t -= delta
	if _crush_t > 0.0:
		return
	_crush_t = 0.1
	for pb in _bodies:
		var v := pb.linear_velocity.length()
		if v > 5.0:
			smash(pb.global_position, 7.0, {"damage": 12.0 * v, "source": self, "building": 3.0, "push": v, "pop": 3.0}, Combat.WORLD | Combat.PROPS | Combat.HERO)
	var chest := bone_pos("chest")
	if not _landed and state_t > 1.5 and chest.y < global_position.y + 10.0:
		_landed = true
		Comic.ring(get_tree(), Vector3(chest.x, global_position.y + 0.3, chest.z), 45.0, Color(1.0, 0.85, 0.5), 0.8)
		Comic.burst(get_tree(), Vector3(chest.x, global_position.y + 0.5, chest.z), Color(0.62, 0.56, 0.5), 50, 20.0, 2.5, 1.2)
		Comic.sfx(get_tree(), chest + Vector3.UP * 10.0, "KRA-THOOOOOM!", Color(1.0, 0.85, 0.3), 240)
		shake(chest, 2.0)
