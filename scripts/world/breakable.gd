class_name Breakable
extends StaticBody3D
## Somebody's stuff inside a building: vases, servers, a fish tank. Break it and the price
## comes out of the mission's security deposit. If a villain breaks it, that's on them.

signal smashed(cost: int, item: String, mine: bool)

## Part of something bigger (a bomb): no label of its own.
var quiet := false

var item := ""
var cost := 0
var hp := 20.0
var broken := false
var tint := Color.WHITE
var _size := Vector3.ONE
var _visual: Node3D


func setup(nm: String, price: int, size: Vector3, color: Color, shape: String, toughness: float) -> void:
	item = nm
	cost = price
	hp = toughness
	tint = color
	_size = size
	collision_layer = Combat.PROPS
	collision_mask = 0
	add_to_group("breakables")
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position.y = size.y * 0.5
	add_child(cs)
	_visual = Node3D.new()
	add_child(_visual)
	Comic.merged(_visual, _pieces(shape, size, color))


static func _pieces(shape: String, s: Vector3, c: Color) -> Array:
	var dark := c.darkened(0.35)
	match shape:
		"vase":
			return [
				{"size": Vector3(s.x, s.y * 0.42, s.z), "pos": Vector3(0, s.y * 0.21, 0), "color": Color(0.9, 0.88, 0.84)},
				{"size": Vector3(s.x * 0.42, s.y * 0.1, s.z * 0.42), "pos": Vector3(0, s.y * 0.47, 0), "color": dark},
				{"size": Vector3(s.x * 0.72, s.y * 0.26, s.z * 0.72), "pos": Vector3(0, s.y * 0.64, 0), "color": c},
				{"size": Vector3(s.x * 0.34, s.y * 0.14, s.z * 0.34), "pos": Vector3(0, s.y * 0.83, 0), "color": c.lightened(0.2)},
				{"size": Vector3(s.x * 0.54, s.y * 0.07, s.z * 0.54), "pos": Vector3(0, s.y * 0.93, 0), "color": dark},
			]
		"painting":
			return [
				{"size": Vector3(s.x * 0.08, s.y * 0.5, s.z * 0.5), "pos": Vector3(-s.x * 0.3, s.y * 0.25, 0), "color": dark},
				{"size": Vector3(s.x * 0.08, s.y * 0.5, s.z * 0.5), "pos": Vector3(s.x * 0.3, s.y * 0.25, 0), "color": dark},
				{"size": Vector3(s.x, s.y * 0.6, s.z * 0.3), "pos": Vector3(0, s.y * 0.68, 0), "color": Color(0.85, 0.65, 0.2)},
				{"size": Vector3(s.x * 0.84, s.y * 0.46, s.z * 0.36), "pos": Vector3(0, s.y * 0.68, 0), "color": c},
				{"size": Vector3(s.x * 0.3, s.y * 0.2, s.z * 0.42), "pos": Vector3(s.x * 0.12, s.y * 0.7, 0), "color": c.lightened(0.45)},
			]
		"screen":
			return [
				{"size": Vector3(s.x, s.y * 0.3, s.z), "pos": Vector3(0, s.y * 0.15, 0), "color": dark},
				{"size": Vector3(s.x * 0.95, s.y * 0.62, s.z * 0.3), "pos": Vector3(0, s.y * 0.65, 0), "color": Color(0.12, 0.12, 0.16)},
				{"size": Vector3(s.x * 0.86, s.y * 0.52, s.z * 0.34), "pos": Vector3(0, s.y * 0.65, 0), "color": c, "glow": 0.7},
			]
		"shelf":
			var out: Array = [{"size": Vector3(s.x, s.y, s.z * 0.3), "pos": Vector3(0, s.y * 0.5, -s.z * 0.3), "color": dark}]
			for k in 4:
				var y := s.y * (0.06 + k * 0.25)
				out.append({"size": Vector3(s.x, s.y * 0.04, s.z), "pos": Vector3(0, y, 0), "color": dark.lightened(0.1)})
				for q in 4:
					var hue := c if (q + k) % 2 == 0 else c.lightened(0.4)
					out.append({"size": Vector3(s.x * 0.15, s.y * (0.1 + 0.03 * ((q * 3 + k) % 3)), s.z * 0.5), "pos": Vector3((q - 1.5) * s.x * 0.23, y + s.y * 0.09, s.z * 0.1), "color": hue})
			return out
		"tank":
			return [
				{"size": Vector3(s.x, s.y * 0.4, s.z), "pos": Vector3(0, s.y * 0.2, 0), "color": Color(0.25, 0.2, 0.2)},
				{"size": Vector3(s.x * 0.96, s.y * 0.54, s.z * 0.9), "pos": Vector3(0, s.y * 0.68, 0), "color": c, "glow": 0.5},
				{"size": Vector3(s.x * 0.2, s.y * 0.12, s.z * 0.94), "pos": Vector3(s.x * 0.15, s.y * 0.72, 0), "color": Color(1.0, 0.55, 0.15), "glow": 0.4},
				{"size": Vector3(s.x, s.y * 0.06, s.z), "pos": Vector3(0, s.y * 0.97, 0), "color": Color(0.25, 0.2, 0.2)},
			]
	return [
		{"size": s, "pos": Vector3(0, s.y * 0.5, 0), "color": c},
		{"size": Vector3(s.x * 1.03, s.y * 0.12, s.z * 1.03), "pos": Vector3(0, s.y * 0.5, 0), "color": dark},
	]


func hit_point(from: Vector3) -> Vector3:
	return Vector3(global_position.x, clampf(from.y, global_position.y, global_position.y + _size.y), global_position.z)


func take_hit(info: Dictionary) -> void:
	if broken:
		return
	hp -= float(info.get("damage", 0.0)) * float(info.get("building", 1.0))
	if hp > 0.0:
		var tw := create_tween()
		tw.tween_property(_visual, "rotation:z", 0.12, 0.05)
		tw.tween_property(_visual, "rotation:z", 0.0, 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		return
	broken = true
	collision_layer = 0
	_visual.visible = false
	Comic.burst(get_tree(), global_position + Vector3.UP * _size.y * 0.5, tint, 26, 6.0, 0.3, 0.7)
	# What's left of it, on the floor.
	var bits: Array = []
	for k in 5:
		bits.append({"size": Vector3(0.3, 0.08, 0.22) * randf_range(0.6, 1.3), "pos": Vector3(randf_range(-0.7, 0.7), 0.05, randf_range(-0.7, 0.7)), "color": tint.darkened(randf() * 0.3), "rot": Vector3(0, randf() * TAU, 0)})
	Comic.merged(self, bits, false)
	smashed.emit(cost, item, Combat.by_hero(info))
