class_name TouchPad
extends Control
## The phone controls. Left thumb: put it down anywhere on the left and a stick appears
## under it (push past the ring to sprint). Right thumb: drag anywhere to look, and the
## buttons around the corner are your powers. You can drag from a button too, so you can
## aim while you shoot. Everything presses the same actions the keyboard does.

const STICK := 125.0
const LOOK := 0.0046
## How much bigger than it looks each button is to a thumb.
const SLOP := 1.14

## action, label, x and y from the bottom-right corner, radius, color
const LAYOUT := [
	["attack", "", -262, -250, 112, Color(1.0, 0.8, 0.1)],
	["jump", "JUMP", -108, -112, 82, Color(1.0, 0.97, 0.91)],
	["dodge", "DODGE", -296, -72, 62, Color(1.0, 0.97, 0.91)],
	["heavy", "", -452, -166, 80, Color(1.0, 0.62, 0.35)],
	["power_area", "", -462, -350, 80, Color(1.0, 0.5, 0.62)],
	["movement_power", "", -304, -462, 78, Color(0.6, 0.85, 1.0)],
	["pool_1", "", -112, -412, 66, Color(0.82, 0.7, 1.0)],
	["pool_2", "", -106, -560, 62, Color(0.82, 0.7, 1.0)],
	["sidekick", "THROW", -258, -616, 60, Color(0.6, 1.0, 0.65)],
	["target", "NEXT", -452, -520, 54, Color(1.0, 0.97, 0.91)],
	["descend", "DOWN", -632, -96, 66, Color(0.6, 0.85, 1.0)],
	["use", "USE", -640, -262, 92, Color(0.45, 1.0, 0.55)],
]
const SLOTS := {"attack": 0, "heavy": 1, "power_area": 2, "pool_1": 3, "pool_2": 4}

var hero: Hero
var hud: Hud
var btn := {}
## Whatever E or G would do right now ("" when there's nothing to do).
var use_text := ""
var use_action := "interact"
var _fingers := {}
var _stick_id := -1
var _stick_at := Vector2.ZERO
var _stick_now := Vector2.ZERO
var _late: Array = []
var _held := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	for l in LAYOUT:
		btn[l[0]] = {"off": Vector2(l[2], l[3]), "r": float(l[4]), "color": l[5], "text": l[1], "on": true, "ready": 1.0, "down": false}
	for i in 4:
		btn["pickup_%d" % (i + 1)] = {"off": Vector2(0, -66), "r": 50.0, "color": Rpg.PICKUPS[Rpg.PICKUP_ORDER[i]]["color"], "text": Rpg.PICKUPS[Rpg.PICKUP_ORDER[i]]["name"], "on": false, "ready": 1.0, "down": false, "mid": true}
	btn["pause"] = {"off": Vector2(-62, 62), "r": 46.0, "color": Color(1.0, 0.97, 0.91), "text": "II", "on": true, "ready": 1.0, "down": false, "top": true}


func spot(id: String) -> Vector2:
	var b: Dictionary = btn[id]
	var off: Vector2 = b["off"]
	if b.has("top"):
		return Vector2(size.x + off.x, off.y)
	if b.has("mid"):
		return Vector2(size.x * 0.5 + off.x, size.y + off.y)
	return size + off


func active() -> bool:
	return is_visible_in_tree() and hud != null and not hud.busy_with_menu()


## True while a thumb is steering the camera.
func looking() -> bool:
	for f in _fingers.values():
		if f["look"] and f["moved"] > 12.0:
			return true
	return false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_APPLICATION_PAUSED:
		let_go()


## Every finger off everything.
func let_go() -> void:
	for a in _held.keys():
		Input.action_release(a)
	_held.clear()
	_late.clear()
	_fingers.clear()
	_stick_id = -1
	for b in btn.values():
		b["down"] = false


func _press(a: String, strength := 1.0) -> void:
	_held[a] = Engine.get_physics_frames()
	Input.action_press(a, strength)


## A tap shorter than a blink still counts: held for at least a few steps of the game.
func _release(a: String) -> void:
	if _held.has(a):
		_late.append([a, int(_held[a]) + 4])


func _input(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag) or not active():
		return
	var ev := make_input_local(event)
	if ev is InputEventScreenTouch:
		var t := ev as InputEventScreenTouch
		if t.pressed and not t.canceled:
			_down(t.index, t.position)
		else:
			_up(t.index)
	else:
		var d := ev as InputEventScreenDrag
		_drag(d.index, d.position, d.relative)
	queue_redraw()


func _down(id: int, at: Vector2) -> void:
	_up(id)
	var hit := ""
	var best := 1.0
	for k in btn:
		var b: Dictionary = btn[k]
		if not b["on"]:
			continue
		var d := at.distance_to(spot(k)) / (float(b["r"]) * SLOP)
		if d < best:
			best = d
			hit = k
	if hit != "":
		btn[hit]["down"] = true
		var act := use_action if hit == "use" else hit
		for l in _late.duplicate():
			if l[0] == act:
				_late.erase(l)
				Input.action_release(act)
		_press(act)
		_fingers[id] = {"btn": hit, "act": act, "look": hit != "pause", "moved": 0.0}
		return
	if hud.tapped(at):
		return
	if at.x < size.x * 0.42 and _stick_id < 0:
		_stick_id = id
		_stick_at = Vector2(maxf(at.x, STICK), clampf(at.y, STICK, size.y - STICK * 0.7))
		_stick_now = at
		_steer()
		return
	_fingers[id] = {"btn": "", "act": "", "look": true, "moved": 0.0}


func _drag(id: int, at: Vector2, rel: Vector2) -> void:
	if id == _stick_id:
		_stick_now = at
		# The stick follows a thumb that wanders off.
		var off := _stick_now - _stick_at
		if off.length() > STICK * 1.7:
			_stick_at = _stick_now - off.normalized() * STICK * 1.7
		_steer()
	elif _fingers.has(id):
		var f: Dictionary = _fingers[id]
		f["moved"] += rel.length()
		# Small slips while tapping a button don't swing the camera.
		if f["look"] and hero and (f["btn"] == "" or f["moved"] > 26.0):
			hero.look(rel * LOOK)


func _up(id: int) -> void:
	if id == _stick_id:
		_stick_id = -1
		for a in ["move_left", "move_right", "move_forward", "move_back", "sprint"]:
			Input.action_release(a)
			_held.erase(a)
	elif _fingers.has(id):
		var f: Dictionary = _fingers[id]
		_fingers.erase(id)
		if f["btn"] != "":
			btn[f["btn"]]["down"] = false
			_release(f["act"])


func _steer() -> void:
	var v := (_stick_now - _stick_at) / STICK
	var push := v.length()
	if push < 0.14:
		v = Vector2.ZERO
	elif push > 1.0:
		v /= push
	for a in [["move_left", -v.x], ["move_right", v.x], ["move_forward", -v.y], ["move_back", v.y]]:
		if float(a[1]) > 0.01:
			# The game ignores the first 30% of a stick; a thumb shouldn't have to.
			_press(a[0], lerpf(0.3, 1.0, float(a[1])))
		else:
			Input.action_release(a[0])
			_held.erase(a[0])
	if push > 1.22:
		_press("sprint")
	elif push < 1.08:
		Input.action_release("sprint")
		_held.erase("sprint")


func _process(_delta: float) -> void:
	if not active():
		if not _held.is_empty() or not _fingers.is_empty() or _stick_id >= 0:
			let_go()
		modulate.a = 0.0
		return
	modulate.a = 1.0
	for l in _late.duplicate():
		if Engine.get_physics_frames() >= int(l[1]):
			_late.erase(l)
			Input.action_release(l[0])
			_held.erase(l[0])
	_refresh()
	queue_redraw()


func _refresh() -> void:
	if hero == null or hero.powers == null:
		return
	for k in SLOTS:
		var s: Dictionary = hero.powers.slots[SLOTS[k]]
		btn[k]["text"] = s["name"]
		btn[k]["on"] = s["name"] != ""
		btn[k]["ready"] = hero.powers.ready_fraction(SLOTS[k]) if s["name"] != "" else 0.0
	var mv: String = Game.build["movement"]
	btn["movement_power"]["on"] = mv != "none"
	if mv != "none":
		btn["movement_power"]["text"] = "LAND" if hero.flying else {"flight": "FLY", "super_leap": "LEAP", "super_speed": "SPEED", "teleport": "BLINK"}.get(mv, Game.MOVEMENTS[mv]["name"])
		btn["movement_power"]["ready"] = clampf(1.0 - hero.blink_cd / 1.4, 0.0, 1.0) if mv == "teleport" else 1.0
	btn["jump"]["text"] = "UP" if hero.flying else "JUMP"
	btn["dodge"]["text"] = "ROLL" if hero.flying else "DODGE"
	btn["descend"]["on"] = hero.flying
	btn["target"]["on"] = hero.target != null
	var side: Sidekick = hud.main.life.sidekick if is_instance_valid(hud.main.life.sidekick) else null
	btn["sidekick"]["on"] = side != null
	if side:
		btn["sidekick"]["ready"] = clampf(1.0 - side.fast_t / Sidekick.FASTBALL, 0.0, 1.0)
	btn["use"]["on"] = use_text != "" or btn["use"]["down"]
	if use_text != "":
		btn["use"]["text"] = use_text
	# Only the pick-me-ups you have.
	var have: Array = []
	for i in 4:
		var n := int(Rpg.pickups.get(Rpg.PICKUP_ORDER[i], 0))
		var b: Dictionary = btn["pickup_%d" % (i + 1)]
		b["on"] = n > 0
		b["text"] = "%s ×%d" % [Rpg.PICKUPS[Rpg.PICKUP_ORDER[i]]["name"], n]
		if n > 0:
			have.append(b)
	for i in have.size():
		have[i]["off"] = Vector2((i - (have.size() - 1) * 0.5) * 118.0 - 120.0, -66)


func _draw() -> void:
	var base := _stick_at if _stick_id >= 0 else Vector2(250, size.y - 230)
	var a := 0.6 if _stick_id >= 0 else 0.28
	draw_circle(base, STICK, Color(0.11, 0.07, 0.21, a * 0.55))
	draw_arc(base, STICK, 0, TAU, 48, Color(1, 1, 1, a), 6.0, true)
	var knob := base
	if _stick_id >= 0:
		knob = base + (_stick_now - base).limit_length(STICK * 1.25)
	var fast := Input.is_action_pressed("sprint")
	draw_circle(knob, 56, Color(1.0, 0.8, 0.1, 0.85) if fast else Color(1, 1, 1, a + 0.15))
	draw_arc(knob, 56, 0, TAU, 32, Color(UIKit.INK, a + 0.3), 5.0, true)
	for k in btn:
		if btn[k]["on"]:
			_draw_button(spot(k), btn[k])


func _draw_button(c: Vector2, b: Dictionary) -> void:
	var r: float = b["r"]
	var down: bool = b["down"]
	var ready: float = b["ready"]
	var col: Color = b["color"]
	if down:
		r *= 0.93
	else:
		draw_circle(c + Vector2(5, 6), r, Color(UIKit.INK, 0.55))
	draw_circle(c, r, Color(col.darkened(0.12) if down else col, 0.88) if ready >= 1.0 else Color(col.lerp(UIKit.NIGHT, 0.62), 0.8))
	draw_arc(c, r, 0, TAU, 48, UIKit.INK, 7.0, true)
	if ready < 1.0:
		draw_arc(c, r - 9.0, -PI * 0.5, -PI * 0.5 + TAU * ready, 48, col, 9.0, true)
	# The name, one or two words to a line, as big as fits.
	var f := UIKit.bangers()
	var lines := String(b["text"]).to_upper().split(" ", false)
	if lines.is_empty():
		return
	if lines.size() > 3:
		lines = PackedStringArray([lines[0] + " " + lines[1], " ".join(lines.slice(2))])
	var fs := int(clampf(r * 0.62, 24, 58))
	var widest := 1.0
	for l in lines:
		widest = maxf(widest, f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	fs = int(minf(fs, fs * r * (1.62 if lines.size() == 1 else 1.45) / widest))
	fs = int(minf(fs, r * 1.45 / lines.size()))
	var h := fs * 0.94
	for i in lines.size():
		var w := f.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var p := c + Vector2(-w * 0.5, (i - (lines.size() - 1) * 0.5) * h + fs * 0.34)
		if ready < 1.0:
			draw_string_outline(f, p, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, UIKit.INK)
		draw_string(f, p, lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UIKit.INK if ready >= 1.0 else Color.WHITE)
