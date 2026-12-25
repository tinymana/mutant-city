class_name Civilian
extends CharacterBody3D
## A city resident: a real, randomly rolled person (see Avatar.random_civilian_look). They
## stroll the sidewalks, stop to look around, run from fights, and some get trapped under
## rubble until a hero digs them out in the repair phase.

signal rescued
## A tied-up hostage caught your blast.
signal struck

var trapped := false
## Held hostage indoors: stands still until you untie them.
var tied := false
var _struck_t := 0.0
var saved := false
var home := Vector3.ZERO
var avatar: Avatar
var _target := Vector3.ZERO
var _flee_from := Vector3.ZERO
var _flee_time := 0.0
var _pause := 0.0
var _idle_anim := "idle"
var _help: Label3D
var _t := 0.0
## In a titan's jaws.
var held := false
var _fall_t := 0.0
## Knocked over by a hero: gets up shaking it off and runs, instead of cheering.
var _angry := false
var _look_t := randf() * 0.4


func setup(rng: RandomNumberGenerator, is_trapped := false, outfits: Array = []) -> void:
	add_to_group("civilians")
	collision_layer = Combat.CIVILIANS
	collision_mask = Combat.WORLD
	trapped = is_trapped
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	cs.shape = cap
	cs.position.y = 0.85
	add_child(cs)
	var gender := "male" if rng.randf() < 0.5 else "female"
	avatar = Avatar.new()
	add_child(avatar)
	avatar.build(gender, Avatar.random_civilian_look(rng, gender, outfits))
	avatar.rotation.y = rng.randf() * TAU
	_idle_anim = ["idle", "idle_alt", "idle_alt", "thumbs_up"][rng.randi_range(0, 3)] if rng.randf() < 0.35 else "idle"
	home = global_position
	_target = home
	_pause = rng.randf_range(0.0, 4.0)
	if trapped:
		_help = Label3D.new()
		_help.text = "HELP!"
		_help.font = Comic.font()
		_help.font_size = 84
		_help.outline_size = 18
		_help.outline_modulate = Comic.INK
		_help.modulate = Color(1, 1, 1)
		_help.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_help.no_depth_test = true
		_help.pixel_size = 0.01
		_help.position.y = 2.6
		add_child(_help)
		avatar.play("knock_down", 0.0)


## Hurt in the street (a city job): lying down, calling out until a hero helps.
func set_hurt() -> void:
	if _help:
		_help.text = "OUCH… HELP?"
		_help.modulate = Color(1.0, 0.7, 0.8)


func panic(from: Vector3) -> void:
	if trapped or saved or tied:
		return
	_flee_from = from
	_flee_time = 4.0
	_pause = 0.0


func rescue() -> void:
	if saved:
		return
	Game.repair_blame(self, global_position)
	saved = true
	trapped = false
	if _help:
		_help.text = "THANKS!"
		_help.modulate = Color(1.0, 0.85, 0.2)
	Comic.burst(get_tree(), global_position + Vector3.UP, Color(1.0, 0.9, 0.3), 14, 4.0)
	rescued.emit()
	avatar.play_once("get_up", "cheer", 0.15, 1.4)
	var tw := create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(avatar, "scale", Vector3(0.05, 0.05, 0.05), 0.35)
	tw.tween_callback(queue_free)


## Snatched by a titan.
func _show_help(text: String, color: Color) -> void:
	if _help == null:
		_help = Label3D.new()
		_help.font = Comic.font()
		_help.font_size = 84
		_help.outline_size = 18
		_help.outline_modulate = Comic.INK
		_help.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_help.no_depth_test = true
		_help.pixel_size = 0.01
		_help.position.y = 2.6
		add_child(_help)
	_help.font_size = 84
	_help.pixel_size = 0.01
	_help.position.y = 2.6
	_help.text = text
	_help.modulate = color
	_help.visible = true


func grab() -> void:
	held = true
	velocity = Vector3.ZERO
	collision_layer = 0
	avatar.nap(false)
	avatar.play("fall", 0.1)
	if _help == null:
		_help = Label3D.new()
		_help.font = Comic.font()
		_help.font_size = 84
		_help.outline_size = 18
		_help.outline_modulate = Comic.INK
		_help.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_help.no_depth_test = true
		_help.pixel_size = 0.01
		_help.position.y = 2.6
		add_child(_help)
	_help.text = "HEEELP!"
	_help.modulate = Color(1, 1, 1)
	_help.visible = true


## Dropped when a hero makes the titan let go: tumbles down, gets up and cheers.
func drop(vel: Vector3) -> void:
	held = false
	collision_layer = Combat.CIVILIANS
	_fall_t = 0.0
	avatar.ragdoll(vel)
	if _help:
		_help.text = "THANK YOU!"
		_help.modulate = Color(1.0, 0.85, 0.2)


## Caught in a hero's blast: knocked flat, and the city won't forget it.
func take_hit(info: Dictionary) -> void:
	if tied and Combat.by_hero(info) and _t > _struck_t:
		_struck_t = _t + 1.0
		struck.emit()
	if held or tied or trapped or avatar.ragdolling or not Combat.by_hero(info):
		return
	var kb: Vector3 = info.get("knockback", Vector3.ZERO)
	var away: Vector3 = global_position - info.get("point", global_position) + Vector3.UP * 0.5
	var push := kb if kb.length() > 1.0 else away.normalized() * 4.0
	Game.hurt_residents(1)
	Game.cause_damage(30000, 7.0, global_position, "resident", self)
	Comic.sfx(get_tree(), global_position + Vector3.UP * 2.2, ["OW!", "HEY!", "MY BACK!"].pick_random(), Color(1, 1, 1), 90)
	_fall_t = 0.0
	_angry = true
	collision_layer = 0
	avatar.ragdoll(push + Vector3.UP * 2.0)
	_flee_from = info.get("point", global_position)


## Hit by falling concrete.
func crushed(by_hero: bool, from: Vector3) -> void:
	if held or tied or trapped or saved or avatar.ragdolling:
		return
	if by_hero:
		Game.hurt_residents(1)
		Game.cause_damage(30000, 5.0, global_position, "resident", self)
	Comic.sfx(get_tree(), global_position + Vector3.UP * 2.2, "OW!", Color(1, 1, 1), 90)
	_fall_t = 0.0
	_angry = true
	collision_layer = 0
	avatar.ragdoll((global_position - from).normalized() * 3.0 + Vector3.UP * 2.0)
	_flee_from = from


## A building came down on them: stuck in the rubble until somebody digs them out.
func bury(by_hero: bool) -> void:
	if held or trapped or saved:
		return
	if avatar.ragdolling:
		avatar.end_ragdoll()
	trapped = true
	if by_hero:
		Game.hurt_residents(1)
		Game.cause_damage(60000, 6.0, global_position, "resident buried", self)
	_show_help("HELP! I'M UNDER HERE!", Color(1, 1, 1))
	avatar.nap(false)
	avatar.play("knock_down", 0.1)


## A line in a speech bubble.
func say(text: String, color := Color(1, 1, 1)) -> void:
	if trapped or held or saved or avatar.ragdolling:
		return
	_show_help(text, color)
	_help.font_size = 52
	_help.pixel_size = 0.007
	_help.position.y = 2.35
	var tw := create_tween()
	tw.tween_interval(3.2)
	tw.tween_callback(func() -> void:
		if not trapped and not saved and not held:
			_help.visible = false
			_help.font_size = 84
			_help.pixel_size = 0.01
			_help.position.y = 2.6)


func eaten() -> void:
	queue_free()


## Far away and nothing going on: they stand still and cost next to nothing.
var _napping := false
var _nap_t := randf() * 0.5


func _far(delta: float) -> bool:
	_nap_t -= delta
	if _nap_t <= 0.0:
		_nap_t = 0.5
		var far := not (held or avatar.ragdolling or _flee_time > 0.0 or saved or _angry)
		if far:
			var reach := Gfx.crowd_range()
			for h in get_tree().get_nodes_in_group("heroes"):
				if (h as Node3D).global_position.distance_squared_to(global_position) < reach * reach:
					far = false
		if far != _napping:
			_napping = far
			avatar.nap(far and not trapped and not tied)
	return _napping and not (held or avatar.ragdolling or _flee_time > 0.0 or saved)


func _physics_process(delta: float) -> void:
	_t += delta
	if _far(delta):
		return
	if held:
		return
	# People glance at a hero who comes close.
	_look_t -= delta
	if _look_t <= 0.0 and not avatar.ragdolling:
		_look_t = 0.4
		var near: Node3D = null
		for h in get_tree().get_nodes_in_group("heroes"):
			if (h as Node3D).global_position.distance_to(global_position) < 7.0:
				near = h
		if near and not trapped:
			avatar.look_at_point(near.global_position + Vector3.UP * 1.6, 0.0, 0.9)
		else:
			avatar.look_at_point(global_position, 0.0, 0.0)
	if avatar.ragdolling:
		_fall_t += delta
		var hips := avatar.hips_position()
		global_position = Vector3(hips.x, hips.y - 0.9, hips.z)
		if _fall_t > 0.8 and (avatar.ragdoll_settled() or _fall_t > 3.0):
			var at := avatar.end_ragdoll()
			var hit := Combat.ray(self, at + Vector3.UP * 2.0, at + Vector3.DOWN * 30.0, Combat.WORLD, [get_rid()])
			global_position = (hit["position"] if not hit.is_empty() else at) + Vector3.UP * 0.05
			home = global_position
			_target = home
			_pause = 4.0
			collision_layer = Combat.CIVILIANS
			if _angry:
				# Hurt by a hero: stays down until someone helps them up.
				_angry = false
				trapped = true
				_show_help("OUCH… HELP?", Color(1.0, 0.7, 0.8))
				avatar.play("knock_down", 0.2)
				return
			else:
				avatar.play_once("get_up", "cheer", 0.1, 1.4)
			if _help:
				var tw := create_tween()
				tw.tween_interval(3.5)
				tw.tween_callback(func() -> void: _help.visible = false)
		return
	if trapped:
		if _help:
			_help.position.y = 2.6 + sin(_t * 4.0) * 0.12
		return
	if saved:
		return
	# When the city stops trusting its hero, people back away from you.
	if Game.trust < 35.0 and _flee_time <= 0.0 and fmod(_t, 0.5) < delta:
		for h in get_tree().get_nodes_in_group("heroes"):
			if (h as Node3D).global_position.distance_to(global_position) < 9.0:
				panic((h as Node3D).global_position)
	var speed := 1.5
	if _flee_time > 0.0:
		_flee_time -= delta
		var away := global_position - _flee_from
		away.y = 0.0
		_target = global_position + away.normalized() * 6.0
		speed = 5.5
	elif _pause > 0.0:
		_pause -= delta
		speed = 0.0
	elif global_position.distance_to(_target) < 1.0:
		_target = home + Vector3(randf_range(-10, 10), 0, randf_range(-10, 10))
		_pause = randf_range(1.0, 6.0) if randf() < 0.5 else 0.0
	var dir := _target - global_position
	dir.y = 0.0
	if speed > 0.0 and dir.length() > 0.2:
		dir = dir.normalized()
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		avatar.rotation.y = lerp_angle(avatar.rotation.y, atan2(dir.x, dir.z), 8.0 * delta)
		avatar.move_anim("run" if speed > 3.0 else "walk", speed, 0.25)
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		avatar.play(_idle_anim, 0.35)
	velocity.y = 0.0 if is_on_floor() else velocity.y - 24.0 * delta
	move_and_slide()
	if get_slide_collision_count() > 0 and _flee_time <= 0.0:
		_target = home
