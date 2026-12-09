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

void fragment() {
	ALBEDO = albedo.rgb;
	EMISSION = emission_color.rgb;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (LIGHT_IS_DIRECTIONAL) {
		float lit = step(0.5, ATTENUATION) * step(0.0, ndl);
		float band = ndl > 0.55 ? 1.0 : 0.72;
		// Halftone dots in the shadow, sized in screen pixels like printed comics.
		vec2 cell = fract(FRAGCOORD.xy / dot_scale) - 0.5;
		float dots = step(length(cell), 0.34);
		float shade = mix(0.42 - 0.13 * dots, band, lit);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * shade;
	} else {
		float l = smoothstep(0.0, 0.1, ndl) * ATTENUATION;
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * step(0.15, l) * 0.9;
	}
}
"""

const OUTLINE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;

uniform vec4 ink : source_color = vec4(0.05, 0.04, 0.08, 1.0);
uniform float thickness = 0.04;
uniform bool box_mode = false;

void vertex() {
	if (box_mode) {
		VERTEX += sign(VERTEX) * thickness;
	} else {
		VERTEX += NORMAL * thickness;
	}
}

void fragment() {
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
static func unique_material(color: Color, box := true, thickness := 0.06) -> ShaderMaterial:
	var m: ShaderMaterial = material(color, true, box, thickness).duplicate(true)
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
