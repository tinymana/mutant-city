extends Node
## Character creator review shots (needs a display):
##   godot --path . --rendering-method gl_compatibility res://tests/creator_shots.tscn -- --out=/tmp/creator

var out := "/tmp/creator"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("saved ", name)


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _run() -> void:
	var game: Node = get_node("/root/Game")
	game.day_ends = false
	game.hero_file = "user://test_hero.json"
	game.hero = {}
	game.roll_build("hydro")
	var c: Node = load("res://scenes/creator.tscn").instantiate()
	get_tree().root.add_child(c)
	await _wait(1.0)
	await _shot("01_body")
	c._show_tab("head")
	await _wait(0.3)
	await _shot("02_head")
	c._show_tab("costume")
	await _wait(0.3)
	await _shot("03_costume")
	c._show_tab("gear")
	c.look["pieces"] = {"cape": Color(0.7, 0.08, 0.1), "boots": Color(0.07, 0.06, 0.08), "gloves": Color(0.07, 0.06, 0.08), "belt": Color(1.0, 0.8, 0.1), "shoulders": Color(0.75, 0.75, 0.78)}
	c._changed()
	c._show_tab("gear")
	await _wait(0.3)
	await _shot("04_gear")
	for i in 3:
		c.rng.seed = 100 + i
		c._randomize()
		c.avatar.rotation.y = 0.3 + i * 0.6
		await _wait(0.6)
		await _shot("05_random_%d" % i)
	c._close = true
	c._place_camera()
	await _wait(0.3)
	await _shot("06_face")
	c.hero_name = "Captain Test"
	c.save_hero()
	print("saved hero: ", game.has_hero(), " ", game.hero_name())
	game.hero = {}
	game.load_hero()
	print("reloaded hero: ", game.has_hero(), " ", game.hero_name(), " gender=", game.hero.get("gender"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_hero.json"))
	get_tree().quit()
