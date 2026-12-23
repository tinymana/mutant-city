class_name Building
extends Node3D
## A stack of FloorChunks. Destroying a floor brings down every floor above it into a rubble
## pile. In the repair phase, heroes rebuild it floor by floor.

signal floors_lost(count: int)
signal changed

const FLOOR_H := 3.4

var footprint := Vector2(12, 12)
var floors: Array[FloorChunk] = []
var base_color := Color.WHITE
var front_dir := Vector3.FORWARD
var _rubble: StaticBody3D
var _rubble_mesh: MeshInstance3D
var _rubble_shape: BoxShape3D
var _rubble_amount := 0
var _rest_y: Array[float] = []
var _collapse_gen := 0
var _rubble_shown := 0
var _roof: Node3D
## Curtain-wall glass tower (Financial Spire, Midtown).
var glass := false
var _style: Dictionary = {}
## Height of one section. Ordinary buildings: one storey per section. Skyscrapers stack
## several storeys per section, so a 50-storey tower stays a manageable number of pieces.
var floor_h := FLOOR_H
var stories := 1
## The top section's footprint (skyscrapers step in as they rise); the roof sits on it.
var top_size := Vector2(12, 12)
var tower := false
## Water towers and billboards up top.
var roof_props: Array[RoofProp] = []
var shop: Storefront
## Concrete is tougher than it was: it takes this much more to bring a floor down.
const TOUGH := 2.2


## A skyscraper: `sections` stacked sections of `per` storeys each, stepping in at about
## 60% and 82% of its height (wedding-cake setbacks), crowned with a spire.
func build_tower(size: Vector2, sections: int, per: int, color: Color, window_color: Color, rng: RandomNumberGenerator, front: Vector3, style: Dictionary = {}) -> void:
	tower = true
	stories = per
	floor_h = FLOOR_H * per
	footprint = size
	base_color = color
	front_dir = front
	_style = style
	glass = rng.randf() < float(style.get("glass", 0.0)) + 0.35
	var lit_pattern := rng.randf()
	var cur := size
	for i in sections:
		var t := float(i) / sections
		if t >= 0.82:
			cur = size * 0.56
		elif t >= 0.6:
			cur = size * 0.78
		var f := FloorChunk.new()
		var s := Vector3(cur.x, floor_h, cur.y)
		add_child(f)
		f.position = Vector3(0, floor_h * (i + 0.5), 0)
		_rest_y.append(f.position.y)
		var shade := color.darkened(0.05) if i % 2 == 1 else color
		f.setup(self, i, s, shade, TOUGH * 110.0 * per * (1.4 if i == 0 else 1.0))
		_add_detail(f, i, s, window_color, rng, 0.0, lit_pattern, per)
		if i == 0:
			shop = Storefront.new()
			f.add_child(shop)
			shop.position = Vector3(0, -floor_h * 0.5 + FLOOR_H * 0.5, front.z * s.z * 0.5)
			shop.rotation.y = 0.0 if front.z > 0.0 else PI
			shop.build(s.x, FLOOR_H, color, rng)
		floors.append(f)
	top_size = cur
	_build_roof(rng)
	_build_rubble()
	if rng.randf() < float(style.get("billboards", 0.0)):
		_wall_screen(rng)


func build(size: Vector2, floor_count: int, color: Color, window_color: Color, rng: RandomNumberGenerator, front: Vector3, style: Dictionary = {}) -> void:
	footprint = size
	top_size = size
	base_color = color
	front_dir = front
	_style = style
	glass = floor_count >= 6 and rng.randf() < float(style.get("glass", 0.0))
	var fire_escape_side := 0.0
	if not glass and floor_count >= 4 and rng.randf() < float(style.get("fire_escapes", 0.6)):
		fire_escape_side = 1.0 if rng.randf() < 0.5 else -1.0
	var lit_pattern := rng.randf()
	for i in floor_count:
		var f := FloorChunk.new()
		var s := Vector3(size.x, FLOOR_H, size.y)
		add_child(f)
		f.position = Vector3(0, floor_h * (i + 0.5), 0)
		_rest_y.append(f.position.y)
		var shade := color.darkened(0.06) if i % 2 == 1 else color
		f.setup(self, i, s, shade, TOUGH * (140.0 if i == 0 else 110.0))
		_add_detail(f, i, s, window_color, rng, fire_escape_side, lit_pattern)
		if i == 0:
			shop = Storefront.new()
			f.add_child(shop)
			shop.position = Vector3(0, 0, front.z * s.z * 0.5)
			shop.rotation.y = 0.0 if front.z > 0.0 else PI
			shop.build(s.x, s.y, color, rng)
		floors.append(f)
	_build_roof(rng)
	_build_rubble()
	if floor_count >= 6 and rng.randf() < float(style.get("billboards", 0.0)) * 0.6:
		_wall_screen(rng)


## All of one floor's small parts in a single mesh: windows, mullions, the ledge at the floor
## line, and fire escape landings. They fall with the floor and return when it is rebuilt.
func _add_detail(f: FloorChunk, i: int, s: Vector3, window_color: Color, rng: RandomNumberGenerator, fe_side: float, lit_pattern: float, rows := 1) -> void:
	var pieces: Array = []
	var story := s.y / rows
	var h := story * (0.78 if glass else 0.44)
	var dark := window_color.darkened(0.6) if not glass else window_color.darkened(0.35)
	var mull := Comic.INK.lightened(0.18)
	var faces := [
		{"n": Vector3(0, 0, 1), "len": s.x, "off": s.z * 0.5},
		{"n": Vector3(0, 0, -1), "len": s.x, "off": s.z * 0.5},
		{"n": Vector3(1, 0, 0), "len": s.z, "off": s.x * 0.5},
		{"n": Vector3(-1, 0, 0), "len": s.z, "off": s.x * 0.5},
	]
	for face in faces:
		var n: Vector3 = face["n"]
		if i == 0 and n.is_equal_approx(front_dir):
			continue
		var length: float = face["len"]
		var count := maxi(2, int(length / (3.6 if glass else 2.7)))
		var along := Vector3(absf(n.z), 0, absf(n.x))
		for r in rows:
			var skip_lobby := i == 0 and r == 0 and rows > 1 and n.is_equal_approx(front_dir)
			if skip_lobby:
				continue
			var y := -s.y * 0.5 + story * (r + 0.5) + (0.05 if glass else 0.15)
			_window_row(pieces, n, along, length, float(face["off"]), count, h, y, window_color, dark, mull, lit_pattern, i * rows + r)
	if rows > 1:
		# Storey lines on tall sections.
		for r in range(1, rows):
			pieces.append({"size": Vector3(s.x + 0.2, 0.18, s.z + 0.2), "pos": Vector3(0, -s.y * 0.5 + story * r, 0), "color": base_color.darkened(0.22)})
	_finish_detail(f, pieces, s, fe_side, i)


func _window_row(pieces: Array, n: Vector3, along: Vector3, length: float, off: float, count: int, h: float, y: float, window_color: Color, dark: Color, mull: Color, lit_pattern: float, level: int) -> void:
	for k in count:
		var t := -length * 0.42 + length * 0.84 * (k + 0.5) / count
		var lit := fmod(lit_pattern * 37.0 + k * 1.7 + level * 2.3, 1.0) < (0.7 if glass else 0.55)
		var win := window_color if lit else dark
		var gap := 0.12 if glass else 0.32
		var wsize := along * (length * 0.84 / count - gap) + Vector3(0, h, 0) + n.abs() * 0.08
		pieces.append({"size": wsize, "pos": n * (off + 0.03) + along * t + Vector3(0, y, 0), "color": win, "glow": 10.0 + ((0.25 if glass else 0.35) if lit else 0.0)})
		if not glass:
			# Sill under each window.
			pieces.append({"size": along * (length * 0.84 / count - 0.1) + Vector3(0, 0.12, 0) + n.abs() * 0.22, "pos": n * (off + 0.1) + along * t + Vector3(0, y - h * 0.5 - 0.06, 0), "color": base_color.lightened(0.2)})
	for k in range(count + 1):
		var t := -length * 0.42 + length * 0.84 * float(k) / count
		pieces.append({"size": along * (0.1 if glass else 0.24) + Vector3(0, h + 0.1, 0) + n.abs() * 0.12, "pos": n * (off + 0.06) + along * t + Vector3(0, y, 0), "color": mull if not glass else base_color.darkened(0.35)})


func _finish_detail(f: FloorChunk, pieces: Array, s: Vector3, fe_side: float, i: int) -> void:
	# The ledge along the floor line gives every storey an inked edge.
	pieces.append({"size": Vector3(s.x + 0.36, 0.24, s.z + 0.36), "pos": Vector3(0, -s.y * 0.5 + 0.12, 0), "color": base_color.darkened(0.32)})
	if fe_side != 0.0 and i >= 1:
		var x := fe_side * (s.x * 0.5 + 0.7)
		var iron := Color(0.16, 0.14, 0.18)
		pieces.append({"size": Vector3(1.3, 0.12, 3.8), "pos": Vector3(x, -s.y * 0.5 + 0.12, 0), "color": iron})
		pieces.append({"size": Vector3(0.07, 0.07, 3.8), "pos": Vector3(x + fe_side * 0.62, -s.y * 0.5 + 1.1, 0), "color": iron})
		for z in [-1.85, -0.6, 0.6, 1.85]:
			pieces.append({"size": Vector3(0.07, 1.0, 0.07), "pos": Vector3(x + fe_side * 0.62, -s.y * 0.5 + 0.6, z), "color": iron})
		pieces.append({"size": Vector3(0.55, 0.08, 4.0), "pos": Vector3(x - fe_side * 0.2, -s.y * 0.5 - s.y * 0.5 + 0.12, 0.2), "rot": Vector3(-0.72, 0, 0), "color": iron})
	Comic.merged(f, pieces)


func _build_roof(rng: RandomNumberGenerator) -> void:
	_roof = Node3D.new()
	add_child(_roof)
	_roof.position.y = floor_h * floors.size()
	var pieces: Array = []
	var trim := base_color.darkened(0.3)
	# Parapet walls and a cornice.
	pieces.append({"size": Vector3(top_size.x + 0.6, 0.35, top_size.y + 0.6), "pos": Vector3(0, 0.17, 0), "color": trim.darkened(0.15)})
	pieces.append({"size": Vector3(top_size.x + 0.3, 0.9, 0.3), "pos": Vector3(0, 0.75, top_size.y * 0.5), "color": trim})
	pieces.append({"size": Vector3(top_size.x + 0.3, 0.9, 0.3), "pos": Vector3(0, 0.75, -top_size.y * 0.5), "color": trim})
	pieces.append({"size": Vector3(0.3, 0.9, top_size.y), "pos": Vector3(top_size.x * 0.5, 0.75, 0), "color": trim})
	pieces.append({"size": Vector3(0.3, 0.9, top_size.y), "pos": Vector3(-top_size.x * 0.5, 0.75, 0), "color": trim})
	# AC units, vents and a stair hut.
	for k in rng.randi_range(1, 3):
		var p := Vector3(rng.randf_range(-top_size.x * 0.3, top_size.x * 0.3), 0.75, rng.randf_range(-top_size.y * 0.3, top_size.y * 0.3))
		pieces.append({"size": Vector3(1.6, 1.0, 1.2), "pos": p, "color": Color(0.72, 0.72, 0.76)})
		pieces.append({"size": Vector3(1.0, 0.08, 0.8), "pos": p + Vector3(0, 0.52, 0), "color": Color(0.3, 0.3, 0.34)})
	for k in rng.randi_range(1, 3):
		var p := Vector3(rng.randf_range(-top_size.x * 0.4, top_size.x * 0.4), 0.9, rng.randf_range(-top_size.y * 0.4, top_size.y * 0.4))
		pieces.append({"size": Vector3(0.3, 1.2, 0.3), "pos": p, "color": Color(0.5, 0.5, 0.55)})
	if rng.randf() < 0.5:
		pieces.append({"size": Vector3(3.0, 2.6, 2.6), "pos": Vector3(-top_size.x * 0.22, 1.6, top_size.y * 0.18), "color": trim.lightened(0.1)})
	var crowned := tower or (glass and floors.size() >= 13)
	if crowned:
		# A stepped crown and an antenna mast on the tallest towers.
		var k := 2.5 if tower else 1.0
		pieces.append({"size": Vector3(top_size.x * 0.62, 3.0 * k, top_size.y * 0.62), "pos": Vector3(0, 1.5 * k + 0.3, 0), "color": base_color.lightened(0.1)})
		pieces.append({"size": Vector3(top_size.x * 0.32, 2.4 * k, top_size.y * 0.32), "pos": Vector3(0, 4.2 * k, 0), "color": base_color.lightened(0.2)})
		pieces.append({"size": Vector3(0.3 * k, 9.0 * k, 0.3 * k), "pos": Vector3(0, 5.4 * k + 4.5 * k, 0), "color": Color(0.75, 0.75, 0.8)})
		pieces.append({"size": Vector3(0.6 * k, 0.6 * k, 0.6 * k), "pos": Vector3(0, 5.4 * k + 9.2 * k, 0), "color": Color(1.0, 0.2, 0.15), "glow": 1.0})
	Comic.merged(_roof, pieces)
	if crowned:
		return
	if rng.randf() < float(_style.get("water_towers", 0.5)):
		_water_tower(rng)
	elif rng.randf() < float(_style.get("billboards", 0.45)) and floors.size() <= 10:
		_billboard(rng)


func _water_tower(rng: RandomNumberGenerator) -> void:
	var tower := Node3D.new()
	var rp := RoofProp.new()
	_roof.add_child(rp)
	rp.add_child(tower)
	rp.setup(self, tower, Vector3(2.8, 5.2, 2.8), true)
	roof_props.append(rp)
	rp.position = Vector3(rng.randf_range(-top_size.x * 0.2, top_size.x * 0.2), 0.35, rng.randf_range(-top_size.y * 0.2, top_size.y * 0.2))
	var legs: Array = []
	for leg in [Vector3(-0.8, 1.0, -0.8), Vector3(0.8, 1.0, -0.8), Vector3(-0.8, 1.0, 0.8), Vector3(0.8, 1.0, 0.8)]:
		legs.append({"size": Vector3(0.18, 2.0, 0.18), "pos": leg, "color": Color(0.25, 0.2, 0.25)})
	legs.append({"size": Vector3(2.4, 0.15, 2.4), "pos": Vector3(0, 2.0, 0), "color": Color(0.3, 0.24, 0.24)})
	Comic.merged(tower, legs)
	var tank := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.25
	cyl.bottom_radius = 1.25
	cyl.height = 2.4
	cyl.radial_segments = 14
	tank.mesh = cyl
	tank.material_override = Comic.material(Color(0.55, 0.36, 0.24), true, false, 0.05)
	tank.position = Vector3(0, 3.25, 0)
	tower.add_child(tank)
	var cone := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 1.35
	cm.height = 0.9
	cm.radial_segments = 14
	cone.mesh = cm
	cone.material_override = Comic.material(Color(0.38, 0.26, 0.2), true, false, 0.05)
	cone.position = Vector3(0, 4.9, 0)
	tower.add_child(cone)


## A big glowing ad screen on the front of a tall building, Midtown style. It hangs on an
## upper floor and falls with it.
func _wall_screen(rng: RandomNumberGenerator) -> void:
	const SCREENS := [
		["ZAP! COLA", Color(0.95, 0.2, 0.25)], ["CAPY KART", Color(0.2, 0.65, 0.95)], ["DRINK MANA", Color(0.55, 0.25, 0.9)],
		["HERO INSURANCE", Color(0.15, 0.7, 0.45)], ["TOP HERO?", Color(1.0, 0.75, 0.1)], ["MUTANT NEWS 24", Color(0.95, 0.35, 0.15)],
	]
	var ad: Array = SCREENS[rng.randi_range(0, SCREENS.size() - 1)]
	var fi := clampi(floors.size() - 3, 2, floors.size() - 1)
	var f := floors[fi]
	var holder := Node3D.new()
	f.add_child(holder)
	holder.position = Vector3(0, -floor_h * 0.5 + FLOOR_H * 0.8, front_dir.z * (f.size.z * 0.5 + 0.35))
	holder.rotation.y = 0.0 if front_dir.z > 0.0 else PI
	var w := f.size.x * 0.8
	Comic.merged(holder, [
		{"size": Vector3(w + 0.4, FLOOR_H * 1.6 + 0.4, 0.3), "pos": Vector3(0, 0, -0.1), "color": Comic.INK},
		{"size": Vector3(w, FLOOR_H * 1.6, 0.2), "pos": Vector3(0, 0, 0.05), "color": ad[1], "glow": 0.8},
	])
	var label := Label3D.new()
	label.text = ad[0]
	label.font = Comic.font()
	label.font_size = 128
	label.outline_size = 24
	label.outline_modulate = Comic.INK
	label.pixel_size = minf(0.025, w / maxf(1.0, ad[0].length()) / 75.0)
	label.position = Vector3(0, 0, 0.2)
	holder.add_child(label)


## A rooftop billboard with an in-world ad (a few Tiny Mana easter eggs among them).
func _billboard(rng: RandomNumberGenerator) -> void:
	const ADS := [
		["ZAP! COLA", Color(0.9, 0.15, 0.15)], ["CAPY KART", Color(0.2, 0.6, 0.9)], ["DRINK MANA", Color(0.45, 0.2, 0.75)],
		["BATTLE MAGE", Color(0.25, 0.2, 0.55)], ["SIEGE INFINITY", Color(0.55, 0.15, 0.1)], ["HERO INSURANCE", Color(0.15, 0.5, 0.35)],
	]
	var ad: Array = ADS[rng.randi_range(0, ADS.size() - 1)]
	var board := Node3D.new()
	var rp := RoofProp.new()
	_roof.add_child(rp)
	rp.add_child(board)
	rp.setup(self, board, Vector3(minf(top_size.x * 0.8, 9.0), 5.6, 0.8), false)
	roof_props.append(rp)
	rp.position = Vector3(0, 0.35, 0)
	board.rotation.y = 0.0 if front_dir.z > 0.0 else PI
	var w := minf(top_size.x * 0.8, 9.0)
	Comic.merged(board, [
		{"size": Vector3(0.2, 3.0, 0.2), "pos": Vector3(-w * 0.35, 1.5, 0), "color": Color(0.25, 0.25, 0.3)},
		{"size": Vector3(0.2, 3.0, 0.2), "pos": Vector3(w * 0.35, 1.5, 0), "color": Color(0.25, 0.25, 0.3)},
		{"size": Vector3(w, 2.6, 0.25), "pos": Vector3(0, 4.2, 0), "color": ad[1]},
		{"size": Vector3(w + 0.2, 0.18, 0.4), "pos": Vector3(0, 2.85, 0.1), "color": Color(0.2, 0.2, 0.24)},
	])
	var label := Label3D.new()
	label.text = ad[0]
	label.font = Comic.font()
	label.font_size = 160
	label.pixel_size = 0.01
	label.outline_size = 28
	label.outline_modulate = Comic.INK
	label.modulate = Color(1.0, 0.9, 0.3)
	label.position = Vector3(0, 4.2, 0.14)
	label.width = w * 90.0
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	board.add_child(label)


func _build_rubble() -> void:
	_rubble = StaticBody3D.new()
	_rubble.collision_layer = Combat.WORLD
	add_child(_rubble)
	var cs := CollisionShape3D.new()
	_rubble_shape = BoxShape3D.new()
	_rubble_shape.size = Vector3(footprint.x + 2.0, 0.1, footprint.y + 2.0)
	cs.shape = _rubble_shape
	_rubble.add_child(cs)
	_rubble_mesh = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1, 1, 1)
	_rubble_mesh.mesh = bm
	_rubble_mesh.material_override = Comic.material(base_color.darkened(0.45))
	_rubble.add_child(_rubble_mesh)
	_rubble.visible = false
	cs.disabled = true


func _update_rubble() -> void:
	var amount := mini(_rubble_shown, _rubble_amount)
	var h := clampf(0.6 + amount * 0.45, 0.0, 3.2)
	var on := amount > 0
	_rubble.visible = on
	for c in _rubble.get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).set_deferred("disabled", not on)
	_rubble_shape.size = Vector3(footprint.x + 2.0, h, footprint.y + 2.0)
	_rubble.position.y = h * 0.5
	_rubble_mesh.scale = Vector3(footprint.x + 2.0, h, footprint.y + 2.0)
	_rubble_mesh.rotation.y = 0.04 * amount


func intact_floors() -> int:
	var n := 0
	for f in floors:
		if f.state < 3:
			n += 1
	return n


## Knocks a few blocks out without the usual cost (falling roofs, old damage).
func scar(i: int, blocks: int, point: Vector3) -> void:
	var f := floors[i]
	if f.state >= 3:
		return
	var per := f.max_hp / maxf(1.0, 200.0)
	f.apply_hp(maxf(f.max_hp * 0.05, f.hp - per * blocks * 1.5))
	f.crumble_to_hp(point, null, 3)
	changed.emit()


## Old damage from an earlier day: floors from `i` up are gone, no drama.
func ruin_from(i: int) -> void:
	for k in range(i, floors.size()):
		var f := floors[k]
		if f.state < 3:
			f.set_destroyed(true)
			f.set_meta("doomed", true)
			_rubble_amount += 1
	_drop_proxy()
	_rubble_shown = _rubble_amount
	_roof.visible = false
	_set_roof_solid(false)
	_update_rubble()


func _set_roof_solid(on: bool) -> void:
	for r in roof_props:
		if is_instance_valid(r) and not r.broken:
			r.collision_layer = Combat.PROPS if on else 0


## From far away a building is one simple mesh instead of dozens. The first scratch
## switches it back to the real thing for good.
const NEAR := 95.0
var _proxy: MeshInstance3D


func make_proxy() -> void:
	var shell: Array = []
	for f in floors:
		shell.append({"size": f.size, "pos": f.position, "color": f.base_color})
	var all := Comic.merged_arrays(shell)
	for f in floors:
		for c in f.get_children():
			_add_raw(all, c, f.transform)
	for c in _roof.get_children():
		_add_raw(all, c, _roof.transform)
	all[Mesh.ARRAY_INDEX] = Comic.box_triangles((all[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 24)
	_proxy = MeshInstance3D.new()
	_proxy.mesh = Comic.mesh_from(all)
	_proxy.material_override = Comic.merged_material(false)
	_proxy.visibility_range_begin = NEAR
	_proxy.visibility_range_begin_margin = 6.0
	for f in floors:
		Comic.only_near(f, NEAR)
	Comic.only_near(_roof, NEAR)
	add_child(_proxy)
	changed.connect(_drop_proxy)


static func _add_raw(all: Array, c: Node, at: Transform3D) -> void:
	if not c.has_meta("raw"):
		return
	var raw: Array = c.get_meta("raw")
	c.remove_meta("raw")
	var vs: PackedVector3Array = all[Mesh.ARRAY_VERTEX]
	all[Mesh.ARRAY_VERTEX] = null
	vs.append_array(at * (raw[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	all[Mesh.ARRAY_VERTEX] = vs
	for k in [Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_COLOR, Mesh.ARRAY_CUSTOM0]:
		# Let go of it first, or every addition copies the whole thing.
		var v: Variant = all[k]
		all[k] = null
		v.append_array(raw[k])
		all[k] = v


func _drop_proxy() -> void:
	if _proxy == null:
		return
	_proxy.queue_free()
	_proxy = null
	for f in floors:
		Comic.only_near(f, 0.0)
	Comic.only_near(_roof, 0.0)


## People caught under a collapse: some get trapped in the rubble until somebody digs.
func _bury(by_hero: bool) -> void:
	var caught := 0
	for c in get_tree().get_nodes_in_group("civilians"):
		var civ := c as Civilian
		if civ == null or civ.trapped or civ.saved or caught >= 4:
			continue
		var d := (civ.global_position - global_position).abs()
		if d.x < footprint.x * 0.5 + 4.0 and d.z < footprint.y * 0.5 + 4.0:
			civ.bury(by_hero)
			caught += 1


func damage_floor(i: int, dmg: float, point: Vector3, by_hero := false, source: Variant = null) -> void:
	var f := floors[i]
	if f.state >= 3:
		return
	# A building with floors already down is weakened: everything hits it harder.
	if intact_floors() < floors.size() and not Net.applying:
		dmg *= 1.5
	# In co-op the host speaks for everyone who isn't a player.
	if not by_hero and Net.client() and not Net.applying:
		return
	if not by_hero:
		dmg *= TOUGH
	Net.floor_hit(self, i, dmg, point)
	var before := f.hp
	f.apply_hp(f.hp - dmg)
	var src: Object = source if is_instance_valid(source) else null
	var blocks := f.crumble_to_hp(point, src)
	if blocks > 0:
		Sound.at("crumble", point)
		if not by_hero or randf() < 0.5:
			Sound.at("glass", point)
	if blocks >= 4:
		Comic.burst(get_tree(), point, Color(0.66, 0.63, 0.66), mini(8 + blocks, 19), 5.0, 0.5, 0.7)
		if randf() < 0.35:
			Comic.sfx(get_tree(), point + Vector3.UP, ["CRUMBLE!", "KRAK!", "KRUNCH!", "CHUNK!"].pick_random(), Color(0.95, 0.9, 0.85), 80)
	if by_hero:
		# Chipping a building costs a little; knocking it down costs a lot (see collapse_from).
		var lost := before - f.hp
		Game.cause_damage(int(lost * 115.0), lost * 0.009, point, "wall", f)
	if f.state >= 3:
		collapse_from(i, point, by_hero)
	changed.emit()


## Seconds between floors in a collapse: the stack pancakes down one floor at a time.
const COLLAPSE_STEP := 0.55


## Everything from floor i up is doomed. The floors go one at a time from the bottom:
## each crumbles into dust and the stack above (roof included) drops into its place.
func collapse_from(i: int, point: Vector3, by_hero := false) -> void:
	var lost := 0
	for k in range(i, floors.size()):
		var f := floors[k]
		if f.get_meta("doomed", false) or not f.visible:
			continue
		f.set_meta("doomed", true)
		lost += 1
		f.state = 3
		f.hp = 0.0
	if lost == 0:
		return
	_rubble_amount += lost
	Game.bump("floors_lost", lost)
	if by_hero:
		# Every floor you brought down is owed until it's rebuilt.
		var n := 0
		for k in range(i, floors.size()):
			var fk := floors[k]
			if fk.get_meta("doomed", false) and not fk.has_meta("counted"):
				fk.set_meta("counted", true)
				Game.cause_damage(150000, 2.0 if n < 7 else 0.0, point, "floor", fk)
				n += 1
	floors_lost.emit(lost)
	Sound.at("collapse", floors[mini(i, floors.size() - 1)].global_position)
	_bury(by_hero)
	for r in roof_props:
		if is_instance_valid(r) and not r.broken and randf() < 0.6:
			r.knock_off(Vector3.ZERO, null)
	Comic.sfx(get_tree(), point + Vector3.UP * 2.0, ["KRAKOOM!", "CRUNCH!", "KRASH!"].pick_random(), Color(1.0, 0.6, 0.15), 160)
	_collapse_gen += 1
	_cascade(_collapse_gen)


func _cascade(gen: int) -> void:
	var shown_rubble := _rubble_shown
	while true:
		if gen != _collapse_gen or not is_inside_tree():
			return
		# The lowest doomed floor still standing crumbles.
		var j := -1
		for k in floors.size():
			if floors[k].state >= 3 and floors[k].visible:
				j = k
				break
		if j < 0:
			break
		var f := floors[j]
		for c in f.get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).set_deferred("disabled", true)
		var dust := f.global_position + Vector3.UP * floor_h * 0.5
		Comic.burst(get_tree(), dust, base_color.darkened(0.3), 18, 7.0, 0.7, 0.9)
		Comic.burst(get_tree(), dust, Color(0.55, 0.5, 0.6), 12, 4.0, 1.1, 1.2)
		for q in 7:
			var side := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
			Debris.throw(f.global_position + side * footprint.x * 0.5, side * randf_range(4.0, 10.0) + Vector3.UP * randf_range(1.0, 5.0), base_color.lerp(Color(0.6, 0.58, 0.6), 0.5), randf_range(0.6, 1.3), null)
		if randf() < 0.45:
			Comic.sfx(get_tree(), dust + Vector3.UP * 2.0, ["KRAK!", "CRUNCH!", "RRUMBLE…", "KRASH!"].pick_random(), Color(1.0, 0.65, 0.2), 110)
		var tw := f.create_tween()
		tw.tween_property(f, "scale", Vector3(1.04, 0.05, 1.04), COLLAPSE_STEP * 0.6).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.tween_callback(_finish_fall.bind(f, j))
		# Everything above sinks one floor, wobbling a little more each time.
		var above: Array[Node3D] = []
		for k in range(j + 1, floors.size()):
			if floors[k].visible:
				above.append(floors[k])
		if _roof.visible:
			above.append(_roof)
		var tilt := Vector3(randf_range(-0.025, 0.025), 0.0, randf_range(-0.025, 0.025))
		for n in above:
			var st := n.create_tween()
			st.tween_property(n, "position:y", n.position.y - floor_h, COLLAPSE_STEP * 0.85).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			st.parallel().tween_property(n, "rotation", n.rotation + tilt, COLLAPSE_STEP * 0.85)
		shown_rubble += 1
		_rubble_shown = mini(shown_rubble, _rubble_amount)
		_update_rubble()
		await get_tree().create_timer(COLLAPSE_STEP).timeout
	if gen == _collapse_gen and intact_floors() < floors.size() and _top_gone():
		_roof.visible = false
	_rubble_shown = _rubble_amount
	_update_rubble()


func _top_gone() -> bool:
	return floors[floors.size() - 1].state >= 3


## Ends any collapse in progress at once (before repairs move floors around).
func _settle() -> void:
	_collapse_gen += 1
	for k in floors.size():
		var f := floors[k]
		if f.state >= 3:
			_finish_fall(f, k)
		else:
			f.position.y = _rest_y[k]
			f.rotation = Vector3.ZERO
	if _top_gone():
		_roof.visible = false
	_roof.position.y = floor_h * floors.size()
	_roof.rotation = Vector3.ZERO
	_rubble_shown = _rubble_amount


func _finish_fall(f: FloorChunk, k: int) -> void:
	f.visible = false
	f.scale = Vector3.ONE
	f.position.y = _rest_y[k]
	f.rotation = Vector3.ZERO
	for c in f.get_children():
		if c is CollisionShape3D:
			(c as CollisionShape3D).set_deferred("disabled", true)


func needs_repair() -> bool:
	for f in floors:
		if f.state > 0:
			return true
	return false


func damage_fraction() -> float:
	var total := 0.0
	for f in floors:
		total += 1.0 - f.hp / f.max_hp
	return total / maxf(1.0, floors.size())


## Rebuilds the lowest destroyed floor, or patches the most damaged one.
## Returns "rebuilt", "patched" or "" when nothing is left to fix.
func repair_step() -> String:
	Net.repaired(self)
	_settle()
	for k in floors.size():
		var f := floors[k]
		if f.state >= 3:
			f.set_destroyed(false)
			f.set_meta("doomed", false)
			f.remove_meta("counted")
			Game.repair_blame(f, f.global_position)
			f.position.y = _rest_y[k]
			f.rotation = Vector3.ZERO
			f.scale = Vector3(1.0, 0.05, 1.0)
			var tw := f.create_tween()
			tw.tween_property(f, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			_rubble_amount = maxi(0, _rubble_amount - 1)
			_update_rubble()
			if intact_floors() == floors.size():
				_roof.visible = true
				for r in roof_props:
					r.restore()
				_roof.position.y = floor_h * floors.size()
			Comic.burst(get_tree(), f.global_position, Color(1.0, 0.85, 0.2), 16, 5.0, 0.4, 0.6)
			changed.emit()
			return "rebuilt"
	var worst: FloorChunk = null
	for f in floors:
		if f.state > 0 and (worst == null or f.hp < worst.hp):
			worst = f
	if worst:
		worst.set_destroyed(false)
		if worst.index == floors.size() - 1:
			for r in roof_props:
				r.restore()
		Game.repair_blame(worst, worst.global_position)
		Comic.burst(get_tree(), worst.global_position, Color(0.6, 1.0, 0.6), 12, 4.0, 0.35, 0.5)
		changed.emit()
		return "patched"
	return ""


## Where heroes stand to repair: on the sidewalk in front of the building.
func site_position() -> Vector3:
	return global_position + front_dir * (footprint.y * 0.5 + 2.2)
