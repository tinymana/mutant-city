extends Node
## Plays the phone version with pretend fingers:
##   godot --headless --path . res://tests/touch_test.tscn

var bad := 0
var count := 0
var main: Node
var hero: Hero
var pad: TouchPad


func _ready() -> void:
	_run.call_deferred()


func check(ok: bool, what: String) -> void:
	count += 1
	if not ok:
		bad += 1
	print("%s %s" % ["ok  " if ok else "FAIL", what])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
	await get_tree().process_frame


## Real touch events, sent the way the phone sends them.
func _finger(id: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = id
	e.position = pad.get_viewport().get_final_transform() * (pad.get_global_transform() * at)
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _slide(id: int, from: Vector2, to: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = id
	var t := pad.get_viewport().get_final_transform() * pad.get_global_transform()
	e.position = t * to
	e.relative = t.basis_xform(to - from)
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _run() -> void:
	Game.day_ends = false
	Game.hero_file = "user://touch_hero.json"
	Rpg.file = "user://touch_rpg.json"
	Rpg.reset()
	Game.level = 10
	Game.district_seed = 4242
	Game.district_style = "docks"
	Game.roll_build("fire")
	Game.set_movement("flight")
	Game.use_touch()
	Game.notch = 130.0
	for sc in ["title", "city_map", "creator", "base"]:
		if Game.career.is_empty():
			Game.load_career()
		var t: Node = load("res://scenes/%s.tscn" % sc).instantiate()
		add_child(t)
		await _frames(3)
		var view := get_viewport().get_visible_rect()
		var out: Array[String] = []
		var small: Array[String] = []
		for b in t.find_children("*", "Button", true, false):
			var bt := b as Button
			if not bt.is_visible_in_tree() or bt.text == "":
				continue
			var inside := false
			var up: Node = bt.get_parent()
			while up:
				if up is ScrollContainer:
					inside = true
				up = up.get_parent()
			if not inside and not view.grow(2.0).encloses(bt.get_global_rect()):
				out.append(bt.text)
			if bt.size.y < 60.0 and not inside:
				small.append(bt.text)
		check(out.is_empty(), "%s: every button is on the screen %s" % [sc, out])
		check(small.is_empty(), "%s: buttons are thumb-sized %s" % [sc, small])
		t.queue_free()
		await _frames(2)
	main = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	get_tree().current_scene = main
	await _frames(20)
	hero = main.hero
	pad = main.hud.pad
	hero.max_hp = 99999.0
	hero.hp = 99999.0
	main.director.set_process(false)
	main.life.sidekick.process_mode = Node.PROCESS_MODE_DISABLED
	check(pad != null and pad.size.x > 1000.0, "the phone controls are there")
	check(not main.hud._slot_row.is_visible_in_tree() or main.hud._slot_row.modulate.a == 0.0, "the keyboard bar isn't")
	# No two buttons that can show together overlap.
	var ids := pad.btn.keys()
	var clash: Array[String] = []
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			if String(ids[i]).begins_with("pickup") and String(ids[j]).begins_with("pickup"):
				continue
			if pad.spot(ids[i]).distance_to(pad.spot(ids[j])) < pad.btn[ids[i]]["r"] + pad.btn[ids[j]]["r"]:
				clash.append("%s/%s" % [ids[i], ids[j]])
	check(clash.is_empty(), "no buttons overlap %s" % [clash])
	for k in ids:
		var r: float = pad.btn[k]["r"]
		var c := pad.spot(k)
		if c.x - r < 0 or c.y - r < 0 or c.x + r > pad.size.x or c.y + r > pad.size.y:
			check(false, "%s is off the edge" % k)
	# Left thumb: walk, sprint, stop.
	var at := Vector2(280, pad.size.y - 260)
	_finger(0, at, true)
	_slide(0, at, at + Vector2(0, -110))
	await _frames(30)
	var sp := Vector2(hero.velocity.x, hero.velocity.z).length()
	check(sp > 5.0 and not Input.is_action_pressed("sprint"), "the stick runs (%.1f m/s)" % sp)
	_slide(0, at + Vector2(0, -110), at + Vector2(0, -190))
	await _frames(30)
	check(Vector2(hero.velocity.x, hero.velocity.z).length() > sp + 2.0, "pushed past the ring, it sprints (%.1f m/s)" % Vector2(hero.velocity.x, hero.velocity.z).length())
	# Right thumb at the same time: look.
	var yaw := hero._yaw
	var free := Vector2(pad.size.x * 0.62, pad.size.y * 0.42)
	_finger(1, free, true)
	_slide(1, free, free + Vector2(150, 0))
	await _frames(2)
	check(absf(hero._yaw - yaw) > 0.4 and Input.is_action_pressed("move_forward"), "you can look while you run")
	_finger(1, free, false)
	_finger(0, at, false)
	await _frames(25)
	check(Vector2(hero.velocity.x, hero.velocity.z).length() < 1.0, "let go and you stop")
	# A tap anywhere empty must not shoot.
	hero.powers.slots[0]["timer"] = 0.0
	hero._since_attack = 9.0
	_finger(1, free, true)
	await _frames(2)
	_finger(1, free, false)
	await _frames(4)
	check(hero._since_attack > 1.0, "tapping empty space doesn't attack")
	# Powers.
	for b in [["attack", 0], ["heavy", 1], ["power_area", 2]]:
		hero.endurance = 100.0
		hero.powers.slots[b[1]]["timer"] = 0.0
		hero._since_attack = 9.0
		_finger(2, pad.spot(b[0]), true)
		await _frames(3)
		_finger(2, pad.spot(b[0]), false)
		await _frames(5)
		check(hero._since_attack < 1.0, "%s fires from its button" % hero.powers.slots[b[1]]["name"])
		await _frames(20)
	check(not Input.is_action_pressed("attack"), "and nothing stays stuck down")
	# Hold to keep shooting, and drag from the button to aim.
	yaw = hero._yaw
	_finger(2, pad.spot("attack"), true)
	_slide(2, pad.spot("attack"), pad.spot("attack") + Vector2(-120, 0))
	await _frames(3)
	check(Input.is_action_pressed("attack") and absf(hero._yaw - yaw) > 0.25, "you can aim from the attack button")
	_finger(2, pad.spot("attack"), false)
	await _frames(8)
	# A very quick tap.
	hero.global_position = main.district.hero_spawn + Vector3(0, 0.3, 0)
	await _frames(20)
	_finger(3, pad.spot("jump"), true)
	_finger(3, pad.spot("jump"), false)
	var top := 0.0
	for i in 30:
		await get_tree().physics_frame
		top = maxf(top, hero.velocity.y)
	check(top > 4.0, "even the quickest tap jumps")
	await _frames(40)
	_finger(3, pad.spot("movement_power"), true)
	await _frames(3)
	_finger(3, pad.spot("movement_power"), false)
	await _frames(10)
	check(hero.flying and pad.btn["descend"]["on"] and pad.btn["jump"]["text"] == "UP", "FLY takes off and brings up UP and DOWN")
	hero._land_from_flight(false)
	hero.flying = false
	# The camera helps you fight.
	var e := Enemy.new()
	e.setup("thug", hero, main.district)
	main.add_child(e)
	e.global_position = hero.global_position + Basis(Vector3.UP, hero._yaw + 0.9) * Vector3(0, 0, -8)
	e.max_hp = 9000.0
	e.hp = 9000.0
	await _frames(5)
	hero.set_target(null)
	hero.powers.slots[0]["timer"] = 0.0
	hero.endurance = 100.0
	_finger(2, pad.spot("attack"), true)
	await _frames(50)
	var to := e.global_position - hero.global_position
	check(hero.target == e and absf(angle_difference(hero._yaw, atan2(-to.x, -to.z))) < 0.45, "shooting finds the nearest villain and turns to them (%.2f)" % absf(angle_difference(hero._yaw, atan2(-to.x, -to.z))))
	# Pausing drops everything.
	_finger(3, pad.spot("pause"), true)
	await _frames(2)
	for i in 6:
		await get_tree().process_frame
	check(get_tree().paused and main.hud._pause.visible, "the pause button pauses")
	check(not Input.is_action_pressed("attack"), "and lets go of the trigger")
	Input.action_release("pause")
	main.hud.toggle_pause()
	await _frames(3)
	check(not get_tree().paused, "and back")
	e.queue_free()
	# What you read is tappable.
	var mid: Vector2 = pad.get_global_transform().affine_inverse() * (main.hud._hp_box.get_global_transform() * (main.hud._hp_box.size * 0.5))
	_finger(4, mid, true)
	for i in 4:
		await get_tree().process_frame
	check(main.hud.sheet.visible, "tapping your health opens the hero sheet")
	main.hud.sheet.close()
	await _frames(2)
	# The word on the work button.
	main.hud._on_prompt("HOLD E: CLEAR THE WRECK", 0.3)
	main.hud._offer("")
	pad._refresh()
	check(pad.btn["use"]["on"] and pad.btn["use"]["text"] == "HOLD" and not main.hud._prompt.text.contains("E:"), "work prompts become a button")
	main.hud._on_prompt("", 0.0)
	main.hud._offer("E: TALK TO DOTTIE")
	check(pad.use_text == "TALK", "so do people to talk to")
	main.hud._offer("G: TEAM UP WITH DOCTOR MAYBE")
	check(pad.use_text == "TEAM UP" and pad.use_action == "team", "and heroes to team up with")
	# Far people nap; near ones don't.
	hero.global_position = main.district.hero_spawn
	await _frames(90)
	var asleep := 0
	var awake := 0
	var wrong := 0
	for c in get_tree().get_nodes_in_group("civilians"):
		if not (c as Node).can_process():
			continue
		var d := (c as Node3D).global_position.distance_to(hero.global_position)
		if c._napping:
			asleep += 1
			if d < Gfx.crowd_range() - 8.0:
				wrong += 1
		else:
			awake += 1
	check(asleep > awake and wrong == 0, "far-away people nap (%d asleep, %d awake)" % [asleep, awake])
	var sleeper: Civilian = null
	for c in get_tree().get_nodes_in_group("civilians"):
		if c._napping and not c.trapped and c.avatar.process_mode == Node.PROCESS_MODE_DISABLED:
			sleeper = c
			break
	sleeper.grab()
	check(sleeper.avatar.process_mode != Node.PROCESS_MODE_DISABLED, "and wake up when something happens to them")
	sleeper.drop(Vector3.UP * 3.0)
	await _frames(20)
	check(sleeper.avatar.ragdolling, "properly awake")
	print("TOUCH TEST %s (%d checks, %d failed)" % ["PASSED" if bad == 0 else "FAILED", count, bad])
	get_tree().quit(bad)
