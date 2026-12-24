class_name Sidekick
extends AllyHero
## Your randomly rolled sidekick (see SidekickRoll). Follows you everywhere, fights with
## one odd power, fixes things when it's quiet, and has one bad habit you pay for. The
## longer you work together, the better they hit and the less they break. T throws them.

const FASTBALL := 30.0
const LEAP := 24.0
const BOND_MAX := 10

var data := {}
## How big they are next to a person.
var size := 1.0
var pw := {}
var flier := false
## A friend's sidekick: their machine runs it, ours shows it.
var ghost := false
var fast_t := 0.0
var _habit_t := 40.0
var _nurse_t := 4.0
var _voice_t := 20.0
var _job := {}
var _job_t := 0.0
var _job_think := 2.0
var _air := false
var _air_w := 0.0
var _land_w := 0.0
var _throw := {}
var _nap := 0.0
var _net_pos := Vector3.ZERO
var _net_yaw := 0.0
var _net_air := false
var _spin := 0.0


static func bond_of(d: Dictionary) -> int:
	return clampi(1 + int(sqrt(float(d.get("xp", 0)) / 6.0)), 1, BOND_MAX)


func bond() -> int:
	return bond_of(data)


func begin(h: Hero, d: District, who: Dictionary) -> void:
	hero = h
	district = d
	data = who
	hero_name = str(who["name"])
	size = float(who["feet"]) / 6.0
	pw = SidekickRoll.POWERS[who["power"]]
	color = pw["color"]
	flier = bool(SidekickRoll.CREATURES[who["kind"]].get("fly", false))
	level = Game.level
	add_to_group("sidekicks")
	collision_layer = 0
	collision_mask = Combat.WORLD if not ghost else 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36 * size
	cap.height = 1.8 * size
	cs.shape = cap
	cs.position.y = 0.9 * size
	add_child(cs)
	avatar = Avatar.new()
	add_child(avatar)
	avatar.build("male", SidekickRoll.look(who))
	SidekickRoll.dress(avatar, who)
	avatar.play("idle", 0.0)
	_tag = Label3D.new()
	_tag.font = Comic.font()
	_tag.font_size = 44
	_tag.outline_size = 12
	_tag.outline_modulate = Comic.INK
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.position.y = 2.5 * size + 0.3
	_tag.modulate = Color(1.0, 0.85, 0.4)
	_tag.text = hero_name
	add_child(_tag)
	_goal = global_position
	_net_pos = global_position
	_habit_t = randf_range(35.0, 60.0)


func say(text: String) -> void:
	Rpg.feed.emit("%s: %s" % [hero_name, text], Color(1.0, 0.85, 0.45))


func shout(text: String, big := 80, c := Color(1.0, 0.85, 0.4)) -> void:
	Comic.sfx(get_tree(), global_position + Vector3.UP * (2.3 * size + 0.7), text, c, big)


## Working together makes you closer.
func closer(xp: int) -> void:
	if ghost:
		return
	var was := bond()
	data["xp"] = int(data["xp"]) + xp
	Rpg._dirty = true
	if bond() > was:
		shout("BEST FRIENDS! LV %d" % bond(), 110, Color(1.0, 0.6, 0.85))
		Rpg.feed.emit("You and %s are closer (level %d). They hit harder and break less." % [hero_name, bond()], Color(1.0, 0.7, 0.9))
		Rpg.changed.emit()


# --- Getting around -----------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if ghost:
		_follow(delta)
		return
	if hero == null or not is_instance_valid(hero):
		return
	_busy = maxf(0.0, _busy - delta)
	_shoot -= delta
	_think -= delta
	_nurse_t -= delta
	fast_t = maxf(0.0, fast_t - delta)
	if not _throw.is_empty():
		_ride(delta)
		return
	if _nap > 0.0:
		_nap -= delta
		if _nap <= 0.0:
			shout("I'M UP! I'M UP!")
	if _think <= 0.0:
		_think = 0.3
		level = Game.level
		foe = _pick_foe() if _nap <= 0.0 else null
		_plan()
	_live(delta)
	var to := _goal - global_position
	var flat := Vector3(to.x, 0.0, to.z)
	var far := flat.length()
	var apart := hero.global_position - global_position
	if hero.flying and not flier:
		apart.y = 0.0
	if apart.length() > (80.0 if foe else 55.0) or global_position.y < -6.0:
		_drop_in()
		return
	if _nap > 0.0 or _busy > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, 40.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 40.0 * delta)
		velocity.y -= 26.0 * delta
		move_and_slide()
	elif flier and global_position.x < 2000.0 and (far > 14.0 or absf(to.y) > 3.0 or hero.flying or foe):
		flying = true
		var aim := to + Vector3.UP * (3.0 if foe or far > 14.0 else 0.6)
		velocity = velocity.lerp(aim.limit_length(1.0) * minf(FLY, 5.0 + aim.length() * 1.6) + (Vector3.UP * 14.0 if is_on_wall() else Vector3.ZERO), 1.0 - exp(-3.5 * delta))
		move_and_slide()
	else:
		flying = false
		var floor_now := is_on_floor()
		if floor_now and _air:
			_touch_down()
		if floor_now and (far > 13.0 or to.y > 2.2) and global_position.x < 2000.0:
			_leap(to)
		elif floor_now:
			var run := RUN * (0.8 + 0.3 * size)
			var want := flat.normalized() * minf(run, 2.0 + far * 1.6) if far > 0.8 + size * 0.5 else Vector3.ZERO
			velocity.x = move_toward(velocity.x, want.x, 50.0 * delta)
			velocity.z = move_toward(velocity.z, want.z, 50.0 * delta)
		elif is_on_wall() and to.y > -1.0:
			# Up and over.
			velocity.y = maxf(velocity.y, 13.0)
		velocity.y -= 26.0 * delta
		_air = not floor_now
		move_and_slide()
	if foe and is_instance_valid(foe) and _shoot <= 0.0 and _busy <= 0.0 and _nap <= 0.0:
		_attack()
	_animate(delta)
	Net.sidekick_at(self)


## A jump that lands where they're going.
func _leap(to: Vector3) -> void:
	var flat := Vector3(to.x, 0, to.z)
	var t := clampf(flat.length() / LEAP, 0.65, 1.7)
	velocity = flat / t
	velocity.y = clampf(to.y / t + 13.0 * t, 8.0, 34.0)
	_air = true
	avatar.play("jump", 0.08)
	Sound.at("jump", global_position, -4.0, clampf(1.5 - size * 0.4, 0.6, 1.4))


func _touch_down() -> void:
	_land_w = 1.0
	if size > 1.25:
		Sound.at("land_big", global_position, -6.0)
		Comic.ring(get_tree(), global_position + Vector3.UP * 0.1, 2.2 * size, Color(0.85, 0.8, 0.7), 0.3)
		if is_instance_valid(hero) and hero.global_position.distance_to(global_position) < 18.0:
			hero.shake(0.12 * size)
	else:
		Sound.at("land", global_position, -6.0, 1.3)


func _drop_in() -> void:
	_throw = {}
	super._drop_in()
	_goal = global_position


func _plan() -> void:
	if foe:
		_job = {}
		var away := global_position - foe.global_position
		away.y = 0.0
		var ring := (2.0 + size) if pw["near"] else 10.0
		if foe is Titan:
			ring = 15.0
		if away.length() > ring * 1.25 or away.length() < ring * 0.4:
			_goal = foe.global_position + (away.normalized() if away.length() > 0.1 else Vector3.RIGHT) * ring
			if not flier:
				_goal.y = global_position.y if foe.global_position.y < global_position.y + 2.0 else foe.global_position.y
		else:
			_goal = global_position
		return
	if not _job.is_empty():
		return
	var ahead := hero.forward_flat()
	var side := ahead.cross(Vector3.UP)
	_goal = hero.global_position + side * (2.6 + size * 1.2) - ahead * 0.4
	if hero.flying and not flier:
		# Can't fly. Runs along underneath, waving.
		var hit := Combat.ray(self, Vector3(_goal.x, hero.global_position.y, _goal.z), Vector3(_goal.x, -3.0, _goal.z), Combat.WORLD, [get_rid(), hero.get_rid()])
		_goal.y = hit["position"].y if not hit.is_empty() else 0.0


func _pick_foe() -> Node3D:
	if hero.target_ok(hero.target) and hero._since_attack < 6.0:
		return hero.target
	var best: Node3D = null
	var best_d := 26.0
	for g in ["enemies", "titans"]:
		for n in get_tree().get_nodes_in_group(g):
			if n.get("dead") or (n is Enemy and not (n as Enemy).aggro) or n is Saucer:
				continue
			var d := (n as Node3D).global_position.distance_to(global_position)
			if d < best_d:
				best_d = d
				best = n
	return best


# --- Fighting -----------------------------------------------------------------------

func might() -> float:
	return (13.0 + size * 5.0) * (1.0 + (level - 1) * 0.06) * (1.0 + (bond() - 1) * 0.08)


func _hit(r: Object, info: Dictionary) -> void:
	if not (r is Enemy or r is Titan):
		return
	AllyHero.strike(r, info, self)
	if r is Enemy and is_instance_valid(r) and (r as Enemy).dead:
		closer(2 if (r as Enemy).kind in ["thug", "gunner"] else 5)


func _around(reach: float) -> Array:
	var out: Array = []
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and not e.dead and (e as Node3D).global_position.distance_to(global_position) < reach:
			out.append(e)
	for t in get_tree().get_nodes_in_group("titans"):
		if (t as Node3D).global_position.distance_to(global_position) < reach + 16.0:
			out.append(t)
	return out


func _attack() -> void:
	var at := hero.target_point(foe)
	var dist := Vector2(at.x - global_position.x, at.z - global_position.z).length()
	var reach := 3.4 + size * 1.6 + (16.0 if foe is Titan else 0.0)
	if pw["near"] and (dist > reach or absf(foe.global_position.y - global_position.y) > 4.0 + size and not foe is Titan):
		return
	_face = atan2(at.x - global_position.x, at.z - global_position.z)
	match data["power"]:
		"smash":
			_shoot = 1.9
			_swing("ground_slam", 0.9, 1.5)
			get_tree().create_timer(0.38).timeout.connect(_slam.bind(reach))
		"toss":
			_shoot = 1.6
			_swing("ground_slam", 0.6, 1.8)
			shout(["HEAVE!", "UP YOU GO!", "WHEEE!"].pick_random())
			_hit(foe, {"damage": might() * 1.5, "point": at, "knockback": Vector3(randf_range(-6, 6), 17.0, randf_range(-6, 6)), "color": color})
			Sound.at("swing", global_position)
		"roar":
			_shoot = 2.6
			_swing("cheer", 0.9, 1.3)
			shout(["HONK!!", "RAAAH!", "BLAAAAH!", "HEY!!!"].pick_random(), 130, color)
			Sound.at("sonic", global_position, 0.0, clampf(1.6 - size * 0.4, 0.6, 1.5))
			Comic.ring(get_tree(), global_position + Vector3.UP, reach * 1.5, color, 0.35)
			for e in _around(reach * 1.5):
				_hit(e, {"damage": might() * 0.6, "stun": 1.6, "point": e.global_position + Vector3.UP, "color": color})
		_:
			_bolt(at)
	Net.sidekick_does(self, data["power"], at)


func _swing(anim: String, busy: float, speed: float) -> void:
	avatar.play_once(anim, "idle", 0.1, speed)
	_busy = busy


func _slam(reach: float) -> void:
	if not is_inside_tree():
		return
	Sound.at("stomp", global_position, -4.0, clampf(1.4 - size * 0.3, 0.7, 1.3))
	Comic.ring(get_tree(), global_position + Vector3.UP * 0.15, reach, color, 0.35)
	Comic.burst(get_tree(), global_position + Vector3.UP * 0.3, Color(0.7, 0.66, 0.62), 16, 7.0, 0.5, 0.5)
	if ghost:
		return
	for e in _around(reach):
		var away: Vector3 = (e.global_position - global_position).normalized()
		_hit(e, {"damage": might() * 1.15, "knockback": away * 9.0 + Vector3.UP * 7.0, "point": e.global_position + Vector3.UP, "color": color})


func _bolt(at: Vector3) -> void:
	var from := global_position + Vector3.UP * 1.45 * size
	if from.distance_to(at) > 34.0:
		return
	_shoot = randf_range(0.7, 1.05)
	var chill: bool = data["power"] == "chill"
	avatar.aim_arm(true, at - from, 1.0)
	Sound.at("ice_shot" if chill else "zap", from, -9.0, 1.2)
	var dmg := might() * (0.55 if data["power"] == "nurse" else 0.8)
	var me: Sidekick = self
	Projectile.launch(get_tree().current_scene, from + (at - from).normalized() * size * 0.7, (at - from).normalized() * 40.0, color, 0.16 + size * 0.09, Combat.WORLD | Combat.ENEMIES, func(p: Vector3, c: Object) -> void:
		if not is_instance_valid(me) or me.ghost:
			return
		var info := {"damage": dmg, "point": p, "color": color}
		if chill and randf() < 0.4:
			info["freeze"] = 1.6
		me._hit(Combat.receiver_of(c), info), 0.0, [get_rid()])


## T: they jump (or get thrown) at whatever you're looking at.
func fastball(at: Vector3) -> bool:
	if fast_t > 0.0 or not _throw.is_empty() or ghost or hero.downed:
		return false
	_nap = 0.0
	_job = {}
	fast_t = FASTBALL * (1.0 - (bond() - 1) * 0.04)
	# Little ones leave from your hand. You don't pick up the big ones.
	var from := hero.global_position + Vector3.UP * 1.6 if size < 1.1 else global_position
	var to := at if at.distance_to(from) < 60.0 else from + (at - from).normalized() * 60.0
	_fling(from, to)
	hero._since_attack = 0.0
	Sound.at("leap", from)
	Net.sidekick_does(self, "fastball", to)
	return true


func _fling(from: Vector3, to: Vector3) -> void:
	global_position = from
	_throw = {"from": from, "to": to, "t": 0.0, "time": clampf(from.distance_to(to) / 38.0, 0.35, 1.3)}
	shout("%s SPECIAL!" % String(SidekickRoll.CREATURES[data["kind"]]["name"]).to_upper(), 150)


func _ride(delta: float) -> void:
	_throw["t"] = float(_throw["t"]) + delta / float(_throw["time"])
	var k := minf(1.0, float(_throw["t"]))
	var from: Vector3 = _throw["from"]
	var to: Vector3 = _throw["to"]
	global_position = from.lerp(to, k) + Vector3.UP * sin(k * PI) * minf(7.0, from.distance_to(to) * 0.2)
	_spin += delta * 17.0
	avatar.basis = (Basis(Vector3.UP, atan2(to.x - from.x, to.z - from.z)) * Basis(Vector3.RIGHT, _spin)).scaled(Vector3.ONE * size)
	avatar.position = Vector3.UP * size - avatar.basis * Vector3.UP
	if k < 1.0:
		return
	_throw = {}
	_spin = 0.0
	velocity = Vector3.ZERO
	var reach := 4.5 + size * 2.2
	Sound.at("boom", global_position, -2.0)
	Comic.ring(get_tree(), to + Vector3.UP * 0.2, reach, Color(1.0, 0.8, 0.3), 0.4)
	Comic.burst(get_tree(), to + Vector3.UP, color, 40, 13.0, 0.6, 0.7)
	Comic.flash(get_tree(), to, color, 3.0, 12.0, 0.25)
	if ghost:
		return
	hero.shake(0.4)
	for e in _around(reach):
		_hit(e, {"damage": might() * 4.0, "knockback": (e.global_position - to).normalized() * 15.0 + Vector3.UP * 10.0, "point": e.global_position + Vector3.UP, "color": color})
	# Anything that heavy landing that fast leaves a mark. That one's on you.
	if size > 1.1 and to.y < 0.9:
		Crater.make(district, to, 1.4 + size, true)
	_busy = 0.7
	avatar.play_once("get_up", "idle", 0.1, 1.8)


# --- Between fights -----------------------------------------------------------------

func _live(delta: float) -> void:
	if data["power"] == "nurse" and _nurse_t <= 0.0 and not hero.downed and hero.hp < hero.max_hp * 0.65 and hero.global_position.distance_to(global_position) < 30.0:
		_nurse_t = 9.0
		var heal := hero.max_hp * (0.16 + bond() * 0.01)
		hero.hp = minf(hero.max_hp, hero.hp + heal)
		hero.health_changed.emit(hero.hp, hero.max_hp)
		Sound.at("heal", hero.global_position)
		Comic.burst(get_tree(), hero.global_position + Vector3.UP, color, 16, 4.0, 0.3, 0.6)
		shout(["HOLD STILL!", "BOO-BOO FIXED!", "THIS WON'T HURT ME AT ALL!"].pick_random(), 70, color)
	if foe or _nap > 0.0 or hero.downed:
		_habit_t = maxf(_habit_t, 4.0) if data["habit"] != "selfie" else _habit_t
	_voice_t -= delta
	if _voice_t <= 0.0:
		_voice_t = randf_range(24.0, 50.0)
		if _nap <= 0.0:
			shout((SidekickRoll.CREATURES[data["kind"]]["voice"] as Array).pick_random(), 58)
	_habit_t -= delta
	if _habit_t <= 0.0:
		_habit_t = randf_range(45.0, 80.0) * (1.0 + (bond() - 1) * 0.16)
		misbehave()
	if foe == null and _nap <= 0.0:
		_help_out(delta)


## When it's quiet they fix things near you, one piece at a time.
func _help_out(delta: float) -> void:
	var m := get_tree().current_scene
	if m == null or m.get("jobs") == null or global_position.x > 2000.0:
		return
	_job_think -= delta
	if _job.is_empty():
		if _job_think > 0.0:
			return
		_job_think = 1.5
		var best_d := 38.0
		for j in m.jobs.jobs:
			if not j["type"] in ["rebuild", "clear", "cleanup"] or j.get("volunteers", false):
				continue
			var p: Vector3 = j["pos"]
			# The one you're working on is yours.
			var d := p.distance_to(hero.global_position)
			if d > 5.0 and d < best_d:
				best_d = d
				_job = j
		_job_t = 0.0
		return
	if not m.jobs.jobs.has(_job) or (_job["pos"] as Vector3).distance_to(hero.global_position) > 60.0:
		_job = {}
		return
	var at: Vector3 = _job["pos"]
	_goal = at
	var gap := Vector2(at.x - global_position.x, at.z - global_position.z).length()
	if gap > 2.4 + size:
		return
	_goal = global_position
	_face = atan2(at.x - global_position.x, at.z - global_position.z)
	var was := _job_t
	_job_t += delta
	if int(was / 1.3) != int(_job_t / 1.3):
		Sound.at("hammer", at, -6.0, 1.1)
		Comic.sfx(get_tree(), at + Vector3.UP * 2.0, ["TAP TAP!", "BONK!", "HEAVE!"].pick_random(), Color(1.0, 0.85, 0.2), 54)
	if _job_t > 7.5 / (0.75 + size * 0.35):
		var done := _job
		_job = {}
		_job_think = 2.5
		closer(1)
		m.volunteers._fix(done, "%s FIXED IT!" % hero_name.to_upper())


func _bill(n: Object, amount: int, trust: float, at: Vector3) -> void:
	# Half price: the city knows they mean well.
	Game.cause_damage(amount, trust, at, "sidekick", n)


## The bad habit. It gets rarer as you get closer.
func misbehave() -> void:
	if hero.global_position.distance_to(global_position) > 34.0:
		return
	var m := get_tree().current_scene
	match data["habit"]:
		"clumsy":
			_break_something([], 12.0, 8000, ["OOPS!", "THAT WAS LIKE THAT.", "WHO PUT THAT THERE?"])
		"hungry":
			if int(Rpg.pickups.get("hotdog", 0)) > 0:
				Rpg.pickups["hotdog"] = int(Rpg.pickups["hotdog"]) - 1
				Rpg.changed.emit()
				shout("*GULP*", 90)
				say("Was that your hot dog? It was very good.")
			else:
				var lines := ["CRUNCH. NOT BAD.", "NEEDS SALT.", "TASTES LIKE TAXES."]
				# Mailboxes for preference. But hungry is hungry.
				if not _break_something(["mailbox", "newsbox", "trash", "bench"], 18.0, 5000, lines):
					_break_something([], 18.0, 5000, lines)
		"hugger":
			var best: Car = null
			var best_d := 16.0
			for c in City.at(global_position).cars if City.now and global_position.x < 2000.0 else []:
				if is_instance_valid(c) and not c.is_wreck and not c.cleared and c.global_position.distance_to(global_position) < best_d:
					best = c
					best_d = c.global_position.distance_to(global_position)
			if best:
				var at := best.global_position
				shout("CAR! HUG!", 110, Color(1.0, 0.6, 0.85))
				best.take_hit({"damage": 9999.0, "source": self, "point": global_position})
				_bill(best, int(best.wreck_cost * 0.5), 0.8, at)
				say("I love him. I named him Flat.")
		"selfie":
			_swing("thumbs_up", 2.2, 1.0)
			_face = atan2(hero.global_position.x - global_position.x, hero.global_position.z - global_position.z)
			shout(["SELFIE!", "SAY CHEESE!", "FOR THE FANS!"].pick_random(), 90)
			Comic.flash(get_tree(), global_position + Vector3.UP * 2.0 * size, Color.WHITE, 3.0, 8.0, 0.2)
			Rpg.add_clout(2 + Game.level / 4)
		"narrator":
			var nm := Game.hero_name() if Game.hero_name() != "" else "The hero"
			say(["\"%s stood there, heroically.\"" % nm, "\"Little did %s know, they had something in their teeth.\"" % nm, "\"The city slept. %s did not. %s was tired.\"" % [nm, nm], "\"And that's when it all went wrong.\" ...Nothing yet. Hang on."].pick_random())
		"finder":
			var n := 5 + Game.level
			Rpg.add_clout(n)
			Sound.at("coin", global_position)
			shout("FOUND %d CLOUT!" % n, 80, Color(1.0, 0.85, 0.3))
			say(["It was in somebody's pocket.", "Finders keepers.", "Don't turn around."].pick_random())
		"weepy":
			shout("WAAAAAH!", 120, Color(0.5, 0.8, 1.0))
			Comic.burst(get_tree(), global_position + Vector3.UP * 1.7 * size, Color(0.5, 0.8, 1.0), 40, 9.0, 0.3, 0.9)
			var put_out := 0
			if m and m.get("jobs"):
				for j in m.jobs.jobs.duplicate():
					if j["type"] == "fire" and is_instance_valid(j["node"]) and (j["pos"] as Vector3).distance_to(global_position) < 60.0:
						(j["node"] as FloorChunk).extinguish()
						put_out += 1
			say("I saw a dog tied up outside a store. ...%s" % ("Is that fire out? You're welcome." if put_out > 0 else "He looked so patient."))
		"sleepy":
			if foe == null:
				_nap = 7.0
				shout("ZZZZZ…", 90, Color(0.7, 0.8, 1.0))
		"cannonball":
			if global_position.x < 2000.0 and global_position.y < 0.9:
				shout("CANNONBAAAALL!", 130)
				Sound.at("stomp", global_position)
				hero.shake(0.4)
				var hole := Crater.make(district, global_position, 1.2 + size, false)
				if hole:
					_bill(hole, 10000, 0.4, global_position)


func _break_something(kinds: Array, reach: float, cost: int, lines: Array) -> bool:
	var site: JobSite = get_tree().current_scene.life.site if get_tree().current_scene.get("life") else null
	if site:
		# Indoors it's somebody's vase, and it comes out of your deposit.
		for b in site.items:
			if is_instance_valid(b) and not b.broken and b.global_position.distance_to(global_position) < 6.0:
				shout(lines.pick_random(), 90)
				b.take_hit({"damage": 9999.0, "source": hero})
				return true
		return false
	var best: Prop = null
	var best_d := reach
	for p in City.at(global_position).props if City.now else []:
		if p.broken or (not kinds.is_empty() and not p.kind in kinds) or p.kind == "tree":
			continue
		var d: float = p.global_position.distance_to(global_position)
		if d < best_d:
			best = p
			best_d = d
	if best == null:
		return false
	shout(lines.pick_random(), 90)
	best.take_hit({"damage": 9999.0, "source": self, "point": global_position})
	if best.broken:
		_bill(best, cost, 0.4, best.global_position)
	return true


# --- Showing it ---------------------------------------------------------------------

func _animate(delta: float) -> void:
	var hs := Vector2(velocity.x, velocity.z).length()
	var cam := get_viewport().get_camera_3d()
	if cam:
		var cd := cam.global_position.distance_to(global_position)
		_tag.visible = cd > 4.0 + size * 2.0 and cd < 70.0
		_tag.pixel_size = 0.009 * clampf(cd / 16.0, 0.35, 2.5)
	if hs > 0.8 and _busy <= 0.0:
		_face = atan2(velocity.x, velocity.z)
	var up := flying and not is_on_floor()
	_cruise = move_toward(_cruise, smoothstep(8.0, 18.0, velocity.length()) if up else 0.0, 3.0 * delta)
	_pitch = lerpf(_pitch, 1.3 * _cruise, 6.0 * delta)
	var yaw := lerp_angle(avatar.rotation.y, _face, 9.0 * delta)
	var lean := 0.0
	if _nap > 0.0:
		lean = 0.25 + sin(Time.get_ticks_msec() * 0.002) * 0.06
	var b := (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, _pitch + lean)).scaled(Vector3.ONE * size)
	avatar.basis = b
	avatar.position = Vector3.UP * size - b * Vector3.UP
	avatar.set_fly_pose((1.0 - _cruise) if up else 0.0, _cruise if up else 0.0)
	_air_w = move_toward(_air_w, 1.0 if _air and not flying else 0.0, delta * 7.0)
	_land_w = move_toward(_land_w, 0.0, delta * 4.0)
	var rise := clampf(velocity.y / 9.0, 0.0, 1.0)
	var fall := clampf(-velocity.y / 11.0, 0.0, 1.0)
	avatar.set_air_pose(_air_w, rise, clampf(1.0 - rise - fall, 0.0, 1.0), fall, _land_w * (1.0 - _air_w))
	avatar.set_cape(0.1 + clampf(velocity.length() / 25.0, 0.0, 1.0) * 0.6, 0.2 + _cruise * 0.5)
	if _busy > 0.0:
		return
	if up or _air or hs < 0.4:
		avatar.play("rescue" if not _job.is_empty() and hs < 0.4 and not _air and _job_t > 0.0 else "idle", 0.2)
	else:
		avatar.move_anim("run", hs / size, 0.15)
	if _shoot > 0.45:
		avatar.aim_arm(true, Vector3.FORWARD, 0.0)


# --- A friend's sidekick ------------------------------------------------------------

func hear(pos: Vector3, yaw: float, up: bool) -> void:
	_net_pos = pos
	_net_yaw = yaw
	_net_air = up


func act(what: String, at: Vector3) -> void:
	match what:
		"fastball":
			_fling(global_position, at)
		"smash":
			_swing("ground_slam", 0.9, 1.5)
			get_tree().create_timer(0.38).timeout.connect(_slam.bind(3.4 + size * 1.6))
		"toss":
			_swing("ground_slam", 0.6, 1.8)
		"roar":
			_swing("cheer", 0.9, 1.3)
			shout("RAAAH!", 130, color)
			Comic.ring(get_tree(), global_position + Vector3.UP, 5.0 + size * 2.4, color, 0.35)
		_:
			_bolt(at)


func _follow(delta: float) -> void:
	_busy = maxf(0.0, _busy - delta)
	_shoot -= delta
	if not _throw.is_empty():
		_ride(delta)
		return
	var was := global_position
	global_position = global_position.lerp(_net_pos, 1.0 - exp(-10.0 * delta)) if global_position.distance_to(_net_pos) < 16.0 else _net_pos
	velocity = (global_position - was) / maxf(delta, 0.001)
	flying = flier and _net_air
	_air = _net_air and not flier
	_animate(delta)
	_face = lerp_angle(_face, _net_yaw, 8.0 * delta)
