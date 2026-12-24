class_name Statue
extends StaticBody3D
## What an A on the report card gets you: yourself, in stone, in every plaza.

static func put(d: District, look: Dictionary, gender: String, year: int) -> void:
	var s := Statue.new()
	s.name = "Statue"
	s.collision_layer = Combat.WORLD
	s.collision_mask = 0
	d.add_child(s)
	s.global_position = d.block_centers[d.plaza_index] + Vector3(2.8, 0.4, 8.8)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(2.4, 1.5, 2.4)
	cs.shape = bs
	cs.position.y = 0.75
	s.add_child(cs)
	var stone := Color(0.72, 0.72, 0.76)
	Comic.merged(s, [{"size": Vector3(2.4, 0.4, 2.4), "pos": Vector3(0, 0.2, 0), "color": stone.darkened(0.25)}, {"size": Vector3(1.9, 1.1, 1.9), "pos": Vector3(0, 0.95, 0), "color": stone.darkened(0.12)},
		{"size": Vector3(1.5, 0.7, 0.06), "pos": Vector3(0, 0.95, 0.97), "color": Color(0.95, 0.78, 0.3)}])
	var a := Avatar.new()
	s.add_child(a)
	a.build(gender, look)
	a.position.y = 1.5
	a.scale = Vector3.ONE * 1.7
	a.play("idle", 0.0)
	a.set_cape(0.5, 0.2)
	_turn_to_stone(a, Comic.material(stone, true, false, 0.011))
	var l := Label3D.new()
	l.text = "HERO OF THE YEAR\nYEAR %d" % year
	l.font = Comic.font()
	l.font_size = 40
	l.pixel_size = 0.0055
	l.modulate = Comic.INK
	l.outline_size = 0
	l.position = Vector3(0, 0.95, 1.02)
	s.add_child(l)
	# Hold that pose. Forever.
	s.get_tree().create_timer(0.4).timeout.connect(func() -> void:
		if is_instance_valid(a):
			a.process_mode = Node.PROCESS_MODE_DISABLED)


static func _turn_to_stone(n: Node, m: Material) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_override = m
		(n as MeshInstance3D).material_overlay = null
	for c in n.get_children(true):
		_turn_to_stone(c, m)
