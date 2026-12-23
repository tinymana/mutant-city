class_name SiteDoor
extends Node3D
## A glowing doorway on the sidewalk: walk up and press E to start an indoor mission.

const REACH := 4.0


static func place(parent: Node3D, pos: Vector3, yaw: float, text: String) -> SiteDoor:
	var d := SiteDoor.new()
	parent.add_child(d)
	d.global_position = pos
	frame(d, Vector3.ZERO, yaw, Color(1.0, 0.78, 0.2), text)
	# A light column you can find from the air.
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.9
	cm.bottom_radius = 0.9
	cm.height = 70.0
	cm.radial_segments = 10
	beam.mesh = cm
	beam.material_override = Comic.glow_material(Color(1.0, 0.78, 0.2, 0.16))
	beam.position.y = 39.0
	d.add_child(beam)
	return d


## A door frame facing along yaw, with its name above it.
static func frame(parent: Node3D, pos: Vector3, yaw: float, color: Color, text: String) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	parent.add_child(n)
	Comic.merged(n, [
		{"size": Vector3(0.35, 3.4, 0.4), "pos": Vector3(-1.4, 1.7, 0), "color": color, "glow": 1.0},
		{"size": Vector3(0.35, 3.4, 0.4), "pos": Vector3(1.4, 1.7, 0), "color": color, "glow": 1.0},
		{"size": Vector3(3.15, 0.35, 0.4), "pos": Vector3(0, 3.5, 0), "color": color, "glow": 1.0},
		{"size": Vector3(2.5, 3.3, 0.16), "pos": Vector3(0, 1.65, 0), "color": Color(0.2, 0.13, 0.2)},
		{"size": Vector3(0.18, 0.18, 0.3), "pos": Vector3(0.9, 1.6, 0), "color": color, "glow": 0.6},
	], false)
	var l := Label3D.new()
	l.text = text
	l.font = Comic.font()
	l.font_size = 84
	l.outline_size = 22
	l.outline_modulate = Comic.INK
	l.modulate = color.lightened(0.3)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.008
	l.position.y = 4.4
	l.no_depth_test = true
	n.add_child(l)
