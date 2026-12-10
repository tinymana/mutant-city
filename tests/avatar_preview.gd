extends Node3D
## Renders a line-up of avatars for review (needs a display):
##   godot --path . --rendering-method gl_compatibility res://tests/avatar_preview.tscn -- --out=/tmp/av

var out := "/tmp/av"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.45, 0.7)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.36, 0.6)
	env.ambient_light_energy = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, -30, 0)
	sun.light_color = Color(1.0, 0.88, 0.78)
	sun.shadow_enabled = true
	add_child(sun)
	Comic.box(self, Vector3(20, 0.2, 10), Color(0.62, 0.6, 0.66), Vector3(0, -0.1, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var looks := [
		["male", Avatar.hero_look("fire"), "idle"],
		["female", Avatar.hero_look("hydro"), "idle_fight"],
		["male", Avatar.hero_look("gravity"), "run"],
		["female", Avatar.random_civilian_look(rng), "walk"],
		["male", Avatar.random_civilian_look(rng), "idle_alt"],
	]
	looks[0][1]["hair_style"] = "mohawk"
	looks[1][1]["hair_style"] = "ponytail"
	looks[2][1]["pieces"] = {"shoulders": Color(0.15, 0.1, 0.2), "belt": Color(1, 0.8, 0.1), "boots": Color(0.15, 0.1, 0.2), "gloves": Color(0.15, 0.1, 0.2)}
	looks[2][1]["hair_style"] = "crop"
	looks[3][1]["hair_style"] = "long"
	looks[4][1]["hair_style"] = "afro"
	looks[2][1]["body"] = {"Huge": 1.0}
	looks[2][1]["patterns"] = {"torso": 3}
	for i in looks.size():
		var a := Avatar.new()
		add_child(a)
		a.position = Vector3(-4.0 + i * 2.0, 0, 0)
		a.build(looks[i][0], looks[i][1])
		a.play(looks[i][2], 0.0)
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0, 1.4, 7.5)
	cam.look_at(Vector3(0, 1.0, 0))
	cam.fov = 55
	cam.current = true
	_run.call_deferred()


func _run() -> void:
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/lineup.png")
	print("saved lineup")
	for i in 30:
		await get_tree().process_frame
	var cam := get_viewport().get_camera_3d()
	cam.position = Vector3(-4.0, 1.75, 1.3)
	cam.look_at(Vector3(-4.0, 1.68, 0))
	cam.fov = 30
	for i in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/closeup.png")
	print("saved closeup")
	await _crowd()
	get_tree().quit()


## A crowd of residents and the Red Hand gang, to check variety.
func _crowd() -> void:
	for c in get_children():
		if c is Avatar:
			c.queue_free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in 14:
		var a := Avatar.new()
		add_child(a)
		var g := "male" if rng.randf() < 0.5 else "female"
		a.build(g, Avatar.random_civilian_look(rng, g))
		a.position = Vector3(-7.0 + (i % 7) * 2.3, 0, -2.2 * float(i / 7))
		a.play(["idle", "walk", "idle_alt", "clap"][i % 4], 0.0)
	var gang := ["thug", "thug", "gunner", "brute", "boss"]
	for i in gang.size():
		var a := Avatar.new()
		add_child(a)
		a.build("female" if i == 1 else "male", Avatar.gang_look(gang[i], rng))
		a.scale = Vector3.ONE * (1.25 if gang[i] == "brute" else (1.6 if gang[i] == "boss" else 1.0))
		a.position = Vector3(-6.0 + i * 2.8, 0, 2.6)
		a.play("idle_fight", 0.0)
	var cam := get_viewport().get_camera_3d()
	cam.position = Vector3(0, 3.2, 12.5)
	cam.look_at(Vector3(0, 1.0, 0))
	cam.fov = 55
	for i in 40:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out + "/crowd.png")
	print("saved crowd")
