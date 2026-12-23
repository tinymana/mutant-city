class_name RoofProp
extends StaticBody3D
## A water tower or billboard on a roof: hit it hard enough and it comes off, tumbles into
## the street and makes a mess of whatever it lands on.

var building: Building
var wet := false
var hp := 45.0
var broken := false
var visual: Node3D


func setup(b: Building, node: Node3D, size: Vector3, holds_water: bool) -> void:
	building = b
	visual = node
	wet = holds_water
	collision_layer = Combat.PROPS
	collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position.y = size.y * 0.5
	add_child(cs)


func hit_point(from: Vector3) -> Vector3:
	return global_position + Vector3.UP * clampf(from.y - global_position.y, 0.5, 4.5)


func take_hit(info: Dictionary) -> void:
	if broken:
		return
	hp -= float(info.get("damage", 0.0)) * float(info.get("building", 1.0))
	if hp > 0.0:
		return
	knock_off(info.get("knockback", Vector3.ZERO), info.get("source"))


func knock_off(push: Vector3, source: Variant) -> void:
	if broken:
		return
	broken = true
	collision_layer = 0
	visual.visible = false
	var by_hero: bool = is_instance_valid(source) and source is Hero
	var top: FloorChunk = building.floors[building.floors.size() - 1]
	if by_hero:
		Game.cause_damage(25000, 0.8, global_position, "roof", top)
	building.scar(top.index, 2, global_position)
	var body := RigidBody3D.new()
	body.collision_layer = 0
	body.collision_mask = Combat.WORLD
	body.mass = 300.0
	body.contact_monitor = true
	body.max_contacts_reported = 3
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2.4, 2.4, 2.4)
	cs.shape = bs
	cs.position.y = 2.5
	body.add_child(cs)
	get_tree().current_scene.add_child(body)
	body.global_transform = global_transform.translated(Vector3.UP * 0.6)
	var copy := visual.duplicate() as Node3D
	copy.visible = true
	copy.position = Vector3.ZERO
	body.add_child(copy)
	var dir := push if push.length() > 1.0 else Vector3(building.front_dir.x, 0.4, building.front_dir.z) * 9.0
	body.linear_velocity = Vector3(dir.x, 4.0, dir.z).limit_length(12.0)
	body.angular_velocity = Vector3(randf_range(-2, 2), randf_range(-1, 1), randf_range(-2, 2))
	Comic.sfx(get_tree(), global_position + Vector3.UP * 5.0, "KREEEAK!", Color(1.0, 0.85, 0.4), 120)
	if wet:
		Comic.burst(get_tree(), global_position + Vector3.UP * 3.0, Color(0.5, 0.8, 1.0), 40, 9.0, 0.5, 0.9)
	var src: Object = source if is_instance_valid(source) else null
	var state := {"done": false, "born": Time.get_ticks_msec()}
	var is_wet := wet
	var smash := func(_o: Object = null) -> void:
		if state["done"] or not is_instance_valid(body) or not body.is_inside_tree():
			return
		if body.global_position.y > 4.0 and Time.get_ticks_msec() - int(state["born"]) < 6000:
			return
		state["done"] = true
		var p := body.global_position
		var tree := body.get_tree()
		Comic.burst(tree, p + Vector3.UP, Color(0.5, 0.8, 1.0) if is_wet else Color(0.8, 0.7, 0.5), 60, 12.0, 0.5, 0.9)
		Comic.ring(tree, p, 5.0, Color(0.6, 0.85, 1.0) if is_wet else Color(1.0, 0.8, 0.4), 0.4)
		Comic.sfx(tree, p + Vector3.UP * 3.0, "SPA-LOOOSH!" if is_wet else "KRASH!", Color(0.6, 0.88, 1.0) if is_wet else Color(1.0, 0.7, 0.3), 160)
		Combat.hit_sphere(body, p, 5.0, {"damage": 45.0, "source": src, "push": 14.0, "pop": 6.0, "building": 1.0, "slot": -1}, Combat.WORLD | Combat.ENEMIES | Combat.PROPS | (Combat.CIVILIANS if src is Hero else 0))
		body.queue_free()
	body.body_entered.connect(smash)
	body.get_tree().create_timer(7.0).timeout.connect(smash)


func restore() -> void:
	broken = false
	hp = 45.0
	collision_layer = Combat.PROPS
	visual.visible = true
