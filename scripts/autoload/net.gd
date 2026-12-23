extends Node
## Co-op: play the same city with friends (up to 8). One player hosts. The host's machine
## runs the villains and the events; everyone runs their own hero; anything that breaks or
## gets fixed is told to everybody. Your bill, trust, debt, missions and loot stay your own.
## Traffic and residents are local to each player for now.

signal lobby_changed
signal status(text: String)

const PORT := 24642
const BEACON_PORT := 24643
const MAX_PLAYERS := 8
## Players must run the same version.
const VERSION := 2

var active := false
var hosting := false
var menu := false
## True while we're doing something another player told us about (so we don't echo it).
var applying := false
## peer id -> {name, look, gender, power, movement, level, role}
var players := {}
var remotes := {}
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


func client() -> bool:
	return active and not hosting


func _me() -> Dictionary:
	var b: Dictionary = Game.build
	return {"name": Game.hero_name() if Game.hero_name() != "" else "Hero", "look": b.get("look", {}) if not Game.has_hero() else Game.hero["look"],
		"gender": Game.hero.get("gender", "male") if Game.has_hero() else b.get("gender", "male"), "power": b["primary"], "movement": b["movement"], "level": Game.level, "role": Rpg.role}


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
	enemies = {}
	world = {}
	_ready_peers = {}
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
	enemies = {}
	if not active:
		return
	if hosting:
		_ready_peers = {}
		world = {"seed": Game.district_seed, "style": Game.district_style}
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
	var d: District = main.district
	var floors: Array = []
	for bi in d.buildings.size():
		var b := d.buildings[bi]
		for f in b.floors:
			if f.state > 0:
				floors.append([bi, f.index, f.hp / f.max_hp])
	var gone: Array = []
	for i in d.cars.size():
		var c: Variant = d.cars[i]
		if not is_instance_valid(c) or c.is_wreck or c.cleared:
			gone.append([i, not is_instance_valid(c) or c.cleared])
	var broken: Array = []
	for i in d.props.size():
		if d.props[i].broken:
			broken.append(i)
	_catch_up.rpc_id(id, floors, gone, broken, [main.hud._event_title.text, main.director.stage])
	for k in enemies:
		var e: Enemy = enemies[k]
		if is_instance_valid(e) and not e.dead:
			_foe_new.rpc_id(id, k, e.kind, e.level, e.look_seed, e.global_position, e.display_name, e.hp / e.max_hp, e.max_hp, e.gang)


@rpc("authority", "reliable")
func _catch_up(floors: Array, gone: Array, broken: Array, stage: Array) -> void:
	if main == null:
		return
	applying = true
	var d: District = main.district
	for r in floors:
		var b := d.buildings[int(r[0])]
		if float(r[2]) <= 0.0:
			b.ruin_from(int(r[1]))
		elif b.floors[int(r[1])].state < 3:
			var f := b.floors[int(r[1])]
			b._drop_proxy()
			f.apply_hp(f.max_hp * float(r[2]))
			f.crumble_to_hp(f.global_position + Vector3(0, 0, f.size.z * 0.5), null, 1)
	for r in gone:
		if int(r[0]) < _cars0(d) and is_instance_valid(d.cars[int(r[0])]):
			var c := d.cars[int(r[0])]
			if bool(r[1]):
				c.clear_wreck()
			else:
				c._wreck()
	for i in broken:
		var p := d.props[int(i)]
		p._break(p.global_position + Vector3.LEFT, Vector3.ZERO)
	applying = false
	main.director.stage_changed.emit(str(stage[1]), str(stage[0]), "")


## Parked cars are the same on every machine; moving traffic (added later) isn't.
func _cars0(d: District) -> int:
	return d.parked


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
	if main.get("hud"):
		main.hud._update_party()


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
	if not hosting or not e is Enemy or (e as Enemy).local_only or (e as Enemy).net_id != 0 or e is Nemesis:
		return
	var en := e as Enemy
	en.net_id = _next_id
	_next_id += 1
	enemies[en.net_id] = en
	# A frame later it's standing where it belongs.
	_announce.call_deferred(en)


func _announce(en: Enemy) -> void:
	if is_instance_valid(en) and en.is_inside_tree() and not multiplayer.get_peers().is_empty():
		_foe_new.rpc(en.net_id, en.kind, en.level, en.look_seed, en.global_position, en.display_name, 1.0, en.max_hp, en.gang)


@rpc("authority", "reliable")
func _foe_new(id: int, kind: String, level: int, look: int, pos: Vector3, nm: String, frac: float, hp_max: float, gang: String) -> void:
	if main == null or not is_instance_valid(main) or enemies.has(id) or not Enemy.KINDS.has(kind):
		return
	var e := Enemy.new()
	e.puppet = true
	e.net_id = id
	e.look_seed = look
	e.gang = gang
	e.setup(kind, main.hero, main.district, 1.0, level)
	e.max_hp = hp_max
	e.hp = hp_max * frac
	e.display_name = nm
	main.add_child(e)
	e.global_position = pos
	e._net_pos = pos
	enemies[id] = e
	if kind == "boss":
		main.director.boss_spawned.emit(e)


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
		var f := (1 if en.tumbling else 0) | (2 if en._freeze_t > 0.0 else 0) | (4 if en._stun_t > 0.0 else 0) | (8 if en.aggro else 0) | (16 if en.held else 0) | (32 if en._under else 0)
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
func foe_act(e: Enemy, act: String, a := Vector3.ZERO, b := 0.0) -> void:
	if hosting and e.net_id != 0 and not multiplayer.get_peers().is_empty():
		_foe_act.rpc(e.net_id, act, a, b)


@rpc("authority", "unreliable")
func _foe_act(id: int, act: String, a: Vector3, b: float) -> void:
	var e: Variant = enemies.get(id)
	if is_instance_valid(e) and not e.dead:
		(e as Enemy).perform(act, a, b)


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
		var bi: int = main.district.buildings.find(b)
		if bi >= 0:
			_floor_hit.rpc(bi, i, dmg, point)


@rpc("any_peer", "reliable")
func _floor_hit(bi: int, i: int, dmg: float, point: Vector3) -> void:
	if main == null or bi < 0 or bi >= main.district.buildings.size():
		return
	var b: Building = main.district.buildings[bi]
	if i < 0 or i >= b.floors.size():
		return
	applying = true
	b.damage_floor(i, dmg / Building.TOUGH, point, false)
	applying = false


func repaired(b: Building) -> void:
	if _tell():
		_repaired.rpc(main.district.buildings.find(b))


@rpc("any_peer", "reliable")
func _repaired(bi: int) -> void:
	if main == null or bi < 0 or bi >= main.district.buildings.size():
		return
	applying = true
	main.district.buildings[bi].repair_step()
	applying = false


func car_changed(c: Car, cleared: bool) -> void:
	if _tell():
		var i: int = main.district.cars.find(c)
		if i >= 0 and i < _cars0(main.district):
			_car.rpc(i, cleared)


@rpc("any_peer", "reliable")
func _car(i: int, cleared: bool) -> void:
	if main == null or i < 0 or i >= _cars0(main.district) or not is_instance_valid(main.district.cars[i]):
		return
	var c: Car = main.district.cars[i]
	applying = true
	if cleared and not c.cleared:
		c.clear_wreck()
	elif not cleared and not c.is_wreck:
		c._wreck()
	applying = false


func prop_changed(p: Prop) -> void:
	if _tell():
		_prop.rpc(main.district.props.find(p), p.broken)


@rpc("any_peer", "reliable")
func _prop(i: int, broken: bool) -> void:
	if main == null or i < 0 or i >= main.district.props.size():
		return
	var p: Prop = main.district.props[i]
	applying = true
	if broken and not p.broken:
		p._break(p.global_position + Vector3.LEFT, Vector3.ZERO)
	elif not broken:
		p.restore()
	applying = false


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
		for c in main.district.craters:
			if is_instance_valid(c) and not c.fixed and c.global_position.distance_to(at) < 1.0:
				c.fill()
		applying = false
