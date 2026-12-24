class_name ReportCard
extends Control
## The mayor's report card, handed to you at your base after December. Each grade gets
## stamped on, one at a time, then the final one.

var _stamps: Array[Label] = []
var _shown := 0
var _t := 0.7
var _final: Array[Control] = []
var _go: Button


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)


func show_card(r: Dictionary) -> void:
	var mid := CenterContainer.new()
	mid.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(mid)
	var paper := UIKit.pad(UIKit.panel(UIKit.PAPER), 44, 30)
	mid.add_child(paper)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.custom_minimum_size = Vector2(1240, 0)
	paper.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var h := UIKit.label("REPORT CARD", 60, UIKit.RED)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(h)
	var who := VBoxContainer.new()
	who.add_theme_constant_override("separation", 0)
	top.add_child(who)
	for line in [["YEAR %d" % int(r["num"]), 34, UIKit.VIOLET], [(Game.hero_name() if Game.hero_name() != "" else "Our Hero").to_upper(), 24, UIKit.INK]]:
		var l := UIKit.label(line[0], line[1], line[2])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		who.add_child(l)
	v.add_child(_rule())
	for s in r["subjects"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 24)
		v.add_child(row)
		var left := VBoxContainer.new()
		left.add_theme_constant_override("separation", 0)
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(left)
		left.add_child(UIKit.label(String(s["name"]).to_upper(), 28, UIKit.INK))
		left.add_child(UIKit.label("\"%s\"" % s["note"], 21, Color(0.32, 0.24, 0.5), false))
		var fact := UIKit.label(s["fact"], 20, Color(0.4, 0.38, 0.46), false)
		fact.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(fact)
		var g := UIKit.label(s["grade"], 54, YearBook.COLORS[s["grade"]])
		g.custom_minimum_size = Vector2(64, 0)
		g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		g.modulate.a = 0.0
		row.add_child(g)
		_stamps.append(g)
	v.add_child(_rule())
	var end := HBoxContainer.new()
	end.add_theme_constant_override("separation", 34)
	v.add_child(end)
	var big := UIKit.label(r["grade"], 130, YearBook.COLORS[r["grade"]])
	big.custom_minimum_size = Vector2(120, 0)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	end.add_child(big)
	var say := VBoxContainer.new()
	say.add_theme_constant_override("separation", 6)
	say.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	say.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	end.add_child(say)
	say.add_child(UIKit.label(r["title"], 44, YearBook.COLORS[r["grade"]]))
	var note := UIKit.label("\"%s\"  —%s" % [r["comment"], YearBook.MAYOR], 23, UIKit.INK, false)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(1000, 0)
	say.add_child(note)
	say.add_child(UIKit.label("YOU GET:  " + "  ·  ".join(r["got"]), 24, UIKit.VIOLET))
	_stamps.append(big)
	big.modulate.a = 0.0
	say.modulate.a = 0.0
	_final.append(say)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 18)
	v.add_child(row2)
	var jail: bool = r["grade"] == "F" and YearBook.jailed()
	_go = UIKit.button("GO TO JAIL" if jail else "START YEAR %d" % (int(r["num"]) + 1), UIKit.GOLD, 34)
	_go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_go.pressed.connect(func() -> void:
		_put_away()
		get_tree().change_scene_to_file("res://scenes/main.tscn" if jail else "res://scenes/city_map.tscn"))
	row2.add_child(_go)
	if jail:
		var cost := YearBook.bail()
		var b := UIKit.button("PAY BAIL  %d CLOUT%s" % [cost, "" if Rpg.clout >= cost else "  (YOU HAVE %d)" % Rpg.clout], Color(1, 1, 1), 34)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = Rpg.clout < cost
		b.modulate.a = 0.75 if b.disabled else 1.0
		b.pressed.connect(func() -> void:
			if YearBook.pay_bail():
				_put_away()
				get_tree().change_scene_to_file("res://scenes/city_map.tscn"))
		row2.add_child(b)
	row2.modulate.a = 0.0
	_final.append(row2)
	_go.grab_focus()


## You've read it. It won't come up again.
func _put_away() -> void:
	Game.career["report"] = null
	Game.mode = "street"
	Game.last_day = {}
	Game.save_career()


static func _rule() -> ColorRect:
	var c := ColorRect.new()
	c.color = UIKit.INK
	c.custom_minimum_size = Vector2(0, 4)
	return c


func _process(delta: float) -> void:
	if _shown > _stamps.size():
		return
	_t -= delta
	if _t > 0.0:
		return
	if _shown < _stamps.size():
		var l := _stamps[_shown]
		l.modulate.a = 1.0
		l.pivot_offset = l.size * 0.5
		l.scale = Vector2.ONE * 2.4
		l.create_tween().tween_property(l, "scale", Vector2.ONE, 0.16).set_ease(Tween.EASE_IN)
		Sound.play("stamp")
		_t = 0.42 if _shown < _stamps.size() - 2 else 0.9
	else:
		for f in _final:
			f.create_tween().tween_property(f, "modulate:a", 1.0, 0.3)
	_shown += 1
