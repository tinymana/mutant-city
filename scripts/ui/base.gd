extends Node3D
## Your base: where the day ends. A hideout with your accolades on show (a trophy for
## every titan you've beaten, Gazette clippings pinned to the wall, your records, the Keys
## to the City once you earn them) and a TV that plays the nightly news about your day.

var _ui: CanvasLayer
var _news: PanelContainer
var _headline: Label
var _type_t := 0.0
var _small: HBoxContainer
var _cam: Camera3D
var _t := 0.0

const TONE := {
	"good": ["GOOD PRESS", Color(0.36, 0.86, 0.42)],
	"neutral": ["MIXED REVIEWS", Color(1.0, 0.8, 0.1)],
	"bad": ["BAD PRESS", Color(0.95, 0.3, 0.25)],
}


func _ready() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Game.fit(1.25)
	if Game.career.is_empty():
		Game.load_career()
	_room()
	_accolades()
	_hero()
	_ui = CanvasLayer.new()
	add_child(_ui)
	_build_news()


# --- The room -------------------------------------------------------------------

func _room() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.03, 0.1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.38, 0.62)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.glow_enabled = true
	env.glow_intensity = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var wall := Color(0.3, 0.22, 0.42)
	var brick := Color(0.42, 0.26, 0.3)
	Comic.box(self, Vector3(16, 0.2, 13), Color(0.22, 0.17, 0.2), Vector3(0, -0.1, 0.5))
	Comic.box(self, Vector3(9, 0.05, 6), Color(0.55, 0.2, 0.25), Vector3(0, 0.03, 0.8), false)
	Comic.box(self, Vector3(16, 5, 0.3), wall, Vector3(0, 2.5, -5.0))
	Comic.box(self, Vector3(0.3, 5, 13), brick, Vector3(-7.5, 2.5, 0.5))
	Comic.box(self, Vector3(0.3, 5, 13), wall, Vector3(7.5, 2.5, 0.5))
	Comic.box(self, Vector3(16, 0.2, 13), Color(0.12, 0.08, 0.16), Vector3(0, 5.0, 0.5))
	# A big window on the right wall: the city at night.
	Comic.box(self, Vector3(0.1, 2.6, 6.0), Color(0.08, 0.06, 0.2), Vector3(7.33, 2.6, -0.5), false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in 9:
		var h := rng.randf_range(0.6, 2.3)
		var z := -3.2 + i * 0.68
		var b := Comic.box(self, Vector3(0.05, h, 0.5), Color(0.14, 0.1, 0.28), Vector3(7.3, 1.3 + h * 0.5, z), false)
		b.name = "Skyline%d" % i
		for k in int(h * 3):
			if rng.randf() < 0.6:
				var lit := MeshInstance3D.new()
				var q := BoxMesh.new()
				q.size = Vector3(0.02, 0.08, 0.08)
				lit.mesh = q
				lit.material_override = Comic.glow_material(Color(1.0, 0.85, 0.45))
				lit.position = Vector3(7.27, 1.4 + k * 0.3, z + rng.randf_range(-0.15, 0.15))
				add_child(lit)
	for y in [1.3, 3.9]:
		Comic.box(self, Vector3(0.14, 0.14, 6.2), Comic.INK, Vector3(7.3, y, -0.5))
	# TV on a low stand, couch facing it, a lamp.
	Comic.box(self, Vector3(4.2, 0.7, 1.0), Color(0.25, 0.16, 0.12), Vector3(0, 0.35, -4.2))
	Comic.box(self, Vector3(3.6, 2.1, 0.22), Comic.INK, Vector3(0, 1.85, -4.3))
	var screen := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(3.3, 1.85, 0.05)
	screen.mesh = sm
	screen.material_override = Comic.glow_material(Color(0.35, 0.55, 1.0))
	screen.position = Vector3(0, 1.85, -4.17)
	add_child(screen)
	var tv_light := OmniLight3D.new()
	tv_light.light_color = Color(0.5, 0.65, 1.0)
	tv_light.light_energy = 1.6
	tv_light.omni_range = 5.5
	tv_light.position = Vector3(0, 1.8, -3.2)
	add_child(tv_light)
	var logo := _sign("NIGHTLY\nNEWS", Vector3(0, 1.85, -4.13), 64, Color(1, 1, 1))
	logo.modulate = Color(1.0, 0.92, 0.95)
	var couch := Color(0.2, 0.42, 0.55)
	Comic.box(self, Vector3(4.0, 0.55, 1.3), couch, Vector3(0, 0.45, 2.6))
	Comic.box(self, Vector3(4.0, 1.0, 0.35), couch.darkened(0.15), Vector3(0, 1.0, 3.2))
	for x in [-2.1, 2.1]:
		Comic.box(self, Vector3(0.35, 0.8, 1.3), couch.darkened(0.1), Vector3(x, 0.7, 2.6))
	Comic.box(self, Vector3(0.12, 1.8, 0.12), Comic.INK, Vector3(-6.2, 0.9, -1.0))
	Comic.sphere(self, 0.35, Color(1.0, 0.85, 0.5), Vector3(-6.2, 1.95, -1.0))
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.78, 0.5)
	lamp.light_energy = 1.3
	lamp.omni_range = 7.0
	lamp.position = Vector3(-6.0, 2.2, -0.8)
	add_child(lamp)
	_cam = Camera3D.new()
	_cam.fov = 62.0
	_cam.position = Vector3(0, 2.9, 6.4)
	add_child(_cam)
	_cam.look_at(Vector3(0, 1.7, -3.0))
	_cam.current = true


# --- What you've earned ---------------------------------------------------------

func _accolades() -> void:
	var c := Game.career
	# Trophy shelf over the TV: one trophy per titan beaten, empty stands for the rest.
	Comic.box(self, Vector3(9.0, 0.16, 0.6), Color(0.3, 0.2, 0.14), Vector3(0, 3.45, -4.75))
	var titans: Array = c.get("titans", [])
	for i in 6:
		var x := -3.75 + i * 1.5
		var won := i < titans.size()
		var gold := Color(1.0, 0.78, 0.2) if won else Color(0.35, 0.3, 0.42)
		Comic.box(self, Vector3(0.6, 0.18, 0.4), Comic.INK.lightened(0.15), Vector3(x, 3.62, -4.7))
		if won:
			Comic.box(self, Vector3(0.14, 0.4, 0.14), gold, Vector3(x, 3.9, -4.7))
			var cup := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.32
			cm.bottom_radius = 0.1
			cm.height = 0.45
			cup.mesh = cm
			cup.material_override = Comic.material(gold)
			cup.position = Vector3(x, 4.3, -4.7)
			add_child(cup)
			_sign(str(titans[i]).to_upper(), Vector3(x, 3.32, -4.43), 24, gold)
		else:
			_sign("?", Vector3(x, 3.95, -4.6), 48, gold)
	_sign("TITANS BEATEN", Vector3(0, 4.75, -4.83), 40, Color(1.0, 0.85, 0.3))
	# The Keys to the City, if you've earned them.
	if c.get("keys", false):
		var key := Node3D.new()
		key.position = Vector3(-5.6, 3.2, -4.8)
		key.rotation.z = -0.5
		add_child(key)
		var gold := Color(1.0, 0.8, 0.2)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.25
		tm.outer_radius = 0.42
		ring.mesh = tm
		ring.material_override = Comic.material(gold)
		ring.rotation.x = PI * 0.5
		key.add_child(ring)
		Comic.box(key, Vector3(0.14, 1.3, 0.1), gold, Vector3(0, -0.95, 0))
		Comic.box(key, Vector3(0.32, 0.14, 0.1), gold, Vector3(0.18, -1.45, 0))
		Comic.box(key, Vector3(0.24, 0.14, 0.1), gold, Vector3(0.14, -1.2, 0))
		_sign("KEYS TO THE CITY", Vector3(-5.6, 1.6, -4.8), 26, gold)
	# Records on the right of the TV.
	_sign("DAYS ON PATROL\n%d" % int(c.get("day", 0)), Vector3(4.6, 2.6, -4.8), 34, Color(1, 1, 1))
	_sign("BIGGEST WRECK\n%s" % WreckMeter.commas(int(c.get("best_wreck", 0))), Vector3(4.6, 1.6, -4.8), 30, Color(1.0, 0.55, 0.4))
	_sign("GOOD %d · MIXED %d · BAD %d" % [int(c.get("good", 0)), int(c.get("neutral", 0)), int(c.get("bad", 0))], Vector3(4.6, 0.95, -4.8), 22, Color(0.8, 0.8, 1.0))
	var past: Array = c.get("reports", [])
	if not past.is_empty():
		var lg := str(past[-1]["grade"])
		_sign("YEAR %d GRADE: %s" % [int(past[-1]["year"]), lg], Vector3(4.6, 3.05 + 0.25, -4.8), 34, (YearBook.COLORS[lg] as Color).lightened(0.35))
	# Gazette clippings pinned to the left wall, newest first.
	var clips: Array = c.get("clippings", [])
	var shown := 0
	for k in range(clips.size() - 1, -1, -1):
		if shown >= 8:
			break
		var clip: Dictionary = clips[k]
		var col := shown % 2
		var row := shown / 2
		var pos := Vector3(-7.32, 3.6 - row * 0.85, -2.6 + col * 2.2)
		var tone: Color = TONE.get(str(clip.get("tone", "neutral")), TONE["neutral"])[1]
		var paper := Comic.box(self, Vector3(0.04, 0.72, 2.0), Color(0.95, 0.92, 0.82), pos, false)
		paper.rotation.x = (randf() - 0.5) * 0.08
		Comic.box(self, Vector3(0.05, 0.08, 2.0), tone, pos + Vector3(0, 0.32, 0), false)
		var l := _sign("DAY %d · %s" % [int(clip.get("day", 0)), str(clip.get("text", ""))], pos + Vector3(0.05, -0.02, 0), 20, Comic.INK, false)
		l.rotation.y = PI * 0.5
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.width = 760
		shown += 1
	if shown > 0:
		var head := _sign("THE GAZETTE", Vector3(-7.3, 4.45, -1.5), 34, Color(1.0, 0.9, 0.6))
		head.rotation.y = PI * 0.5


func _sign(text: String, pos: Vector3, size: int, color: Color, outline := true) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = Comic.font()
	l.font_size = size
	l.pixel_size = 0.006
	l.modulate = color
	l.outline_size = 10 if outline else 0
	l.outline_modulate = Comic.INK
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position = pos
	add_child(l)
	return l


func _hero() -> void:
	if not Game.build.has("look"):
		return
	var a := Avatar.new()
	add_child(a)
	a.build(Game.build.get("gender", "male"), Game.build["look"])
	# Standing by the TV, turned toward you.
	a.position = Vector3(-2.7, 0.05, -1.6)
	a.rotation.y = 0.45
	a.play("idle", 0.0)


# --- The nightly news -----------------------------------------------------------

func _build_news() -> void:
	var r: Dictionary = Game.last_day
	if r.is_empty():
		r = {"tone": "neutral", "headline": "QUIET NIGHT IN MUTANT CITY", "stories": ["No patrol today."], "signoff": "We'll be watching.", "lines": [], "day": int(Game.career.get("day", 0))}
	var tone: Array = TONE.get(str(r["tone"]), TONE["neutral"])
	_news = UIKit.pad(UIKit.panel(UIKit.NIGHT), 34, 26)
	_news.set_anchors_preset(Control.PRESET_CENTER)
	_news.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_news.grow_vertical = Control.GROW_DIRECTION_BOTH
	_news.custom_minimum_size = Vector2(1180, 0)
	_ui.add_child(_news)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	_news.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var brand := UIKit.outlined("MUTANT CITY NIGHTLY NEWS", 44, UIKit.RED)
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(brand)
	top.add_child(UIKit.label("%s · ● LIVE" % (("%s, YEAR %d" % [str(r["month"]).to_upper(), int(r["year"])]) if r.has("month") else "DAY %d" % int(r.get("day", 0))), 26, Color(1, 0.35, 0.3)))
	var banner := UIKit.pad(UIKit.panel(tone[1]), 18, 6)
	v.add_child(banner)
	var bl := UIKit.label("%s  ·  with %s" % [tone[0], NightlyNews.ANCHOR], 26, UIKit.INK)
	banner.add_child(bl)
	_headline = UIKit.outlined("", 62, Color(1, 1, 1))
	_headline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_headline.custom_minimum_size = Vector2(1100, 0)
	_headline.set_meta("full", str(r["headline"]))
	v.add_child(_headline)
	if r.get("keys", false):
		v.add_child(UIKit.outlined("BREAKING: THE MAYOR HANDS OUR HERO THE KEYS TO THE CITY!", 34, UIKit.GOLD))
	if r.has("memo"):
		var ml := UIKit.label(str(r["memo"]), 28, UIKit.GOLD)
		ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ml.custom_minimum_size = Vector2(1100, 0)
		v.add_child(ml)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 36)
	v.add_child(row)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 8)
	sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sv)
	for s in r.get("stories", []):
		var l := UIKit.label("• " + str(s), 24, Color(0.92, 0.9, 1.0), false)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(620, 0)
		sv.add_child(l)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	sv.add_child(gap)
	sv.add_child(UIKit.label("\"%s\"" % str(r["signoff"]), 28, UIKit.GOLD))
	var numbers := UIKit.pad(UIKit.panel(UIKit.PAPER), 22, 16)
	numbers.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(numbers)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 10)
	numbers.add_child(nv)
	nv.add_child(UIKit.label("BY THE NUMBERS", 26, UIKit.RED))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 4)
	nv.add_child(grid)
	for line in r.get("lines", []):
		grid.add_child(UIKit.label(str(line[0]), 19, UIKit.INK, false))
		grid.add_child(UIKit.label(str(line[1]), 22, UIKit.VIOLET))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 18)
	var bgap := Control.new()
	bgap.custom_minimum_size = Vector2(0, 4)
	v.add_child(bgap)
	v.add_child(buttons)
	var due := Game.career.get("report") is Dictionary
	var next := UIKit.button("SEE YOUR REPORT CARD" if due else "NEXT DAY")
	next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next.pressed.connect(_next_day)
	buttons.add_child(next)
	var look := UIKit.button("LOOK AROUND", Color(1, 1, 1))
	look.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	look.pressed.connect(func() -> void:
		_news.visible = false
		_small.visible = true)
	buttons.add_child(look)
	var menu := UIKit.button("MENU", Color(1, 1, 1))
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://scenes/title.tscn"))
	buttons.add_child(menu)
	next.grab_focus()
	# Small buttons while you look around the base.
	_small = HBoxContainer.new()
	_small.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_small.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_small.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_small.offset_right = -36
	_small.offset_bottom = -32
	_small.add_theme_constant_override("separation", 12)
	_small.visible = false
	_ui.add_child(_small)
	var again := UIKit.button("WATCH THE NEWS", Color(1, 1, 1), 26)
	again.pressed.connect(func() -> void:
		_news.visible = true
		_small.visible = false)
	_small.add_child(again)
	var next2 := UIKit.button("REPORT CARD" if due else "NEXT DAY", UIKit.GOLD, 26)
	next2.pressed.connect(_next_day)
	_small.add_child(next2)


func _next_day() -> void:
	if Game.career.get("report") is Dictionary:
		_news.visible = false
		_small.visible = false
		var card := ReportCard.new()
		_ui.add_child(card)
		card.show_card(Game.career["report"])
		return
	Game.last_day = {}
	get_tree().change_scene_to_file("res://scenes/city_map.tscn")


func _process(delta: float) -> void:
	_t += delta
	# The headline types itself out like a news crawl.
	if _headline and _headline.text.length() < str(_headline.get_meta("full")).length():
		_type_t += delta
		_headline.text = str(_headline.get_meta("full")).substr(0, int(_type_t * 38.0))
	# A slow drift of the camera around the room.
	if _cam:
		var look_target := Vector3(0, 1.7, -3.0) if _news.visible else Vector3(-1.5 + sin(_t * 0.15) * 3.5, 2.4, -3.0)
		_cam.position = Vector3(sin(_t * 0.12) * 0.8, 2.9, 6.4)
		_cam.look_at(look_target)
