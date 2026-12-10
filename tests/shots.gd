extends Node
## Renders review screenshots (needs a display, e.g. xvfb-run):
##   godot --path . --rendering-method gl_compatibility res://tests/shots.tscn -- --out=/tmp/shots

var out := "/tmp/shots"
var quick := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		if a == "--quick":
			quick = true
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("saved ", name)


func _run() -> void:
	var game: Node = get_node("/root/Game")
	game.day_ends = false
	game.district_seed = 4242
	game.roll_build("fire")
	game.set_movement("none")
	var title: Node = load("res://scenes/title.tscn").instantiate()
	get_tree().root.add_child(title)
	await _wait(20)
	await _shot("01_title")
	title.queue_free()
	await _wait(2)
	var main: Node = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	var hero: Hero = main.hero
	hero.max_hp = 99999.0
	hero.hp = 99999.0
	await _wait(60)
	if quick:
		await _shot("02_street")
		hero.global_position = main.district.intersections[7] + Vector3(-3, 0.5, 4)
		hero._yaw = -0.6
		hero._pitch = -0.05
		await _wait(30)
		await _shot("02b_corner")
		hero.global_position += Vector3(0, 30, 0)
		hero.flying = true
		hero._pitch = -0.5
		await _wait(20)
		await _shot("02c_above")
		hero.flying = false
		var qb: Building = main.district.buildings[3]
		qb.damage_floor(1, 99999.0, qb.global_position)
		await _wait(40)
		hero.global_position = qb.site_position() + Vector3.UP * 0.5
		hero._yaw = atan2(qb.front_dir.x, qb.front_dir.z)
		main.jobs.scan()
		main.jobs.spawn_ambient("fire")
		main.jobs.spawn_ambient("help")
		await _wait(30)
		await _shot("07_repair")
		main.hud._offer_travel_power()
		await _wait(10)
		await _shot("08_travel_pick")
		get_tree().paused = false
		main.hud.show_debrief()
		await _wait(10)
		await _shot("09_debrief")
		get_tree().quit()
		return
	await _shot("02_street")
	# Turn to face the action and let a wave arrive.
	main.director._stage_t = 0.0
	await _wait(240)
	hero._yaw += PI * 0.7
	await _wait(10)
	hero.powers.use(1)
	await _wait(6)
	await _shot("03_fight")
	hero.powers.use(2)
	await _wait(8)
	await _shot("04_nova")
	# Knock down a building and look at it.
	var b: Building = main.district.buildings[3]
	b.damage_floor(1, 99999.0, b.global_position + Vector3.UP * 5.0)
	hero.global_position = b.site_position() + Vector3.UP * 0.5
	hero._yaw = atan2(b.front_dir.x, b.front_dir.z)
	hero._pitch = 0.35
	await _wait(20)
	await _shot("05_collapse")
	await _wait(60)
	await _shot("06_rubble")
	# Skip to the repair phase.
	for e in get_tree().get_nodes_in_group("enemies"):
		e.queue_free()
	main.jobs.scan()
	await _wait(30)
	await _shot("07_repair")
	main.hud._offer_travel_power()
	await _wait(10)
	await _shot("08_travel_pick")
	get_tree().paused = false
	main.hud.show_debrief()
	await _wait(10)
	await _shot("09_debrief")
	get_tree().quit()
