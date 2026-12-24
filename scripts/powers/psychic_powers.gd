class_name PsychicPowers
extends PowerSet
## Mind: Mind Jab (basic), Yeet (heavy: lifts whoever you're looking at and throws them where
## you look; with nobody there it grabs a parked car, and that one's on your bill), and
## Puppet Show (area: a whole crowd goes limp in the air and follows your eyes, then gets
## thrown wherever you're looking. Press the button again to throw early).

const SHOW_TIME := 2.6
const CROWD := 14

var _show_t := -1.0
var _puppets: Array = []
var _cars: Array = []
var _threads: Array[MeshInstance3D] = []
var _spin := 0.0


func _setup() -> void:
	slots = [
		{"name": "Mind Jab", "cooldown": 0.36},
		{"name": "Yeet", "cooldown": 3.6},
		{"name": "Puppet Show", "cooldown": 10.0},
	]
	hit_words = ["BONK!", "MIGRAINE!", "BRAIN BLAST!", "OW, MY THOUGHTS!"]


func _basic() -> void:
	shoot(52.0, 0.24, func(p: Vector3, _c: Object) -> void:
		Combat.hit_sphere(hero, p, 1.3, info(14.0, {"stun": 0.25, "building": 0.4, "push": 2.0, "pop": 2.0}), Combat.HERO_TARGETS)
		Comic.ring(hero.get_tree(), p, 1.2, color, 0.18)
		Comic.burst(hero.get_tree(), p, color, 8, 4.0, 0.2, 0.3))


# --- Yeet ---------------------------------------------------------------------------

func _heavy() -> void:
	var at := aim_spot(34.0)
	Comic.sfx(hero.get_tree(), hero.global_position + Vector3.UP * 2.6, "UP YOU GO!", color, 80)
	if not hero.is_local:
		Comic.ring(hero.get_tree(), at, 2.0, color, 0.3)
		return
	var who: Node3D = hero.target if hero.target_ok(hero.target) and hero.target.global_position.distance_to(hero.global_position) < 38.0 else nearest_to(at, 7.0, null)
	if who is Titan:
		_poke_titan(who, 60.0)
		return
	if who is Saucer:
		_shove(who, 46.0)
		return
	if who is Enemy:
		_yeet(who as Enemy)
		return
	var ride: Car = null
	var best := 9.0
	for c in hero.get_tree().get_nodes_in_group("cars"):
		var car := c as Car
		if car and not car.cleared and not car.thrown and not car.is_in_group("traffic") and car.global_position.distance_to(at) < best:
			best = car.global_position.distance_to(at)
			ride = car
	if ride:
		_yeet_car(ride)
	else:
		refund()


func _yeet(e: Enemy) -> void:
	e.levitate(e.global_position + Vector3.UP * 5.0, 0.6, hero)
	e.take_hit(info(20.0, {"pierce": true}))
	await hero.get_tree().create_timer(0.5).timeout
	if not is_inside_tree() or not is_instance_valid(e) or e.dead:
		return
	using = 1
	var from := e.middle()
	var dir := _throw_dir(from)
	Comic.sfx(hero.get_tree(), from + Vector3.UP * 2.0, "YEET!", color, 150)
	Sound.at("mind_throw", from)
	e.fling(dir * 34.0 + Vector3.UP * 2.5, hero, dmg(30.0), 1)


func _yeet_car(c: Car) -> void:
	c.freeze = false
	var t := 0.0
	while t < 0.55:
		await hero.get_tree().physics_frame
		if not is_inside_tree() or not is_instance_valid(c) or c.cleared:
			return
		t += get_physics_process_delta_time()
		c.linear_velocity = Vector3.UP * 9.0
	var dir := _throw_dir(c.global_position)
	Comic.sfx(hero.get_tree(), c.global_position + Vector3.UP * 3.0, "THAT WAS SOMEBODY'S CAR!", color, 72)
	Sound.at("mind_throw", c.global_position)
	c.throw(dir * 30.0 + Vector3.UP * 3.0, hero)


func _throw_dir(from: Vector3) -> Vector3:
	var to := look_spot(60.0) + Vector3.UP * 0.8 - from
	return to.normalized() if to.length() > 1.0 else hero.forward_flat()


func _shove(e: Enemy, d: float) -> void:
	var dir := (look_spot(90.0) - e.global_position)
	dir = dir.normalized() if dir.length() > 6.0 else (hero.forward_flat() + Vector3.DOWN * 0.4).normalized()
	bolt(hero.hand_pos(), e.global_position, 0.14)
	e.take_hit(info(d, {"knockback": dir * 20.0, "stun": 1.6, "pierce": true, "point": e.global_position}))


## You can't lift a titan. You can make it hit itself.
func _poke_titan(t: Titan, d: float) -> void:
	var p := hero.target_point(t)
	bolt(hero.hand_pos(), p, 0.18)
	t.rocked(d)
	t.take_hit(info(d, {"stun": 1.0, "point": p}))
	Comic.sfx(hero.get_tree(), p + Vector3.UP * 4.0, "STOP HITTING YOURSELF!", color, 130)


# --- Puppet Show --------------------------------------------------------------------

func use(i: int) -> bool:
	if i == 2 and _show_t >= 0.0:
		return false
	return super.use(i)


func _area() -> void:
	var c := aim_spot(28.0)
	Comic.ring(hero.get_tree(), c, 12.0, color, 0.4)
	Comic.sfx(hero.get_tree(), c + Vector3.UP * 4.0, "PUPPET SHOW!", color, 160)
	if not hero.is_local:
		return
	_show_t = 0.0
	_spin = 0.0
	_puppets.clear()
	_cars.clear()
	var near: Array = []
	for n in hero.get_tree().get_nodes_in_group("enemies"):
		var e := n as Enemy
		if e == null or e.dead or e.held:
			continue
		var d := minf(e.global_position.distance_to(c), e.global_position.distance_to(hero.global_position) + 2.0)
		if e is Saucer:
			if e.global_position.distance_to(c) < 18.0 or e.global_position.distance_to(hero.global_position) < 16.0:
				_shove(e, 40.0)
		elif d < 12.0:
			near.append([d, e])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for p in near.slice(0, CROWD):
		_puppets.append(p[1])
		(p[1] as Enemy).take_hit(info(16.0, {"pierce": true}))
	for t in hero.get_tree().get_nodes_in_group("titans"):
		if t is Titan and (t as Titan).global_position.distance_to(c) < 26.0:
			_poke_titan(t, 95.0)
	# Loose traffic cones are free. Cars are not, so only the closest couple come along.
	for q in hero.get_tree().get_nodes_in_group("cars"):
		var car := q as Car
		if _cars.size() < 2 and car and not car.cleared and not car.thrown and not car.is_in_group("traffic") and car.global_position.distance_to(c) < 7.0:
			car.freeze = false
			_cars.append(car)
	for k in _puppets.size():
		var th := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, 0.05, 1.0)
		th.mesh = bm
		th.material_override = Comic.glow_material(Color(color.r, color.g, color.b, 0.55))
		hero.get_tree().current_scene.add_child(th)
		_threads.append(th)


func _physics_process(delta: float) -> void:
	if _show_t < 0.0:
		return
	_show_t += delta
	_spin += delta * 1.7
	if hero.downed:
		_finale(true)
		return
	var mid := look_spot(17.0)
	mid.y = maxf(mid.y, hero.global_position.y) + 5.0
	var n := maxi(1, _puppets.size())
	var hand := hero.hand_pos()
	for k in _puppets.size():
		var e: Variant = _puppets[k]
		var line := _threads[k]
		if not is_instance_valid(e) or e.dead:
			line.visible = false
			continue
		var r := 1.6 + n * 0.28
		var a := _spin + TAU * k / n
		var goal := mid + Vector3(cos(a) * r, sin(_spin * 2.0 + k * 1.7) * 1.1, sin(a) * r)
		(e as Enemy).levitate(goal, 0.3, hero)
		var to: Vector3 = (e as Enemy).middle()
		var len := hand.distance_to(to)
		line.visible = len > 0.5
		if line.visible:
			line.global_position = (hand + to) * 0.5
			var up := Vector3.UP if absf((to - hand).normalized().y) < 0.95 else Vector3.RIGHT
			line.look_at(to, up)
			(line.mesh as BoxMesh).size.z = len
	for k in _cars.size():
		var c: Variant = _cars[k]
		if is_instance_valid(c) and not c.cleared:
			var goal2 := mid + Vector3(cos(-_spin + k * PI), 0.4, sin(-_spin + k * PI)) * 5.5
			(c as Car).linear_velocity = ((goal2 - (c as Car).global_position) * 3.0).limit_length(12.0)
	var again := _show_t > 0.3 and hero.is_local and Input.is_action_just_pressed("power_area")
	if _show_t > SHOW_TIME or again:
		_finale(false)


func _finale(dropped: bool) -> void:
	_show_t = -1.0
	using = 2
	for th in _threads:
		if is_instance_valid(th):
			th.queue_free()
	_threads.clear()
	var spot := look_spot(60.0)
	var threw := 0
	for x in _puppets:
		if not is_instance_valid(x) or x.dead:
			continue
		var e := x as Enemy
		threw += 1
		var from := e.middle()
		var to := spot + Vector3.UP * 0.5 - from
		# Looking at the ground under them: straight down it is.
		var flat := Vector2(to.x, to.z).length()
		var vel := Vector3.DOWN * 26.0 if flat < 7.0 else to.normalized() * 30.0 + Vector3.UP * 3.0
		e.fling(Vector3.ZERO if dropped else vel, hero, dmg(26.0), 2)
	for c in _cars:
		if is_instance_valid(c) and not c.cleared:
			var dir := (spot - (c as Car).global_position).normalized()
			(c as Car).take_hit(info(34.0, {"knockback": dir * 24.0}))
	if threw > 0 and not dropped:
		Comic.sfx(hero.get_tree(), hero.global_position + Vector3.UP * 3.2, "AND… SCENE!" if threw < 5 else "CROWD SURF!", color, 110)
		Sound.at("mind_throw", hero.global_position)
	_puppets.clear()
	_cars.clear()


## What you're looking at, ignoring everything you're juggling.
func look_spot(reach: float) -> Vector3:
	if not hero.is_local or hero.camera == null:
		return hero.aim_point()
	var from := hero.camera.global_position
	var dir := -hero.camera.global_transform.basis.z
	var hit := Combat.ray(hero, from, from + dir * 160.0, Combat.WORLD, [hero.get_rid()])
	var p: Vector3 = hit["position"] if not hit.is_empty() else from + dir * 160.0
	var to := p - hero.global_position
	if to.length() > reach:
		p = hero.global_position + to.normalized() * reach
	return p


func _exit_tree() -> void:
	for th in _threads:
		if is_instance_valid(th):
			th.queue_free()
	_threads.clear()
