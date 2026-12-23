class_name Titan
extends Node3D
## Base for every titan in the roster: health, hitboxes that ride the skeleton, code-driven
## posing, camera shake, and plowing straight through whatever is in the way. Subclasses
## (ReptileTitan, …) decide how the titan moves and fights.

signal health_changed(hp: float, max_hp: float)
signal died(titan: Titan)
signal caption(text: String)

var id := ""
var info: Dictionary = {}
var max_hp := 4000.0
var hp := 4000.0
var dead := false
var hero: Hero
var district: District
var skeleton: Skeleton3D
var model: Node3D
var mat: ShaderMaterial
## Bones nearest these get double damage (the head, usually).
var weak_bones: Array[String] = []

## Co-op. A puppet is a titan the host's machine is running; ours acts out the same moves.
var puppet := false
## Who it's after right now (with friends around, it changes its mind).
var quarry: Hero
var _net_pos := Vector3.ZERO
var _net_yaw := 0.0
var _net_speed := 0.0

var _bones := {}
var _rest := {}
var _hitboxes: Array = []
var _flash := 0.0
var _plow_t := 0.0
## Where the last hit landed, so the titan can flinch away from it.
var last_hit := Vector3.ZERO


func setup(titan_id: String, data: Dictionary) -> void:
	id = titan_id
	info = data
	max_hp = float(data["hp"]) * (1.0 + (Game.level - 1) * 0.08)
	hp = max_hp


func _ready() -> void:
	add_to_group("titans")
	model = (load(info["model"]) as PackedScene).instantiate()
	model.scale = Vector3.ONE * float(info.get("scale", 1.0))
	add_child(model)
	_find(model)
	for i in skeleton.get_bone_count():
		_bones[skeleton.get_bone_name(i)] = i
		_rest[i] = [skeleton.get_bone_rest(i).basis.get_rotation_quaternion(), skeleton.get_bone_global_rest(i).basis.orthonormalized().inverse()]
	_build_hitboxes()


func _find(n: Node) -> void:
	if n is Skeleton3D and skeleton == null:
		skeleton = n
	if n is MeshInstance3D:
		mat = ShaderMaterial.new()
		mat.shader = load("res://assets/shaders/titan.gdshader")
		mat.set_shader_parameter("scale_color", info.get("scales", Color(0.22, 0.3, 0.26)))
		mat.set_shader_parameter("scale_dark", info.get("scales_dark", Color(0.12, 0.17, 0.15)))
		mat.set_shader_parameter("belly_color", info.get("belly", Color(0.62, 0.58, 0.44)))
		mat.set_shader_parameter("plate_color", info.get("plates", Color(0.82, 0.86, 0.9)))
		mat.set_shader_parameter("glow_color", info.get("glow", Color(0.3, 0.9, 1.0)))
		var o := ShaderMaterial.new()
		var os := Shader.new()
		os.code = Comic.OUTLINE_SHADER
		o.shader = os
		o.set_shader_parameter("thickness", 0.12)
		o.set_shader_parameter("box_mode", false)
		mat.next_pass = o
		(n as MeshInstance3D).material_override = mat
	for c in n.get_children():
		_find(c)


## Subclasses list their hitboxes: [bone, end_bone, radius].
func hitbox_list() -> Array:
	return []


func _build_hitboxes() -> void:
	for h in hitbox_list():
		var body := StaticBody3D.new()
		body.collision_layer = Combat.ENEMIES
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		var r := float(h[2]) * float(info.get("scale", 1.0))
		cap.radius = r
		cs.shape = cap
		body.add_child(cs)
		add_child(body)
		_hitboxes.append([body, cap, String(h[0]), String(h[1]), r])


func _update_hitboxes() -> void:
	for h in _hitboxes:
		var a := bone_pos(h[2])
		var b := bone_pos(h[3])
		var body: StaticBody3D = h[0]
		var cap: CapsuleShape3D = h[1]
		var len := maxf(a.distance_to(b), 0.1)
		cap.height = len + float(h[4]) * 2.0
		# Capsules run along their local Y axis.
		var y := (b - a) / len
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		var z := x.cross(y).normalized()
		body.global_transform = Transform3D(Basis(x, y, z), (a + b) * 0.5)


func bone_pos(bone: String) -> Vector3:
	var i: int = _bones.get(bone, -1)
	if i < 0:
		return global_position
	return skeleton.global_transform * skeleton.get_bone_global_pose(i).origin


## Rotates a bone from its rest pose about axes given in the titan's own space
## (X = its left, Y = up, Z = forward). rots = [[axis, angle], ...].
func pose(bone: String, rots: Array) -> void:
	var i: int = _bones.get(bone, -1)
	if i < 0:
		return
	var r: Array = _rest[i]
	var q: Quaternion = r[0]
	for a in rots:
		if absf(float(a[1])) > 0.0001:
			q = q * Quaternion(((r[1] as Basis) * (a[0] as Vector3)).normalized(), float(a[1]))
	skeleton.set_bone_pose_rotation(i, q)


func forward() -> Vector3:
	return Vector3(sin(rotation.y), 0, cos(rotation.y))


## Turns toward a point at most `rate` radians per second. Returns the angle still to go.
func turn_toward(p: Vector3, rate: float, delta: float) -> float:
	var to := p - global_position
	to.y = 0.0
	if to.length() < 0.5:
		return 0.0
	var want := atan2(to.x, to.z)
	var diff := wrapf(want - rotation.y, -PI, PI)
	rotation.y += clampf(diff, -rate * delta, rate * delta)
	return diff


## Smashes whatever the titan is wading through: buildings, cars, lamps, trees.
func plow(delta: float, points: Array, radius: float) -> void:
	_plow_t -= delta
	if _plow_t > 0.0:
		return
	_plow_t = 0.15
	for p in points:
		smash(p, radius, {"damage": 45.0, "source": self, "building": 3.0, "push": 8.0}, Combat.WORLD | Combat.PROPS)


func shake(at: Vector3, strength: float) -> void:
	if hero and is_instance_valid(hero) and hero.has_method("shake"):
		var d := hero.global_position.distance_to(at)
		hero.shake(strength * clampf(1.0 - d / 140.0, 0.0, 1.0))


func hit_point(center: Vector3) -> Vector3:
	var best := global_position
	var best_d := INF
	for h in _hitboxes:
		var p: Vector3 = (h[0] as Node3D).global_position
		var d := p.distance_to(center)
		if d < best_d:
			best_d = d
			best = p
	return best


## Every blow a titan lands goes through here. On a friend's screen it's only for show:
## the host's machine decides what got hit.
func smash(at: Vector3, radius: float, hit: Dictionary, mask: int) -> void:
	if not puppet:
		Combat.hit_sphere(self, at, radius, hit, mask)


## Goes after somebody still standing: usually the closest, sometimes whoever it likes.
func pick_quarry() -> void:
	quarry = hero
	if not Net.hosting:
		return
	var up: Array = []
	for h in get_tree().get_nodes_in_group("heroes"):
		if h is Hero and not (h as Hero).downed and (h as Hero).global_position.x < 2000.0:
			up.append(h)
	if up.is_empty():
		return
	up.sort_custom(func(a: Hero, b: Hero) -> bool: return a.global_position.distance_to(global_position) < b.global_position.distance_to(global_position))
	quarry = up[0] if randf() < 0.55 else up.pick_random()


## The host's titan is here, facing there, with this much left.
func hear(pos: Vector3, yaw: float, speed: float, left: float, who: Hero) -> void:
	_net_pos = pos
	_net_yaw = yaw
	_net_speed = speed
	quarry = who
	var now := max_hp * left
	if now < hp - 0.5:
		mat.set_shader_parameter("flash", Color(0.5, 0.5, 0.5))
		_flash = 0.07
		rocked(hp - now)
	hp = now


func _follow(delta: float) -> void:
	_net_pos += Vector3(sin(_net_yaw), 0, cos(_net_yaw)) * _net_speed * delta
	global_position = global_position.lerp(_net_pos, 1.0 - exp(-3.0 * delta)) if global_position.distance_to(_net_pos) < 40.0 else _net_pos
	rotation.y = lerp_angle(rotation.y, _net_yaw, 1.0 - exp(-4.0 * delta))


func rocked(_damage: float) -> void:
	pass


func take_hit(hit: Dictionary) -> void:
	if dead:
		return
	if puppet:
		if Combat.by_hero(hit):
			var pd := float(hit.get("damage", 0.0))
			var pat: Vector3 = hit.get("point", global_position)
			last_hit = pat
			Game.bump("damage", int(pd))
			Comic.number(get_tree(), pat + Vector3.UP * 1.5, int(round(pd)), pd >= 40.0, Color(1, 1, 1))
			Net.hit_titan(pd, pat, hit.has("freeze") or hit.has("stun"))
		return
	var d := float(hit.get("damage", 0.0))
	var at: Vector3 = hit.get("point", global_position)
	last_hit = at
	for wb in weak_bones:
		if bone_pos(wb).distance_to(at) < 5.0:
			d *= 2.0
			if randf() < 0.25:
				Comic.sfx(get_tree(), at + Vector3.UP * 2.0, "WEAK SPOT!", Color(1.0, 0.9, 0.2), 110)
			break
	if hit.has("freeze") or hit.has("stun"):
		d *= 1.1
	hp -= d
	Game.bump("damage", int(d))
	if Combat.by_hero(hit):
		Comic.number(get_tree(), at + Vector3.UP * 1.5, int(round(d)), d >= 40.0, Color(1, 1, 1))
		if d >= 40.0:
			Combat.hitstop(get_tree(), 0.06)
	var words: Array = hit.get("words", [])
	if not words.is_empty() and randf() < 0.25:
		Comic.sfx(get_tree(), at + Vector3.UP * 2.0, words.pick_random(), hit.get("color", Color(1, 0.8, 0.1)), 110)
	_flash = 0.07
	mat.set_shader_parameter("flash", Color(0.5, 0.5, 0.5))
	health_changed.emit(maxf(hp, 0.0), max_hp)
	on_hurt(d)
	if hp <= 0.0:
		dead = true
		remove_from_group("titans")
		Game.bump("titan_kills")
		on_death()
		died.emit(self)


## Subclass hooks.
func on_hurt(_damage: float) -> void:
	pass


func on_death() -> void:
	pass


func _physics_process(delta: float) -> void:
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			mat.set_shader_parameter("flash", Color.BLACK)
	_update_hitboxes()
