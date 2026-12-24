extends Node
## Co-op: play the same city with friends (up to 8). One player hosts. The host's machine
## runs the villains and the events; everyone runs their own hero; anything that breaks or
## gets fixed is told to everybody. Titans and arch-nemeses are shared fights: the host runs
## them, but whatever a nemesis pins on you goes on your own bill. Your bill, trust, debt, missions and loot stay your own.
## Traffic and residents are local to each player for now.

signal lobby_changed
signal status(text: String)

const PORT := 24642
const BEACON_PORT := 24643
const MAX_PLAYERS := 8
## Players must run the same version.
const VERSION := 6

var active := false
var hosting := false
var menu := false
## True while we're doing something another player told us about (so we don't echo it).
var applying := false
## peer id -> {name, look, gender, power, movement, level, role}
var players := {}
var remotes := {}
## Friends' sidekicks: peer id -> Sidekick.
var sides := {}
var _side_t := 0
## Games heard on this network: ip -> {name, players, seen}
var found := {}
var public_address := ""
var main: Node
var world := {}
var enemies := {}
var _next_id := 1
var _udp: PacketPeerUDP
var _beat := 0.0
var _hero_t := 0.0
var _foe_t := 0.0
## Damage to buildings, added up and sent ten times a second (a titan breaks a lot).
var _floors := {}
var _floor_t := 0.0
var _upnp: Thread
var _ready_peers := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer)
	multiplayer.peer_disconnected.connect(_on_left)
	multiplayer.connected_to_server.connect(func() -> void:
		_hello.rpc_id(1, VERSION, _me()))
	multiplayer.connection_failed.connect(func() -> void:
		leave()
		status.emit("Couldn't reach that game."))
	multiplayer.server_disconnected.connect(func() -> void: _host_gone("The host left."))


func my_id() -> int:
	return multiplayer.get_unique_id() if active else 1


func client() -> bool:
	return active and not hosting


func _me() -> Dictionary:
	var b: Dictionary = Game.build
	return {"name": Game.hero_name() if Game.hero_name() != "" else "Hero", "look": b.get("look", {}) if not Game.has_hero() else Game.hero["look"],
		"gender": Game.hero.get("gender", "male") if Game.has_hero() else b.get("gender", "male"), "power": b["primary"], "movement": b["movement"], "level": Game.level, "role": Rpg.role,
		"foe": Rpg.next_nemesis(), "side": Rpg.ensure_sidekick()}


# --- Hosting and joining ------------------------------------------------------------

func host() -> bool:
	leave()
	var p := ENetMultiplayerPeer.new()
	if p.create_server(PORT, MAX_PLAYERS - 1) != OK:
		status.emit("Couldn't open a game (is one already running?).")
		return false
	multiplayer.multiplayer_peer = p
	active = true
	hosting = true
	players = {1: _me()}
	_open_udp(false)
	_ask_router()
	lobby_changed.emit()
	return true


func join(address: String) -> bool:
	leave()
	var p := ENetMultiplayerPeer.new()
	if address.strip_edges() == "" or p.create_client(address.strip_edges(), PORT) != OK:
		status.emit("That address doesn't look right.")
		return false
	multiplayer.multiplayer_peer = p
	active = true
	hosting = false
	status.emit("Calling %s…" % address)
	lobby_changed.emit()
	return true


func leave() -> void:
	if multiplayer.multiplayer_peer and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	active = false
	hosting = false
	menu = false
	players = {}
	remotes = {}
	sides = {}
	enemies = {}
	world = {}
	_ready_peers = {}
	_floors = {}
	if _udp:
		_udp.close()
		_udp = null
	lobby_changed.emit()


## This computer's address on the home network, for reading out loud.
func local_address() -> String:
	for a in IP.get_local_addresses():
		if a.begins_with("192.168.") or a.begins_with("10.") or (a.begins_with("172.") and int(a.get_slice(".", 1)) in range(16, 32)):
			return a
	return "127.0.0.1"


## Asks the router to let friends in from outside. Many routers say no; that's fine.
func _ask_router() -> void:
	if DisplayServer.get_name() == "headless" or (_upnp and _upnp.is_alive()):
		return
	if _upnp:
		_upnp.wait_to_finish()
	_upnp = Thread.new()
	_upnp.start(func() -> void:
		var u := UPNP.new()
		var addr := ""
		if u.discover(1500) == UPNP.UPNP_RESULT_SUCCESS and u.get_gateway() and u.get_gateway().is_valid_gateway():
			if u.add_port_mapping(PORT, PORT, "Mutant City", "UDP") == UPNP.UPNP_RESULT_SUCCESS:
				addr = u.query_external_address()
		_router_said.call_deferred(addr))


func _router_said(addr: String) -> void:
	public_address = addr
	lobby_changed.emit()


func _exit_tree() -> void:
	if _upnp:
		_upnp.wait_to_finish()


func _open_udp(listen: bool) -> void:
	_udp = PacketPeerUDP.new()
	if listen:
		if _udp.bind(BEACON_PORT) != OK:
			_udp = null
	else:
		_udp.set_broadcast_enabled(true)
		_udp.set_dest_address("255.255.255.255", BEACON_PORT)


## Listens for games on this network (the join screen calls this).
func look_around(on: bool) -> void:
	if active:
		return
	if _udp:
		_udp.close()
		_udp = null
	found = {}
	if on:
		_open_udp(true)


func _on_peer(_id: int) -> void:
	pass


func _on_left(id: int) -> void:
	if players.has(id):
		Rpg.feed.emit("%s went home." % players[id]["name"], Color(0.7, 0.85, 1.0))
	players.erase(id)
	_ready_peers.erase(id)
	if remotes.has(id) and is_instance_valid(remotes[id]):
		remotes[id].queue_free()
	remotes.erase(id)
	if sides.has(id) and is_instance_valid(sides[id]):
		sides[id].queue_free()
	sides.erase(id)
	lobby_changed.emit()


func _host_gone(why: String) -> void:
	leave()
	status.emit(why)
	if main and is_instance_valid(main):
		Rpg.feed.emit("%s The city is yours alone now." % why, Color(1.0, 0.7, 0.5))
		main.director.set_process(true)
		if main.director.stage != "patrol":
			main.director._back_to_patrol()
		for e in get_tree().get_nodes_in_group("enemies"):
			if e is Enemy and e.puppet:
				e.queue_free()
		if is_instance_valid(main.director.titan) and main.director.titan.puppet:
			main.director.titan.queue_free()
			main.director.titan = null


@rpc("any_peer", "reliable")
func _hello(version: int, info: Dictionary) -> void:
	if not hosting:
		return
	var id := multiplayer.get_remote_sender_id()
	if version != VERSION:
		_refused.rpc_id(id, "You need the same version of the game as the host.")
		return
	players[id] = info
	_roster.rpc(players)
	Rpg.feed.emit("%s joined!" % info["name"], Color(0.5, 1.0, 0.6))
	lobby_changed.emit()
	_place_remotes()
	if not world.is_empty():
		# They start in the part of town you're in.
		if main and is_instance_valid(main):
			world["style"] = main.district.style_id
		_load_city.rpc_id(id, world)


@rpc("authority", "reliable")
func _refused(why: String) -> void:
	_host_gone(why)


@rpc("authority", "reliable")
func _roster(list: Dictionary) -> void:
	for id in list:
		if id != multiplayer.get_unique_id() and not players.has(id):
			Rpg.feed.emit("%s is here." % list[id]["name"], Color(0.5, 1.0, 0.6))
	players = list
	lobby_changed.emit()
	_place_remotes()


# --- The shared city ----------------------------------------------------------------

## Called by the game scene when it's built (on every machine).
func enter(m: Node) -> void:
	main = m
	remotes = {}
	sides = {}
	enemies = {}
	if not active:
		return
	if hosting:
		_ready_peers = {}
		world = {"seed": Game.district_seed, "style": m.district.style_id}
		players[1] = _me()
		for e in get_tree().get_nodes_in_group("enemies"):
			register(e)
		_load_city.rpc(world)
		_roster.rpc(players)
		Rpg.feed.emit("Your city is open. Friends on this network can join from the title screen.", Color(0.5, 1.0, 0.6))
		Rpg.feed.emit("Or by address: %s%s" % [local_address(), ("  (outside your home: %s)" % public_address) if public_address != "" else ""], Color(0.7, 0.9, 1.0))
	else:
		# Villains and events come from the host.
		m.director.set_process(false)
		for e in get_tree().get_nodes_in_group("enemies"):
			if e is Enemy and not e.local_only:
				e.queue_free()
		m.director.crews.clear()
		_loaded.rpc_id(1)
	_place_remotes()


## Called when the game scene closes.
func exit_city() -> void:
	main = null
	if active and hosting and not world.is_empty():
		world = {}
		_city_closed.rpc()
	elif client():
		leave()


@rpc("authority", "reliable")
func _load_city(w: Dictionary) -> void:
	world = w
	Game.district_seed = int(w["seed"])
	Game.district_style = str(w["style"])
	Game.mode = "street"
	main = null
	get_tree().paused = false
	get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn")


@rpc("authority", "reliable")
func _city_closed() -> void:
	status.emit("The host is picking a new district…")
	world = {}
	if main and is_instance_valid(main):
		Rpg.feed.emit("The host went home. Hang tight, or go home too.", Color(1.0, 0.8, 0.5))


## A friend's city finished loading: tell them everything that's already happened here.
@rpc("any_peer", "reliable")
func _loaded() -> void:
	if not hosting or main == null:
		return
	var id := multiplayer.get_remote_sender_id()
	_ready_peers[id] = true
	# The whole island: what's built here now, and what we remember of the rest.
	var city: City = main.city
	for sid in City.ORDER:
		if city.districts.has(sid):
			_catch_up.rpc_id(id, sid, city.write_down(city.districts[sid], false))
		elif city.ledger.has(sid):
			var note: Dictionary = (city.ledger[sid] as Dictionary).duplicate(true)
			for kind in [["floors", 3], ["cars", 2], ["props", 1], ["holes", 2]]:
				for r in note.get(kind[0], []):
					r[kind[1]] = []
			for r in note.get("floors", []):
				r[4] = false
			_catch_up.rpc_id(id, sid, note)
	_catch_up_stage.rpc_id(id, main.hud._event_title.text, main.director.stage)
	for k in enemies:
		var e: Enemy = enemies[k]
		if is_instance_valid(e) and not e.dead:
			_foe_new.rpc_id(id, k, e.kind, e.level, e.look_seed, e.global_position, e.display_name, e.hp / e.max_hp, e.max_hp, e.gang, e.net_extra())
	var t: Titan = main.director.titan
	if is_instance_valid(t) and not t.dead:
		_titan_new.rpc_id(id, t.id, t.global_position, t.rotation.y, t.hp, t.max_hp, (t as ReptileTitan).state != "rise")


@rpc("authority", "reliable")
func _catch_up(id: String, note: Dictionary) -> void:
	if main == null or not City.ORDER.has(id):
		return
	var city: City = main.city
	if city.districts.has(id):
		city._replay(city.districts[id], note)
	else:
		city.ledger[id] = note


@rpc("authority", "reliable")
func _catch_up_stage(title: String, stage_now: String) -> void:
	if main:
		main.director.stage_changed.emit(stage_now, title, "")


## Parked cars, street furniture and buildings are the same on every machine, so we name
## them by district and number. (-1, -1) for anything only we have, like moving traffic.
func _ref(n: Node3D) -> Vector2i:
	var d := City.at(n.global_position)
	for q in [d] + City.built():
		var i: int = q.buildings.find(n) if n is Building else (q.cars.find(n) if n is Car else q.props.find(n))
		if i >= 0:
			return Vector2i(City.ORDER.find(q.style_id), i) if not n is Car or i < q.parked else Vector2i(-1, -1)
	return Vector2i(-1, -1)


func _find(r: Vector2i, cars: bool) -> Node3D:
	if r.x < 0 or r.x >= City.ORDER.size() or r.y < 0 or not main.city.districts.has(City.ORDER[r.x]):
		return null
	var d: District = main.city.districts[City.ORDER[r.x]]
	if cars:
		return d.cars[r.y] if r.y < d.parked and is_instance_valid(d.cars[r.y]) else null
	return d.props[r.y] if r.y < d.props.size() else null


func _place_remotes() -> void:
	if not active or main == null or not is_instance_valid(main) or main.get("hero") == null:
		return
	for id in players:
		if id == multiplayer.get_unique_id() or remotes.has(id):
			continue
		var r := RemoteHero.new()
		r.peer = id
		r.who = players[id]
		r.name = "Remote%d" % id
		r.position = main.district.hero_spawn + Vector3(2.0 + remotes.size(), 0, 0)
		main.add_child(r)
		remotes[id] = r
		_place_side(id)
	if main.get("hud"):
		main.hud._update_party()


## A friend's sidekick comes along.
func _place_side(id: int) -> void:
	if sides.has(id) and is_instance_valid(sides[id]):
		sides[id].queue_free()
	sides.erase(id)
	var d := SidekickRoll.checked(players[id].get("side", {}))
	if d.is_empty() or not remotes.has(id):
		return
	var s := Sidekick.new()
	s.ghost = true
	main.add_child(s)
	s.global_position = remotes[id].global_position + Vector3(2, 0, 0)
	s.begin(remotes[id], main.district, d)
	sides[id] = s


## Tell the others about you again (a new sidekick, a new level).
func news() -> void:
	if active and main and is_instance_valid(main) and not multiplayer.get_peers().is_empty():
		players[my_id()] = _me()
		_new_side.rpc(Rpg.sidekick)


@rpc("any_peer", "reliable")
func _new_side(d: Dictionary) -> void:
	var id := multiplayer.get_remote_sender_id()
	if players.has(id) and main and is_instance_valid(main):
		players[id]["side"] = d
		_place_side(id)


func sidekick_at(s: Sidekick) -> void:
	_side_t += 1
	if active and _side_t % 6 == 0 and not multiplayer.get_peers().is_empty():
		_side_at.rpc(s.global_position, s._face, s.flying or s._air)


@rpc("any_peer", "unreliable_ordered")
func _side_at(pos: Vector3, yaw: float, up: bool) -> void:
	var s: Variant = sides.get(multiplayer.get_remote_sender_id())
	if is_instance_valid(s):
		s.hear(pos, yaw, up)


func sidekick_does(s: Sidekick, what: String, at: Vector3) -> void:
	if active and not s.ghost and not multiplayer.get_peers().is_empty():
		_side_does.rpc(what, at)


@rpc("any_peer", "reliable")
func _side_does(what: String, at: Vector3) -> void:
	var s: Variant = sides.get(multiplayer.get_remote_sender_id())
	if is_instance_valid(s):
		s.act(what, at)


func remote(id: int) -> RemoteHero:
	var r: Variant = remotes.get(id)
	return r if is_instance_valid(r) else null


# --- Every frame --------------------------------------------------------------------

func _process(delta: float) -> void:
	_beat -= delta
	if _udp and _beat <= 0.0 and hosting:
		_beat = 1.0
		_udp.put_packet(JSON.stringify({"game": "mutant-city", "v": VERSION, "name": _me()["name"], "players": players.size()}).to_utf8_buffer())
	elif _udp and not hosting:
		while _udp.get_available_packet_count() > 0:
			var raw := _udp.get_packet()
			var ip := _udp.get_packet_ip()
			var j: Variant = JSON.parse_string(raw.get_string_from_utf8())
			if j is Dictionary and j.get("game", "") == "mutant-city":
				var fresh := not found.has(ip)
				found[ip] = {"name": str(j.get("name", "?")).left(24), "players": int(j.get("players", 1)), "seen": Time.get_ticks_msec()}
				if fresh:
					lobby_changed.emit()
		for ip in found.keys():
			if Time.get_ticks_msec() - int(found[ip]["seen"]) > 4000:
				found.erase(ip)
				lobby_changed.emit()


func _physics_process(delta: float) -> void:
	if not active or main == null or not is_instance_valid(main) or multiplayer.get_peers().is_empty():
		return
	_hero_t -= delta
	if _hero_t <= 0.0:
		_hero_t = 0.05
		var h: Hero = main.hero
		if is_instance_valid(h):
			var flags := (1 if h.flying else 0) | (2 if h.downed else 0) | (4 if h.tumbling else 0) | (8 if h.busy else 0) | (16 if h._boosting else 0)
			_hero_state.rpc(h.global_position, h.velocity, h._yaw, h._pitch, flags, h.hp / maxf(1.0, h.max_hp))
	if hosting:
		_foe_t -= delta
		if _foe_t <= 0.0:
			_foe_t = 0.08
			_send_foes()
			_send_titan()
	elif main.director.stage == "nemesis":
		main.director._event_t += delta
	_floor_t -= delta
	if _floor_t <= 0.0:
		_floor_t = 0.1
		_flush_floors()


@rpc("any_peer", "unreliable_ordered")
func _hero_state(pos: Vector3, vel: Vector3, yaw: float, pitch: float, flags: int, hp: float) -> void:
	var r := remote(multiplayer.get_remote_sender_id())
	if r:
		r.hear(pos, vel, yaw, pitch, flags, hp)


## You fired a power: friends see it too (the damage is counted on your machine).
func power_used(slot: int, aim: Vector3) -> void:
	if active and not multiplayer.get_peers().is_empty():
		_power.rpc(slot, aim, str(main.hero.powers.slots[slot].get("id", "")))


@rpc("any_peer", "reliable")
func _power(slot: int, aim: Vector3, extra: String) -> void:
	var r := remote(multiplayer.get_remote_sender_id())
	if r:
		slot = clampi(slot, 0, 4)
		if slot >= 3:
			r.powers.learn([extra if slot == 3 else "", extra if slot == 4 else ""])
		r.show_power(slot, aim)


## A villain (on the host) hit a friend's hero: their machine takes the hit.
func hurt_remote(peer: int, info: Dictionary) -> void:
	_hurt.rpc_id(peer, float(info.get("damage", 0.0)), info.get("knockback", Vector3.ZERO), float(info.get("drain", 0.0)), bool(info.get("hook", false)))


@rpc("authority", "reliable")
func _hurt(damage: float, knock: Vector3, drain: float, hook: bool) -> void:
	if main and is_instance_valid(main.hero):
		main.hero.take_hit({"damage": damage, "knockback": knock, "drain": drain, "hook": hook})


# --- Villains (the host is in charge) -------------------------------------------------

func register(e: Node) -> void:
	if not hosting or not e is Enemy or (e as Enemy).local_only or (e as Enemy).net_id != 0:
		return
	var en := e as Enemy
	en.net_id = _next_id
	_next_id += 1
	enemies[en.net_id] = en
	# A frame later it's standing where it belongs.
	_announce.call_deferred(en)


func _announce(en: Enemy) -> void:
	if is_instance_valid(en) and en.is_inside_tree() and not multiplayer.get_peers().is_empty():
		_foe_new.rpc(en.net_id, en.kind, en.level, en.look_seed, en.global_position, en.display_name, 1.0, en.max_hp, en.gang, en.net_extra())


@rpc("authority", "reliable")
func _foe_new(id: int, kind: String, level: int, look: int, pos: Vector3, nm: String, frac: float, hp_max: float, gang: String, extra: Dictionary) -> void:
	if main == null or not is_instance_valid(main) or enemies.has(id) or not Enemy.KINDS.has(kind):
		return
	var e: Enemy
	if kind == "nemesis":
		var nd := Nemesis.from_net(extra)
		if nd.is_empty():
			return
		e = Nemesis.new()
		(e as Nemesis).owner_peer = int(extra.get("owner", 1))
		(e as Nemesis).prepare(nd, main.hero, main.district, bool(extra.get("decoy", false)))
		e.level = level
	else:
		e = Saucer.new() if kind in ["saucer", "mothership"] else Enemy.new()
		e.gang = gang
		e.setup(kind, main.hero, main.district, 1.0, level)
	e.puppet = true
	e.net_id = id
	e.look_seed = look
	e.gang = gang
	e.max_hp = hp_max
	e.hp = hp_max * frac
	e.display_name = nm
	main.add_child(e)
	e.global_position = pos
	e._net_pos = pos
	enemies[id] = e
	if kind == "boss":
		main.director.boss_spawned.emit(e)
	elif kind == "mothership":
		main.director.mothership = e
	elif kind == "nemesis" and not (e as Nemesis).decoy:
		main.director.nemesis = e
		main.director._event_t = 0.0
		main.director.boss_spawned.emit(e)
		if (e as Nemesis).owner_peer == my_id():
			var own := _my_nemesis(nm)
			if not own.is_empty():
				own["met"] = int(own["met"]) + 1
				Rpg._dirty = true


func _send_foes() -> void:
	var out := PackedFloat32Array()
	for id in enemies.keys():
		var e: Variant = enemies[id]
		if not is_instance_valid(e):
			enemies.erase(id)
			if not multiplayer.get_peers().is_empty():
				_foe_gone.rpc(id)
			continue
		var en := e as Enemy
		if en.dead:
			continue
		var f := (1 if en.tumbling else 0) | (2 if en._freeze_t > 0.0 else 0) | (4 if en._stun_t > 0.0 else 0) | (8 if en.aggro else 0) | (16 if en.held else 0) | (32 if en._under else 0) | (64 if en._float_t > 0.0 or en._fling_t > 0.0 else 0)
		out.append_array([id, en.global_position.x, en.global_position.y, en.global_position.z, en._model.rotation.y if en._model else 0.0, en.hp / en.max_hp, f])
		if out.size() > 230:
			_foes.rpc(out)
			out = PackedFloat32Array()
	if out.size() > 0:
		_foes.rpc(out)


@rpc("authority", "unreliable_ordered")
func _foes(s: PackedFloat32Array) -> void:
	for i in range(0, s.size() - 6, 7):
		var e: Variant = enemies.get(int(s[i]))
		if is_instance_valid(e):
			(e as Enemy).hear(Vector3(s[i + 1], s[i + 2], s[i + 3]), s[i + 4], s[i + 5], int(s[i + 6]))


@rpc("authority", "reliable")
func _foe_gone(id: int) -> void:
	var e: Variant = enemies.get(id)
	if is_instance_valid(e) and not e.dead:
		e.queue_free()
	enemies.erase(id)


## Your hit landed on a villain the host is running.
func hit_foe(e: Enemy, info: Dictionary) -> void:
	var small := {}
	for k in ["damage", "knockback", "burn", "slow", "freeze", "stun", "held", "point", "crit", "pierce"]:
		if info.has(k):
			small[k] = info[k]
	_hit_foe.rpc_id(1, e.net_id, small)


@rpc("any_peer", "reliable")
func _hit_foe(id: int, info: Dictionary) -> void:
	var e: Variant = enemies.get(id)
	if not hosting or not is_instance_valid(e):
		return
	var r := remote(multiplayer.get_remote_sender_id())
	info["source"] = r
	(e as Enemy).take_hit(info)
	if r and is_instance_valid(e) and not e.dead:
		(e as Enemy).target = r


## Your mind has hold of a villain the host is running.
func mind(e: Enemy, v: Vector3, time: float, throw: bool, d: float, slot: int) -> void:
	_mind.rpc_id(1, e.net_id, v, time, throw, d, slot)


@rpc("any_peer", "reliable")
func _mind(id: int, v: Vector3, time: float, throw: bool, d: float, slot: int) -> void:
	var e: Variant = enemies.get(id)
	var r := remote(multiplayer.get_remote_sender_id())
	if not hosting or r == null or not is_instance_valid(e) or not v.is_finite():
		return
	if throw:
		(e as Enemy).fling(v.limit_length(45.0), r, clampf(d, 0.0, 400.0), clampi(slot, 0, 4))
	elif v.distance_to(r.global_position) < 70.0:
		(e as Enemy).levitate(v, clampf(time, 0.0, 1.0), r)


func foe_died(e: Enemy) -> void:
	if hosting and e.net_id != 0 and not multiplayer.get_peers().is_empty():
		_foe_died.rpc(e.net_id, e._last_kb)
	enemies.erase(e.net_id)


@rpc("authority", "reliable")
func _foe_died(id: int, kb: Vector3) -> void:
	var e: Variant = enemies.get(id)
	enemies.erase(id)
	if not is_instance_valid(e):
		return
	var en := e as Enemy
	en._last_kb = kb
	if Time.get_ticks_msec() - en.my_hit > 6000:
		en.last_slot = -1
	# Everyone in the neighborhood shares the win.
	en._die(main != null and main.hero.global_position.distance_to(en.global_position) < 90.0)


## What a villain is doing, so friends can see it coming.
func foe_act(e: Enemy, act: String, a := Vector3.ZERO, b := 0.0, sure := false) -> void:
	if hosting and e.net_id != 0 and not multiplayer.get_peers().is_empty():
		if sure:
			_foe_act_sure.rpc(e.net_id, act, a, b)
			return
		_foe_act.rpc(e.net_id, act, a, b)


@rpc("authority", "unreliable")
func _foe_act(id: int, act: String, a: Vector3, b: float) -> void:
	var e: Variant = enemies.get(id)
	if is_instance_valid(e) and not e.dead:
		(e as Enemy).perform(act, a, b)


@rpc("authority", "reliable")
func _foe_act_sure(id: int, act: String, a: Vector3, b: float) -> void:
	_foe_act(id, act, a, b)


# --- Titans -----------------------------------------------------------------------

func titan_rises(t: Titan) -> void:
	if hosting and not multiplayer.get_peers().is_empty():
		_titan_new.rpc(t.id, t.global_position, t.rotation.y, t.hp, t.max_hp, false)


@rpc("authority", "reliable")
func _titan_new(id: String, pos: Vector3, yaw: float, left: float, full: float, up: bool) -> void:
	if main == null or not is_instance_valid(main) or not TitanRoster.TITANS.has(id):
		return
	var t := TitanRoster.create(id)
	t.puppet = true
	t.hero = main.hero
	t.quarry = main.hero
	t.district = main.district
	t.max_hp = full
	t.hp = left
	t._net_pos = pos
	t._net_yaw = yaw
	main.add_child(t)
	t.global_position = pos
	t.rotation.y = yaw
	if up:
		(t as ReptileTitan).already_up()
	main.director.titan = t
	main.district.panic(pos, 90.0)


func _titan() -> Titan:
	return main.director.titan if main and is_instance_valid(main) and is_instance_valid(main.director.titan) else null


func _send_titan() -> void:
	var t := _titan()
	if t and not t.dead:
		var who := 1
		if t.quarry is RemoteHero and is_instance_valid(t.quarry):
			who = (t.quarry as RemoteHero).peer
		_titan_state.rpc(t.global_position, t.rotation.y, (t as ReptileTitan)._speed, t.hp / t.max_hp, who)


@rpc("authority", "unreliable_ordered")
func _titan_state(pos: Vector3, yaw: float, speed: float, left: float, who: int) -> void:
	var t := _titan()
	if t and t.puppet and not t.dead:
		var h: Hero = main.hero if who == my_id() else remote(who)
		t.hear(pos, yaw, speed, left, h)


func titan_does(t: ReptileTitan, what: String, sweep: float, prey: Node3D) -> void:
	if not hosting or multiplayer.get_peers().is_empty():
		return
	var ref := Vector2i(-1, -1)
	if what == "grab_car" and prey is Car:
		ref = _ref(prey)
	elif what == "snatch" and prey is Enemy:
		ref.y = (prey as Enemy).net_id
	_titan_act.rpc(what, sweep, ref)


@rpc("authority", "reliable")
func _titan_act(what: String, sweep: float, ref: Vector2i) -> void:
	var t := _titan() as ReptileTitan
	if t == null or not t.puppet:
		return
	var prey: Node3D = null
	if what == "grab_car":
		prey = _find(ref, true)
		if prey == null:
			prey = t._nearest_car(40.0)
	elif what == "snatch":
		var e: Variant = enemies.get(ref.y) if ref.y > 0 else null
		if is_instance_valid(e):
			prey = e
		else:
			# Residents are different on every screen, so somebody else gets the bad day.
			for c in main.district.civilians:
				if is_instance_valid(c) and not c.trapped and not c.saved and not c.held and not c.avatar.ragdolling and (prey == null or c.global_position.distance_to(t.global_position) < prey.global_position.distance_to(t.global_position)):
					prey = c
			if prey == null or prey.global_position.distance_to(t.global_position) > 45.0:
				var extra := Civilian.new()
				main.district.add_child(extra)
				extra.global_position = t.global_position + t.forward() * 14.0
				extra.setup(main.district.rng, false, main.district.style.get("outfits", []))
				main.district.civilians.append(extra)
				prey = extra
	t.act(what, sweep, prey)


func titan_drops() -> void:
	if hosting and not multiplayer.get_peers().is_empty():
		_titan_drops.rpc()


@rpc("authority", "reliable")
func _titan_drops() -> void:
	var t := _titan() as ReptileTitan
	if t and t.puppet and t._held:
		t._let_go(true)


func hit_titan(damage: float, at: Vector3, chill: bool) -> void:
	_hit_titan.rpc_id(1, damage, at, chill)


@rpc("any_peer", "reliable")
func _hit_titan(damage: float, at: Vector3, chill: bool) -> void:
	var t := _titan()
	if hosting and t:
		var info := {"damage": damage, "point": at, "source": remote(multiplayer.get_remote_sender_id())}
		if chill:
			info["stun"] = 0.1
		t.take_hit(info)


func titan_died(t: Titan) -> void:
	if hosting and not multiplayer.get_peers().is_empty():
		_titan_died.rpc(t.last_hit)


@rpc("authority", "reliable")
func _titan_died(at: Vector3) -> void:
	var t := _titan()
	if t == null or t.dead:
		return
	t.dead = true
	t.last_hit = at
	t.remove_from_group("titans")
	t.on_death()
	Game.bump("titan_kills")
	var tl: Array = Game.stats.get("titans_list", [])
	tl.append(str(t.info.get("name", "Titan")))
	Game.stats["titans_list"] = tl
	Rpg.feed.emit("%s is down! +%d XP" % [t.info["name"], Game.add_xp(int(t.info.get("xp", 500)))], Color(0.5, 1.0, 0.6))
	main.director.event_ended.emit("titan", true)


# --- Arch-nemeses -------------------------------------------------------------------

## Somebody's nemesis turns up. Everyone has their own; any of them will do.
func pick_nemesis() -> Dictionary:
	var pool: Array = []
	for id in players:
		var d: Dictionary = Rpg.next_nemesis() if id == my_id() else Nemesis.from_net(players[id].get("foe", {}))
		if not d.is_empty():
			pool.append({"data": d, "owner": id})
	return pool.pick_random() if not pool.is_empty() else {"data": {}, "owner": 1}


func _my_nemesis(nm: String) -> Dictionary:
	for n in Rpg.nemeses:
		if n["name"] == nm:
			return n
	return {}


## The nemesis got a friend: their machine puts it on their bill.
func bill(peer: int, e: Nemesis, amount: int, trust: float, what: String, at: Vector3, on: Object) -> void:
	_bill.rpc_id(peer, e.net_id, amount, trust, what, at, on is Car, _ref(on) if on is Car or on is Prop else Vector2i(-1, -1))


@rpc("authority", "reliable")
func _bill(id: int, amount: int, trust: float, what: String, at: Vector3, car: bool, ref: Vector2i) -> void:
	var e: Variant = enemies.get(id)
	if main == null or not is_instance_valid(e) or not e is Nemesis:
		return
	var n := e as Nemesis
	if what == "invoice":
		if main.hero._iframes <= 0.0 and main.hero.bubble_t <= 0.0:
			n.pin_invoice(at)
		return
	Comic.sfx(get_tree(), at + Vector3.UP * 3.2, "LOOK WHAT YOU DID!", Color(1.0, 0.6, 0.9), 110)
	var on := _find(ref, car)
	var owed0 := Game.owed
	Game.cause_damage(amount, trust, at, "framed", on)
	if on:
		n.framed.append(on)
	else:
		n.pinned_cash += Game.owed - owed0
		n.pinned_trust += trust


func nemesis_over(n: Nemesis, won: bool) -> void:
	if hosting and not multiplayer.get_peers().is_empty():
		_nemesis_over.rpc(won, str(n.data["name"]), n.owner_peer)


@rpc("authority", "reliable")
func _nemesis_over(won: bool, nm: String, whose: int) -> void:
	if main == null or not is_instance_valid(main):
		return
	var n: Nemesis = main.director.nemesis if is_instance_valid(main.director.nemesis) else null
	var own := _my_nemesis(nm) if whose == my_id() else {}
	Game.stats["nemesis_name"] = nm
	if won:
		var torn := n.tear_up() if n else 0
		Game.bump("nemesis_beaten")
		if not own.is_empty():
			Rpg.nemesis_beaten(own, n.last_slot if n else -1)
		Rpg.feed.emit("%s beaten! +%d XP%s" % [nm, Game.add_xp(80), (", and %s in phony charges torn up" % Game.money(torn)) if torn > 0 else ""], Color(0.5, 1.0, 0.6))
		Rpg.notify("event_won", "nemesis")
	else:
		var stuck := n.pinned_total() if n else 0
		Game.bump("nemesis_escaped")
		if not own.is_empty():
			own["escaped"] = int(own["escaped"]) + 1
		if stuck > 0:
			Rpg.feed.emit("%s stuck you with %s." % [nm, Game.money(stuck)], Color(1.0, 0.6, 0.5))
		if n:
			n.escape()
	Rpg._dirty = true
	main.director.event_ended.emit("nemesis", won)
	if not own.is_empty():
		_news.rpc_id(1, _me())


## A friend levelled up, or their nemesis changed: keep the host's notes current.
@rpc("any_peer", "reliable")
func _news(info: Dictionary) -> void:
	var id := multiplayer.get_remote_sender_id()
	if hosting and players.has(id):
		players[id] = info


# --- Events -----------------------------------------------------------------------

func stage(s: String, title: String, sub: String, beacon: Vector3) -> void:
	if hosting and not multiplayer.get_peers().is_empty():
		_stage.rpc(s, title, sub, beacon)


@rpc("authority", "reliable")
func _stage(s: String, title: String, sub: String, beacon: Vector3) -> void:
	if main == null:
		return
	var d: ThreatDirector = main.director
	var was := d.stage
	d.stage = s
	d._hot_spot = beacon
	if s in ["event", "boss"] and was != s:
		d._place_beacon(beacon)
		main.district.panic(beacon, 35.0)
	elif not s in ["event", "boss"]:
		d._remove_beacon()
	if s == "cleanup" and was in ["event", "boss"] and title != "THEY GOT AWAY":
		Rpg.notify("event_won", "raid")
		Game.bump("events_won")
		Game.add_xp(40)
	d.stage_changed.emit(s, title, sub)


func caption(text: String) -> void:
	if hosting and not multiplayer.get_peers().is_empty():
		_caption.rpc(text)


@rpc("authority", "reliable")
func _caption(text: String) -> void:
	if main:
		main.director.caption.emit(text)


func progress(done: int, total: int) -> void:
	if hosting and not multiplayer.get_peers().is_empty():
		_progress.rpc(done, total)


@rpc("authority", "reliable")
func _progress(done: int, total: int) -> void:
	if main:
		main.director.progress_changed.emit(done, total)


# --- Breaking and fixing ----------------------------------------------------------

func _tell() -> bool:
	return active and not applying and main != null and is_instance_valid(main) and not multiplayer.get_peers().is_empty()


func floor_hit(b: Building, i: int, dmg: float, point: Vector3) -> void:
	if _tell():
		var r := _ref(b)
		if r.x >= 0:
			var k := Vector3i(r.x, r.y, i)
			_floors[k] = [float((_floors.get(k, [0.0]) as Array)[0]) + dmg, point]


func _flush_floors() -> void:
	if not _floors.is_empty() and _tell():
		for k in _floors:
			_change.rpc(k.x, ["hit", k.y, k.z, _floors[k][0], _floors[k][1]])
	_floors.clear()


## Something broke or got fixed on a friend's screen.
@rpc("any_peer", "reliable")
func _change(where: int, what: Array) -> void:
	if main == null or not is_instance_valid(main) or where < 0 or where >= City.ORDER.size() or what.size() < 2:
		return
	main.city.hear(City.ORDER[where], what)


func repaired(b: Building) -> void:
	if _tell():
		_flush_floors()
		var r := _ref(b)
		_change.rpc(r.x, ["fix", r.y])


func car_changed(c: Car, cleared: bool) -> void:
	if _tell():
		var r := _ref(c)
		if r.x >= 0:
			_change.rpc(r.x, ["car", r.y, cleared])


func prop_changed(p: Prop) -> void:
	if _tell():
		var r := _ref(p)
		if r.x >= 0:
			_change.rpc(r.x, ["prop", r.y, p.broken])


func crater(at: Vector3, r: float) -> void:
	if _tell():
		_crater.rpc(at, r)


@rpc("any_peer", "reliable")
func _crater(at: Vector3, r: float) -> void:
	if main:
		applying = true
		Crater.make(main.district, at, clampf(r, 0.5, 6.0), false)
		applying = false


func crater_filled(at: Vector3) -> void:
	if _tell():
		_filled.rpc(at)


@rpc("any_peer", "reliable")
func _filled(at: Vector3) -> void:
	if main:
		applying = true
		for c in City.at(at).craters:
			if is_instance_valid(c) and not c.fixed and c.global_position.distance_to(at) < 1.0:
				c.fill()
		applying = false
