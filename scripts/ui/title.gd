extends Control
## Title screen: the key art, the logo, and a hero card showing the rolled mutation.
## Play-test helpers let the creative director force a power set or movement power.

var _card: VBoxContainer
var _play: Button


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().paused = false
	Game.fit(1.4)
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
	logo.position = Vector2(30 + Game.edge(), 70)
	add_child(logo)
	var tag := UIKit.panel(UIKit.GOLD)
	tag.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	tag.grow_vertical = Control.GROW_DIRECTION_BEGIN
	tag.position = Vector2(40 + Game.edge(), -86)
	add_child(tag)
	tag.add_child(UIKit.label("ISSUE #1 · THE ISLAND · PHASE 1 BUILD", 26))
	var side := VBoxContainer.new()
	side.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	side.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	side.grow_vertical = Control.GROW_DIRECTION_BEGIN
	side.position = Vector2(-60 - Game.edge(), -50)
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
		if Game.career.is_empty():
			Game.load_career()
		# The mayor is still holding your report card out.
		var due := Game.career.get("report") is Dictionary
		get_tree().change_scene_to_file("res://scenes/base.tscn" if due else "res://scenes/city_map.tscn"))
	side.add_child(_play)
	var co := UIKit.button("PLAY WITH FRIENDS", Color(0.55, 1.0, 0.65), 32)
	co.pressed.connect(func() -> void: add_child(CoopPanel.new()))
	side.add_child(co)
	var tests := HBoxContainer.new()
	tests.add_theme_constant_override("separation", 12)
	side.add_child(tests)
	var titan := UIKit.button("TITAN TEST", Color(0.55, 0.95, 1.0), 30)
	titan.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titan.pressed.connect(func() -> void:
		Game.mode = "titan"
		_start())
	tests.add_child(titan)
	var alien := UIKit.button("ALIEN TEST", Color(0.6, 1.0, 0.8), 30)
	alien.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	alien.pressed.connect(func() -> void:
		Game.mode = "invasion"
		_start())
	tests.add_child(alien)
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
	var prow := GridContainer.new()
	prow.columns = 4
	prow.add_theme_constant_override("h_separation", 8)
	prow.add_theme_constant_override("v_separation", 8)
	tv.add_child(prow)
	for id in Game.POWER_SETS:
		var b := UIKit.button(Game.POWER_SETS[id]["name"], Game.POWER_SETS[id]["suit"].lightened(0.35), 17)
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
	var fresh := UIKit.button("NEW GAME", Color(1.0, 0.7, 0.62), 28)
	fresh.pressed.connect(_ask_new_game)
	fresh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var quit := UIKit.button("QUIT", Color(1, 1, 1), 28)
	quit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quit.pressed.connect(func() -> void: get_tree().quit())
	var ends := HBoxContainer.new()
	ends.add_theme_constant_override("separation", 12)
	ends.add_child(fresh)
	ends.add_child(quit)
	side.add_child(ends)
	side.move_child(ends, _play.get_index() + 1)
	var foot := UIKit.label("© 2026 Tiny Mana Studios · placeholder art · in development", 18, Color(1, 1, 1), false)
	foot.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	foot.position = Vector2(40 + Game.edge(), -40)
	foot.add_theme_color_override("font_outline_color", UIKit.INK)
	foot.add_theme_constant_override("outline_size", 6)
	add_child(foot)
	if Game.touch:
		quit.visible = false
		_tuck_away(side, [card_box, reroll, tests, test_box])
	_refresh()
	_play.grab_focus()
	if Net.active and not Net.hosting:
		Net.leave()


## A phone has room for the buttons you need. The play-testing tools go behind one of them.
func _tuck_away(side: VBoxContainer, extras: Array) -> void:
	side.custom_minimum_size.x = 500
	side.add_theme_constant_override("separation", 16)
	_play.add_theme_font_size_override("font_size", 64)
	_play.custom_minimum_size.y = 112
	side.move_child(_play, 0)
	var veil := ColorRect.new()
	veil.color = Color(0.05, 0.03, 0.1, 0.8)
	veil.visible = false
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mid := CenterContainer.new()
	veil.add_child(mid)
	mid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	mid.add_child(row)
	for i in 2:
		var v := VBoxContainer.new()
		v.custom_minimum_size = Vector2(560, 0)
		v.add_theme_constant_override("separation", 14)
		row.add_child(v)
	for i in extras.size():
		(extras[i] as Node).reparent(row.get_child(0 if i < 2 else 1))
	var done := UIKit.button("DONE", UIKit.GOLD, 36)
	done.pressed.connect(func() -> void: veil.visible = false)
	row.get_child(1).add_child(done)
	var open := UIKit.button("POWERS & TESTS", Color(1, 1, 1), 32)
	open.pressed.connect(func() -> void:
		veil.move_to_front()
		veil.visible = true)
	side.add_child(open)


## Starting over is worth one question.
func _ask_new_game() -> void:
	var veil := ColorRect.new()
	veil.color = Color(0.05, 0.03, 0.1, 0.75)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	var mid := CenterContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.add_child(mid)
	var box := UIKit.pad(UIKit.panel(UIKit.PAPER), 36, 28)
	mid.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	box.add_child(v)
	v.add_child(UIKit.label("START OVER?", 54, UIKit.VIOLET))
	var who := Game.hero_name() if Game.hero_name() != "" else "Your hero"
	var t := UIKit.label("%s (level %d) retires. You get a new hero, new powers, a new city and a new random sidekick. The old save is set aside, not erased." % [who, Game.level], 24, UIKit.INK, false)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.custom_minimum_size = Vector2(760, 0)
	v.add_child(t)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)
	var no := UIKit.button("KEEP PLAYING", UIKit.GOLD, 32)
	no.pressed.connect(veil.queue_free)
	row.add_child(no)
	var yes := UIKit.button("NEW GAME", Color(1.0, 0.7, 0.62), 32)
	yes.pressed.connect(func() -> void:
		Rpg.new_game()
		get_tree().change_scene_to_file("res://scenes/creator.tscn"))
	row.add_child(yes)
	no.grab_focus()


func _refresh() -> void:
	for c in _card.get_children():
		c.queue_free()
	var b := Game.build
	var p: Dictionary = Game.POWER_SETS[b["primary"]]
	if Game.has_hero():
		_card.add_child(UIKit.label(Game.hero_name().to_upper(), 40, UIKit.VIOLET))
	_card.add_child(UIKit.label("YOUR MUTATION", 22, UIKit.RED))
	var rows := [
		["Primary power", p["name"], Game.say("Left click, right click and Q.", "Your three big buttons.")],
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
	var sk := Rpg.ensure_sidekick()
	_card.add_child(UIKit.label("Level %d hero  ·  Sidekick: %s" % [Game.level, sk["name"]], 20, UIKit.INK, false))


func _start() -> void:
	if Game.district_seed == 0:
		Game.new_district()
	get_tree().change_scene_to_file("res://scenes/main.tscn")
