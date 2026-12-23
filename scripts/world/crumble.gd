class_name Crumble
extends Node3D
## Turns one floor of a building into breakable concrete. The walls become a grid of small
## blocks (under a meter, smaller than Minecraft's). Hits knock blocks out near the point of
## impact, so you punch holes instead of deleting floors, and you can see (and fly) inside.
## The original meshes stay: a small mask texture tells the shaders which blocks are gone.

const THICK := 0.5
## With fewer blocks than this standing, the floor can't hold the building up.
const HOLDS := 0.42

var floor_ref: FloorChunk
var half := Vector3.ONE
var cell := 0.85
var cols := [1, 1]
var rows := 1
var total := 0
var standing := 0
## 0 standing, 1 standing with its glass gone, 2 gone. Faces in order +x, -x, +z, -z.
var grid := PackedByteArray()
var _img: Image
var _tex: ImageTexture
var _rim: MultiMeshInstance3D
var _bodies: Array[CollisionShape3D] = []
var _rng := RandomNumberGenerator.new()
var _start: Array[int] = []
static var _unit: Mesh


func setup(f: FloorChunk) -> void:
	floor_ref = f
	half = f.size * 0.5
	cell = 0.85 if f.size.y < 5.0 else 1.25
	cols = [maxi(3, int(round(f.size.z / cell))), maxi(3, int(round(f.size.x / cell)))]
	rows = maxi(3, int(round(f.size.y / cell)))
	_rng.seed = hash(f.global_position)
	for k in 4:
		_start.append(total)
		total += int(cols[k / 2]) * rows
	standing = total
	grid.resize(total)
	_img = Image.create(maxi(cols[0], cols[1]), rows * 4, false, Image.FORMAT_R8)
	_tex = ImageTexture.create_from_image(_img)
	_mask_material(f.mesh, half)
	for c in f.get_children():
		if c is MeshInstance3D and c != f.mesh:
			c.material_override = (c.material_override as ShaderMaterial).duplicate(false)
			_mask_material(c, half)
	_inside()
	_rim = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	if _unit == null:
		var holder := Node3D.new()
		_unit = Comic.merged(holder, [{"size": Vector3.ONE, "pos": Vector3.ZERO, "color": Color.WHITE}], false).mesh
		holder.free()
	mm.mesh = _unit
	_rim.multimesh = mm
	_rim.material_override = Comic.merged_material(false)
	add_child(_rim)


func _mask_material(mi: MeshInstance3D, h: Vector3) -> void:
	var m := mi.material_override as ShaderMaterial
	if m.next_pass:
		m.next_pass = m.next_pass.duplicate(false)
	for s in [m, m.next_pass]:
		if s:
			s.set_shader_parameter("masked", true)
			s.set_shader_parameter("mask", _tex)
			s.set_shader_parameter("mask_half", h)
			s.set_shader_parameter("mask_dim", Vector3(cols[1], cols[0], rows))


## What you see through the hole: wallpaper, floorboards and somebody's furniture.
func _inside() -> void:
	var h := half - Vector3(THICK, 0.16, THICK)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = h * 2.0
	bm.flip_faces = true
	mi.mesh = bm
	var paper: Color = [Color(0.75, 0.62, 0.5), Color(0.55, 0.68, 0.66), Color(0.78, 0.55, 0.55), Color(0.66, 0.66, 0.5), Color(0.6, 0.58, 0.74)][_rng.randi_range(0, 4)]
	mi.material_override = Comic.material(paper, false).duplicate(false)
	_mask_material(mi, h)
	add_child(mi)
	var pieces: Array = [{"size": Vector3(h.x * 2.0 - 0.1, 0.06, h.z * 2.0 - 0.1), "pos": Vector3(0, -h.y + 0.04, 0), "color": Color(0.66, 0.54, 0.4)}]
	var wood := Color(0.5, 0.34, 0.2)
	var n := clampi(int(h.x * h.z / 5.0), 4, 14)
	for k in n:
		var p := Vector3(_rng.randf_range(-h.x + 1.3, h.x - 1.3), -h.y + 0.07, _rng.randf_range(-h.z + 1.3, h.z - 1.3))
		var c := Color.from_hsv(_rng.randf(), 0.5, 0.75)
		match _rng.randi_range(0, 4):
			0:
				pieces.append({"size": Vector3(1.6, 0.1, 0.8), "pos": p + Vector3(0, 0.8, 0), "color": wood})
				for sx in [-0.7, 0.7]:
					pieces.append({"size": Vector3(0.1, 0.8, 0.7), "pos": p + Vector3(sx, 0.4, 0), "color": wood.darkened(0.3)})
				pieces.append({"size": Vector3(0.7, 0.45, 0.08), "pos": p + Vector3(0, 1.15, -0.1), "color": Color(0.5, 0.8, 1.0), "glow": 0.6})
			1:
				pieces.append({"size": Vector3(2.0, 0.45, 0.9), "pos": p + Vector3(0, 0.3, 0), "color": c})
				pieces.append({"size": Vector3(2.0, 0.6, 0.25), "pos": p + Vector3(0, 0.7, -0.4), "color": c.darkened(0.15)})
			2:
				pieces.append({"size": Vector3(1.4, 0.4, 2.0), "pos": p + Vector3(0, 0.3, 0), "color": Color(0.92, 0.9, 0.86)})
				pieces.append({"size": Vector3(1.42, 0.12, 1.3), "pos": p + Vector3(0, 0.52, 0.35), "color": c})
			3:
				pieces.append({"size": Vector3(1.2, 1.9, 0.4), "pos": p + Vector3(0, 0.95, 0), "color": wood.darkened(0.2)})
				for q in 3:
					pieces.append({"size": Vector3(1.0, 0.3, 0.44), "pos": p + Vector3(0, 0.45 + q * 0.55, 0.02), "color": Color.from_hsv(_rng.randf(), 0.55, 0.8)})
			4:
				pieces.append({"size": Vector3(0.45, 0.5, 0.45), "pos": p + Vector3(0, 0.25, 0), "color": Color(0.75, 0.4, 0.28)})
				pieces.append({"size": Vector3(0.8, 0.9, 0.8), "pos": p + Vector3(0, 0.95, 0), "color": Color(0.3, 0.6, 0.32), "rot": Vector3(0, 0.6, 0)})
	Comic.merged(self, pieces, false)
	if Gfx.lights():
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.82, 0.6)
		l.light_energy = 1.2
		l.omni_range = maxf(h.x, h.z) * 1.3
		l.distance_fade_enabled = true
		l.distance_fade_begin = 55.0
		l.distance_fade_length = 20.0
		add_child(l)


# --- The grid ---------------------------------------------------------------------

func _i(face: int, c: int, r: int) -> int:
	return _start[face] + r * int(cols[face / 2]) + c


## Middle of a block, on the outer surface of the wall.
func _pos(face: int, c: int, r: int) -> Vector3:
	var n: int = cols[face / 2]
	var y := -half.y + (r + 0.5) * half.y * 2.0 / rows
	if face < 2:
		return Vector3(half.x if face == 0 else -half.x, y, -half.z + (c + 0.5) * half.z * 2.0 / n)
	return Vector3(-half.x + (c + 0.5) * half.x * 2.0 / n, y, half.z if face == 2 else -half.z)


func _gone(face: int, c: int, r: int) -> bool:
	if c < 0 or r < 0 or c >= int(cols[face / 2]) or r >= rows:
		return false
	return grid[_i(face, c, r)] == 2


## Knocks out `count` blocks nearest to a point (in this floor's space). Returns where they were.
func knock_out(count: int, at: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if count <= 0:
		return out
	var near: Array = []
	for face in 4:
		for r in rows:
			for c in int(cols[face / 2]):
				var id := _i(face, c, r)
				if grid[id] < 2:
					near.append(Vector2(_pos(face, c, r).distance_to(at) + _rng.randf() * cell * 0.9, id))
	near.sort()
	var reach := 0.0
	for k in mini(count, near.size()):
		var id := int(near[k].y)
		grid[id] = 2
		standing -= 1
		reach = near[k].x
		out.append(_pos_of(id))
	# Blocks left hanging in the air fall too.
	for face in 4:
		for r in range(1, rows):
			for c in int(cols[face / 2]):
				var id := _i(face, c, r)
				if grid[id] < 2 and _gone(face, c, r - 1) and (_gone(face, c - 1, r) or c == 0) and (_gone(face, c + 1, r) or c == int(cols[face / 2]) - 1):
					grid[id] = 2
					standing -= 1
					out.append(_pos(face, c, r))
	# The shock takes out the glass a little further than the wall.
	for v in near:
		if v.x > reach + 1.7:
			break
		if grid[int(v.y)] == 0:
			grid[int(v.y)] = 1
	refresh()
	return out


func _pos_of(id: int) -> Vector3:
	var face := 3
	while id < _start[face]:
		face -= 1
	var k := id - _start[face]
	var n: int = cols[face / 2]
	return _pos(face, k % n, k / n)


func refresh() -> void:
	for face in 4:
		for r in rows:
			for c in int(cols[face / 2]):
				var g := grid[_i(face, c, r)]
				_img.set_pixel(c, face * rows + r, Color(g * 0.5, 0, 0))
	_tex.update(_img)
	_rebuild_rim()
	_rebuild_walls()


## Raw concrete, half-blocks and bent rebar around every hole.
func _rebuild_rim() -> void:
	var xf: Array[Transform3D] = []
	var col: Array[Color] = []
	var gray := Color(0.56, 0.54, 0.56).lerp(floor_ref.base_color, 0.2)
	for face in 4:
		var n: int = cols[face / 2]
		var out := Vector3(1 if face == 0 else -1, 0, 0) if face < 2 else Vector3(0, 0, 1 if face == 2 else -1)
		var along := Vector3(0, 0, 1) if face < 2 else Vector3(1, 0, 0)
		var w := (half.z if face < 2 else half.x) * 2.0 / n
		var h := half.y * 2.0 / rows
		for r in rows:
			for c in n:
				var gone := _gone(face, c, r)
				var p := _pos(face, c, r)
				var q := hash(_i(face, c, r) * 7 + face)
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if gone:
						# A smaller chunk still clinging to the edge.
						var nb_in: bool = c + d.x >= 0 and c + d.x < n and r + d.y >= 0 and r + d.y < rows
						if nb_in and not _gone(face, c + d.x, r + d.y) and (q >> (absi(d.x) * 2 + d.y + 2)) % 5 < 2:
							var s := 0.3 + (q % 7) * 0.035
							var sz := (along * w + Vector3.UP * h) * s + out.abs() * THICK * 0.7
							xf.append(Transform3D(Basis.from_scale(sz), p - out * THICK * 0.55 + (along * d.x * w + Vector3.UP * d.y * h) * (0.5 - s * 0.5)))
							col.append(gray.darkened(0.08 + (q % 5) * 0.03).srgb_to_linear())
							if q % 3 == 0:
								var bar := (along.abs() if d.x != 0 else Vector3.UP) * w * 0.95 + Vector3.ONE * 0.05
								xf.append(Transform3D(Basis.from_euler(Vector3((q % 9 - 4) * 0.05, (q % 5 - 2) * 0.06, 0)) * Basis.from_scale(bar), p - out * THICK * 0.5 + (along * d.x * w + Vector3.UP * d.y * h) * 0.1))
								col.append(Color(0.5, 0.25, 0.14).srgb_to_linear())
					elif _gone(face, c + d.x, r + d.y):
						xf.append(Transform3D(Basis.from_scale(along * w + Vector3.UP * h + out.abs() * (THICK - 0.03)), p - out * (THICK * 0.5 + 0.02)))
						col.append(gray.darkened((q % 6) * 0.03).srgb_to_linear())
						break
	var mm := _rim.multimesh
	mm.instance_count = 0
	mm.instance_count = xf.size()
	for k in xf.size():
		mm.set_instance_transform(k, xf[k])
		mm.set_instance_color(k, col[k])


## Solid where there's wall, open where there isn't: big enough holes let you fly in.
func _rebuild_walls() -> void:
	for b in _bodies:
		floor_ref.remove_child(b)
		b.queue_free()
	_bodies.clear()
	_solid(Vector3(half.x * 2.0, 0.3, half.z * 2.0), Vector3(0, -half.y + 0.15, 0))
	_solid(Vector3(half.x * 2.0, 0.2, half.z * 2.0), Vector3(0, half.y - 0.1, 0))
	for face in 4:
		var n: int = cols[face / 2]
		var w := (half.z if face < 2 else half.x) * 2.0 / n
		var h := half.y * 2.0 / rows
		var along := Vector3(0, 0, 1) if face < 2 else Vector3(1, 0, 0)
		var out := Vector3(1 if face == 0 else -1, 0, 0) if face < 2 else Vector3(0, 0, 1 if face == 2 else -1)
		var c := 0
		while c < n:
			# Columns that look the same share their boxes.
			var e := c + 1
			while e < n and _same(face, c, e):
				e += 1
			var r := 0
			while r < rows:
				if _gone(face, c, r):
					r += 1
					continue
				var t := r + 1
				while t < rows and not _gone(face, c, t):
					t += 1
				var a := _pos(face, c, r)
				var b := _pos(face, e - 1, t - 1)
				_solid(along * w * (e - c) + Vector3.UP * h * (t - r) + out.abs() * THICK, (a + b) * 0.5 - out * THICK * 0.5)
				r = t
			c = e
	for c in floor_ref.get_children():
		if c is CollisionShape3D and not _bodies.has(c):
			(c as CollisionShape3D).set_deferred("disabled", true)


func _same(face: int, a: int, b: int) -> bool:
	for r in rows:
		if _gone(face, a, r) != _gone(face, b, r):
			return false
	return true


func _solid(size: Vector3, at: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = at
	floor_ref.add_child(cs)
	_bodies.append(cs)


func fraction() -> float:
	return float(standing) / maxf(1.0, total)


## Good as new: the floor goes back to its plain solid self.
func clear() -> void:
	for b in _bodies:
		floor_ref.remove_child(b)
		b.queue_free()
	_bodies.clear()
	for c in floor_ref.get_children():
		if c is MeshInstance3D:
			var m := c.material_override as ShaderMaterial
			m.set_shader_parameter("masked", false)
			if m.next_pass:
				(m.next_pass as ShaderMaterial).set_shader_parameter("masked", false)
	queue_free()
