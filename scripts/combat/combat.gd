class_name Combat
extends RefCounted
## Shared hit logic. Anything that can be hurt implements take_hit(info: Dictionary).
## info keys: damage, source, kind, knockback (Vector3), push (float, away from the center),
## burn (damage per second), slow (0-1), freeze (seconds), stun (seconds), lift (seconds),
## building (damage multiplier against buildings and props).

const WORLD := 1
const HERO := 2
const ENEMIES := 4
const PROPS := 8
const CIVILIANS := 16

## Hero attacks hit residents too: aim carefully.
const HERO_TARGETS := WORLD | ENEMIES | PROPS | CIVILIANS
const ENEMY_TARGETS := WORLD | HERO | PROPS


static func receiver_of(collider: Object) -> Object:
	if collider == null:
		return null
	if collider.has_method("take_hit"):
		return collider
	if collider is Node and collider.get_parent() != null and collider.get_parent().has_method("take_hit"):
		return collider.get_parent()
	return null


## Hits everything in a sphere. Returns the number of things hit.
static func hit_sphere(from: Node3D, center: Vector3, radius: float, info: Dictionary, mask: int, cone_dir := Vector3.ZERO, cone_deg := 180.0) -> int:
	# A friend's power on your screen is only for show: their machine counts the damage.
	var src: Variant = info.get("source")
	if is_instance_valid(src) and src is Hero and not (src as Hero).is_local:
		return 0
	var space := from.get_world_3d().direct_space_state
	var shape := SphereShape3D.new()
	shape.radius = radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, center)
	q.collision_mask = mask
	q.collide_with_areas = false
	var results := space.intersect_shape(q, 96)
	var seen := {}
	var count := 0
	for r in results:
		var rec := receiver_of(r.get("collider"))
		if rec == null or seen.has(rec) or rec == info.get("source"):
			continue
		seen[rec] = true
		var target_pos: Vector3 = (rec as Node3D).global_position if rec is Node3D else center
		if rec.has_method("hit_point"):
			target_pos = rec.hit_point(center)
		if cone_dir != Vector3.ZERO:
			var to := target_pos - center
			to.y = 0.0
			var flat := Vector3(cone_dir.x, 0, cone_dir.z).normalized()
			if to.length() > 0.8 and rad_to_deg(flat.angle_to(to.normalized())) > cone_deg * 0.5:
				continue
		var hit := info.duplicate()
		hit["point"] = target_pos
		if info.has("push"):
			var away := target_pos - center
			away.y = 0.0
			if away.length() < 0.1:
				away = cone_dir if cone_dir != Vector3.ZERO else Vector3.FORWARD
			hit["knockback"] = away.normalized() * float(info["push"]) + Vector3.UP * float(info.get("pop", 3.0))
		rec.take_hit(hit)
		count += 1
	return count


## True if a hit came from a hero (counts toward collateral, shows damage numbers).
static func by_hero(info: Dictionary) -> bool:
	var src: Variant = info.get("source")
	return is_instance_valid(src) and src is Hero and (src as Hero).is_local


static var _stopping := false

## Hit-stop: the world freezes for a split second on a big hit so it lands with weight.
static func hitstop(tree: SceneTree, seconds := 0.05) -> void:
	if Net.active or _stopping or tree == null or Engine.time_scale < 0.99:
		return
	_stopping = true
	Engine.time_scale = 0.06
	await tree.create_timer(seconds, true, false, true).timeout
	Engine.time_scale = 1.0
	_stopping = false


static func ray(from: Node3D, a: Vector3, b: Vector3, mask: int, exclude: Array = []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b, mask)
	q.exclude = exclude
	return from.get_world_3d().direct_space_state.intersect_ray(q)
