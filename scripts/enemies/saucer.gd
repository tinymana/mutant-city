class_name Saucer
extends Enemy
## The Zorble Vacation Club's tour buses. A small saucer drifts down the street, picks up
## residents with its beam and ferries them to the mothership for a "free 90-minute
## presentation". Hit one while it's beaming and it drops whoever it's holding. Shoot one
## down and it lets everybody off, then falls out of the sky: where it lands is your bill.
## The beam lifts heroes too, so anybody can get up there.

signal delivered(ship: Saucer)

const CRUISE := 10.5
const SEATS := 2
const BEAM := 3.4
const SPILL := 34.0

## arrive, roam, beam, home, parked, engaged, fall, flee, gone
var mode := "arrive"
var mother := false
var home: Saucer
var post := Vector3.ZERO
var cargo: Array = []
var hover := CRUISE
var _t := 0.0
var _clock := 0.0
var _guest: Variant = null
var _guest_from := Vector3.ZERO
var _beam_t := 0.0
var _beam_on := false
var _beam: MeshInstance3D
var _shook := 0.0
var _climb := 0.0
var _vel := Vector3.ZERO
var _hull: MeshInstance3D
var _rim: Node3D
var _killer: Variant = null
var _evict_t := 6.0
var _reward := false
var _tilt := Vector3.ZERO


func _init() -> void:
	kind = "saucer"


func radius() -> float:
	return 9.5 if mother else 2.7


func _ready() -> void:
	mother = kind == "mothership"
	if look_seed == 0:
		look_seed = randi() % 16000000 + 1
	collision_layer = 0 if mother else Combat.ENEMIES
	collision_mask = 0 if mother else Combat.WORLD
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	if not mother:
		add_to_group("enemies")
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = radius()
	cy.height = 1.9 if not mother else 5.0
	cs.shape = cy
	add_child(cs)
	_attack_cd = randf_range(2.0, 4.0)
	_t = randf() * 9.0
	_build_model()
	Net.register(self)
	Sound.at("saucer", global_position)


# --- Looks ----------------------------------------------------------------------------

func _build_model() -> void:
	var s := radius() / 2.7
	_model = Node3D.new()
	_model.scale = Vector3.ONE * s
	add_child(_model)
	var steel := Color(0.74, 0.78, 0.86)
	_hull = _disc(1.55, 2.7, 0.55, steel, 0.27)
	_disc(2.7, 1.2, 0.6, steel.darkened(0.25), -0.3)
	_disc(1.2, 0.9, 0.16, Color(0.5, 1.0, 0.85), -0.66, true)
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.25
	sm.height = 2.2
	sm.radial_segments = 20
	sm.rings = 10
	dome.mesh = sm
	dome.material_override = Comic.glow_material(Color(0.6, 1.0, 0.92, 0.32))
	dome.position.y = 0.6
	_model.add_child(dome)
	# The driver. He's been up since four.
	Comic.sphere(_model, 0.42, Color(0.45, 0.85, 0.4), Vector3(0, 1.0, 0))
	for x in [-0.16, 0.16]:
		Comic.sphere(_model, 0.12, Color(0.05, 0.06, 0.1), Vector3(x, 1.06, 0.33))
	_rim = Node3D.new()
	_model.add_child(_rim)
	for k in 10:
		var a := TAU * k / 10.0
		var bulb := Comic.sphere(_rim, 0.15, Color.WHITE, Vector3(cos(a) * 2.55, 0.02, sin(a) * 2.55))
		bulb.material_override = Comic.glow_material([Color(1.0, 0.4, 0.75), Color(1.0, 0.9, 0.35), Color(0.45, 1.0, 0.85)][k % 3])
	var sign := Label3D.new()
	sign.text = "ZORBLE VACATION CLUB" if mother else ["FREE TOURS", "ASK ME HOW", "NO OBLIGATION", "COMPLIMENTARY SNACK"][look_seed % 4]
	sign.font = Comic.font()
	sign.font_size = 72
	sign.outline_size = 18
	sign.outline_modulate = Comic.INK
	sign.modulate = Color(1.0, 0.92, 0.45)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.pixel_size = 0.009 if not mother else 0.006
	sign.position.y = 2.35
	_model.add_child(sign)
	_beam = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.9 * s
	cm.bottom_radius = 1.9 * (1.0 if not mother else 2.0)
	cm.height = 1.0
	cm.radial_segments = 18
	cm.cap_bottom = false
	cm.cap_top = false
	_beam.mesh = cm
	_beam.material_override = Comic.glow_material(Color(0.5, 1.0, 0.85, 0.36))
	_beam.visible = false
	add_child(_beam)


func _disc(top: float, bottom: float, h: float, c: Color, y: float, glow := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top
	cm.bottom_radius = bottom
	cm.height = h
	cm.radial_segments = 24
	mi.mesh = cm
	mi.material_override = Comic.glow_material(c) if glow else Comic.material(c, true, false, 0.05)
	mi.position.y = y
	_model.add_child(mi)
	return mi


func _tint() -> void:
	if _hull:
		_hull.material_overlay = Comic.glow_material(Color(1, 1, 1, 0.6)) if _flash > 0.0 else (Comic.glow_material(Color(0.6, 0.9, 1.0, 0.5)) if _freeze_t > 0.0 else null)


func _show_ice(_on: bool) -> void:
	_tint()


# --- Flying ---------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	_t += delta
	_shook = maxf(0.0, _shook - delta)
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			_tint()
	if _rim:
		_rim.rotation.y += delta * (1.4 if not mother else 0.5)
	match mode:
		"fall":
			_fall(delta)
			return
		"flee":
			_vel.y = minf(_vel.y + 26.0 * delta, 46.0)
			global_position += _vel * delta
			_model.rotation.z = lerpf(_model.rotation.z, 0.35, delta)
			if dead and randf() < delta * 14.0:
				Comic.burst(get_tree(), global_position + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6)), Color(0.25, 0.22, 0.28), 4, 3.0, 1.1, 0.8)
			return
		"gone":
			return
	if dead:
		return
	_wobble(delta)
	if puppet:
		global_position = _net_pos if global_position.distance_to(_net_pos) > 25.0 else global_position.lerp(_net_pos, 1.0 - exp(-10.0 * delta))
		_ride(delta)
		return
	if Net.hosting:
		_retarget -= delta
		if _retarget <= 0.0:
			_retarget = 1.0
			_nearest_hero()
	_tick_status(delta)
	if dead:
		return
	_attack_cd -= delta
	_clock += delta
	if _freeze_t > 0.0 or _stun_t > 0.0:
		if _guest != null:
			spill()
		_go(Vector3.ZERO, delta)
		return
	match mode:
		"arrive":
			_fly_to(post, 26.0, delta)
			if global_position.distance_to(post) < 3.0 or _clock > 14.0:
				mode = "roam"
		"roam":
			_roam(delta)
		"beam":
			_go(Vector3.ZERO, delta)
			_beaming(delta)
		"home":
			_go_home(delta)
		"parked":
			global_position = global_position.lerp(post, 1.0 - exp(-0.7 * delta))
		"engaged":
			global_position = global_position.lerp(post + Vector3(sin(_t * 0.3) * 2.0, 0, cos(_t * 0.23) * 2.0), 1.0 - exp(-0.8 * delta))
			_evict_t -= delta
			if _evict_t <= 0.0:
				_evict_t = 9.0
				_evict()
	if mode in ["roam", "beam", "engaged"] and _attack_cd <= 0.0:
		_pew()
	_ride(delta)


func _wobble(delta: float) -> void:
	var lean := Vector3(velocity.z, 0, -velocity.x) * 0.022 if not mother else Vector3.ZERO
	var shake := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * _shook * 0.5
	_tilt = _tilt.lerp(lean + shake, minf(1.0, 6.0 * delta))
	_model.rotation = _tilt + Vector3(sin(_t * 1.9), 0, cos(_t * 1.5)) * (0.05 if not mother else 0.015)
	_model.position.y = sin(_t * 2.1) * (0.18 if not mother else 0.5)


func _go(vel: Vector3, delta: float) -> void:
	_vel = _vel.lerp(vel, 1.0 - exp(-4.0 * delta))
	velocity = _vel + _knock
	_knock = _knock.lerp(Vector3.ZERO, 3.0 * delta)
	move_and_slide()


## Down the streets when it can, over the rooftops when it can't.
func _fly_to(goal: Vector3, speed: float, delta: float) -> void:
	var flat := Vector3(goal.x - global_position.x, 0, goal.z - global_position.z)
	var far := flat.length()
	var want_y := goal.y
	if far > 4.0:
		var dir := flat.normalized()
		var blocked := false
		for side in [-0.35, 0.0, 0.35]:
			if not Combat.ray(self, global_position, global_position + dir.rotated(Vector3.UP, side) * minf(far, 11.0), Combat.WORLD, [get_rid()]).is_empty():
				blocked = true
		if blocked:
			_climb = 1.0
		_climb -= delta
		if _climb > 0.0:
			want_y = global_position.y + 10.0
		elif global_position.y > goal.y + 4.0 and far > 12.0:
			want_y = global_position.y
	var v := flat.limit_length(1.0) * minf(speed, far * 2.0 + 1.0) * (0.25 if _climb > 0.0 and far > 4.0 else 1.0)
	v.y = clampf((want_y - global_position.y) * 2.0, -speed * 0.8, speed * 0.7)
	_go(v, delta)


func _roam(delta: float) -> void:
	if _clock > 55.0 or cargo.size() >= SEATS:
		mode = "home"
		return
	if not _can_board(_guest):
		_guest = null
		_think -= delta
		if _think <= 0.0:
			_think = 0.6
			_guest = _find_guest(global_position, 80.0)
		if _guest == null:
			_fly_to(post + Vector3(sin(_t * 0.4), 0, cos(_t * 0.4)) * 9.0, 8.0, delta)
			return
	var c := _guest as Civilian
	var over := c.global_position + Vector3.UP * CRUISE
	_fly_to(over, float(cfg["speed"]) * 1.3, delta)
	var off := Vector2(over.x - global_position.x, over.z - global_position.z).length()
	if off < 1.4 and absf(over.y - global_position.y) < 3.5:
		_start_beam(c)


static func _can_board(c: Variant) -> bool:
	return c != null and is_instance_valid(c) and c is Civilian and c.is_inside_tree() and not c.trapped and not c.saved and not c.held and not c.tied and not c.avatar.ragdolling


func _find_guest(near: Vector3, reach: float) -> Variant:
	var best: Variant = null
	var others: Array = []
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Saucer and e != self:
			others.append((e as Saucer)._guest)
	for n in get_tree().get_nodes_in_group("civilians"):
		if not _can_board(n) or others.has(n) or not (n as Node).can_process():
			continue
		var d := (n as Node3D).global_position.distance_to(near)
		if (n as Node3D).global_position.distance_to(post) < 95.0 and d < reach:
			reach = d
			best = n
	return best


# --- The beam -------------------------------------------------------------------------

func _start_beam(c: Civilian) -> void:
	mode = "beam"
	_beam_t = 0.0
	_taken_in = 0.0
	_guest = c
	_guest_from = c.global_position
	c.grab()
	_beam_on = true
	Sound.at("beam", c.global_position)
	Comic.sfx(get_tree(), c.global_position + Vector3.UP * 3.0, ["GOING UP!", "WELCOME ABOARD!", "MIND THE GAP!"].pick_random(), Color(0.5, 1.0, 0.85), 90)
	if not puppet:
		Net.foe_act(self, "beam", c.global_position, 0.0, true)


## Damage taken since the beam came on: enough of it and they lose their grip.
var _taken_in := 0.0


func _beaming(delta: float) -> void:
	_beam_t += delta
	if not is_instance_valid(_guest) or _taken_in >= SPILL:
		spill()
		return
	if _beam_t >= BEAM:
		stow()


func stow() -> void:
	if is_instance_valid(_guest):
		(_guest as Civilian).visible = false
		cargo.append(_guest)
		Comic.sfx(get_tree(), global_position + Vector3.UP * 2.0, "PLEASE HOLD ALL QUESTIONS!", Color(0.5, 1.0, 0.85), 70)
	_guest = null
	_beam_on = false
	mode = "roam"
	if not puppet:
		Net.foe_act(self, "stow", Vector3.ZERO, 0.0, true)


## Lost their grip: whoever was in the beam comes down, whoever's inside stays inside.
func spill() -> void:
	if is_instance_valid(_guest):
		(_guest as Civilian).drop(Vector3(randf_range(-2, 2), 1.0, randf_range(-2, 2)))
		_credit(_guest)
		Comic.sfx(get_tree(), global_position + Vector3.DOWN * 2.0, "OOPSIE!", Color(1, 1, 1), 100)
	_guest = null
	_beam_on = false
	if mode == "beam":
		mode = "roam"
	_think = 3.0
	if not puppet:
		Net.foe_act(self, "spill", Vector3.ZERO, 0.0, true)


## Everybody out.
func let_off() -> int:
	var n := 0
	spill()
	for c in cargo:
		if is_instance_valid(c) and c.is_inside_tree():
			c.global_position = global_position + Vector3(randf_range(-1.5, 1.5), -1.8, randf_range(-1.5, 1.5))
			c.visible = true
			c.drop(Vector3(randf_range(-4, 4), 5.0, randf_range(-4, 4)))
			_credit(c)
			n += 1
	cargo.clear()
	return n


func _credit(_c: Variant) -> void:
	if not puppet:
		Game.bump("rescued")
		Game.add_xp(8)


## Draws the beam, lifts whoever's in it, heroes included.
func _ride(_delta: float) -> void:
	_beam.visible = _beam_on
	if not _beam_on:
		return
	if is_instance_valid(_guest):
		if puppet:
			_beam_t += _delta
		var c := _guest as Civilian
		var k := smoothstep(0.0, 1.0, _beam_t / BEAM)
		var top := global_position + Vector3.DOWN * 2.2
		c.global_position = Vector3(lerpf(_guest_from.x, top.x, minf(1.0, _beam_t * 1.5)), lerpf(_guest_from.y, top.y, k), lerpf(_guest_from.z, top.z, minf(1.0, _beam_t * 1.5)))
		c.avatar.rotation.y += _delta * 3.0
	var ground := 0.0
	var hit := Combat.ray(self, global_position + Vector3.DOWN * (radius() * 0.5), global_position + Vector3.DOWN * 140.0, Combat.WORLD, [get_rid()])
	if not hit.is_empty():
		ground = (hit["position"] as Vector3).y
	var tall := maxf(1.0, global_position.y - 0.7 - ground)
	_beam.scale = Vector3(1.0 + sin(_t * 9.0) * 0.04, tall, 1.0 + sin(_t * 9.0) * 0.04)
	_beam.position = Vector3(0, -0.7 - tall * 0.5, 0)
	var reach := 3.6 if mother else 1.8
	for h in get_tree().get_nodes_in_group("heroes"):
		var hr := h as Hero
		if hr == null or not hr.is_local or hr.downed or hr.flying:
			continue
		var off := hr.global_position - global_position
		if Vector2(off.x, off.z).length() < reach and off.y < -radius() * 0.55 - 1.0:
			hr.velocity.y = maxf(hr.velocity.y, 17.0)


# --- Shooting -------------------------------------------------------------------------

func _pew() -> void:
	_attack_cd = float(cfg["cd"]) * randf_range(0.8, 1.3)
	if target == null or not is_instance_valid(target) or target.downed or target.global_position.distance_to(global_position) > float(cfg["range"]):
		return
	_telegraph(0.4)
	await get_tree().create_timer(0.4).timeout
	if dead or not is_inside_tree() or not is_instance_valid(target):
		return
	var from := global_position + Vector3.DOWN * (radius() * 0.35)
	var aim := (target.global_position + Vector3.UP + target.velocity * 0.25 - from).normalized()
	Net.foe_act(self, "shot", aim * 27.0)
	_bolt_out(aim * 27.0)


func _bolt_out(vel: Vector3) -> void:
	var from := global_position + Vector3.DOWN * (radius() * 0.35)
	Sound.at("pew", from)
	Projectile.launch(get_tree().current_scene, from, vel, Gangs.get_gang("visitors")["shot"], 0.3, Combat.HERO | Combat.WORLD, func(p: Vector3, c: Object) -> void:
		Comic.ring(get_tree(), p, 1.6, Gangs.get_gang("visitors")["shot"], 0.2)
		var r := Combat.receiver_of(c)
		if r is Hero and is_instance_valid(self) and not puppet:
			_shot_lands(r, vel.normalized()), 0.0, [get_rid()])


## The mothership clears a spot for the new resort.
func _evict() -> void:
	var d := City.at(global_position) if City.now else district
	if d == null:
		return
	var best: Building = null
	var pool: Array = []
	for b in d.buildings:
		var flat := Vector2(b.global_position.x - global_position.x, b.global_position.z - global_position.z).length()
		if is_instance_valid(b) and b.intact_floors() > 1 and flat > 12.0 and flat < 60.0:
			pool.append(b)
	if pool.is_empty():
		return
	best = pool.pick_random()
	var f: FloorChunk = best.floors[randi_range(maxi(0, best.intact_floors() - 3), best.intact_floors() - 1)]
	var p := f.hit_point(global_position)
	Net.foe_act(self, "evict", p, 0.0, true)
	_eviction(p)


func _eviction(p: Vector3) -> void:
	var line := _ray_mesh(p, 0.12, Color(1.0, 0.35, 0.7, 0.8))
	Comic.sfx(get_tree(), p + Vector3.UP * 3.0, ["OCEAN VIEW!", "GREAT LOCATION!", "WE'LL TAKE IT!", "LOVELY FIXER-UPPER!"].pick_random(), Color(1.0, 0.5, 0.8), 130)
	Sound.at("alert", p)
	await get_tree().create_timer(1.5).timeout
	if is_instance_valid(line):
		line.queue_free()
	if dead or not is_inside_tree():
		return
	var big := _ray_mesh(p, 1.3, Color(1.0, 0.55, 0.85, 0.9))
	Sound.at("evict", p)
	Comic.ring(get_tree(), p, 6.0, Color(1.0, 0.5, 0.8), 0.4)
	Comic.burst(get_tree(), p, Color(1.0, 0.6, 0.85), 34, 11.0, 0.6, 0.7)
	get_tree().create_timer(0.35).timeout.connect(big.queue_free)
	if not puppet:
		Combat.hit_sphere(self, p, 3.6, {"damage": 60.0, "source": self, "building": 2.2, "push": 12.0, "pop": 5.0}, Combat.ENEMY_TARGETS)


func _ray_mesh(to: Vector3, thick: float, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var from := global_position + Vector3.DOWN * 1.5
	bm.size = Vector3(thick, thick, from.distance_to(to))
	mi.mesh = bm
	mi.material_override = Comic.glow_material(c)
	get_tree().current_scene.add_child(mi)
	mi.global_position = (from + to) * 0.5
	mi.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.95 else Vector3.RIGHT)
	return mi


# --- Coming and going -----------------------------------------------------------------

func _go_home(delta: float) -> void:
	if not is_instance_valid(home) or home.dead:
		mode = "roam"
		_clock = 0.0
		return
	# Straight up first, then across to the mothership.
	collision_mask = 0
	var goal := home.global_position + Vector3.DOWN * 4.0
	if global_position.y < goal.y - 14.0:
		_go(Vector3.UP * 15.0, delta)
	else:
		_go((goal - global_position).limit_length(1.0) * 20.0, delta)
	if global_position.distance_to(goal) < 5.0:
		mode = "gone"
		dead = true
		remove_from_group("enemies")
		delivered.emit(self)
		queue_free()


## The mothership comes down to do it itself.
func engage(at: Vector3) -> void:
	mode = "engaged"
	post = at
	_beam_on = true
	collision_layer = Combat.ENEMIES
	add_to_group("enemies")
	_attack_cd = 3.0
	if puppet:
		get_tree().call_group("director", "emit_signal", "boss_spawned", self)
	if not puppet:
		Net.foe_act(self, "engage", at, 0.0, true)


## Leaves on its own terms.
func depart() -> void:
	if mode in ["flee", "gone", "fall"]:
		return
	mode = "flee"
	_beam_on = false
	_beam.visible = false
	collision_layer = 0
	collision_mask = 0
	remove_from_group("enemies")
	if not puppet:
		Net.foe_act(self, "flee", Vector3.ZERO, 0.0, true)
		get_tree().create_timer(5.0).timeout.connect(queue_free)


func perform(act: String, a: Vector3, b: float) -> void:
	match act:
		"beam":
			var c: Variant = null
			var near := 14.0
			for n in get_tree().get_nodes_in_group("civilians"):
				if _can_board(n) and (n as Node3D).global_position.distance_to(a) < near:
					near = (n as Node3D).global_position.distance_to(a)
					c = n
			if c != null:
				_start_beam(c)
			_beam_on = true
		"stow":
			stow()
		"spill":
			spill()
		"engage":
			engage(a)
		"evict":
			_eviction(a)
		"flee":
			depart()
		"shot":
			_bolt_out(a)
		"alert":
			_telegraph(b)


func hear(pos: Vector3, _yaw: float, frac: float, flags: int) -> void:
	_net_pos = pos
	hp = maxf(1.0, max_hp * frac)
	_stun_t = 0.3 if (flags & 4) != 0 else 0.0


# --- Getting hit ----------------------------------------------------------------------

func take_hit(info: Dictionary) -> void:
	if dead or mode in ["parked", "flee", "gone", "fall"]:
		return
	_shook = 0.5
	_taken_in += float(info.get("damage", 0.0))
	if is_instance_valid(info.get("source")):
		_killer = info["source"]
	super.take_hit(info)


## Nothing in there to go limp. It lurches instead.
func _tumble(kb: Vector3) -> void:
	_vel += kb * 0.4
	_shook = 1.0
	if _guest != null and not puppet:
		spill()


func pull_toward(center: Vector3, strength: float) -> void:
	if puppet or mother:
		return
	_knock = _knock.lerp((center - global_position).normalized() * strength, 0.15)


func levitate(_to: Vector3, _time: float, _by: Hero) -> void:
	pass


func fling(vel: Vector3, _by: Hero, _d := 0.0, _slot := 0) -> void:
	if not puppet:
		_tumble(vel * 0.5)


func grab() -> void:
	pass


func middle() -> Vector3:
	return global_position


func _die(award: bool) -> void:
	if dead:
		return
	dead = true
	_reward = award
	Net.foe_died(self)
	remove_from_group("enemies")
	collision_layer = 0
	_tint()
	let_off()
	_beam.visible = false
	if award:
		var gap := clampf(1.0 + (level - Game.level) * 0.12, 0.25, 1.6)
		Game.add_xp(int(round(float(cfg["xp"]) * Game.trust_mult() * gap * (1.0 + level * 0.06))))
		Rpg.enemy_down(kind, level, last_slot)
		Game.bump("kos")
	died.emit(self)
	if mother:
		mode = "flee"
		_vel = Vector3(4, 0, 3)
		Comic.sfx(get_tree(), global_position + Vector3.DOWN * 4.0, "WE'RE LEAVING A REVIEW!", Color(1.0, 0.6, 0.85), 190)
		Comic.burst(get_tree(), global_position, Color(1.0, 0.6, 0.3), 60, 18.0, 1.2, 1.0)
		Sound.at("boom2", global_position)
		get_tree().create_timer(5.0).timeout.connect(queue_free)
		return
	mode = "fall"
	_vel = velocity * 0.4 + _last_kb * 0.55 + Vector3.UP * 3.0
	Comic.sfx(get_tree(), global_position + Vector3.UP * 3.0, ["TOUR CANCELLED!", "MAYDAY! MAYDAY!", "NO REFUNDS!"].pick_random(), Color(1.0, 0.75, 0.35), 130)
	Sound.at("saucer_fall", global_position)


func _fall(delta: float) -> void:
	_clock = 0.0
	_vel.y -= 17.0 * delta
	_model.rotation += Vector3(2.2, 5.0, 1.4) * delta
	if randf() < delta * 26.0:
		Comic.burst(get_tree(), global_position, Color(0.25, 0.22, 0.28), 3, 2.0, 0.7, 0.7)
	var from := global_position
	var to := from + _vel * delta
	var hit := Combat.ray(self, from, to + _vel.normalized() * 1.2, Combat.WORLD, [get_rid()])
	global_position = to
	if not hit.is_empty():
		_crash(hit["position"])
	elif global_position.y < -0.4:
		mode = "gone"
		Comic.sfx(get_tree(), global_position + Vector3.UP * 3.0, "SPLOOSH!", Color(0.5, 0.85, 1.0), 170)
		Comic.burst(get_tree(), global_position, Color(0.6, 0.9, 1.0), 50, 14.0, 0.7, 0.9)
		Sound.at("water", global_position)
		_loot()
		queue_free()


func _crash(p: Vector3) -> void:
	mode = "gone"
	visible = false
	Comic.ring(get_tree(), p, 7.0, Color(1.0, 0.6, 0.3), 0.4)
	Comic.burst(get_tree(), p, Color(1.0, 0.55, 0.2), 45, 14.0, 0.8, 0.9)
	Comic.burst(get_tree(), p, Color(0.74, 0.78, 0.86), 26, 11.0, 0.5, 1.2)
	Comic.sfx(get_tree(), p + Vector3.UP * 3.5, ["KRA-KRUNCH!", "KER-SPLANG!", "BA-DOOOM!"].pick_random(), Color(1.0, 0.6, 0.25), 180)
	Sound.at("boom1", p)
	Sound.at("crash", p)
	if not puppet:
		# Whoever shot it down picked the parking spot.
		var mine: bool = is_instance_valid(_killer) and _killer is Hero and (_killer as Hero).is_local
		var src: Node3D = _killer if mine else self
		Combat.hit_sphere(self, p, 5.0, {"damage": 80.0, "source": src, "push": 14.0, "pop": 6.0, "building": 1.4, "slot": maxi(0, last_slot)}, Combat.HERO_TARGETS)
		Crater.make(district, p, 2.8, mine)
	_loot()
	queue_free()


func _loot() -> void:
	if not _reward:
		return
	Rpg.give_pickup()
	var drop := Rpg.roll_drop("brute", level)
	if not drop.is_empty():
		LootDrop.spawn(self, drop)


## A friend's saucer that's gone: the residents your screen was hiding come back out.
func _exit_tree() -> void:
	if not puppet:
		return
	for c in cargo + [_guest]:
		if is_instance_valid(c) and c.is_inside_tree():
			c.visible = true
			c.global_position = Vector3(c.home.x, maxf(0.3, c.home.y), c.home.z)
			c.held = false
			c.collision_layer = Combat.CIVILIANS
			if c._help:
				c._help.visible = false
