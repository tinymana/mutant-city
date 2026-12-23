class_name Prop
extends RigidBody3D
## Street furniture that breaks: hydrants burst into geysers, benches, trash cans and news
## boxes go flying, lamps, traffic lights and trees topple, bus shelters and planters shatter.
## Everything is restored by the repair phase's block clean-up job.

signal broken_changed(prop: Prop)

const HP := {"hydrant": 40.0, "bench": 30.0, "trash": 15.0, "newsbox": 20.0, "mailbox": 30.0,
	"lamp": 45.0, "traffic": 50.0, "tree": 70.0, "planter": 25.0, "busstop": 45.0}
const TOPPLES := ["lamp", "traffic", "tree"]
const FLIES := ["bench", "trash", "newsbox", "mailbox"]

var kind := "bench"
var block := -1
var broken := false
var hp := 30.0
var _home: Transform3D
var _visual: Node3D
var _glass: Node3D
var _lamp: OmniLight3D
var _fx: CPUParticles3D


func setup(k: String, rng: RandomNumberGenerator, block_index: int) -> void:
	kind = k
	block = block_index
	hp = HP[k]
	add_to_group("props")
	collision_layer = Combat.PROPS
	collision_mask = Combat.WORLD | Combat.PROPS
	freeze = true
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	mass = 60.0
	_visual = Node3D.new()
	add_child(_visual)
	var shape_size := Vector3(0.8, 1.0, 0.8)
	match k:
		"hydrant":
			var red := Color(0.86, 0.16, 0.14)
			Comic.merged(_visual, [
				{"size": Vector3(0.55, 0.12, 0.55), "pos": Vector3(0, 0.06, 0), "color": red.darkened(0.3)},
				{"size": Vector3(0.38, 0.62, 0.38), "pos": Vector3(0, 0.42, 0), "color": red},
				{"size": Vector3(0.46, 0.12, 0.46), "pos": Vector3(0, 0.78, 0), "color": red.darkened(0.2)},
				{"size": Vector3(0.22, 0.2, 0.22), "pos": Vector3(0, 0.92, 0), "color": red},
				{"size": Vector3(0.62, 0.14, 0.14), "pos": Vector3(0, 0.55, 0), "color": Color(0.85, 0.8, 0.3)},
			])
			shape_size = Vector3(0.5, 1.0, 0.5)
		"bench":
			var wood := Color(0.62, 0.4, 0.22)
			var iron := Color(0.15, 0.17, 0.18)
			Comic.merged(_visual, [
				{"size": Vector3(2.2, 0.1, 0.22), "pos": Vector3(0, 0.48, 0.15), "color": wood},
				{"size": Vector3(2.2, 0.1, 0.22), "pos": Vector3(0, 0.48, -0.12), "color": wood.darkened(0.1)},
				{"size": Vector3(2.2, 0.22, 0.08), "pos": Vector3(0, 0.82, -0.3), "color": wood},
				{"size": Vector3(2.2, 0.22, 0.08), "pos": Vector3(0, 1.1, -0.32), "color": wood.darkened(0.1)},
				{"size": Vector3(0.1, 0.5, 0.6), "pos": Vector3(-0.95, 0.25, 0), "color": iron},
				{"size": Vector3(0.1, 0.5, 0.6), "pos": Vector3(0.95, 0.25, 0), "color": iron},
				{"size": Vector3(0.1, 0.7, 0.08), "pos": Vector3(-0.95, 0.85, -0.3), "color": iron},
				{"size": Vector3(0.1, 0.7, 0.08), "pos": Vector3(0.95, 0.85, -0.3), "color": iron},
			])
			shape_size = Vector3(2.2, 1.2, 0.8)
		"trash":
			var g := Color(0.2, 0.42, 0.28)
			Comic.merged(_visual, [
				{"size": Vector3(0.6, 0.9, 0.6), "pos": Vector3(0, 0.45, 0), "color": g},
				{"size": Vector3(0.68, 0.1, 0.68), "pos": Vector3(0, 0.95, 0), "color": g.darkened(0.25)},
				{"size": Vector3(0.62, 0.08, 0.62), "pos": Vector3(0, 0.6, 0), "color": g.lightened(0.15)},
			])
			shape_size = Vector3(0.6, 1.0, 0.6)
		"newsbox":
			var c := Color(0.95, 0.75, 0.15) if rng.randf() < 0.5 else Color(0.2, 0.45, 0.85)
			Comic.merged(_visual, [
				{"size": Vector3(0.55, 0.75, 0.5), "pos": Vector3(0, 0.75, 0), "color": c},
				{"size": Vector3(0.42, 0.3, 0.06), "pos": Vector3(0, 0.85, 0.26), "color": Color(0.85, 0.92, 0.95), "glow": 0.1},
				{"size": Vector3(0.08, 0.4, 0.08), "pos": Vector3(-0.2, 0.2, 0), "color": Comic.INK},
				{"size": Vector3(0.08, 0.4, 0.08), "pos": Vector3(0.2, 0.2, 0), "color": Comic.INK},
			])
			shape_size = Vector3(0.6, 1.2, 0.55)
		"mailbox":
			var b := Color(0.15, 0.3, 0.62)
			Comic.merged(_visual, [
				{"size": Vector3(0.6, 0.9, 0.55), "pos": Vector3(0, 0.75, 0), "color": b},
				{"size": Vector3(0.62, 0.22, 0.57), "pos": Vector3(0, 1.28, 0), "color": b.lightened(0.1)},
				{"size": Vector3(0.4, 0.06, 0.06), "pos": Vector3(0, 1.05, 0.28), "color": Comic.INK},
				{"size": Vector3(0.5, 0.3, 0.45), "pos": Vector3(0, 0.15, 0), "color": b.darkened(0.35)},
			])
			shape_size = Vector3(0.6, 1.45, 0.6)
		"lamp":
			var pole := Color(0.18, 0.22, 0.2)
			Comic.merged(_visual, [
				{"size": Vector3(0.4, 0.5, 0.4), "pos": Vector3(0, 0.25, 0), "color": pole.darkened(0.2)},
				{"size": Vector3(0.16, 5.6, 0.16), "pos": Vector3(0, 3.0, 0), "color": pole},
				{"size": Vector3(0.12, 0.12, 1.6), "pos": Vector3(0, 5.7, 0.7), "color": pole},
				{"size": Vector3(0.5, 0.22, 0.7), "pos": Vector3(0, 5.6, 1.45), "color": pole.lightened(0.1)},
				{"size": Vector3(0.4, 0.06, 0.55), "pos": Vector3(0, 5.47, 1.45), "color": Color(1.0, 0.88, 0.5), "glow": 1.0},
			])
			shape_size = Vector3(0.35, 6.0, 0.35)
			_lamp = OmniLight3D.new()
			_lamp.position = Vector3(0, 5.0, 1.45)
			_lamp.light_color = Color(1.0, 0.78, 0.48)
			_lamp.light_energy = 2.6
			_lamp.omni_range = 11.0
			_lamp.omni_attenuation = 1.1
			_lamp.distance_fade_enabled = true
			_lamp.distance_fade_begin = 70.0
			_lamp.distance_fade_length = 25.0
			_lamp.visible = Gfx.lights()
			_visual.add_child(_lamp)
			Gfx.changed.connect(func(_l: int) -> void: _lamp.visible = Gfx.lights() and not broken)
		"traffic":
			var pole := Color(0.2, 0.2, 0.18)
			var lights: Array = [
				{"size": Vector3(0.18, 5.0, 0.18), "pos": Vector3(0, 2.5, 0), "color": pole},
				{"size": Vector3(0.12, 0.12, 3.2), "pos": Vector3(0, 4.9, 1.5), "color": pole},
				{"size": Vector3(0.5, 1.4, 0.45), "pos": Vector3(0, 4.3, 3.0), "color": Color(0.95, 0.8, 0.15)},
			]
			for idx in 3:
				var lc: Color = [Color(1, 0.2, 0.15), Color(1, 0.8, 0.2), Color(0.3, 1, 0.45)][idx]
				lights.append({"size": Vector3(0.28, 0.28, 0.08), "pos": Vector3(0, 4.75 - idx * 0.42, 3.24), "color": lc, "glow": 0.9 if idx == rng.randi_range(0, 2) else 0.1})
			Comic.merged(_visual, lights)
			shape_size = Vector3(0.35, 5.2, 0.35)
		"tree":
			_build_tree(rng)
			shape_size = Vector3(0.6, 3.2, 0.6)
		"planter":
			Comic.merged(_visual, [
				{"size": Vector3(1.4, 0.7, 1.4), "pos": Vector3(0, 0.35, 0), "color": Color(0.62, 0.58, 0.55)},
				{"size": Vector3(1.2, 0.1, 1.2), "pos": Vector3(0, 0.71, 0), "color": Color(0.32, 0.22, 0.15)},
			])
			for k2 in 3:
				var bush := Comic.sphere(_visual, rng.randf_range(0.4, 0.55), Color(0.26, 0.55, 0.28).lightened(rng.randf() * 0.15), Vector3(rng.randf_range(-0.3, 0.3), 1.0, rng.randf_range(-0.3, 0.3)))
				bush.scale.y = 0.85
			if rng.randf() < 0.5:
				for f in 4:
					Comic.sphere(_visual, 0.11, [Color(1, 0.4, 0.5), Color(1, 0.85, 0.2), Color(0.95, 0.95, 1)][f % 3], Vector3(rng.randf_range(-0.45, 0.45), 1.35, rng.randf_range(-0.45, 0.45)))
			shape_size = Vector3(1.4, 1.3, 1.4)
		"busstop":
			var frame := Color(0.2, 0.25, 0.3)
			Comic.merged(_visual, [
				{"size": Vector3(0.12, 2.6, 0.12), "pos": Vector3(-1.9, 1.3, -0.6), "color": frame},
				{"size": Vector3(0.12, 2.6, 0.12), "pos": Vector3(1.9, 1.3, -0.6), "color": frame},
				{"size": Vector3(0.12, 2.6, 0.12), "pos": Vector3(-1.9, 1.3, 0.6), "color": frame},
				{"size": Vector3(0.12, 2.6, 0.12), "pos": Vector3(1.9, 1.3, 0.6), "color": frame},
				{"size": Vector3(4.2, 0.18, 1.6), "pos": Vector3(0, 2.65, 0), "color": frame.lightened(0.1)},
				{"size": Vector3(3.4, 0.12, 0.45), "pos": Vector3(0, 0.5, -0.35), "color": Color(0.6, 0.6, 0.65)},
				{"size": Vector3(0.9, 0.5, 0.08), "pos": Vector3(1.4, 2.3, 0.82), "color": Color(0.95, 0.85, 0.2)},
			])
			_glass = Node3D.new()
			_visual.add_child(_glass)
			Comic.merged(_glass, [
				{"size": Vector3(3.7, 1.9, 0.06), "pos": Vector3(0, 1.4, -0.62), "color": Color(0.65, 0.85, 0.95), "glow": 0.1},
				{"size": Vector3(0.06, 1.9, 1.1), "pos": Vector3(-1.9, 1.4, 0), "color": Color(0.65, 0.85, 0.95), "glow": 0.1},
			], false)
			shape_size = Vector3(4.0, 2.7, 1.4)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = shape_size
	cs.shape = box
	cs.position.y = shape_size.y * 0.5
	add_child(cs)


func _build_tree(rng: RandomNumberGenerator) -> void:
	var bark := Color(0.4, 0.27, 0.17)
	var trunk_h := rng.randf_range(2.6, 3.4)
	var branch_pieces: Array = [
		{"size": Vector3(0.45, trunk_h, 0.45), "pos": Vector3(0, trunk_h * 0.5, 0), "color": bark},
		{"size": Vector3(0.7, 0.3, 0.7), "pos": Vector3(0, 0.15, 0), "color": bark.darkened(0.2)},
	]
	for k in 3:
		var a := k * TAU / 3.0 + rng.randf()
		branch_pieces.append({"size": Vector3(0.18, 1.6, 0.18), "pos": Vector3(cos(a) * 0.45, trunk_h + 0.4, sin(a) * 0.45), "rot": Vector3(sin(a) * 0.6, 0, -cos(a) * 0.6), "color": bark})
	Comic.merged(_visual, branch_pieces)
	var green := Color(0.27, 0.56, 0.3).lightened(rng.randf() * 0.12)
	var lumps := rng.randi_range(5, 7)
	for k in lumps:
		var a := k * TAU / lumps + rng.randf() * 0.5
		var r := rng.randf_range(0.9, 1.4)
		var p := Vector3(cos(a) * rng.randf_range(0.6, 1.2), trunk_h + rng.randf_range(0.6, 1.8), sin(a) * rng.randf_range(0.6, 1.2))
		var shade := green.darkened(0.12) if p.y < trunk_h + 1.0 else green.lightened(0.08)
		Comic.sphere(_visual, r, shade, p)
	Comic.sphere(_visual, rng.randf_range(1.2, 1.5), green.lightened(0.12), Vector3(0, trunk_h + 2.2, 0))


func remember_home() -> void:
	_home = global_transform


func home_position() -> Vector3:
	return _home.origin


func take_hit(info: Dictionary) -> void:
	var dmg := float(info.get("damage", 0.0)) * float(info.get("building", 1.0))
	var kb: Vector3 = info.get("knockback", Vector3.ZERO)
	if broken:
		if kind in FLIES and not freeze:
			apply_central_impulse(kb * mass * 0.3)
		return
	hp -= dmg
	if hp <= 0.0 or (kind in FLIES and kb.length() > 8.0):
		if Combat.by_hero(info):
			Game.cause_damage(5000, 0.6, global_position, kind, self)
		_break(info.get("point", global_position), kb)


func _break(point: Vector3, kb: Vector3) -> void:
	broken = true
	Net.prop_changed(self)
	var away := global_position - point
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
	away = away.normalized()
	if kind in FLIES:
		freeze = false
		apply_central_impulse((kb if kb.length() > 1.0 else away * 8.0 + Vector3.UP * 5.0) * mass * 0.5)
		apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * mass * 2.0)
		Comic.sfx(get_tree(), global_position + Vector3.UP, ["CLANG!", "BONK!", "KLUNK!"].pick_random(), Color(0.95, 0.9, 0.6), 80)
	elif kind in TOPPLES:
		if _lamp:
			_lamp.visible = false
		var axis := Vector3.UP.cross(away).normalized()
		var target := Basis(axis, 1.45 if kind != "tree" else 1.5) * _home.basis
		var tw := create_tween()
		tw.tween_method(func(t: float) -> void:
			global_transform = Transform3D(_home.basis.slerp(target, t), _home.origin), 0.0, 1.0, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(func() -> void:
			Comic.burst(get_tree(), global_position + away * 3.0, Color(0.27, 0.56, 0.3) if kind == "tree" else Color(0.6, 0.6, 0.6), 20, 5.0, 0.4, 0.6))
		Comic.sfx(get_tree(), global_position + Vector3.UP * 3.0, "TIMBERRR!" if kind == "tree" else "KREEEK!", Color(0.95, 0.9, 0.6), 90)
	elif kind == "hydrant":
		_visual.get_child(0).visible = false
		_geyser(true)
		Comic.sfx(get_tree(), global_position + Vector3.UP * 2.0, "SPLOOSH!", Color(0.5, 0.85, 1.0), 110)
	else:
		if _glass:
			_glass.visible = false
		_visual.scale = Vector3(1.0, 0.6, 1.0)
		Comic.burst(get_tree(), global_position + Vector3.UP, Color(0.7, 0.9, 1.0) if kind == "busstop" else Color(0.5, 0.4, 0.3), 18, 5.0, 0.3, 0.6)
		Comic.sfx(get_tree(), global_position + Vector3.UP * 1.5, "KRSSH!", Color(0.7, 0.92, 1.0), 80)
	broken_changed.emit(self)


func _geyser(on: bool) -> void:
	if on and _fx == null:
		_fx = CPUParticles3D.new()
		_fx.amount = 60
		_fx.lifetime = 1.2
		_fx.direction = Vector3.UP
		_fx.spread = 8.0
		_fx.initial_velocity_min = 9.0
		_fx.initial_velocity_max = 12.0
		_fx.gravity = Vector3(0, -14.0, 0)
		var m := BoxMesh.new()
		m.size = Vector3.ONE * 0.3
		m.material = Comic.glow_material(Color(0.55, 0.85, 1.0))
		_fx.mesh = m
		var curve := Curve.new()
		curve.add_point(Vector2(0, 0.6))
		curve.add_point(Vector2(1, 1.4))
		_fx.scale_amount_curve = curve
		_fx.position.y = 0.4
		add_child(_fx)
	if _fx:
		_fx.emitting = on


func restore() -> void:
	if not broken:
		return
	broken = false
	Net.prop_changed(self)
	Game.repair_blame(self, global_position)
	hp = HP[kind]
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = _home
	_visual.scale = Vector3.ONE
	if _visual.get_child_count() > 0:
		_visual.get_child(0).visible = true
	if _glass:
		_glass.visible = true
	if _lamp:
		_lamp.visible = Gfx.lights()
	_geyser(false)
	Comic.burst(get_tree(), global_position + Vector3.UP, Color(1.0, 0.85, 0.2), 10, 3.0, 0.3, 0.5)
	broken_changed.emit(self)
