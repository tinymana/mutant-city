class_name Nemesis
extends Enemy
## Your arch-nemesis: rolled at random, remembered between sessions, and different every
## time they come back. They don't want to beat you, they want to BILL you: they throw
## invoices, and they wreck things while making it look like you did it. Beat them and
## everything they pinned on you is torn up. Let them get away and you're stuck with it.

signal says(text: String)

const UNLOCK := 5
const SECOND := 12
## Beaten this many times, they finally go to jail (and a new one gets the job).
const STRIKES := 3
const INVOICE := 20000

## [name, body, grudge]
const WHO := [
	["Sir Charge", "male", "You dented his Buick. Once. In 2019."],
	["Doctor Deductible", "male", "You saved his life and he had to pay for the ambulance."],
	["Lady Liability", "female", "You landed on her gazebo. She was in the gazebo."],
	["The Subrogator", "male", "Nobody knows what his name means, and he blames you for that."],
	["Baroness von Invoice", "female", "You never replied to her first letter. Or the next forty."],
	["Captain Fine Print", "male", "You didn't read the terms and conditions. Nobody does. He cried."],
	["Notary Public Enemy", "female", "You signed an autograph without a witness."],
	["Professor Premium", "male", "His rates went up because of you. HIS rates. He sells the rates."],
	["The Late Fee", "female", "You returned a library book nine days late. She was waiting for it."],
	["Audit Moth", "male", "You are the light. He is drawn to your paperwork."],
	["Miss Cellaneous", "female", "She's the line on the bill nobody can explain."],
	["Count Overdraft", "male", "You bounced a check off his castle. An actual check. It broke a window."],
]
const COMEBACKS := ["%s", "%s RETURNS", "%s: FINAL NOTICE", "%s: FINAL FINAL NOTICE"]
const GADGETS := {
	"giant": "drank something in a lab and got very large",
	"lawyers": "brought lawyers",
	"decoys": "had cheap copies made",
	"speedy": "bought roller skates",
}
const TAUNTS := ["SIGN HERE!", "THAT'LL COST YOU!", "CASH OR CHECK?", "SMILE, YOU'RE LIABLE!", "PER MY LAST EMAIL!", "I KNOW YOUR LANDLORD!", "INITIAL EACH PAGE!", "NET THIRTY, HERO!"]
const EXITS := ["This isn't over! I have your ADDRESS!", "I'll be back! With interest!", "You haven't heard the last of my billing department!", "Fine! But I'm keeping the pen!"]
const MEMOS := [
	"A note falls out of a pocket: \"Great work with the hero. Keep them paying. xoxo, M.\"",
	"There's a parking pass on the ground. City Hall, reserved, ROW A.",
	"A pay stub slips out. Employer: Mutant City. Job title: \"Consultant (Evil)\".",
]

var data := {}
var decoy := false
## Co-op: whose nemesis this is (everyone gets to deal with them).
var owner_peer := 1
## What got pinned on you this fight: cash and trust from invoices, plus the framed wrecks.
var pinned_cash := 0
var pinned_trust := 0.0
var framed: Array = []
var gone := false
var decoys: Array[Nemesis] = []
var _step := 0
var _taunt_t := 3.0
var _wind := 0.0
var _wind_hits := 0.0
var _wind_ring := 0.0
var _wind_target: Node3D
var _wind_label: Label3D
var _half := false
var _side := 1.0


# --- Who they are -------------------------------------------------------------------

## Rolls a brand-new nemesis nobody's using yet.
static func roll(taken: Array, rng: RandomNumberGenerator) -> Dictionary:
	var pool: Array = []
	for i in WHO.size():
		if not taken.has(WHO[i][0]):
			pool.append(i)
	if pool.is_empty():
		pool = range(WHO.size())
	var w: Array = WHO[pool[rng.randi_range(0, pool.size() - 1)]]
	return {"name": w[0], "body": w[1], "grudge": w[2], "seed": rng.randi_range(1, 999999), "beaten": 0, "escaped": 0, "met": 0, "gadgets": [], "learned": -1, "learned_set": ""}


static func title_of(d: Dictionary) -> String:
	return String(COMEBACKS[clampi(int(d["beaten"]), 0, COMEBACKS.size() - 1)]) % String(d["name"]).to_upper()


func prepare(d: Dictionary, h: Hero, dist: District, fake := false) -> void:
	data = d
	decoy = fake
	setup("nemesis", h, dist, 1.0, clampi(Game.level + 1 + int(d["beaten"]), 1, Rpg.MAX_LEVEL + 3))
	display_name = String(d["name"]) + (" (copy)" if fake else "")
	if has_gadget("giant"):
		cfg["scale"] = 1.9
		max_hp *= 1.35
	if has_gadget("speedy"):
		cfg["speed"] = float(cfg["speed"]) * 1.45
	if fake:
		max_hp = 1.0
	hp = max_hp


func net_extra() -> Dictionary:
	return {"name": data["name"], "seed": data["seed"], "beaten": data["beaten"], "gadgets": data["gadgets"], "learned": data["learned"], "learned_set": data["learned_set"], "decoy": decoy, "owner": owner_peer}


## A nemesis described by another player's machine. {} if it makes no sense.
static func from_net(d: Dictionary) -> Dictionary:
	for w in WHO:
		if w[0] == str(d.get("name", "")):
			var g: Array = []
			for k in d.get("gadgets", []):
				if GADGETS.has(k):
					g.append(k)
			return {"name": w[0], "body": w[1], "grudge": w[2], "seed": int(d.get("seed", 1)), "beaten": clampi(int(d.get("beaten", 0)), 0, STRIKES), "escaped": 0,
				"met": int(d.get("met", 1)), "gadgets": g, "learned": int(d.get("learned", -1)), "learned_set": str(d.get("learned_set", ""))}
	return {}


## With friends around, nobody's paperwork is safe.
func _nearest_hero() -> void:
	if is_instance_valid(target) and not target.downed and randf() > 0.12:
		return
	var up: Array = []
	for h in get_tree().get_nodes_in_group("heroes"):
		if h is Hero and not (h as Hero).downed and (h as Hero).global_position.distance_to(global_position) < 70.0:
			up.append(h)
	if not up.is_empty():
		target = up.pick_random()


func has_gadget(g: String) -> bool:
	return (data.get("gadgets", []) as Array).has(g)


func _build_model() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = int(data["seed"])
	var look := Avatar.hero_look("kinetic")
	var hue := r.randf()
	# A new outfit each comeback, always loud.
	hue = fmod(hue + int(data["beaten"]) * 0.31, 1.0)
	var a := Color.from_hsv(hue, r.randf_range(0.55, 0.9), r.randf_range(0.3, 0.6))
	var b := Color.from_hsv(fmod(hue + r.randf_range(0.35, 0.6), 1.0), 0.75, 0.95)
	for k in look["costume"]:
		look["costume"][k] = b if k in ["hips", "hands", "shins", "feet", "mask"] else a
	look["accent"] = b
	look["emblem_color"] = b
	look["skin"] = Avatar.SKIN_TONES[r.randi_range(0, Avatar.SKIN_TONES.size() - 1)]
	look["hair"] = Avatar.HAIR[r.randi_range(0, Avatar.HAIR.size() - 1)]
	look["hair_style"] = ["crop", "mohawk", "long", "ponytail"][r.randi_range(0, 3)]
	look["pieces"] = {"boots": b, "gloves": b, "belt": b, "cape": b.darkened(0.15), "shoulders": b}
	look["body"] = {"Muscle": r.randf_range(0.0, 1.0)}
	avatar = Avatar.new()
	avatar.scale = Vector3.ONE * float(cfg["scale"])
	add_child(avatar)
	avatar.build(String(data["body"]), look)
	_model = avatar
	# Never without the briefcase.
	var case := Comic.box(avatar.bone_node("LeftHand"), Vector3(0.5, 0.36, 0.13), Color(0.4, 0.24, 0.12), Vector3(0, 0.26, 0.02))
	Comic.box(case, Vector3(0.12, 0.05, 0.15), Color(1.0, 0.8, 0.2), Vector3(0, -0.1, 0))
	var tag := Label3D.new()
	tag.text = String(data["name"]).to_upper()
	tag.font = Comic.font()
	tag.font_size = 60
	tag.outline_size = 16
	tag.outline_modulate = Comic.INK
	tag.modulate = Color(1.0, 0.45, 0.85)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.pixel_size = 0.009
	tag.position.y = 2.35
	avatar.add_child(tag)


# --- The fight ----------------------------------------------------------------------

func _decide(delta: float) -> Vector3:
	if target == null or not is_instance_valid(target) or gone:
		return Vector3.ZERO
	_taunt_t -= delta
	if _taunt_t <= 0.0 and not decoy:
		_taunt_t = randf_range(6.0, 10.0)
		var line := randi() % TAUNTS.size()
		Comic.sfx(get_tree(), _head(), TAUNTS[line], Color(1.0, 0.6, 0.9), 70)
		Net.foe_act(self, "taunt", Vector3.ZERO, line)
	if _wind > 0.0:
		_tick_frame(delta)
		return Vector3.ZERO
	var to := target.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	if _attack_cd <= 0.0 and dist < 38.0:
		_next_move(dist)
	if randf() < delta * 0.4:
		_side = -_side
	var dir := to.normalized() if dist > 0.1 else Vector3.FORWARD
	if dist < 7.0:
		dir = -dir
	elif dist < 17.0:
		dir = dir.rotated(Vector3.UP, PI * 0.5 * _side) * 0.6
	return _avoid_walls(dir, delta) * float(cfg["speed"])


func _next_move(dist: float) -> void:
	_attack_cd = float(cfg["cd"]) * (0.8 if _half else 1.0) * randf_range(0.9, 1.2)
	_step += 1
	if not decoy and _step % 3 == 0:
		var t := _pick_frame()
		if t:
			_start_frame(t)
			return
	if not decoy and dist < 6.0:
		_slam(4.5 * maxf(1.0, float(cfg["scale"]) * 0.8), 0.7, float(cfg["dmg"]), 0.0)
		return
	if not target.downed:
		_invoices()


## A fan of bills. They sting a little. The amount due stings more.
func _invoices() -> void:
	_busy = 0.45
	_telegraph(0.3)
	await get_tree().create_timer(0.3).timeout
	if dead or gone or not is_inside_tree() or not is_instance_valid(target):
		return
	var from := global_position + Vector3.UP * 1.5 * float(cfg["scale"])
	var aim := (target.global_position + Vector3.UP * 1.0 + target.velocity * 0.25 - from).normalized()
	_swing(aim, 0.35, false)
	Net.foe_act(self, "invoice", aim, 1.0 if _half else 0.0)
	_throw_bills(from, aim, _half, _invoice_hit)


func _throw_bills(from: Vector3, aim: Vector3, many: bool, on_hit: Callable) -> void:
	for k in ([0.0] if decoy else ([-0.13, 0.0, 0.13] if not many else [-0.26, -0.13, 0.0, 0.13, 0.26])):
		var p := Projectile.launch(get_tree().current_scene, from, aim.rotated(Vector3.UP, k) * 27.0, Color(1.0, 0.96, 0.85), 0.22, Combat.HERO | Combat.WORLD, on_hit, 0.0, [get_rid()])
		var paper := BoxMesh.new()
		paper.size = Vector3(0.5, 0.04, 0.7)
		(p.get_child(0) as MeshInstance3D).mesh = paper
		p.rotation = Vector3(randf() * 0.8, atan2(aim.x, aim.z), randf() * 0.8)


func _invoice_hit(p: Vector3, c: Object) -> void:
	var r := Combat.receiver_of(c)
	if not r is Hero or not is_instance_valid(self) or dead or gone:
		return
	var h := r as Hero
	if h.downed:
		return
	# Dodging works on paperwork too.
	var dodged := h._iframes > 0.0
	h.take_hit({"damage": float(cfg["dmg"]) * (0.2 if decoy else 0.45), "source": self})
	if decoy:
		return
	if h is RemoteHero:
		# Their machine knows whether they dodged, and whose debt it is.
		Net.bill((h as RemoteHero).peer, self, INVOICE, 0.8, "invoice", p, null)
		return
	if dodged:
		return
	pin_invoice(p)


func pin_invoice(p: Vector3) -> void:
	Sound.at("stamp", p)
	var owed0 := Game.owed
	var trust0 := Game.trust
	Game.cause_damage(INVOICE, 0.8, p, "invoice")
	pinned_cash += Game.owed - owed0
	pinned_trust += trust0 - Game.trust


## The nearest thing that would look bad on your record.
func _pick_frame() -> Node3D:
	var best: Node3D = null
	var best_d := 22.0
	for c in district.cars:
		if is_instance_valid(c) and not c.is_wreck and not c.cleared:
			var d: float = c.global_position.distance_to(global_position)
			if d < best_d:
				best = c
				best_d = d
	if best:
		return best
	for p in district.props:
		if is_instance_valid(p) and not p.broken:
			var d: float = p.global_position.distance_to(global_position)
			if d < best_d:
				best = p
				best_d = d
	return best


func _start_frame(t: Node3D) -> void:
	Net.foe_act(self, "frame", t.global_position, 2.2, true)
	_wind = 2.2
	_wind_hits = 0.0
	_wind_target = t
	Comic.sfx(get_tree(), _head(), "OH NO, HERO, DON'T!", Color(1.0, 0.6, 0.9), 90)
	_wind_label = Label3D.new()
	_wind_label.font = Comic.font()
	_wind_label.font_size = 96
	_wind_label.outline_size = 22
	_wind_label.outline_modulate = Comic.INK
	_wind_label.modulate = Color(1.0, 0.35, 0.3)
	_wind_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_wind_label.no_depth_test = true
	_wind_label.pixel_size = 0.009
	get_tree().current_scene.add_child(_wind_label)
	_wind_label.global_position = _head() + Vector3.UP * 0.7
	_wind_ring = 0.0


## Hit them hard enough while they aim, and the frame-up falls apart.
func _tick_frame(delta: float) -> void:
	if not is_instance_valid(_wind_target):
		_end_frame()
		return
	_wind -= delta
	_swing(_wind_target.global_position - global_position, 0.2, true)
	var to := _wind_target.global_position - global_position
	_model.rotation.y = lerp_angle(_model.rotation.y, atan2(to.x, to.z), 10.0 * delta)
	_wind_label.global_position = _head() + Vector3.UP * 0.7
	_wind_label.text = "FRAME-UP! STOP THEM! %d" % int(ceil(maxf(_wind, 0.01)))
	_wind_ring -= delta
	if _wind_ring <= 0.0:
		_wind_ring = 0.55
		Comic.ring(get_tree(), _wind_target.global_position, 4.0, Color(1.0, 0.4, 0.8), 0.5)
	if _wind_hits >= max_hp * 0.035 or _stun_t > 0.0:
		foil()
		return
	if _wind > 0.0:
		return
	var t := _wind_target
	var at := t.global_position
	_end_frame()
	Comic.burst(get_tree(), at + Vector3.UP, Color(1.0, 0.5, 0.85), 30, 9.0, 0.4, 0.5)
	Comic.sfx(get_tree(), at + Vector3.UP * 3.2, "LOOK WHAT YOU DID!", Color(1.0, 0.6, 0.9), 110)
	var cost := 5000
	var trust_cost := 1.0
	if t is Car:
		cost = (t as Car).wreck_cost
		trust_cost = (t as Car).wreck_trust
	t.take_hit({"damage": 9999.0, "source": self, "knockback": Vector3.UP * 6.0, "point": global_position})
	if target is RemoteHero:
		Net.bill((target as RemoteHero).peer, self, cost, trust_cost, "framed", at, t)
		return
	Game.cause_damage(cost, trust_cost, at, "framed", t)
	if t.has_meta("blame"):
		framed.append(t)


## What they're doing on the host's machine, shown on ours.
func perform(act: String, a: Vector3, b: float) -> void:
	match act:
		"taunt":
			Comic.sfx(get_tree(), _head(), TAUNTS[clampi(int(b), 0, TAUNTS.size() - 1)], Color(1.0, 0.6, 0.9), 70)
		"invoice":
			_throw_bills(global_position + Vector3.UP * 1.5 * float(cfg["scale"]), a, b > 0.5, func(_p: Vector3, _c: Object) -> void: pass)
		"frame":
			var mark := Node3D.new()
			get_tree().current_scene.add_child(mark)
			mark.global_position = a
			get_tree().create_timer(b + 0.2).timeout.connect(mark.queue_free)
			_start_frame(mark)
		"foiled":
			foil()
		_:
			super.perform(act, a, b)


func _puppet_step(delta: float) -> void:
	super._puppet_step(delta)
	if _wind <= 0.0:
		return
	_wind -= delta
	if _wind <= 0.0 or not is_instance_valid(_wind_target) or not is_instance_valid(_wind_label):
		_end_frame()
		return
	_wind_label.global_position = _head() + Vector3.UP * 0.7
	_wind_label.text = "FRAME-UP! STOP THEM! %d" % int(ceil(_wind))
	_wind_ring -= delta
	if _wind_ring <= 0.0:
		_wind_ring = 0.55
		Comic.ring(get_tree(), _wind_target.global_position, 4.0, Color(1.0, 0.4, 0.8), 0.5)


func foil() -> void:
	Net.foe_act(self, "foiled", Vector3.ZERO, 0.0, true)
	_end_frame()
	_busy = 1.4
	_attack_cd = 1.6
	Comic.sfx(get_tree(), _head(), "FOILED!", Color(0.5, 1.0, 0.6), 130)
	Rpg.notify("foiled", String(data["name"]))


func _end_frame() -> void:
	_wind = 0.0
	_wind_target = null
	if is_instance_valid(_wind_label):
		_wind_label.queue_free()
	_wind_label = null


func _head() -> Vector3:
	return global_position + Vector3.UP * 2.6 * float(cfg["scale"])


func take_hit(info: Dictionary) -> void:
	if dead or gone:
		return
	# They remember which power beat them last time, and came dressed for it.
	var learned := int(data.get("learned", -1))
	if learned >= 0 and Net.my_id() == owner_peer and Combat.by_hero(info) and int(info.get("slot", -9)) == learned and data.get("learned_set", "") == Game.build["primary"]:
		info = info.duplicate()
		info["damage"] = float(info.get("damage", 0.0)) * 0.5
		if randf() < 0.3:
			Comic.sfx(get_tree(), _head(), "SAW THAT COMING!", Color(1.0, 0.6, 0.9), 70)
	var before := hp
	super.take_hit(info)
	if dead or puppet:
		return
	if _wind > 0.0:
		_wind_hits += before - hp
		# Being frozen or knocked flying skips _decide, so check here as well.
		if _wind_hits >= max_hp * 0.035 or _stun_t > 0.0 or _freeze_t > 0.0 or tumbling:
			foil()
	if not decoy and not _half and hp < max_hp * 0.5:
		_half = true
		_second_half()


func _second_half() -> void:
	if has_gadget("lawyers"):
		says.emit("Meet my LAWYERS!")
		get_tree().call_group("director", "nemesis_lawyers", global_position)
	if has_gadget("decoys"):
		says.emit("Which one of us is real? Legally, all of us!")
		for k in 2:
			var d := Nemesis.new()
			d.owner_peer = owner_peer
			d.prepare(data, target, district, true)
			get_parent().add_child(d)
			d.global_position = global_position + Vector3(4.0 * (k * 2 - 1), 0.4, randf_range(-3.0, 3.0))
			Comic.burst(get_tree(), d.global_position + Vector3.UP, Color(1.0, 0.6, 0.9), 16, 5.0)
			decoys.append(d)


func _die(award: bool) -> void:
	if dead:
		return
	_end_frame()
	if decoy:
		dead = true
		Net.foe_died(self)
		remove_from_group("enemies")
		Comic.sfx(get_tree(), _head(), "FAKE!", Color(1.0, 0.95, 0.8), 100)
		Comic.burst(get_tree(), global_position + Vector3.UP, Color(1.0, 0.96, 0.85), 26, 7.0, 0.3, 0.6)
		queue_free()
		return
	_drop_decoys()
	super._die(award)


func _drop_decoys() -> void:
	for d in decoys:
		if is_instance_valid(d) and not d.dead:
			d._die(false)
	decoys.clear()


## Everything they pinned on you, torn up. Returns the dollars.
func tear_up() -> int:
	var total := mini(pinned_cash, Game.owed)
	Game.owed -= total
	Game.trust = clampf(Game.trust + pinned_trust, 0.0, 100.0)
	pinned_cash = 0
	pinned_trust = 0.0
	for t in framed:
		if is_instance_valid(t):
			total += Game.repair_blame(t, (t as Node3D).global_position)
	framed.clear()
	Game.trust_changed.emit(Game.trust)
	return total


## Had enough of you: off they go, leaving the bill behind.
func escape() -> void:
	if dead or gone:
		return
	gone = true
	_end_frame()
	_drop_decoys()
	remove_from_group("enemies")
	collision_layer = 0
	Comic.sfx(get_tree(), _head(), "TOODLE-OO!", Color(1.0, 0.6, 0.9), 130)
	Comic.burst(get_tree(), global_position + Vector3.UP, Color(0.85, 0.8, 0.9), 40, 8.0, 0.7, 0.8)
	queue_free()


func pinned_total() -> int:
	var t := pinned_cash
	for f in framed:
		if is_instance_valid(f) and f.has_meta("blame"):
			t += int((f.get_meta("blame") as Array)[0])
	return t
