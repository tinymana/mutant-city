extends Node
## Renders the city map and an aerial and street view of every district style:
##   godot --path . --rendering-method gl_compatibility res://tests/district_shots.tscn -- --out=/tmp/districts

var out := "/tmp/districts"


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


func _run() -> void:
	var game: Node = get_node("/root/Game")
	game.day_ends = false
	game.district_seed = 4242
	game.roll_build("fire")
	game.set_movement("flight")
	var map: Node = load("res://scenes/city_map.tscn").instantiate()
	get_tree().root.add_child(map)
	await get_tree().create_timer(0.5).timeout
	await _shot("00_map")
	map.queue_free()
	if OS.get_environment("MAP_ONLY") != "":
		get_tree().quit()
		return
	var ids: Array = Island.ORDER if OS.get_environment("ONLY") == "" else OS.get_environment("ONLY").split(",")
	for id in ids:
		game.district_style = id
		game.mode = "street"
		var main: Node = load("res://scenes/main.tscn").instantiate()
		get_tree().root.add_child(main)
		get_tree().current_scene = main
		main.director.set_process(false)
		await get_tree().create_timer(0.8).timeout
		var cam := Camera3D.new()
		cam.far = 1500
		main.add_child(cam)
		cam.position = Vector3(-190, 120, 170)
		cam.look_at(Vector3(10, 40, 0))
		cam.current = true
		await get_tree().create_timer(0.2).timeout
		await _shot("%s_aerial" % id)
		var hero: Hero = main.hero
		hero.global_position = main.district.intersections[8] + Vector3(-3, 0.5, 4)
		hero._yaw = -0.7
		hero._pitch = 0.05
		cam.current = false
		hero.camera.current = true
		await get_tree().create_timer(0.6).timeout
		await _shot("%s_street" % id)
		main.queue_free()
		await get_tree().create_timer(0.2).timeout
	get_tree().quit()
