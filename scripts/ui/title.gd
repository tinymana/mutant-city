extends Control
## Title screen: the key art, the logo, and a hero card showing the rolled mutation.
## Play-test helpers let the creative director force a power set or movement power.

var _card: VBoxContainer
var _play: Button


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	var art := TextureRect.new()
	art.texture = load("res://assets/ui/key_art.jpg")
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(art)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.05, 0.03, 0.1, 0.0)
	add_child(shade)
	var logo := TextureRect.new()
	logo.texture = load("res://assets/ui/logo.png")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	logo.set_anchors_preset(Control.PRESET_TOP_LEFT)
	logo.size = Vector2(620, 310)
	logo.position = Vector2(30, 70)
	add_child(logo)
	var tag := UIKit.panel(UIKit.GOLD)
	tag.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	tag.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tag.position = Vector2(40, -86)
	add_child(tag)
	tag.add_child(UIKit.label("ISSUE #1 · THE ISLAND · PHASE 1 BUILD", 26))
	var side := VBoxContainer.new()
	side.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	side.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	side.grow_vertical = Control.GROW_DIRECTION_BEGIN
	side.position = Vector2(-60, -50)
	side.custom_minimum_size = Vector2(560, 0)
	side.add_theme_constant_override("separation", 12)
	add_child(side)
	var card_box := UIKit.panel(UIKit.PAPER)
	side.add_child(card_box)
	_card = VBoxContainer.new()
	_card.add_theme_constant_override("separation", 4)
	card_box.add_child(_card)
	var create := UIKit.button("✎ EDIT YOUR HERO" if Game.has_hero() else "✎ CREATE YOUR HERO", Color(0.75, 0.9, 1.0), 32)
	create.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/creator.tscn"))
	side.add_child(create)
	_play = UIKit.button("▶  PLAY", UIKit.GOLD, 46)
	_play.pressed.connect(func() -> void:
		Game.mode = "street"
		if Game.district_seed == 0:
			Game.new_district()
		get_tree().change_scene_to_file("res://scenes/city_map.tscn"))
	side.add_child(_play)
	var co := UIKit.button("PLAY WITH FRIENDS", Color(0.55, 1.0, 0.65), 32)
	co.pressed.connect(func() -> void: add_child(CoopPanel.new()))
	side.add_child(co)
	var titan := UIKit.button("TITAN TEST: TYRANNOX ATTACKS", Color(0.55, 0.95, 1.0), 30)
	titan.pressed.connect(func() -> void:
		Game.mode = "titan"
		_start())
	side.add_child(titan)
	var reroll := UIKit.button("⚡ ROLL A NEW MUTATION", Color(1, 1, 1), 30)
	reroll.pressed.connect(func() -> void:
		Game.roll_build()
		_refresh())
	side.add_child(reroll)
	var test_box := UIKit.panel(UIKit.NIGHT)
	side.add_child(test_box)
	var tv := VBoxContainer.new()
	test_box.add_child(tv)
	tv.add_child(UIKit.label("PLAY-TEST: PICK A POWER SET", 20, UIKit.GOLD))
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 8)
	tv.add_child(prow)
	for id in Game.POWER_SETS:
		var b := UIKit.button(Game.POWER_SETS[id]["name"], Game.POWER_SETS[id]["suit"].lightened(0.35), 22)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			Game.set_primary(id)
			_refresh())
		prow.add_child(b)
	tv.add_child(UIKit.label("TRAVEL POWER", 20, UIKit.GOLD))
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 8)
	tv.add_child(mrow)
	for id in Game.MOVEMENTS:
		var b := UIKit.button("Earn it" if id == "none" else Game.MOVEMENTS[id]["name"], Color(0.85, 0.92, 1.0), 22)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			Game.set_movement(id)
			_refresh())
		mrow.add_child(b)
	var quit := UIKit.button("QUIT", Color(1, 1, 1), 24)
	quit.pressed.connect(func() -> void: get_tree().quit())
	side.add_child(quit)
	var foot := UIKit.label("© 2026 Tiny Mana Studios · placeholder art · in development", 18, Color(1, 1, 1), false)
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.position = Vector2(40, -40)
	foot.add_theme_color_override("font_outline_color", UIKit.INK)
	foot.add_theme_constant_override("outline_size", 6)
	add_child(foot)
	_refresh()
	_play.grab_focus()
	if Net.active and not Net.hosting:
		Net.leave()


func _refresh() -> void:
	for c in _card.get_children():
		c.queue_free()
	var b := Game.build
	var p: Dictionary = Game.POWER_SETS[b["primary"]]
	if Game.has_hero():
		_card.add_child(UIKit.label(Game.hero_name().to_upper(), 40, UIKit.VIOLET))
	_card.add_child(UIKit.label("YOUR MUTATION", 22, UIKit.RED))
	var rows := [
		["Primary power", p["name"], "Left click, right click and Q."],
		["Travel power", Game.MOVEMENTS[b["movement"]]["name"] + ("" if b["movement"] == "none" else " (inherited)"), Game.MOVEMENTS[b["movement"]]["hint"]],
		["Origin", Game.ORIGINS[b["origin"]]["name"], Game.ORIGINS[b["origin"]]["text"]],
		["Quirk", Game.QUIRKS[b["quirk"]]["name"], Game.QUIRKS[b["quirk"]]["text"]],
	]
	for r in rows:
		var h := HBoxContainer.new()
		var k := UIKit.label(String(r[0]).to_upper(), 18, UIKit.INK, false)
		k.custom_minimum_size = Vector2(160, 0)
		h.add_child(k)
		h.add_child(UIKit.label(r[1], 32, p["suit"] if r[0] == "Primary power" else UIKit.VIOLET))
		_card.add_child(h)
		var hint := UIKit.label(r[2], 17, Color(0.3, 0.28, 0.35), false)
		_card.add_child(hint)
	_card.add_child(UIKit.label("Level %d hero" % Game.level, 20, UIKit.INK, false))


func _start() -> void:
	if Game.district_seed == 0:
		Game.new_district()
	get_tree().change_scene_to_file("res://scenes/main.tscn")
