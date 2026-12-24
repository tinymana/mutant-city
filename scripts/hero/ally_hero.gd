class_name AllyHero
extends CharacterBody3D
## Another hero in the city, run by the computer: they patrol the streets, pitch in when
## you're fighting nearby, and can join your team. Teammates stick with you, go after
## your target, and never break the city (that's your job).

const NAMES := [
	"Captain Overtime", "Moth Lady", "The Plumber", "Kid Voltage", "Granny Gravity", "Sir Loin", "Night Nurse Nova",
	"Doctor Maybe", "Ultra Doug", "Lady Tectonic", "The Understudy", "Pigeon Prime", "Miss Demeanor", "Brick Shorthouse",
	"Señor Tornado", "The Beige Avenger", "Cold Brew", "Wrecking Belle", "Static Clingon", "Professor Punch",
]
const GROUPS := ["Night Shift", "Capes Anonymous", "The B-Team", "Block Party", "Union Local 7"]
const CHATTER := [
	"Anyone else hear that?", "Need one more for a raid downtown.", "Who keeps parking on the sidewalk?",
	"Just hit level up! Buying myself a hot dog.", "Reminder: capes are machine wash COLD.", "Red Hand on 4th. Again.",
	"Whoever leveled that tower, the insurance lady is looking for you.", "Anyone selling boots?",
	"I threw a car. I put it back. We're good.", "Noodles at Mama Quan's after patrol?", "My sidekick quit.",
]
const RUN := 11.0
const FLY := 34.0

var hero_name := ""
var group_name := ""
var level := 1
var power := "fire"
var color := Color.WHITE
var teamed := false
var hp := 100.0
var max_hp := 100.0
var hero: Hero
var district: District
var avatar: Avatar
var flying := false
var foe: Node3D
var _goal := Vector3.ZERO
var _pause := 0.0
var _shoot := 1.0
var _think := 0.0
var _face := 0.0
var _pitch := 0.0
var _cruise := 0.0
var _slot := 0
var _tag: Label3D
var _busy := 0.0


func setup(h: Hero, d: District, nm: String, rng: RandomNumberGenerator) -> void:
	hero = h
	district = d
	hero_name = nm
	add_to_group("ally_heroes")
	collision_layer = 0
	collision_mask = Combat.WORLD
	group_name = GROUPS[rng.randi_range(0, GROUPS.size() - 1)]
	level = clampi(Game.level + rng.randi_range(-1, 3), 1, Rpg.MAX_LEVEL)
	var sets: Array = Game.POWER_SETS.keys()
	power = sets[rng.randi_range(0, sets.size() - 1)]
	color = Game.POWER_SETS[power]["glow"]
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	avatar = Avatar.new()
	add_child(avatar)
	avatar.build("male" if rng.randf() < 0.5 else "female", _look(rng))
	avatar.play("idle", 0.0)
	_tag = Label3D.new()
	_tag.font = Comic.font()
	_tag.font_size = 44
	_tag.outline_size = 12
	_tag.outline_modulate = Comic.INK
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.pixel_size = 0.009
	_tag.position.y = 2.45
	add_child(_tag)
	_retag()
	_goal = global_position


## A costume of their own: the power's look with shuffled colors.
func _look(rng: RandomNumberGenerator) -> Dictionary:
	var l := Avatar.hero_look(power)
	var a := Color.from_hsv(rng.randf(), rng.randf_range(0.5, 0.9), rng.randf_range(0.35, 0.95))
	var b := Color.from_hsv(rng.randf(), rng.randf_range(0.1, 0.8), rng.randf_range(0.6, 1.0))
	for k in l["costume"]:
		l["costume"][k] = b if k in ["hips", "hands", "shins", "feet", "mask"] else a
	l["accent"] = b
	l["emblem_color"] = b
	var pieces := {"boots": b, "gloves": b, "belt": b}
	if rng.randf() < 0.55:
		pieces["cape"] = b.darkened(0.2)
	if rng.randf() < 0.3:
		pieces["shoulders"] = b
	l["pieces"] = pieces
	l["body"] = {"Muscle": rng.randf_range(0.1, 0.8)}
	l["height"] = rng.randf_range(0.93, 1.07)
	return l


func _retag() -> void:
	_tag.text = "%s  LV %d\n<%s>" % [hero_name, level, group_name]
	_tag.modulate = Color(0.5, 1.0, 0.6) if teamed else Color(0.6, 0.88, 1.0)


func set_teamed(on: bool) -> void:
	teamed = on
	if on:
		add_to_group("teammates")
		level = maxi(level, Game.level)
		if global_position.distance_to(hero.global_position) > 30.0:
			_drop_in()
		avatar.play_once("thumbs_up", "idle", 0.15, 1.3)
		_busy = 0.9
	else:
		remove_from_group("teammates")
		_goal = district.random_street_point()
	max_hp = 100.0 + level * 6.0
	hp = max_hp
	_retag()


func say(text: String) -> void:
	Rpg.feed.emit("%s: %s" % [hero_name, text], Color(0.7, 0.85, 1.0))


func _physics_process(delta: float) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	_busy = maxf(0.0, _busy - delta)
	_shoot -= delta
	_think -= delta
	if _think <= 0.0:
		_think = 0.35
		foe = _pick_foe()
		_plan()
	var to := _goal - global_position
	var flat := Vector3(to.x, 0.0, to.z)
	var far := flat.length()
	# Too far behind to catch up (teleporting heroes, super speed): drop in nearby.
	if teamed and global_position.distance_to(hero.global_position) > (75.0 if foe else 45.0):
		_drop_in()
		return
	flying = global_position.x < 2000.0 and (far > 26.0 or to.y > 2.5 or (teamed and hero.flying) or (flying and not is_on_floor() and to.y > -1.0 and far > 3.0))
	var want := Vector3.ZERO
	if _busy <= 0.0:
		if flying:
			var aim := to + Vector3.UP * (4.0 if far > 12.0 else 0.0)
			want = aim.limit_length(1.0) * minf(FLY, 6.0 + aim.length() * 1.6)
			if is_on_wall():
				want.y = 16.0
		elif far > 1.4:
			want = flat.normalized() * minf(RUN, 3.0 + far * 1.5)
	if flying:
		velocity = velocity.lerp(want, 1.0 - exp(-3.5 * delta))
	else:
		velocity.x = move_toward(velocity.x, want.x, 40.0 * delta)
		velocity.z = move_toward(velocity.z, want.z, 40.0 * delta)
		velocity.y -= 24.0 * delta
	move_and_slide()
	if global_position.y < -5.0:
		_drop_in()
	if foe and is_instance_valid(foe) and _shoot <= 0.0 and _busy <= 0.0:
		_attack()
	_animate(delta)


func _pick_foe() -> Node3D:
	if teamed and hero.target_ok(hero.target) and hero._since_attack < 6.0:
		return hero.target
	var best: Node3D = null
	var best_d := 26.0 if teamed else 20.0
	for g in ["enemies", "titans"]:
		for n in get_tree().get_nodes_in_group(g):
			var e := n as Node3D
			if e == null or n.get("dead"):
				continue
			# Only join fights that have started: an idle crew is yours to open on.
			if e is Enemy and not (e as Enemy).aggro:
				continue
			var d := e.global_position.distance_to(global_position)
			if d < best_d:
				best_d = d
				best = e
	return best


func _plan() -> void:
	if foe:
		var away := global_position - foe.global_position
		away.y = 0.0
		var ring := 16.0 if foe is Titan else 9.0
		if away.length() < ring * 0.6 or away.length() > ring * 1.6:
			_goal = foe.global_position + (away.normalized() if away.length() > 0.1 else Vector3.RIGHT) * ring
			_goal.y = maxf(0.0, hero.global_position.y if hero.flying else 0.0)
		else:
			_goal = global_position
		return
	if teamed:
		var side := -1.0 if _slot % 2 == 0 else 1.0
		var back := hero.forward_flat()
		# Beside you and a little ahead, never between you and the camera.
		_goal = hero.global_position + back * (1.5 - _slot * 0.6) + back.cross(Vector3.UP) * side * (3.6 + _slot * 0.9)
		return
	# Patrol: pick a corner, get there, look around, pick another.
	if Vector2(_goal.x - global_position.x, _goal.z - global_position.z).length() < 2.5:
		_pause -= 0.35
		if _pause <= 0.0:
			_pause = randf_range(2.0, 8.0)
			_goal = district.random_street_point()


func _attack() -> void:
	_shoot = randf_range(0.8, 1.25)
	var at := hero.target_point(foe)
	var from := global_position + Vector3.UP * 1.4
	if from.distance_to(at) > 32.0:
		return
	_face = atan2(at.x - from.x, at.z - from.z)
	avatar.aim_arm(true, at - from, 1.0)
	var dmg := (7.0 if teamed else 4.0) * (1.0 + (level - 1) * 0.06)
	var me := self
	Projectile.launch(get_tree().current_scene, from + (at - from).normalized() * 0.8, (at - from).normalized() * 42.0, color, 0.24, Combat.WORLD | Combat.ENEMIES, func(p: Vector3, c: Object) -> void:
		var r := Combat.receiver_of(c)
		# Bad guys only: teammates never add to your bill.
		if r is Enemy or r is Titan:
			AllyHero.strike(r, {"damage": dmg, "point": p, "color": color, "push": 2.0}, me if is_instance_valid(me) else null), 0.0, [get_rid()])


## A teammate lands a hit. In a friend's city the villains live on the host's machine, so
## the hit is sent there.
static func strike(r: Object, info: Dictionary, who: Node3D) -> void:
	if r is Enemy and (r as Enemy).puppet:
		if not (r as Enemy).dead:
			Net.hit_foe(r, info)
		return
	if r is Titan and (r as Titan).puppet:
		Net.hit_titan(float(info["damage"]), info["point"], info.has("stun") or info.has("freeze"))
		return
	info["source"] = who
	r.take_hit(info)


func _drop_in() -> void:
	var back := hero.forward_flat()
	global_position = hero.global_position + back * 1.0 + back.cross(Vector3.UP) * (-3.0 if _slot % 2 == 0 else 3.0) + Vector3.UP * 1.0
	velocity = Vector3.ZERO
	Comic.burst(get_tree(), global_position + Vector3.UP, color, 12, 4.0, 0.3, 0.35)


func _animate(delta: float) -> void:
	var hs := Vector2(velocity.x, velocity.z).length()
	# Name tags keep a readable size: small up close, a bit bigger far away.
	var cam := get_viewport().get_camera_3d()
	if cam:
		var cd := cam.global_position.distance_to(global_position)
		_tag.visible = cd > 3.5 and cd < 90.0
		_tag.pixel_size = 0.009 * clampf(cd / 16.0, 0.3, 2.5)
	if _shoot < 0.35 and hs > 0.6:
		_face = atan2(velocity.x, velocity.z)
	elif foe == null and hs > 0.6:
		_face = atan2(velocity.x, velocity.z)
	var air := flying and not is_on_floor()
	_cruise = move_toward(_cruise, smoothstep(8.0, 18.0, velocity.length()) if air else 0.0, 3.0 * delta)
	_pitch = lerpf(_pitch, 1.35 * _cruise, 6.0 * delta)
	var yaw := lerp_angle(avatar.rotation.y, _face, 9.0 * delta)
	avatar.rotation = Vector3(0.0, yaw, 0.0)
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _pitch)
	avatar.basis = b
	avatar.position = Vector3.UP - b * Vector3.UP
	avatar.set_fly_pose((1.0 - _cruise) if air else 0.0, _cruise if air else 0.0)
	avatar.set_cape(0.1 + clampf(velocity.length() / 25.0, 0.0, 1.0) * 0.6, 0.2 + _cruise * 0.5)
	if _busy > 0.0:
		return
	if air or hs < 0.4:
		avatar.play("idle", 0.2)
	else:
		avatar.move_anim("run", hs, 0.15)
	if _shoot > 0.5 and foe == null:
		avatar.aim_arm(true, Vector3.FORWARD, 0.0)
