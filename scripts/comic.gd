class_name Comic
extends RefCounted
## The comic-book look: cel shading with halftone dots in the shadows, ink outlines,
## and pop-up sound-effect lettering. Every mesh in the game gets its material here.

const INK := Color(0.05, 0.04, 0.08)

const TOON_SHADER := """
shader_type spatial;
render_mode specular_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float dot_scale = 5.0;
uniform bool use_vertex_color = false;
// 0 plain, 1 brick wall, 2 pavement slabs, 3 grass, 4 planks
uniform int surface = 0;
uniform bool masked = false;
uniform sampler2D mask : filter_nearest, repeat_disable;
uniform vec3 mask_half = vec3(1.0);
uniform vec3 mask_dim = vec3(1.0);

// Which block of the wall is this, and is it still there? 0 yes, 0.5 its glass is gone, 1 gone.
float block_state(vec3 p) {
	bool side = abs(p.x) / mask_half.x > abs(p.z) / mask_half.z;
	float along = side ? p.z / mask_half.z : p.x / mask_half.x;
	int n = int(side ? mask_dim.y : mask_dim.x);
	int rows = int(mask_dim.z);
	int face = side ? (p.x > 0.0 ? 0 : 1) : (p.z > 0.0 ? 2 : 3);
	int c = clamp(int((along * 0.5 + 0.5) * float(n)), 0, n - 1);
	int r = clamp(int((p.y / mask_half.y * 0.5 + 0.5) * float(rows)), 0, rows - 1);
	return texelFetch(mask, ivec2(c, face * rows + r), 0).r;
}

varying float glow;
varying float dist;
varying vec3 op;
varying vec3 on;
varying vec3 wp;
varying flat float seed;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	glow = use_vertex_color ? CUSTOM0.w : 0.0;
	seed = use_vertex_color ? hash((MODEL_MATRIX * vec4(CUSTOM0.xyz, 1.0)).xz + (MODEL_MATRIX * vec4(CUSTOM0.xyz, 1.0)).y * 3.7) : 0.0;
	op = VERTEX;
	on = NORMAL;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

// A window: a lit room (back wall, ceiling light, blinds, someone's furniture) seen with a
// little depth, or dark glass that mirrors the evening sky.
vec3 room(vec2 uv, vec3 tint, float lit, vec3 view, vec3 n, vec3 up, out vec3 glowing) {
	vec3 side = normalize(cross(up, n));
	float vn = max(dot(view, n), 0.25);
	vec2 par = vec2(dot(view, side), dot(view, up)) / vn;
	vec2 q = uv - par * 0.16;
	float fres = pow(1.0 - clamp(dot(view, n), 0.0, 1.0), 3.0);
	vec3 sky = mix(vec3(0.75, 0.4, 0.42), vec3(0.2, 0.17, 0.4), smoothstep(0.1, 0.9, uv.y + seed * 0.3));
	float streak = smoothstep(0.48, 0.5, fract(uv.x * 0.7 + uv.y * 0.55 + seed)) * (1.0 - smoothstep(0.62, 0.64, fract(uv.x * 0.7 + uv.y * 0.55 + seed)));
	if (lit < 0.5) {
		glowing = sky * (0.05 + 0.3 * fres);
		return mix(tint * 0.55, sky, 0.22 + 0.3 * streak + 0.3 * fres);
	}
	vec3 warm = mix(tint, vec3(1.0, 0.74, 0.42), 0.3 + 0.45 * fract(seed * 7.0));
	float inside = step(0.1, q.x) * step(q.x, 0.9) * step(0.12, q.y) * step(q.y, 0.9);
	vec3 c = warm * mix(0.62, 0.9, inside);
	c += warm * (1.0 - smoothstep(0.0, 0.32, length((q - vec2(0.5, 0.92)) * vec2(0.8, 1.3)))) * 0.7;
	// Desks, plants and people as flat silhouettes.
	float k = fract(seed * 31.0);
	float shape = step(q.y, 0.24) * step(k * 0.4, q.x) * step(q.x, k * 0.4 + 0.45);
	if (k > 0.72) {
		vec2 hp = q - vec2(0.3 + 0.4 * fract(seed * 13.0), 0.5);
		shape = max(shape, step(length(hp), 0.09));
		shape = max(shape, step(abs(hp.x), 0.13) * step(hp.y, -0.08));
	}
	c = mix(c, warm * 0.28, shape * 0.85);
	float drop = 1.0 - fract(seed * 19.0) * 0.6;
	float blind = step(drop, uv.y) * step(0.35, fract(seed * 5.0));
	c = mix(c, warm * (0.5 + 0.2 * step(0.5, fract(uv.y * 14.0))), blind);
	c = mix(c, sky + 0.15, streak * 0.14 + fres * 0.3);
	glowing = c * c * (0.42 + 0.4 * fract(seed * 3.0));
	return c * 0.42;
}

void fragment() {
	vec3 base = use_vertex_color ? COLOR.rgb : albedo.rgb;
	vec3 e = emission_color.rgb;
	float near = 1.0 - smoothstep(18.0, 75.0, dist);
	float hit = 0.0;
	if (masked && (use_vertex_color || abs(on.y) < 0.5)) {
		hit = block_state(op);
		if (hit > 0.75) {
			discard;
		}
	}
	if (glow > 5.0) {
		// Windows are marked with glow + 10 and carry their own 0..1 coordinates.
		vec3 g;
		if (hit > 0.25) {
			// Shattered: a dark hole with a few shards left in the frame.
			vec2 q = UV - 0.5;
			float a = (atan(q.y, q.x) / 6.2832 + 0.5) * 11.0 + seed * 5.0;
			float cutoff = mix(0.2 + 0.34 * hash(vec2(floor(a), seed)), 0.2 + 0.34 * hash(vec2(floor(a) + 1.0, seed)), step(0.5, fract(a)));
			float shard = step(cutoff + 0.16 * abs(fract(a) - 0.5), max(abs(q.x), abs(q.y)));
			base = mix(vec3(0.05, 0.04, 0.08), vec3(0.6, 0.8, 0.9), shard);
			g = base * 0.15;
		} else {
			base = room(UV, base, step(10.05, glow), VIEW, NORMAL, normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz), g);
		}
		e += g;
	} else {
		e += base * glow * 1.35;
		vec2 f = abs(on.x) > 0.5 ? op.zy : (abs(on.z) > 0.5 ? op.xy : op.xz);
		if (surface == 1 && abs(on.y) < 0.5) {
			vec2 b = f / vec2(0.85, 0.34);
			float row = floor(b.y);
			b.x += mod(row, 2.0) * 0.5;
			vec2 bf = fract(b);
			float line = 1.0 - step(0.05, bf.x) * step(0.12, bf.y);
			float tone = hash(vec2(floor(b.x), row));
			base *= 1.0 + ((tone - 0.5) * 0.17 - line * 0.17) * near;
			// Rain streaks and grime under the ledges.
			base *= 1.0 - 0.16 * smoothstep(0.45, 0.8, noise(vec2(f.x * 1.3, f.y * 0.22)));
		} else if (surface == 2) {
			vec2 s2 = fract(wp.xz / 2.0);
			float line = 1.0 - step(0.025, s2.x) * step(0.025, s2.y);
			base *= 1.0 + (hash(floor(wp.xz / 2.0)) - 0.5) * 0.14 * near - line * 0.28 * near;
			base *= 0.92 + 0.14 * noise(wp.xz * 0.35);
		} else if (surface == 3) {
			float t = noise(wp.xz * 0.5) * 0.6 + noise(wp.xz * 2.3) * 0.4;
			base *= t > 0.55 ? 1.14 : (t > 0.4 ? 1.0 : 0.87);
			base *= 1.0 + (hash(floor(wp.xz * vec2(9.0, 5.0))) - 0.5) * 0.22 * near;
		} else if (surface == 4) {
			float pl = wp.z / 0.6;
			base *= 1.0 + (hash(vec2(floor(pl), 3.0)) - 0.5) * 0.28 - step(fract(pl), 0.08) * 0.35;
		}
	}
	ALBEDO = base;
	EMISSION = e;
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = smoothstep(0.35, 0.65, ATTENUATION) * smoothstep(-0.02, 0.04, ndl);
		float band = mix(0.74, 1.06, smoothstep(0.52, 0.58, ndl));
		// Halftone dots in the shadow, sized in screen pixels like printed comics. They
		// melt away with distance so far buildings stay clean.
		vec2 cell = fract(FRAGCOORD.xy / dot_scale) - 0.5;
		float dots = step(length(cell), 0.32) * (1.0 - smoothstep(12.0, 50.0, dist));
		vec3 shade = vec3(0.34, 0.33, 0.5) - 0.05 * dots;
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(shade, vec3(band), lit);
	} else {
		float a = smoothstep(-0.1, 0.35, ndl) * ATTENUATION;
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * (smoothstep(0.03, 0.06, a) * 0.2 + smoothstep(0.14, 0.19, a) * 0.3 + a * 0.5);
	}
}
"""

const OUTLINE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;

uniform vec4 ink : source_color = vec4(0.05, 0.04, 0.08, 1.0);
uniform float thickness = 0.04;
uniform bool box_mode = false;
uniform bool merged_mode = false;
uniform bool masked = false;
uniform sampler2D mask : filter_nearest, repeat_disable;
uniform vec3 mask_half = vec3(1.0);
uniform vec3 mask_dim = vec3(1.0);

// Which block of the wall is this, and is it still there? 0 yes, 0.5 its glass is gone, 1 gone.
float block_state(vec3 p) {
	bool side = abs(p.x) / mask_half.x > abs(p.z) / mask_half.z;
	float along = side ? p.z / mask_half.z : p.x / mask_half.x;
	int n = int(side ? mask_dim.y : mask_dim.x);
	int rows = int(mask_dim.z);
	int face = side ? (p.x > 0.0 ? 0 : 1) : (p.z > 0.0 ? 2 : 3);
	int c = clamp(int((along * 0.5 + 0.5) * float(n)), 0, n - 1);
	int r = clamp(int((p.y / mask_half.y * 0.5 + 0.5) * float(rows)), 0, rows - 1);
	return texelFetch(mask, ivec2(c, face * rows + r), 0).r;
}
varying vec3 op;

void vertex() {
	op = VERTEX;
	if (merged_mode) {
		// Each merged box stores its own center, so the hull grows from that box's middle.
		VERTEX += sign(VERTEX - CUSTOM0.xyz) * thickness;
	} else if (box_mode) {
		VERTEX += sign(VERTEX) * thickness;
	} else {
		VERTEX += NORMAL * thickness;
	}
}

void fragment() {
	if (masked && block_state(op) > 0.75) {
		discard;
	}
	ALBEDO = ink.rgb;
}
"""

static var _toon: Shader
static var _outline: Shader
static var _cache := {}


static func material(color: Color, outline := true, box := true, thickness := 0.045, glow := Color.BLACK) -> ShaderMaterial:
	var key := "%s|%s|%s|%.3f|%s" % [color.to_html(), outline, box, thickness, glow.to_html()]
	if _cache.has(key):
		return _cache[key]
	if _toon == null:
		_toon = Shader.new()
		_toon.code = TOON_SHADER
		_outline = Shader.new()
		_outline.code = OUTLINE_SHADER
	var m := ShaderMaterial.new()
	m.shader = _toon
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("emission_color", glow)
	if outline:
		var o := ShaderMaterial.new()
		o.shader = _outline
		o.set_shader_parameter("thickness", thickness)
		o.set_shader_parameter("box_mode", box)
		m.next_pass = o
	_cache[key] = m
	return m


## A fresh (uncached) material, for things whose color changes, like damaged floors.
## A shallow copy: it shares the compiled shaders and the outline pass, and only its own
## parameters (the color) are separate. A deep copy would compile new shaders every time.
static func unique_material(color: Color, box := true, thickness := 0.06) -> ShaderMaterial:
	var m: ShaderMaterial = material(color, true, box, thickness).duplicate(false)
	return m


static func glow_material(color: Color) -> StandardMaterial3D:
	var key := "glow|" + color.to_html()
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if color.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cache[key] = m
	return m


static var _surfaces := {}


## Gives a mesh made by box() a surface: 1 brick, 2 pavement, 3 grass, 4 planks.
static func textured(mi: MeshInstance3D, surface: int) -> MeshInstance3D:
	var key := "%d|%d" % [mi.material_override.get_instance_id(), surface]
	if not _surfaces.has(key):
		var m: ShaderMaterial = (mi.material_override as ShaderMaterial).duplicate(false)
		m.set_shader_parameter("surface", surface)
		_surfaces[key] = m
	mi.material_override = _surfaces[key]
	return mi


static var _shaders := {}


## A material from one of the scenery shaders in assets/shaders.
static func scenery(shader: String, params := {}) -> ShaderMaterial:
	if not _shaders.has(shader):
		_shaders[shader] = load("res://assets/shaders/%s.gdshader" % shader)
	var m := ShaderMaterial.new()
	m.shader = _shaders[shader]
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


## A quick flash of real light: blasts and explosions light up the street around them.
static func flash(tree: SceneTree, pos: Vector3, color: Color, energy := 5.0, reach := 12.0, time := 0.3) -> void:
	if tree == null or tree.current_scene == null or not Gfx.lights():
		return
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.light_volumetric_fog_energy = 2.0
	tree.current_scene.add_child(l)
	l.global_position = pos + Vector3.UP * 0.8
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, time).set_ease(Tween.EASE_OUT)
	tw.tween_callback(l.queue_free)


static var _merged_mat: ShaderMaterial
static var _merged_flat: ShaderMaterial


## One material for every merged detail mesh: colors come from the vertices.
static func merged_material(outline := true) -> ShaderMaterial:
	if outline and _merged_mat:
		return _merged_mat
	if not outline and _merged_flat:
		return _merged_flat
	var base := material(Color.WHITE, false)
	var m: ShaderMaterial = base.duplicate()
	m.set_shader_parameter("use_vertex_color", true)
	if outline:
		var o := ShaderMaterial.new()
		o.shader = _outline
		o.set_shader_parameter("thickness", 0.035)
		o.set_shader_parameter("merged_mode", true)
		m.next_pass = o
		_merged_mat = m
	else:
		_merged_flat = m
	return m


## The 24 corners of a box (each face its own four), worked out once.
static var _cube_v := PackedVector3Array()
static var _cube_n := PackedVector3Array()
static var _cube_uv := PackedVector2Array()
static var _cube_i := PackedInt32Array()
## The same triangles for box after box, as long as anything has needed so far.
static var _many_i := PackedInt32Array()
## While a building goes up, its parts keep their raw numbers so the far-away version of it
## can be put together without asking the graphics card for them back.
static var keep_raw := false


static func _cube() -> void:
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)],
		[Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],
		[Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0)],
		[Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)],
		[Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var at := _cube_v.size()
		_cube_v.append_array([(n - u - v) * 0.5, (n - u + v) * 0.5, (n + u + v) * 0.5, (n + u - v) * 0.5])
		_cube_n.append_array([n, n, n, n])
		# Corner order of a face, as 0..1 across and up (upright faces have "up" as their u).
		_cube_uv.append_array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		for k in ([0, 2, 1, 0, 3, 2] if n.dot(u.cross(v)) < 0.0 else [0, 1, 2, 0, 2, 3]):
			_cube_i.append(at + k)


## Triangles for this many boxes in a row.
static func box_triangles(count: int) -> PackedInt32Array:
	if _cube_v.is_empty():
		_cube()
	var have := _many_i.size() / 36
	while have < count:
		for k in 36:
			_many_i.append(_cube_i[k] + have * 24)
		have += 1
	return _many_i.slice(0, count * 36)


static func mesh_from(arrays: Array) -> ArrayMesh:
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return am


## Builds many boxes as ONE mesh (one draw call), each with its own color, glow and ink
## outline. pieces: Array of {size: Vector3, pos: Vector3, color: Color, glow: float, rot: Vector3}.
static func merged(parent: Node3D, pieces: Array, outline := true) -> MeshInstance3D:
	if pieces.is_empty():
		return null
	var arrays := merged_arrays(pieces)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh_from(arrays)
	mi.material_override = merged_material(outline)
	if keep_raw:
		mi.set_meta("raw", arrays)
	parent.add_child(mi)
	return mi


static func merged_arrays(pieces: Array) -> Array:
	var tris := box_triangles(pieces.size())
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var uv := PackedVector2Array()
	var cols := PackedColorArray()
	var custom := PackedFloat32Array()
	var tint := PackedColorArray()
	tint.resize(24)
	var row := PackedFloat32Array()
	row.resize(96)
	for p in pieces:
		var center: Vector3 = p["pos"]
		if p.has("rot"):
			var basis := Basis.from_euler(p["rot"])
			vs.append_array(Transform3D(basis * Basis.from_scale(p["size"]), center) * _cube_v)
			ns.append_array(Transform3D(basis, Vector3.ZERO) * _cube_n)
		else:
			vs.append_array(Transform3D(Basis.from_scale(p["size"]), center) * _cube_v)
			ns.append_array(_cube_n)
		uv.append_array(_cube_uv)
		tint.fill((p["color"] as Color).srgb_to_linear())
		cols.append_array(tint)
		var g := float(p.get("glow", 0.0))
		for k in range(0, 96, 4):
			row[k] = center.x
			row[k + 1] = center.y
			row[k + 2] = center.z
			row[k + 3] = g
		custom.append_array(row)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = vs
	out[Mesh.ARRAY_NORMAL] = ns
	out[Mesh.ARRAY_TEX_UV] = uv
	out[Mesh.ARRAY_COLOR] = cols
	out[Mesh.ARRAY_CUSTOM0] = custom
	out[Mesh.ARRAY_INDEX] = tris
	return out


## Everything under a node stops drawing past a distance (small things nobody can see).
static func only_near(node: Node, dist: float) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).visibility_range_end = dist
		(node as GeometryInstance3D).visibility_range_end_margin = 6.0
	for c in node.get_children():
		only_near(c, dist)


static func box(parent: Node3D, size: Vector3, color: Color, pos := Vector3.ZERO, outline := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material(color, outline, true, clampf(minf(size.x, minf(size.y, size.z)) * 0.06, 0.02, 0.09))
	mi.position = pos
	parent.add_child(mi)
	return mi


static func sphere(parent: Node3D, radius: float, color: Color, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	mi.mesh = mesh
	mi.material_override = material(color, true, false, 0.035)
	mi.position = pos
	parent.add_child(mi)
	return mi


static func capsule(parent: Node3D, radius: float, height: float, color: Color, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 4
	mi.mesh = mesh
	mi.material_override = material(color, true, false, 0.035)
	mi.position = pos
	parent.add_child(mi)
	return mi


static var _font: Font


static func font() -> Font:
	if _font == null:
		_font = load("res://assets/fonts/Bangers-Regular.ttf")
	return _font


## Pops comic lettering ("KRAK!") at a world position; it bounces up and fades.
static func sfx(tree: SceneTree, pos: Vector3, text: String, color := Color(1.0, 0.8, 0.1), size := 96) -> void:
	if tree == null or tree.current_scene == null:
		return
	Sound.word(text, pos)
	var label := Label3D.new()
	label.text = text
	label.font = font()
	label.font_size = size
	label.outline_size = int(size * 0.22)
	label.outline_modulate = INK
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = false
	label.pixel_size = 0.01
	label.rotation_degrees.z = randf_range(-12.0, 12.0)
	tree.current_scene.add_child(label)
	label.global_position = pos + Vector3(randf_range(-0.6, 0.6), 0.6, randf_range(-0.6, 0.6))
	label.scale = Vector3.ONE * 0.4
	var tw := label.create_tween()
	tw.tween_property(label, "scale", Vector3.ONE * 1.1, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(label, "global_position", label.global_position + Vector3.UP * 1.2, 0.7)
	tw.tween_property(label, "modulate:a", 0.0, 0.35)
	tw.parallel().tween_property(label, "outline_modulate:a", 0.0, 0.35)
	tw.tween_callback(label.queue_free)


## A floating damage number (white, gold for big hits).
static func number(tree: SceneTree, pos: Vector3, value: int, big := false, color := Color(1, 1, 1)) -> void:
	if tree == null or tree.current_scene == null or value <= 0:
		return
	Sound.at("punch_big" if big else "punch", pos)
	var label := Label3D.new()
	label.text = str(value)
	label.font = font()
	label.font_size = 72 if big else 50
	label.outline_size = 14
	label.outline_modulate = INK
	label.modulate = Color(1.0, 0.85, 0.15) if big else color
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.fixed_size = true
	label.pixel_size = 0.0011
	tree.current_scene.add_child(label)
	label.global_position = pos + Vector3(randf_range(-0.4, 0.4), 0.3, randf_range(-0.4, 0.4))
	var tw := label.create_tween()
	tw.tween_property(label, "global_position", label.global_position + Vector3(randf_range(-0.6, 0.6), 1.6, 0.0), 0.75).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(label, "modulate:a", 0.0, 0.3).set_delay(0.45)
	tw.parallel().tween_property(label, "outline_modulate:a", 0.0, 0.3).set_delay(0.45)
	tw.tween_callback(label.queue_free)


## A short burst of flat comic particles (sparks, flames, ice, dust).
static func burst(tree: SceneTree, pos: Vector3, color: Color, amount := 18, speed := 6.0, size := 0.35, life := 0.5) -> void:
	if tree == null or tree.current_scene == null:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 0.95
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * size
	mesh.material = glow_material(color)
	p.mesh = mesh
	tree.current_scene.add_child(p)
	p.global_position = pos
	p.emitting = true
	if amount >= 20:
		flash(tree, pos, color, 2.0 + amount * 0.06, 7.0 + amount * 0.12)
	tree.create_timer(life + 0.4).timeout.connect(p.queue_free)


## An expanding flat ring on the ground, used for slams and novas.
static func ring(tree: SceneTree, pos: Vector3, radius: float, color: Color, time := 0.35) -> void:
	if tree == null or tree.current_scene == null:
		return
	var mi := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.82
	mesh.outer_radius = 1.0
	mesh.rings = 32
	mesh.ring_segments = 6
	mi.mesh = mesh
	mi.material_override = glow_material(color)
	tree.current_scene.add_child(mi)
	mi.global_position = pos + Vector3.UP * 0.2
	mi.scale = Vector3(0.3, 0.3, 0.3)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(radius, 0.4, radius), time).set_ease(Tween.EASE_OUT)
	tw.tween_callback(mi.queue_free)
