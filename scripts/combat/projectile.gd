class_name Projectile
extends Node3D
## A moving shot that sweeps a ray each frame so fast shots never pass through walls.
## On impact it calls on_hit(point: Vector3, collider: Object).

var velocity := Vector3.ZERO
var gravity := 0.0
var mask := Combat.HERO_TARGETS
var life := 2.5
var on_hit: Callable
var _by: WeakRef
var exclude: Array = []
var _trail: CPUParticles3D


static func launch(parent: Node, from: Vector3, vel: Vector3, color: Color, radius: float, hit_mask: int, callback: Callable, grav := 0.0, excluded: Array = []) -> Projectile:
	var p := Projectile.new()
	p.velocity = vel
	p.gravity = grav
	p.mask = hit_mask
	p.on_hit = callback
	if callback.get_object() != null:
		p._by = weakref(callback.get_object())
	p.exclude = excluded
	parent.add_child(p)
	p.global_position = from
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	mi.mesh = mesh
	mi.material_override = Comic.material(color.lightened(0.2), true, false, radius * 0.25, color * 0.6)
	p.add_child(mi)
	var t := CPUParticles3D.new()
	t.amount = 16
	t.lifetime = 0.25
	t.local_coords = false
	t.direction = Vector3.ZERO
	t.spread = 180.0
	t.initial_velocity_min = 0.2
	t.initial_velocity_max = 1.0
	t.gravity = Vector3.ZERO
	var tm := BoxMesh.new()
	tm.size = Vector3.ONE * radius * 0.8
	tm.material = Comic.glow_material(color)
	t.mesh = tm
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	t.scale_amount_curve = curve
	p.add_child(t)
	p._trail = t
	if Gfx.lights():
		var l := OmniLight3D.new()
		l.light_color = color
		l.light_energy = 2.2
		l.omni_range = 7.0
		p.add_child(l)
	return p


func _physics_process(delta: float) -> void:
	life -= delta
	velocity.y -= gravity * delta
	var from := global_position
	var to := from + velocity * delta
	var hit := Combat.ray(self, from, to, mask, exclude)
	if not hit.is_empty():
		global_position = hit["position"]
		_finish(hit["position"], hit.get("collider"))
		return
	global_position = to
	if life <= 0.0 or global_position.y < -5.0:
		_finish(global_position, null)


func _finish(point: Vector3, collider: Object) -> void:
	set_physics_process(false)
	# Whoever threw it may be gone by the time it lands.
	# (Remembered at launch: a callback can't be asked about an owner that no longer exists.)
	var by: Variant = _by.get_ref() if _by else null
	if by != null and not (by is Node and (by as Node).is_queued_for_deletion()):
		on_hit.call(point, collider)
	queue_free()
