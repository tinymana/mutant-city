extends Node3D
## The character creator: your hero on a turntable, and a costume sheet beside it.
## Body, head, costume and gear tabs edit the look live; Randomize and Power colors give
## quick starts. Save writes your hero to disk and it becomes the hero you play.

const PALETTE := [
	Color(0.95, 0.15, 0.15), Color(0.7, 0.08, 0.1), Color(1.0, 0.45, 0.1), Color(1.0, 0.8, 0.1), Color(1.0, 0.95, 0.55),
	Color(0.55, 0.85, 0.2), Color(0.1, 0.6, 0.25), Color(0.1, 0.35, 0.2), Color(0.2, 0.85, 0.8), Color(0.15, 0.55, 0.95),
	Color(0.1, 0.25, 0.7), Color(0.08, 0.1, 0.35), Color(0.55, 0.25, 0.9), Color(0.35, 0.12, 0.55), Color(0.95, 0.4, 0.75),
	Color(0.6, 0.1, 0.4), Color(0.98, 0.98, 0.98), Color(0.75, 0.75, 0.78), Color(0.45, 0.45, 0.5), Color(0.22, 0.22, 0.26),
	Color(0.07, 0.06, 0.08), Color(0.55, 0.35, 0.2), Color(0.35, 0.22, 0.12), Color(0.85, 0.7, 0.45), Color(0.8, 0.65, 0.2),
	Color(0.72, 0.74, 0.8), Color(0.4, 0.75, 1.0), Color(0.3, 1.0, 0.6),
]
const EXTRA_SKIN := [Color(0.55, 0.75, 0.45), Color(0.6, 0.65, 0.9), Color(0.85, 0.35, 0.3), Color(0.75, 0.75, 0.8)]
const REGION_ROWS := [
	["torso", "Chest"], ["neck", "Collar"], ["upperarm", "Upper arms"], ["forearm", "Forearms"], ["hands", "Hands"],
	["hips", "Hips"], ["thighs", "Thighs"], ["shins", "Shins"], ["feet", "Feet"],
]
const PATTERNS := ["Solid", "Stripes", "Split", "Chevron", "Mutant veins"]
const PIECE_ROWS := [["boots", "Boots"], ["gloves", "Gloves"], ["belt", "Belt"], ["shoulders", "Shoulder pads"], ["cape", "Cape"]]
const HAIR_NAMES := {"none": "Bald", "crop": "Crop", "mohawk": "Mohawk", "afro": "Afro", "long": "Long", "ponytail": "Ponytail", "bun": "Bun"}
const NAME_A := ["Captain", "Doctor", "Mighty", "Night", "Iron", "Blaze", "Frost", "Volt", "Gravity", "Tidal", "Lady", "Atomic", "Major", "Scarlet", "Cosmic"]
const NAME_B := ["Comet", "Wave", "Fist", "Hawk", "Storm", "Spark", "Titan", "Shadow", "Flare", "Surge", "Mantis", "Jet", "Nova", "Wolf", "Quake"]

var gender := "male"
var look: Dictionary = {}
var hero_name := ""
var avatar: Avatar
var rng := RandomNumberGenerator.new()

var _ui: Control
var _content: VBoxContainer
var _name_edit: LineEdit
var _tab := "body"
var _tab_buttons := {}
var _popup: PopupPanel
var _popup_grid: GridContainer
var _popup_cb: Callable
var _cam: Camera3D
var _close := false
var _spin := 0.0
var _dragging := false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Game.fit(1.2)
	get_tree().paused = false
	rng.randomize()
	_stage()
	if Game.has_hero():
		gender = Game.hero.get("gender", "male")
		look = Game.hero["look"].duplicate(true)
		hero_name = Game.hero_name()
	else:
		gender = "male" if rng.randf() < 0.5 else "female"
		look = Avatar.hero_look(Game.build["primary"])
		hero_name = _random_name()
	_normalize()
	_spawn_avatar()
	_build_ui()
	_show_tab("body")


# --- Stage --------------------------------------------------------------------

func _stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.12, 0.36)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.42, 0.68)
	env.ambient_light_energy = 0.55
	env.glow_enabled = true
	env.glow_intensity = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-32, -28, 0)
	sun.light_color = Color(1.0, 0.9, 0.8)
	sun.shadow_enabled = true
	add_child(sun)
	# A comic plinth: gold disc with an ink rim, halftone wall behind.
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.3
	cm.bottom_radius = 1.4
	cm.height = 0.25
	cm.radial_segments = 40
	disc.mesh = cm
	disc.material_override = Comic.material(Color(1.0, 0.8, 0.1), true, false, 0.04)
	disc.position.y = -0.125
	add_child(disc)
	Comic.box(self, Vector3(30, 0.1, 30), Color(0.3, 0.2, 0.5), Vector3(0, -0.3, 0), false)
	Comic.box(self, Vector3(30, 16, 0.2), Color(0.42, 0.24, 0.72), Vector3(0, 7, -6), false)
	for k in 9:
		var star := Comic.box(self, Vector3(0.5, 0.5, 0.1), Color(1.0, 0.85, 0.3), Vector3(-5.5 + k * 1.4, 4.8 + sin(k * 1.7) * 1.2, -5.85), false)
		star.rotation.z = PI * 0.25
	_cam = Camera3D.new()
	_cam.fov = 40
	add_child(_cam)
	_cam.current = true
	_place_camera()


func _place_camera() -> void:
	# The hero stands left of center so the costume sheet has room on the right.
	if _close:
		var head := Vector3(0, 1.68, 0)
		if avatar and avatar.skeleton:
			head = avatar.bone_node("Head").global_position + Vector3(0, 0.08, 0)
		_cam.position = Vector3(head.x + 0.42, head.y - 0.02, 1.35)
		_cam.look_at(Vector3(head.x + 0.14, head.y - 0.08, 0))
	else:
		_cam.position = Vector3(1.3, 1.25, 5.2)
		_cam.look_at(Vector3(0.75, 1.0, 0))


func _spawn_avatar() -> void:
	var yaw := avatar.rotation.y if avatar else 0.35
	if avatar:
		avatar.queue_free()
	avatar = Avatar.new()
	avatar.editable = true
	add_child(avatar)
	avatar.build(gender, look)
	avatar.rotation.y = yaw
	avatar.play("idle", 0.0)
	_add_glow_hands()


func _add_glow_hands() -> void:
	var glow: Color = look.get("glow_color", Color(1, 0.5, 0.1))
	for bone in ["RightHand", "LeftHand"]:
		var n := avatar.bone_node(bone)
		for c in n.get_children():
			c.queue_free()
		var g := Comic.sphere(n, 0.06, glow, Vector3(0, 0.08, 0))
		g.material_override = Comic.glow_material(glow)


## Fills in every key the editor expects, so old or rolled looks always edit cleanly.
func _normalize() -> void:
	var defaults := {
		"body": {}, "height": 1.0, "skin": Avatar.SKIN_TONES[1], "hair": Avatar.HAIR[0], "costume": {}, "patterns": {},
		"accent": Color(1.0, 0.8, 0.1), "emblem": true, "emblem_color": Color(1.0, 0.8, 0.1),
		"glow_color": Game.power_info()["glow"], "glow": 0.0, "hair_style": "crop", "pieces": {}, "eye_color": Color(0.3, 0.45, 0.25),
	}
	for k in defaults:
		if not look.has(k):
			look[k] = defaults[k]
	for s in Avatar.BODY_SHAPES:
		if not (look["body"] as Dictionary).has(s):
			look["body"][s] = 0.0


func _changed() -> void:
	avatar.look = look
	avatar.refresh()


# --- UI -------------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)
	var title := UIKit.outlined("CREATE YOUR HERO", 56, UIKit.GOLD)
	title.position = Vector2(36, 18)
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.offset_left = Game.edge()
	_ui.offset_right = -Game.edge()
	_ui.add_child(title)
	# Pose and view buttons under the hero.
	var poses := HBoxContainer.new()
	poses.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	poses.position = Vector2(36, -90 if not Game.touch else -112)
	poses.add_theme_constant_override("separation", 10)
	_ui.add_child(poses)
	for p in [["IDLE", "idle"], ["RUN", "run"], ["CHEER", "cheer"], ["THUMBS UP", "thumbs_up"]]:
		var b := UIKit.button(p[0], Color(1, 1, 1), 20)
		b.pressed.connect(func() -> void: avatar.play(p[1], 0.2))
		poses.add_child(b)
	var view := UIKit.button("FACE / FULL", Color(0.75, 0.9, 1.0), 20)
	view.pressed.connect(func() -> void:
		_close = not _close
		_place_camera())
	poses.add_child(view)
	var hint := UIKit.label("Drag to spin your hero", 18, Color(1, 1, 1), false)
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.position = Vector2(40, -30)
	_ui.add_child(hint)
	# The costume sheet.
	var sheet := UIKit.panel(UIKit.PAPER)
	sheet.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	sheet.offset_left = -640
	sheet.offset_right = -24
	sheet.offset_top = 24
	sheet.offset_bottom = -24
	_ui.add_child(sheet)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	sheet.add_child(col)
	var nrow := HBoxContainer.new()
	nrow.add_theme_constant_override("separation", 8)
	col.add_child(nrow)
	nrow.add_child(UIKit.label("HERO NAME", 22, UIKit.RED))
	_name_edit = LineEdit.new()
	_name_edit.text = hero_name
	_name_edit.max_length = 20
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.add_theme_font_override("font", UIKit.bangers())
	_name_edit.add_theme_font_size_override("font_size", 30)
	_name_edit.text_changed.connect(func(t: String) -> void: hero_name = t)
	nrow.add_child(_name_edit)
	var dice := UIKit.button("🎲", UIKit.GOLD, 22)
	dice.tooltip_text = "Random name"
	dice.pressed.connect(func() -> void:
		hero_name = _random_name()
		_name_edit.text = hero_name)
	nrow.add_child(dice)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	col.add_child(tabs)
	for t in [["body", "BODY"], ["head", "HEAD"], ["costume", "COSTUME"], ["gear", "GEAR"]]:
		var b := UIKit.button(t[1], Color(0.85, 0.8, 0.95), 24)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(_show_tab.bind(t[0]))
		tabs.add_child(b)
		_tab_buttons[t[0]] = b
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	scroll.add_child(_content)
	var quick := HBoxContainer.new()
	quick.add_theme_constant_override("separation", 8)
	col.add_child(quick)
	var rnd := UIKit.button("⚡ RANDOMIZE", Color(1, 1, 1), 22)
	rnd.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rnd.pressed.connect(_randomize)
	quick.add_child(rnd)
	var pc := UIKit.button("POWER COLORS", Game.power_info()["suit"].lightened(0.35), 22)
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.pressed.connect(_power_colors)
	quick.add_child(pc)
	var go := HBoxContainer.new()
	go.add_theme_constant_override("separation", 8)
	col.add_child(go)
	var back := UIKit.button("BACK", Color(1, 1, 1), 24)
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/title.tscn"))
	go.add_child(back)
	var save := UIKit.button("✔ SAVE & PLAY", UIKit.GOLD, 32)
	save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save.pressed.connect(_save_and_play)
	go.add_child(save)
	# One shared palette popup for every color button.
	_popup = PopupPanel.new()
	_popup.add_theme_stylebox_override("panel", UIKit.panel_style(UIKit.PAPER))
	_ui.add_child(_popup)
	var pv := VBoxContainer.new()
	_popup.add_child(pv)
	_popup_grid = GridContainer.new()
	_popup_grid.columns = 7
	_popup_grid.add_theme_constant_override("h_separation", 6)
	_popup_grid.add_theme_constant_override("v_separation", 6)
	pv.add_child(_popup_grid)


func _show_tab(t: String) -> void:
	_tab = t
	for k in _tab_buttons:
		var b: Button = _tab_buttons[k]
		b.add_theme_stylebox_override("normal", UIKit.panel_style(UIKit.GOLD if k == t else Color(0.85, 0.8, 0.95), 4, 5))
	for c in _content.get_children():
		c.queue_free()
	match t:
		"body":
			_tab_body()
		"head":
			_tab_head()
		"costume":
			_tab_costume()
		"gear":
			_tab_gear()


func _section(text: String) -> void:
	var l := UIKit.label(text, 26, UIKit.VIOLET)
	_content.add_child(l)


func _row(text: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var l := UIKit.label(text, 19, UIKit.INK, false)
	l.custom_minimum_size = Vector2(150, 0)
	h.add_child(l)
	_content.add_child(h)
	return h


func _slider(text: String, value: float, lo: float, hi: float, cb: Callable) -> void:
	var h := _row(text)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.01
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(0, 32)
	s.value_changed.connect(cb)
	h.add_child(s)


func _swatch(c: Color, size := 40) -> StyleBoxFlat:
	var st := UIKit.panel_style(c, 3, 2)
	st.content_margin_left = 0
	st.content_margin_right = 0
	return st


## A button showing a color; pressing it opens the palette. `extras` adds named choices
## such as ["SKIN", null] (clear the region) or ["NONE", null] (take the piece off).
func _color_button(parent: Control, current: Variant, cb: Callable, extras: Array = [], label := "") -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(110, 40)
	b.text = label if current == null else ""
	b.add_theme_font_override("font", UIKit.bangers())
	b.add_theme_font_size_override("font_size", 18)
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(st, UIKit.INK)
	var shown: Color = current if current is Color else Color(0.92, 0.9, 0.86)
	for state in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(state, _swatch(shown.lightened(0.1) if state == "hover" else shown))
	b.pressed.connect(func() -> void: _open_palette(b, extras, cb))
	parent.add_child(b)
	return b


func _open_palette(from: Control, extras: Array, cb: Callable) -> void:
	for c in _popup_grid.get_children():
		c.queue_free()
	_popup_cb = cb
	for e in extras:
		var x := UIKit.button(e[0], Color(1, 1, 1), 16)
		x.custom_minimum_size = Vector2(46, 46)
		x.pressed.connect(func() -> void:
			_popup.hide()
			cb.call(e[1]))
		_popup_grid.add_child(x)
	for c in PALETTE:
		var sw := Button.new()
		sw.custom_minimum_size = Vector2(46, 46)
		for state in ["normal", "hover", "pressed", "focus"]:
			sw.add_theme_stylebox_override(state, _swatch(c.lightened(0.15) if state == "hover" else c))
		sw.pressed.connect(func() -> void:
			_popup.hide()
			cb.call(c))
		_popup_grid.add_child(sw)
	_popup.reset_size()
	var r := from.get_global_rect()
	_popup.position = Vector2i(int(r.position.x - 380), int(clampf(r.position.y, 20, get_viewport().get_visible_rect().size.y - 300)))
	_popup.popup()


# --- Tabs ---------------------------------------------------------------------------

func _tab_body() -> void:
	_section("BUILD")
	var g := _row("Body")
	for opt in [["male", "MALE"], ["female", "FEMALE"]]:
		var b := UIKit.button(opt[1], UIKit.GOLD if gender == opt[0] else Color(1, 1, 1), 20)
		b.pressed.connect(func() -> void:
			gender = opt[0]
			_spawn_avatar()
			_show_tab("body"))
		g.add_child(b)
	_slider("Height", float(look["height"]), 0.88, 1.12, func(v: float) -> void:
		look["height"] = v
		_changed())
	for s in [["Muscle", "Muscle"], ["Slim", "Slim"], ["Heavy", "Heavy"], ["Huge", "Hulking"]]:
		_slider(s[1], float(look["body"].get(s[0], 0.0)), 0.0, 1.0, func(v: float) -> void:
			look["body"][s[0]] = v
			_changed())
	_section("SKIN")
	var grid := GridContainer.new()
	grid.columns = 10
	grid.add_theme_constant_override("h_separation", 6)
	_content.add_child(grid)
	var tones: Array = Avatar.SKIN_TONES.duplicate()
	tones.append_array(EXTRA_SKIN)
	for t in tones:
		var b := Button.new()
		b.custom_minimum_size = Vector2(46, 46)
		for state in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(state, _swatch(t if state != "hover" else t.lightened(0.1)))
		b.pressed.connect(func() -> void:
			look["skin"] = t
			_changed())
		grid.add_child(b)
	_content.add_child(UIKit.label("The last four are mutant skin tones.", 16, Color(0.35, 0.32, 0.4), false))


func _tab_head() -> void:
	_section("HAIR")
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_content.add_child(grid)
	for id in Avatar.HAIR_STYLES:
		var b := UIKit.button(HAIR_NAMES.get(id, id).to_upper(), UIKit.GOLD if look["hair_style"] == id else Color(1, 1, 1), 20)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			look["hair_style"] = id
			_changed()
			_show_tab("head"))
		grid.add_child(b)
	var hc := _row("Hair color")
	_color_button(hc, look["hair"], func(c: Variant) -> void:
		look["hair"] = c
		_changed()
		_show_tab("head"))
	_section("FACE")
	var mk := _row("Mask")
	var mask: Variant = look["costume"].get("mask", null)
	_color_button(mk, mask, func(c: Variant) -> void:
		if c == null:
			look["costume"].erase("mask")
		else:
			look["costume"]["mask"] = c
		_changed()
		_show_tab("head"), [["NO", null]], "NO MASK")
	var ey := _row("Eyes")
	_color_button(ey, look["eye_color"], func(c: Variant) -> void:
		look["eye_color"] = c
		_changed()
		_show_tab("head"))


func _tab_costume() -> void:
	_section("SUIT")
	_content.add_child(UIKit.label("Pick SKIN to leave a part bare.", 16, Color(0.35, 0.32, 0.4), false))
	for r in REGION_ROWS:
		var key: String = r[0]
		var h := _row(r[1])
		var cur: Variant = look["costume"].get(key, null)
		_color_button(h, cur, func(c: Variant) -> void:
			if c == null:
				look["costume"].erase(key)
			else:
				look["costume"][key] = c
			_changed()
			_show_tab("costume"), [["SKIN", null]], "SKIN")
		var pat := int(look["patterns"].get(key, 0))
		var pb := UIKit.button(PATTERNS[pat].to_upper(), Color(0.9, 0.88, 0.95), 16)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.pressed.connect(func() -> void:
			look["patterns"][key] = (int(look["patterns"].get(key, 0)) + 1) % PATTERNS.size()
			_changed()
			_show_tab("costume"))
		h.add_child(pb)
	var ac := _row("Pattern color")
	_color_button(ac, look["accent"], func(c: Variant) -> void:
		look["accent"] = c
		_changed()
		_show_tab("costume"))
	_section("EMBLEM AND POWER")
	var em := _row("Chest emblem")
	var on := UIKit.button("ON" if look["emblem"] else "OFF", UIKit.GOLD if look["emblem"] else Color(1, 1, 1), 18)
	on.pressed.connect(func() -> void:
		look["emblem"] = not look["emblem"]
		_changed()
		_show_tab("costume"))
	em.add_child(on)
	_color_button(em, look["emblem_color"], func(c: Variant) -> void:
		look["emblem_color"] = c
		_changed()
		_show_tab("costume"))
	var gc := _row("Power glow")
	_color_button(gc, look["glow_color"], func(c: Variant) -> void:
		look["glow_color"] = c
		_changed()
		_add_glow_hands()
		_show_tab("costume"))
	_slider("Glow strength", float(look["glow"]), 0.0, 1.0, func(v: float) -> void:
		look["glow"] = v
		_changed())


func _tab_gear() -> void:
	_section("GEAR")
	_content.add_child(UIKit.label("Pick NONE to take a piece off.", 16, Color(0.35, 0.32, 0.4), false))
	for r in PIECE_ROWS:
		var key: String = r[0]
		var h := _row(r[1])
		var cur: Variant = look["pieces"].get(key, null)
		_color_button(h, cur, func(c: Variant) -> void:
			if c == null:
				look["pieces"].erase(key)
			else:
				look["pieces"][key] = c
			_changed()
			_show_tab("gear"), [["NONE", null]], "NONE")


# --- Quick starts and saving ---------------------------------------------------------

func _randomize() -> void:
	# Suit colors skip the browns so a costume never reads as bare skin.
	var suit_colors: Array = PALETTE.slice(0, 21) + PALETTE.slice(24)
	var c1: Color = suit_colors[rng.randi_range(0, suit_colors.size() - 1)]
	var c2: Color = suit_colors[rng.randi_range(0, suit_colors.size() - 1)]
	var c3: Color = suit_colors[rng.randi_range(0, suit_colors.size() - 1)]
	look["body"] = {"Muscle": rng.randf_range(0.2, 1.0), "Slim": rng.randf_range(0.0, 0.6), "Heavy": rng.randf_range(0.0, 0.4) * float(rng.randf() < 0.3), "Huge": rng.randf_range(0.0, 1.0) * float(rng.randf() < 0.25)}
	look["height"] = rng.randf_range(0.94, 1.08)
	look["skin"] = Avatar.SKIN_TONES[rng.randi_range(0, Avatar.SKIN_TONES.size() - 1)] if rng.randf() < 0.85 else EXTRA_SKIN[rng.randi_range(0, EXTRA_SKIN.size() - 1)]
	look["hair"] = (Avatar.HAIR + [c1, c2])[rng.randi_range(0, Avatar.HAIR.size() + 1)]
	look["hair_style"] = Avatar.HAIR_STYLES[rng.randi_range(0, Avatar.HAIR_STYLES.size() - 1)]
	var suit_map := {"torso": c1, "upperarm": c1, "forearm": c1 if rng.randf() < 0.6 else c2, "hands": c2, "hips": c2, "thighs": c1, "shins": c1 if rng.randf() < 0.5 else c2, "feet": c2}
	if rng.randf() < 0.6:
		suit_map["neck"] = c1
	if rng.randf() < 0.6:
		suit_map["mask"] = c2 if rng.randf() < 0.5 else c3
	look["costume"] = suit_map
	look["patterns"] = {"torso": [0, 0, 1, 2, 3, 4][rng.randi_range(0, 5)]}
	look["accent"] = c3
	look["emblem"] = rng.randf() < 0.7
	look["emblem_color"] = c2 if rng.randf() < 0.5 else c3
	var pieces := {}
	for k in ["boots", "gloves", "belt", "shoulders", "cape"]:
		if rng.randf() < 0.5:
			pieces[k] = [c1, c2, c3][rng.randi_range(0, 2)]
	look["pieces"] = pieces
	gender = "male" if rng.randf() < 0.5 else "female"
	_spawn_avatar()
	_show_tab(_tab)


func _power_colors() -> void:
	var info := Game.power_info()
	var suit: Color = info["suit"]
	var trim: Color = info["trim"]
	look["costume"] = {"torso": suit, "neck": suit, "upperarm": suit, "forearm": suit, "hands": trim, "hips": trim, "thighs": suit, "shins": trim, "feet": trim, "mask": trim}
	look["accent"] = trim
	look["emblem_color"] = trim
	look["glow_color"] = info["glow"]
	for k in look["pieces"].keys():
		look["pieces"][k] = trim if k != "cape" else suit.darkened(0.25)
	_changed()
	_add_glow_hands()
	_show_tab(_tab)


func _random_name() -> String:
	return "%s %s" % [NAME_A[rng.randi_range(0, NAME_A.size() - 1)], NAME_B[rng.randi_range(0, NAME_B.size() - 1)]]


func save_hero() -> void:
	if hero_name.strip_edges() == "":
		hero_name = _random_name()
	Game.save_hero({"name": hero_name.strip_edges(), "gender": gender, "look": look})


func _save_and_play() -> void:
	save_hero()
	Comic.sfx(get_tree(), avatar.global_position + Vector3.UP * 2.3, "LOOKING GOOD!", UIKit.GOLD, 120)
	await get_tree().create_timer(0.6).timeout
	get_tree().change_scene_to_file("res://scenes/city_map.tscn")


# --- Spin -------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_dragging = (event as InputEventMouseButton).pressed
	elif event is InputEventMouseMotion and _dragging:
		avatar.rotation.y += (event as InputEventMouseMotion).relative.x * 0.01


func _process(delta: float) -> void:
	var stick := Input.get_joy_axis(0, JOY_AXIS_RIGHT_X)
	if absf(stick) > 0.2:
		avatar.rotation.y += stick * 2.5 * delta
	if Input.is_action_just_pressed("pause") and not _popup.visible:
		get_tree().change_scene_to_file("res://scenes/title.tscn")
