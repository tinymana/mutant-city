extends Node
## Titan test fight, filmed (needs a display, e.g. xvfb-run):
##   godot --path . --rendering-method gl_compatibility res://tests/titan_shots.tscn -- --out=/tmp/titan
## Tyrannox rises, stomps through the district, tail-swipes, stamps and fires its breath
## beam, then falls. A chase camera grabs frames along the way.

var out := "/tmp/titan"
var cam: Camera3D
var main: Node
var titan: Titan
var frame := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("saved ", name)


## Frames the titan from a spot beside it, looking at a point on its body.
func _frame(side: float, dist: float, height: float, look_h: float) -> void:
	var f := titan.forward()
	var right := f.cross(Vector3.UP)
	cam.global_position = titan.global_position + f * dist * 0.55 + right * side * dist + Vector3.UP * height
	cam.look_at(titan.global_position + Vector3.UP * look_h, Vector3.UP)


func _run() -> void:
	var game: Node = get_node("/root/Game")
	game.district_seed = 4242
	game.roll_build("fire")
	game.set_movement("flight")
	game.mode = "titan"
	main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	var hero: Hero = main.hero
	hero.max_hp = 99999.0
	hero.hp = 99999.0
	await _wait(5)
	titan = main.director.titan
	cam = Camera3D.new()
	cam.fov = 60
	cam.far = 1200
	main.add_child(cam)
	cam.current = true
	# Rising from the street.
	await _wait(80)
	_frame(1.0, 85.0, 10.0, 22.0)
	await _shot("01_rise")
	await _wait(120)
	_frame(-1.0, 80.0, 14.0, 26.0)
	await _shot("02_roar")
	# Let it walk into the blocks.
	hero.global_position = titan.global_position + titan.forward() * 70.0 + Vector3.UP * 1.0
	await _wait(200)
	_frame(1.0, 70.0, 8.0, 14.0)
	await _shot("03_walk")
	await _wait(32)
	await _shot("03b_walk_step")
	await _wait(150)
	_frame(-0.9, 90.0, 45.0, 10.0)
	await _shot("04_wreckage")
	# Stomp.
	titan._begin("stomp")
	await _wait(55)
	_frame(1.0, 80.0, 18.0, 18.0)
	await _shot("05_stomp_up")
	await _wait(22)
	await _shot("06_stomp_hit")
	await _wait(60)
	# Tail swipe.
	titan._begin("swipe")
	await _wait(60)
	_frame(-1.0, 90.0, 35.0, 12.0)
	await _shot("07_swipe")
	await _wait(80)
	# Car toss.
	var car: Car = null
	for c in main.district.cars:
		if is_instance_valid(c) and not c.is_wreck:
			car = c
			break
	car.global_position = titan.global_position + titan.forward() * 14.0 + Vector3(0, 0.2, 0)
	hero.global_position = titan.global_position + titan.forward() * 55.0 + titan.forward().cross(Vector3.UP) * 10.0 + Vector3.UP
	titan._prey = car
	titan._begin("grab_car")
	await _wait(55)
	_frame(1.0, 75.0, 10.0, 14.0)
	await _shot("07b_lunge")
	await _wait(50)
	await _shot("07c_car_in_jaws")
	await _wait(42)
	await _shot("07d_car_thrown")
	await _wait(45)
	await _shot("07e_car_boom")
	# Snatch, then a rescue.
	var civ := Civilian.new()
	main.district.add_child(civ)
	civ.global_position = titan.global_position + titan.forward() * 13.0 + Vector3(0, 0.3, 0)
	civ.setup(main.district.rng)
	titan._prey = civ
	titan._begin("snatch")
	await _wait(95)
	_frame(1.0, 70.0, 14.0, 24.0)
	await _shot("07f_snatched")
	for k in 3:
		titan.take_hit({"damage": 60.0, "point": titan.bone_pos("head")})
	await _wait(20)
	await _shot("07g_dropped")
	await _wait(150)
	cam.global_position = civ.global_position + Vector3(6, 3, 6)
	cam.look_at(civ.global_position + Vector3.UP, Vector3.UP)
	await _shot("07h_saved")
	await _wait(60)
	# Breath beam.
	hero.global_position = titan.global_position + titan.forward() * 60.0 + titan.forward().cross(Vector3.UP) * 15.0 + Vector3.UP
	titan._begin("breath")
	await _wait(100)
	_frame(1.0, 80.0, 18.0, 24.0)
	await _shot("08_charge")
	await _wait(60)
	_frame(1.2, 100.0, 45.0, 8.0)
	await _shot("09_beam")
	await _wait(60)
	await _shot("10_beam_sweep")
	await _wait(120)
	# Down it goes: hit from the side so it topples across the street.
	_frame(1.0, 95.0, 25.0, 14.0)
	titan.take_hit({"damage": 999999.0, "point": titan.global_position + titan.forward().cross(Vector3.UP) * 15.0})
	await _wait(70)
	await _shot("11_fall_start")
	await _wait(40)
	await _shot("11b_falling")
	await _wait(60)
	await _shot("12_down")
	# Aftermath from the hero's view.
	cam.current = false
	hero.camera.current = true
	await _wait(10)
	await _shot("13_hud")
	print("floors lost: ", main.director.district.buildings.reduce(func(acc, b): return acc + (b.floors.size() - b.intact_floors()), 0))
	get_tree().quit()
