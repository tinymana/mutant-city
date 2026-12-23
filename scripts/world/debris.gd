class_name Debris
extends Node3D
## Chunks of concrete that fly, bounce, pile up and hurt whoever they land on. One shared
## pool per district, so a big collapse can't flood the physics.

const MAX := 90
const LIFE := 16.0

var _pool: Array[RigidBody3D] = []
var _next := 0
var _tick := 0
static var here: Debris


func _ready() -> void:
	here = self


func _exit_tree() -> void:
	if here == self:
		here = null


static func throw(pos: Vector3, vel: Vector3, color: Color, size: float, source: Object) -> void:
	if here and is_instance_valid(here) and here.is_inside_tree():
		here._throw(pos, vel, color, size, source)


func _throw(pos: Vector3, vel: Vector3, color: Color, size: float, source: Object) -> void:
	var b: RigidBody3D
	if _pool.size() < MAX:
		b = RigidBody3D.new()
		b.collision_layer = 0
		b.collision_mask = Combat.WORLD
		b.mass = 40.0
		var cs := CollisionShape3D.new()
		cs.shape = BoxShape3D.new()
		b.add_child(cs)
		var mi := MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		b.add_child(mi)
		add_child(b)
		_pool.append(b)
	else:
		b = _pool[_next]
		_next = (_next + 1) % MAX
	var s := Vector3(randf_range(0.7, 1.2), randf_range(0.6, 1.0), randf_range(0.5, 0.9)) * size
	((b.get_child(0) as CollisionShape3D).shape as BoxShape3D).size = s
	var m := b.get_child(1) as MeshInstance3D
	(m.mesh as BoxMesh).size = s
	m.scale = Vector3.ONE
	m.material_override = Comic.material(Color(snappedf(color.r, 0.08), snappedf(color.g, 0.08), snappedf(color.b, 0.08)), true, true, 0.03)
	b.visible = true
	b.freeze = false
	b.sleeping = false
	b.global_transform = Transform3D(Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU), pos)
	b.linear_velocity = vel
	b.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	b.set_meta("life", LIFE + randf() * 4.0)
	b.set_meta("live", true)
	b.set_meta("size", size)
	b.set_meta("hero", source is Hero)
	b.set_meta("source", source if is_instance_valid(source) else null)


func _physics_process(delta: float) -> void:
	_tick += 1
	for i in _pool.size():
		var b := _pool[i]
		if not b.visible:
			continue
		var life: float = float(b.get_meta("life")) - delta
		b.set_meta("life", life)
		if life < 0.0 or b.global_position.y < -8.0:
			b.visible = false
			b.freeze = true
			b.global_position = Vector3(0, -50, 0)
			continue
		if life < 0.6:
			(b.get_child(1) as Node3D).scale = Vector3.ONE * maxf(0.05, life / 0.6)
		if (_tick + i) % 3 == 0 and bool(b.get_meta("live")):
			var v := b.linear_velocity
			if v.length() > 7.0:
				_strike(b, v)
			elif life < LIFE - 1.5:
				b.set_meta("live", false)


## Something heavy arriving at speed: thugs, residents, heroes and cars all feel it.
func _strike(b: RigidBody3D, v: Vector3) -> void:
	var p := b.global_position
	var src: Variant = b.get_meta("source") if b.has_meta("source") else null
	var info := {"damage": 14.0 * float(b.get_meta("size")) + v.length() * 0.6, "source": src if is_instance_valid(src) else null, "point": p, "knockback": Vector3(v.x, 2.0, v.z).limit_length(7.0), "slot": -1}
	for g in ["enemies", "civilians", "heroes"]:
		for n in get_tree().get_nodes_in_group(g):
			var t := n as Node3D
			if t == null or n == src or t.global_position.distance_squared_to(p - Vector3.UP * 0.9) > 1.9:
				continue
			b.set_meta("live", false)
			if n is Civilian:
				(n as Civilian).crushed(bool(b.get_meta("hero")), p)
			elif n.has_method("take_hit"):
				if n is Hero:
					info["damage"] = float(info["damage"]) * 0.35
				n.take_hit(info)
			Comic.sfx(get_tree(), p + Vector3.UP, ["BONK!", "CLONK!", "THUNK!"].pick_random(), Color(0.9, 0.88, 0.85), 70)
			return


func active() -> int:
	var n := 0
	for b in _pool:
		if b.visible:
			n += 1
	return n
