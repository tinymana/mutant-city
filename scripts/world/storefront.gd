class_name Storefront
extends Node3D
## A ground-floor shop front: frame, door, big glass windows, a striped awning and a sign.
## It reacts to its floor's damage: glass shatters when cracked, the awning and sign drop when
## broken, and everything comes back when heroes rebuild the floor.

const SHOPS := [
	"DELI", "PIZZA", "BODEGA", "LAUNDROMAT", "COFFEE", "DINER", "BOOKS", "HARDWARE", "PHARMACY",
	"TAILOR", "BAGELS", "NOODLES", "COMICS", "FLOWERS", "BARBER", "ARCADE", "PAWN SHOP", "TACOS",
	"GYM", "RECORDS", "BAKERY", "HOT DOGS", "PET SHOP", "DUMPLINGS",
]
const AWNINGS := [Color(0.85, 0.2, 0.2), Color(0.15, 0.45, 0.3), Color(0.2, 0.35, 0.75), Color(0.95, 0.75, 0.15), Color(0.55, 0.2, 0.55), Color(0.95, 0.5, 0.15)]

var _glass: MeshInstance3D
var _awning: Node3D
var _sign: Node3D
var _state := 0
var shop_name := "SHOP"
var _label: Label3D
var _shut: Node3D
var _tint := Color.WHITE


func build(width: float, height: float, frame_color: Color, rng: RandomNumberGenerator) -> void:
	var w := width * 0.92
	var pieces: Array = []
	var frame := frame_color.darkened(0.45)
	# Pillars, header band and kick plate.
	for x in [-w * 0.5, w * 0.5, -w * 0.12]:
		pieces.append({"size": Vector3(0.45, height * 0.82, 0.3), "pos": Vector3(x, -height * 0.05, 0.15), "color": frame})
	pieces.append({"size": Vector3(w + 0.45, 0.5, 0.36), "pos": Vector3(0, height * 0.36 - 0.05, 0.18), "color": frame})
	pieces.append({"size": Vector3(w, 0.5, 0.25), "pos": Vector3(0, -height * 0.5 + 0.25, 0.12), "color": frame.darkened(0.2)})
	# Door.
	pieces.append({"size": Vector3(1.3, 2.3, 0.12), "pos": Vector3(-w * 0.31, -height * 0.5 + 1.15 + 0.1, 0.08), "color": Color(0.35, 0.2, 0.12)})
	pieces.append({"size": Vector3(0.9, 1.2, 0.14), "pos": Vector3(-w * 0.31, -height * 0.5 + 1.6, 0.09), "color": Color(0.6, 0.85, 0.95), "glow": 0.15})
	Comic.merged(self, pieces)
	# Shop window glass (its own mesh so it can shatter).
	var glass_pieces: Array = []
	glass_pieces.append({"size": Vector3(w * 0.58, height * 0.5, 0.08), "pos": Vector3(w * 0.19, -height * 0.02, 0.05), "color": Color(0.62, 0.86, 0.98), "glow": 0.25})
	_glass = Comic.merged(self, glass_pieces, false)
	# Striped awning.
	_awning = Node3D.new()
	_awning.position = Vector3(0, height * 0.32, 0.3)
	add_child(_awning)
	var stripe_a: Color = AWNINGS[rng.randi_range(0, AWNINGS.size() - 1)]
	var stripes: Array = []
	var count := int(w / 0.8)
	for k in count:
		var x := -w * 0.5 + (k + 0.5) * w / count
		stripes.append({"size": Vector3(w / count, 0.12, 1.6), "pos": Vector3(x, -0.35, 0.75), "rot": Vector3(0.42, 0, 0), "color": stripe_a if k % 2 == 0 else Color(0.96, 0.95, 0.9)})
	stripes.append({"size": Vector3(w, 0.35, 0.08), "pos": Vector3(0, -0.85, 1.48), "color": stripe_a.darkened(0.2)})
	Comic.merged(_awning, stripes)
	# Sign above the awning.
	_sign = Node3D.new()
	_sign.position = Vector3(w * 0.12, height * 0.36 - 0.05, 0.45)
	add_child(_sign)
	var neon := rng.randf() < 0.5
	Comic.merged(_sign, [{"size": Vector3(minf(w * 0.6, 6.0), 0.75, 0.15), "pos": Vector3.ZERO, "color": Comic.INK.lightened(0.1) if neon else Color(0.96, 0.92, 0.8)}])
	var label := Label3D.new()
	shop_name = SHOPS[rng.randi_range(0, SHOPS.size() - 1)]
	label.text = shop_name
	_label = label
	label.font = Comic.font()
	label.font_size = 72
	label.pixel_size = 0.008
	label.outline_size = 10
	label.outline_modulate = Comic.INK
	label.modulate = Color(1.0, 0.35, 0.6) if neon and rng.randf() < 0.5 else (Color(0.4, 0.95, 1.0) if neon else Color(0.75, 0.15, 0.12))
	label.position.z = 0.09
	if neon:
		label.shaded = false
	_sign.add_child(label)


## Boards over the window and a sad sign, until somebody rebuilds the place.
func set_closed(on: bool) -> void:
	if on and _shut == null:
		_shut = Node3D.new()
		add_child(_shut)
		var boards: Array = []
		for k in 3:
			boards.append({"size": Vector3(4.4, 0.34, 0.09), "pos": Vector3(1.6, -0.75 + k * 0.72, 0.32), "color": Color(0.66, 0.48, 0.3).darkened(k * 0.07), "rot": Vector3(0, 0, [0.09, -0.06, 0.13][k])})
		boards.append({"size": Vector3(1.9, 0.75, 0.06), "pos": Vector3(1.6, -0.05, 0.42), "color": Color(0.95, 0.92, 0.85)})
		Comic.merged(_shut, boards)
		var l := Label3D.new()
		l.text = "CLOSED"
		l.font = Comic.font()
		l.font_size = 72
		l.pixel_size = 0.0065
		l.modulate = Color(0.8, 0.12, 0.1)
		l.outline_size = 0
		l.position = Vector3(1.6, -0.05, 0.47)
		_shut.add_child(l)
		_tint = _label.modulate
		_label.modulate = Color(0.35, 0.33, 0.38)
	elif not on and _shut:
		_shut.queue_free()
		_shut = null
		_label.modulate = _tint


func on_floor_state(s: int) -> void:
	if s == _state:
		return
	if s >= 1 and _state == 0 and _glass.visible:
		_glass.visible = false
		Comic.burst(get_tree(), global_position + Vector3.UP * 0.3, Color(0.7, 0.92, 1.0), 18, 6.0, 0.25, 0.6)
		Comic.sfx(get_tree(), global_position + Vector3.UP, "KRSSH!", Color(0.7, 0.92, 1.0), 80)
	if s >= 2 and _state < 2:
		var tw := create_tween()
		tw.tween_property(_awning, "rotation:x", 1.1, 0.4).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(_sign, "rotation:z", 0.35, 0.5).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	if s == 0:
		_glass.visible = true
		_awning.rotation = Vector3.ZERO
		_sign.rotation = Vector3.ZERO
	_state = s
