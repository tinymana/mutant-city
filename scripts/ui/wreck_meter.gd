class_name WreckMeter
extends Control
## The big damage counter. When YOU break things, a giant dollar total rolls up at the top
## of the screen. Everything you smash within a few seconds of the last thing chains into
## one wreck, and the title gets bigger as the bill climbs (SMASH! up to CITY-WIDE
## CALAMITY!). When the chain ends it stamps TOTAL DAMAGE and fades away. It's the same
## money that goes on your OWED bill.

signal tier_up(tier: int)

const TIERS := [
	[5000, "SMASH!", Color(1.0, 1.0, 1.0)],
	[50000, "WRECKED!", Color(1.0, 0.85, 0.2)],
	[250000, "DEMOLITION!", Color(1.0, 0.6, 0.15)],
	[1000000, "DISASTER!", Color(1.0, 0.32, 0.2)],
	[3000000, "CATASTROPHE!", Color(1.0, 0.25, 0.55)],
	[10000000, "CITY-WIDE CALAMITY!", Color(0.8, 0.4, 1.0)],
]
## Seconds without new damage before the wreck is totaled.
const CHAIN_TIME := 2.8

var total := 0
var shown := 0.0
var tier := -1
var counts := {}
var _since := 99.0
var _state := "idle"
var _hold := 0.0
var _box: VBoxContainer
var _title: Label
var _amount: Label
var _tally: Label
var _punch := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_level = true
	_box = VBoxContainer.new()
	_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_box.add_theme_constant_override("separation", -10)
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	_title = UIKit.outlined("", 70, Color(1, 1, 1))
	_amount = UIKit.outlined("$0", 128, UIKit.GOLD)
	_tally = UIKit.outlined("", 30, Color(1, 1, 1))
	for l in [_title, _amount, _tally]:
		(l as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_box.add_child(l)
	visible = false


## Something you broke. what: "floor", "wall", "car", "resident", or a prop kind.
func add(amount: int, what: String) -> void:
	if amount <= 0:
		return
	if _state != "live":
		total = 0
		shown = 0.0
		tier = -1
		counts = {}
		_title.text = ""
		_tally.text = ""
	_state = "live"
	_since = 0.0
	total += amount
	if what.begins_with("residents:"):
		counts["residents"] = int(counts.get("residents", 0)) + int(what.get_slice(":", 1))
		what = "wall"
	var cat := "floors" if what == "floor" else ("buses" if what == "bus" else ("cars" if what == "car" else ("residents" if what.begins_with("resident") else ("" if what == "wall" else "stuff"))))
	if cat != "":
		counts[cat] = int(counts.get(cat, 0)) + 1
	# Chip damage alone doesn't earn the big counter; real wrecks do.
	if total < int(TIERS[0][0]):
		return
	if not visible:
		visible = true
		modulate.a = 1.0
	_punch = 1.0 + clampf(float(amount) / 150000.0, 0.12, 0.45)
	_box.rotation = randf_range(-0.05, 0.05)
	var t := -1
	for k in TIERS.size():
		if total >= int(TIERS[k][0]):
			t = k
	if t > tier:
		tier = t
		_title.text = TIERS[t][1]
		_title.add_theme_color_override("font_color", TIERS[t][2])
		_title.pivot_offset = _title.size * 0.5
		_title.scale = Vector2.ONE * 2.2
		var tw := _title.create_tween()
		tw.tween_property(_title, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tier_up.emit(t)
	_tally.text = _tally_text()


func _tally_text() -> String:
	var parts: Array[String] = []
	var f := int(counts.get("floors", 0))
	var c := int(counts.get("cars", 0))
	var bu := int(counts.get("buses", 0))
	var s := int(counts.get("stuff", 0))
	var r := int(counts.get("residents", 0))
	if f > 0:
		parts.append("%d FLOOR%s" % [f, "" if f == 1 else "S"])
	if c > 0:
		parts.append("%d CAR%s" % [c, "" if c == 1 else "S"])
	if bu > 0:
		parts.append("%d BUS%s" % [bu, "" if bu == 1 else "ES"])
	if s > 0:
		parts.append("%d STREET STUFF" % s)
	if r > 0:
		parts.append("%d RESIDENT%s HURT" % [r, "" if r == 1 else "S"])
	return " · ".join(parts)


func _process(delta: float) -> void:
	if not visible:
		return
	# Roll the number up like a slot machine; big jumps roll fast, the last bit settles.
	var gap := float(total) - shown
	shown = minf(float(total), shown + maxf(gap * 7.0 * delta, 9000.0 * delta * (1.0 + tier)))
	_amount.text = commas(int(shown))
	_punch = lerpf(_punch, 1.0, 10.0 * delta)
	_box.rotation = lerpf(_box.rotation, 0.0, 6.0 * delta)
	_box.pivot_offset = _box.size * 0.5
	_box.scale = Vector2.ONE * _punch
	var vp := get_viewport_rect().size
	# Below the patrol bar and the target window, so nothing overlaps.
	position = Vector2(vp.x * 0.5, vp.y * 0.2)
	_box.position.x = -_box.size.x * 0.5
	match _state:
		"live":
			_since += delta
			if _since > CHAIN_TIME and shown >= float(total):
				_settle()
		"settled":
			_hold -= delta
			if _hold <= 0.0:
				modulate.a = maxf(0.0, modulate.a - delta * 2.5)
				if modulate.a <= 0.0:
					visible = false
					_state = "idle"


func _settle() -> void:
	_state = "settled"
	_hold = 2.4
	Game.stats["biggest_wreck"] = maxi(int(Game.stats.get("biggest_wreck", 0)), total)
	_title.text = "TOTAL DAMAGE"
	_title.add_theme_color_override("font_color", Color(1, 1, 1))
	_tally.text = _tally_text() + ("  —  FIX IT TO WIN BACK TRUST" if Game.owed > 0 else "")
	_punch = 1.3


## 2150000 -> "$2,150,000"
static func commas(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return "$" + s + out
