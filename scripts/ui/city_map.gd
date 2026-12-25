extends Control
## The city map: the island of Mutant City drawn as a comic map. Each built district is a
## button; one is flaring with trouble. Pick a district, read about it, and deploy.

var _map_rect := Rect2()
var _selected := "docks"
var _hot := "docks"
var _buttons := {}
var _name: Label
var _blurb: Label
var _facts: Label
var _hot_tag: Label
var _deploy: Button
var _t := 0.0


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Game.fit(1.3)
	get_tree().paused = false
	if Game.district_seed == 0:
		Game.new_district()
	var rng := RandomNumberGenerator.new()
	rng.seed = Game.district_seed + Game.titan_index * 31 + Game.level * 7
	_hot = Island.ORDER[rng.randi_range(0, Island.ORDER.size() - 1)]
	_selected = Game.district_style if Island.DISTRICTS.has(Game.district_style) else _hot
	var title := UIKit.outlined("THE ISLAND OF MUTANT CITY", 54, UIKit.GOLD)
	title.position = Vector2(40 + Game.edge(), 22)
	add_child(title)
	var sub := UIKit.panel(UIKit.GOLD)
	sub.position = Vector2(44 + Game.edge(), 96)
	add_child(sub)
	sub.add_child(UIKit.label("PICK A DISTRICT TO PROTECT", 22))
	for id in Island.ORDER:
		var info: Dictionary = Island.DISTRICTS[id]
		var b := UIKit.button(info["name"].to_upper(), info["color"].lightened(0.25), 22)
		b.pressed.connect(_select.bind(id))
		b.focus_entered.connect(_select.bind(id))
		add_child(b)
		_buttons[id] = b
	for id in Island.COMING_SOON:
		var info: Dictionary = Island.COMING_SOON[id]
		var l := UIKit.label(info["name"].to_upper() + " · SOON", 17, Color(0.85, 0.85, 0.9))
		l.add_theme_color_override("font_outline_color", UIKit.INK)
		l.add_theme_constant_override("outline_size", 6)
		l.set_meta("zone", info["zone"])
		l.name = "soon_" + id
		add_child(l)
	# The info card on the right.
	var side := VBoxContainer.new()
	side.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	side.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	side.grow_vertical = Control.GROW_DIRECTION_BOTH
	side.custom_minimum_size = Vector2(520, 0)
	side.position = Vector2(-60 - Game.edge(), -230 if not Game.touch else -165)
	side.add_theme_constant_override("separation", 12)
	add_child(side)
	var card := UIKit.panel(UIKit.PAPER)
	side.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	_hot_tag = UIKit.label("", 20, UIKit.RED)
	v.add_child(_hot_tag)
	_name = UIKit.label("", 46, UIKit.VIOLET)
	v.add_child(_name)
	_blurb = UIKit.label("", 21, UIKit.INK, false)
	_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_blurb.custom_minimum_size = Vector2(480, 0)
	v.add_child(_blurb)
	_facts = UIKit.label("", 19, Color(0.3, 0.28, 0.35), false)
	_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_facts.custom_minimum_size = Vector2(480, 0)
	v.add_child(_facts)
	_deploy = UIKit.button("▶  DEPLOY", UIKit.GOLD, 44)
	_deploy.pressed.connect(_go)
	side.add_child(_deploy)
	var back := UIKit.button("BACK", Color(1, 1, 1), 24)
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/title.tscn"))
	side.add_child(back)
	resized.connect(_layout)
	_layout()
	_select(_selected)
	(_buttons[_selected] as Button).grab_focus()


## The island is drawn wider than its map shape so the districts have room.
const X_STRETCH := 1.5


func _layout() -> void:
	var side := minf(size.y - 170.0, size.x * 0.75)
	_map_rect = Rect2(Vector2(size.x * 0.33 - side * 0.5, 140.0), Vector2(side, side))
	for id in _buttons:
		var b: Button = _buttons[id]
		var p := _to_screen(Island.DISTRICTS[id]["zone"])
		b.reset_size()
		b.position = p - b.size * 0.5 + Vector2(0, 0)
	for c in get_children():
		if String(c.name).begins_with("soon_"):
			var l := c as Label
			l.reset_size()
			l.position = _to_screen(l.get_meta("zone")) - l.size * 0.5
	queue_redraw()


func _to_screen(p: Vector2) -> Vector2:
	return _map_rect.position + Vector2((p.x - 0.5) * X_STRETCH + 0.5, p.y) * _map_rect.size


func _select(id: String) -> void:
	_selected = id
	var info: Dictionary = Island.DISTRICTS[id]
	_name.text = info["name"].to_upper()
	_blurb.text = info["blurb"]
	var fr: Vector2i = info["floors"]
	var tr: Vector2i = info["tall_floors"]
	var lv := Island.level_range(id)
	var lines := ["LEVELS %d–%d%s" % [lv.x, lv.y, "  (tough for you)" if lv.x > Game.level + 1 else ""], "Buildings: %d–%d floors, towers up to %d" % [fr.x, fr.y, tr.y]]
	if float(info.get("glass", 0.0)) > 0.4:
		lines.append("Glass towers everywhere")
	if float(info.get("billboards", 0.0)) > 0.6:
		lines.append("Giant screens and billboards")
	if info.get("lanterns", false):
		lines.append("Lantern-strung streets")
	if float(info.get("street_trees", 0.0)) > 0.4:
		lines.append("Tree-lined sidewalks")
	if info.get("harbor", false):
		lines.append("On the water")
	_facts.text = " · ".join(lines)
	_hot_tag.text = "⚠ VILLAIN ACTIVITY REPORTED!" if id == _hot else "QUIET… FOR NOW"
	_hot_tag.add_theme_color_override("font_color", UIKit.RED if id == _hot else Color(0.35, 0.55, 0.35))
	var past: Dictionary = Rpg.city.get(id, {})
	if not past.is_empty() and int(past.get("seed", 0)) == Game.district_seed:
		var shut: Array = past.get("closed", [])
		_facts.text += "\nMood when you left: %d%%%s%s." % [int(past.get("mood", 70)), ("  ·  %d shops closed" % shut.size()) if not shut.is_empty() else "", ("  ·  %d homeless" % int(past["displaced"])) if int(past.get("displaced", 0)) > 0 else ""]
	queue_redraw()
	var ch := Rpg.next_chapter()
	if not ch.is_empty() and ch["style"] == id and Game.level >= int(ch["level"]) and not Rpg.has_mission(ch["id"]):
		_facts.text += "\n★ Story: %s is looking for you." % ch["contact"]


func _go() -> void:
	Game.district_style = _selected
	Game.mode = "street"
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()
	if Input.is_action_just_pressed("pause"):
		get_tree().change_scene_to_file("res://scenes/title.tscn")


func _draw() -> void:
	# Sea with halftone dots.
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.13, 0.2, 0.4))
	var step := 14.0
	var y := 0.0
	while y < size.y:
		var x := fmod(y * 0.5, step)
		while x < size.x:
			draw_circle(Vector2(x, y), 1.6, Color(0.2, 0.32, 0.58))
			x += step
		y += step
	# Waves around the island.
	for k in 26:
		var p := _map_rect.position + Vector2(fmod(k * 97.0, _map_rect.size.x * 1.4) - _map_rect.size.x * 0.2, fmod(k * 61.0, _map_rect.size.y))
		draw_arc(p, 10.0, PI * 1.1, PI * 1.9, 6, Color(0.45, 0.65, 0.95), 2.0)
	# Island: ink outline, land, then the district zones.
	var pts := PackedVector2Array()
	for p in Island.OUTLINE:
		pts.append(_to_screen(p))
	var shadow := PackedVector2Array()
	for p in pts:
		shadow.append(p + Vector2(10, 10))
	draw_colored_polygon(shadow, UIKit.INK)
	draw_colored_polygon(pts, Color(0.86, 0.8, 0.66))
	for id in Island.DISTRICTS:
		var info: Dictionary = Island.DISTRICTS[id]
		var c := _to_screen(info["zone"])
		var r := _map_rect.size.x * 0.075
		var col: Color = info["color"]
		draw_circle(c, r, Color(col, 0.55 if id != _selected else 0.85))
		draw_arc(c, r, 0, TAU, 40, UIKit.INK, 3.0)
	for id in Island.COMING_SOON:
		var c := _to_screen(Island.COMING_SOON[id]["zone"])
		var r := _map_rect.size.x * 0.055
		draw_circle(c, r, Color(0.5, 0.5, 0.55, 0.45))
		draw_arc(c, r, 0, TAU, 40, UIKit.INK, 2.0)
	# Cross streets, clipped to the coastline.
	for k in 40:
		var yy := 0.06 + k * 0.023
		var span := _span_at(yy)
		if span.x < span.y:
			draw_line(_to_screen(Vector2(span.x + 0.01, yy)), _to_screen(Vector2(span.y - 0.01, yy - 0.006)), Color(0.55, 0.5, 0.42, 0.4), 1.5)
	draw_polyline(pts + PackedVector2Array([pts[0]]), UIKit.INK, 5.0, true)
	# The hot spot pulses.
	var hc := _to_screen(Island.DISTRICTS[_hot]["zone"])
	var pulse := fmod(_t, 1.4) / 1.4
	draw_arc(hc, _map_rect.size.x * (0.075 + 0.06 * pulse), 0, TAU, 48, Color(1.0, 0.2, 0.15, 1.0 - pulse), 6.0)
	# Compass.
	var cp := _map_rect.position + Vector2(_map_rect.size.x * 0.05, _map_rect.size.y * 0.1)
	draw_line(cp + Vector2(0, 30), cp + Vector2(0, -30), UIKit.INK, 4.0)
	draw_colored_polygon(PackedVector2Array([cp + Vector2(0, -38), cp + Vector2(-9, -20), cp + Vector2(9, -20)]), UIKit.RED)
	draw_string(UIKit.bangers(), cp + Vector2(-8, -44), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, UIKit.PAPER)


## Where the island's west and east shores are at a given map height.
func _span_at(y: float) -> Vector2:
	var lo := 1.0
	var hi := 0.0
	var n := Island.OUTLINE.size()
	for i in n:
		var a: Vector2 = Island.OUTLINE[i]
		var b: Vector2 = Island.OUTLINE[(i + 1) % n]
		if (a.y - y) * (b.y - y) <= 0.0 and absf(b.y - a.y) > 0.0001:
			var x := lerpf(a.x, b.x, (y - a.y) / (b.y - a.y))
			lo = minf(lo, x)
			hi = maxf(hi, x)
	return Vector2(lo, hi)
