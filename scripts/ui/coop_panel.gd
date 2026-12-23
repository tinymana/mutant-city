class_name CoopPanel
extends Control
## Play with friends: open your city, or join one on the same network (or by address).

var _list: VBoxContainer
var _note: Label
var _ip: LineEdit
var _host: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var veil := ColorRect.new()
	veil.color = Color(0.05, 0.03, 0.1, 0.78)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	var box := UIKit.pad(UIKit.panel(UIKit.PAPER), 40, 28)
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.custom_minimum_size = Vector2(780, 0)
	add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	box.add_child(v)
	var t := UIKit.outlined("PLAY WITH FRIENDS", 60)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	_host = UIKit.button("OPEN MY CITY", UIKit.GOLD, 38)
	_host.pressed.connect(_open)
	v.add_child(_host)
	v.add_child(UIKit.label("CITIES ON YOUR NETWORK", 26, UIKit.VIOLET))
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	v.add_child(_list)
	v.add_child(UIKit.label("OR TYPE A FRIEND'S ADDRESS", 26, UIKit.VIOLET))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	_ip = LineEdit.new()
	_ip.placeholder_text = "192.168.1.20"
	_ip.add_theme_font_size_override("font_size", 28)
	_ip.add_theme_font_override("font", UIKit.body())
	_ip.add_theme_color_override("font_color", UIKit.INK)
	_ip.add_theme_color_override("caret_color", UIKit.INK)
	_ip.add_theme_color_override("font_placeholder_color", Color(0.55, 0.52, 0.6))
	for st in ["normal", "focus"]:
		_ip.add_theme_stylebox_override(st, UIKit.panel_style(Color(1, 1, 1), 4 if st == "normal" else 5, 0))
	_ip.custom_minimum_size = Vector2(0, 58)
	_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip.text_submitted.connect(func(a: String) -> void: Net.join(a))
	row.add_child(_ip)
	var go := UIKit.button("JOIN", Color(0.55, 1.0, 0.65), 28)
	go.pressed.connect(func() -> void: Net.join(_ip.text))
	row.add_child(go)
	_note = UIKit.label("Everyone needs the same version of the game. Up to %d heroes." % Net.MAX_PLAYERS, 21, Color(0.3, 0.28, 0.35), false)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_note)
	var back := UIKit.button("BACK", Color(1, 1, 1), 26)
	back.pressed.connect(func() -> void:
		if not Net.hosting:
			Net.leave()
		queue_free())
	v.add_child(back)
	Net.lobby_changed.connect(_refresh)
	Net.status.connect(_say)
	Net.look_around(true)
	_refresh()
	_host.grab_focus()


func _exit_tree() -> void:
	if not Net.active:
		Net.look_around(false)


func _say(text: String) -> void:
	_note.text = text


func _open() -> void:
	if not Net.host():
		return
	Game.mode = "street"
	if Game.district_seed == 0:
		Game.new_district()
	get_tree().change_scene_to_file("res://scenes/city_map.tscn")


func _refresh() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	if Net.client():
		var names: Array[String] = []
		for id in Net.players:
			names.append(str(Net.players[id]["name"]))
		_list.add_child(UIKit.label("Connected: %s. Waiting for the host to pick a district." % ", ".join(names) if not names.is_empty() else "Connecting…", 22, UIKit.INK, false))
		return
	if Net.found.is_empty():
		_list.add_child(UIKit.label("Looking… (your friend has to open their city first)", 22, Color(0.3, 0.28, 0.35), false))
	for ip in Net.found:
		var f: Dictionary = Net.found[ip]
		var b := UIKit.button("%s'S CITY  ·  %d PLAYING" % [String(f["name"]).to_upper(), int(f["players"])], Color(0.75, 0.9, 1.0), 28)
		b.pressed.connect(func() -> void: Net.join(ip))
		_list.add_child(b)
