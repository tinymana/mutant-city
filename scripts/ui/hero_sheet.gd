class_name HeroSheet
extends Control
## The character sheet (I): what you're wearing and carrying, how far your powers have
## come, and your missions. Also the window for talking to a contact.

signal closed

var tab := "gear"
var contact: Contact
var _title: Label
var _money: Label
var _tabs: HBoxContainer
var _body: Control
var _tab_buttons := {}

const DIM := Color(0.78, 0.75, 0.9)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var veil := ColorRect.new()
	veil.color = Color(0.05, 0.03, 0.1, 0.72)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(veil)
	var box := UIKit.pad(UIKit.panel(UIKit.NIGHT), 34, 24)
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.custom_minimum_size = Vector2(1560, 880)
	add_child(box)
	if Game.touch:
		box.scale = Vector2.ONE * 1.18
		box.pivot_offset_ratio = Vector2(0.5, 0.5)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	box.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 24)
	v.add_child(top)
	_title = UIKit.outlined("", 52)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	_money = UIKit.label("", 34, UIKit.GOLD)
	_money.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_money)
	var x := UIKit.button("CLOSE", Color(1, 1, 1), 24)
	x.pressed.connect(close)
	top.add_child(x)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 12)
	v.add_child(_tabs)
	for t in [["gear", "GEAR"], ["powers", "POWERS"], ["missions", "MISSIONS"], ["role", "ROLE"], ["sidekick", "SIDEKICK"], ["record", "RECORD"]]:
		var b := UIKit.button(t[1], Color(1, 1, 1), 28)
		b.custom_minimum_size.x = 220
		b.pressed.connect(func() -> void:
			tab = t[0]
			refresh())
		_tabs.add_child(b)
		_tab_buttons[t[0]] = b
	_body = VBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_body)
	Rpg.changed.connect(func() -> void:
		if visible:
			refresh())


func open(t := "") -> void:
	contact = null
	if t != "":
		tab = t
	visible = true
	refresh()


func open_contact(c: Contact) -> void:
	contact = c
	visible = true
	refresh()


func close() -> void:
	visible = false
	contact = null
	closed.emit()


func refresh() -> void:
	# Taken out right away, so the old rows never share the layout with the new ones.
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_money.text = "%d CLOUT" % Rpg.clout
	_tabs.visible = contact == null
	if contact:
		_title.text = contact.contact_name.to_upper()
		_contact_page()
		return
	var nm := Game.hero_name() if Game.hero_name() != "" else "Your hero"
	_title.text = "%s%s  ·  LEVEL %d" % [nm.to_upper(), (", " + Rpg.title.to_upper()) if Rpg.title != "" else "", Game.level]
	_title.clip_text = true
	for k in _tab_buttons:
		(_tab_buttons[k] as Button).modulate = Color(1, 1, 1) if k == tab else Color(0.62, 0.6, 0.72)
	match tab:
		"gear":
			_gear_page()
		"powers":
			_powers_page()
		"missions":
			_missions_page()
		"role":
			_role_page()
		"sidekick":
			_sidekick_page()
		"record":
			_record_page()


func _text(t: String, size := 21, color := DIM, width := 0.0) -> Label:
	var l := UIKit.label(t, size, color, false)
	if width > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = width
	return l


func _card(parent: Control, edge := Color(0.3, 0.24, 0.48)) -> VBoxContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.17, 0.12, 0.3)
	s.border_color = edge
	s.border_width_left = 7
	s.content_margin_left = 18
	s.content_margin_right = 16
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	p.add_theme_stylebox_override("panel", s)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	return v


func _scroll(parent: Control) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(sc)
	var m := MarginContainer.new()
	m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_theme_constant_override("margin_right", 16)
	sc.add_child(m)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	m.add_child(v)
	return v


static func stats_text(it: Dictionary) -> String:
	var parts: Array[String] = []
	for k in it["stats"]:
		parts.append(Rpg.stat_line(k, float(it["stats"][k])))
	return "  ·  ".join(parts)


func _row(v: VBoxContainer) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 14)
	v.add_child(r)
	return r


# --- Gear -------------------------------------------------------------------------

func _gear_page() -> void:
	var h := HBoxContainer.new()
	h.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_theme_constant_override("separation", 30)
	_body.add_child(h)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 10)
	h.add_child(left)
	left.add_child(UIKit.label("WEARING", 28, UIKit.GOLD))
	for s in Rpg.SLOTS:
		if not Rpg.gear.has(s):
			var e := _card(left)
			e.add_child(_text("%s  ·  empty" % Rpg.SLOT_NAMES[s], 21, Color(0.55, 0.5, 0.7)))
			continue
		var it: Dictionary = Rpg.gear[s]
		var c: Color = Rpg.RARITY[it["rarity"]]["color"]
		var v := _card(left, c)
		var r := _row(v)
		var up := int(it.get("up", 0))
		var n := _text("%s%s" % [it["name"], "  +%d" % up if up > 0 else ""], 23, c)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.clip_text = true
		r.add_child(n)
		if up < 5:
			var cost := Rpg.upgrade_cost(it)
			var b := UIKit.button("UPGRADE  %d" % cost, UIKit.GOLD, 18)
			b.disabled = Rpg.clout < cost
			b.modulate.a = 0.45 if b.disabled else 1.0
			b.pressed.connect(func() -> void: Rpg.upgrade(s))
			r.add_child(b)
		v.add_child(_text(stats_text(it), 19, DIM, 500))
	var sums: Array[String] = []
	for k in Rpg.STATS:
		if Rpg.stat(k) > 0.0:
			sums.append(Rpg.stat_line(k, Rpg.stat(k)))
	left.add_child(_text("Total:  " + ("  ·  ".join(sums) if not sums.is_empty() else "nothing yet. Knock out villains to find gear."), 20, Color(0.6, 1.0, 0.7), 640))
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	h.add_child(right)
	var head := _row(right)
	var bl := UIKit.label("BAG  %d / %d" % [Rpg.bag.size(), Rpg.BAG_SIZE], 28, UIKit.GOLD)
	bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(bl)
	var best := UIKit.button("WEAR THE BEST", Color(0.6, 1.0, 0.7), 20)
	best.pressed.connect(func() -> void: Rpg.equip_best())
	head.add_child(best)
	var junk := UIKit.button("SELL THE JUNK", Color(1, 1, 1), 20)
	junk.tooltip_text = "Sells everything that isn't better than what you're wearing. Keeps epics and legendaries."
	junk.pressed.connect(func() -> void: Rpg.sell_junk())
	head.add_child(junk)
	var list := _scroll(right)
	if Rpg.bag.is_empty():
		list.add_child(_text("Your bag is empty.", 21))
	var items := Rpg.bag.duplicate()
	items.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Rpg.item_score(a) > Rpg.item_score(b))
	for it in items:
		var c: Color = Rpg.RARITY[it["rarity"]]["color"]
		var v := _card(list, c)
		var r := _row(v)
		var n := _text("%s%s" % ["▲ " if Rpg.is_upgrade(it) else "", it["name"]], 22, c)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		n.clip_text = true
		r.add_child(n)
		var w := UIKit.button("WEAR", UIKit.GOLD, 18)
		w.pressed.connect(func() -> void: Rpg.equip(it))
		r.add_child(w)
		var sl := UIKit.button("SELL %d" % Rpg.sale_price(it), Color(1, 1, 1), 18)
		sl.pressed.connect(func() -> void: Rpg.sell(it))
		r.add_child(sl)
		v.add_child(_text("%s, level %d  ·  %s" % [String(Rpg.SLOT_NAMES[it["slot"]]).capitalize(), int(it["ilvl"]), stats_text(it)], 18, DIM, 560))


# --- Powers -----------------------------------------------------------------------

func _powers_page() -> void:
	var list := _scroll(_body)
	for i in 2:
		var need := PoolPowers.slot_level(i)
		var open_now := Game.level >= need
		var head := "EXTRA POWER  %s" % ["X", "Z"][i]
		list.add_child(UIKit.label(head if open_now else "%s  ·  UNLOCKS AT LEVEL %d" % [head, need], 28, UIKit.GOLD if open_now else Color(0.62, 0.58, 0.75)))
		if not open_now:
			continue
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 12)
		list.add_child(grid)
		for id in PoolPowers.LIST:
			var pw: Dictionary = PoolPowers.LIST[id]
			var on: bool = Rpg.pool[i] == id
			var cv := _card(grid, UIKit.GOLD if on else pw["color"])
			(cv.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
			cv.add_child(UIKit.label(String(pw["name"]).to_upper(), 24, pw["color"]))
			var tx := _text(pw["text"], 18, DIM, 380)
			tx.size_flags_vertical = Control.SIZE_EXPAND_FILL
			cv.add_child(tx)
			cv.add_child(_text("%ds recharge  ·  %d endurance" % [int(pw["cooldown"]), int(pw["cost"])], 17, Color(0.75, 0.72, 0.9), 380))
			if on:
				cv.add_child(UIKit.label("LEARNED", 20, UIKit.GOLD))
			else:
				var b := UIKit.button("LEARN", UIKit.GOLD, 18)
				b.pressed.connect(func() -> void: Rpg.set_pool(i, id))
				cv.add_child(b)
	list.add_child(UIKit.label("YOUR MAIN POWERS", 28, UIKit.GOLD))
	list.add_child(_text("Powers grow when you use them. Every K.O. trains the power that landed it, and K.O.s that break nothing train it 50% faster.", 22, DIM, 1400))
	var set_id: String = Game.build["primary"]
	var hero := get_tree().get_first_node_in_group("heroes") as Hero
	var names := ["Basic", "Heavy", "Area"]
	for i in 3:
		var st := Rpg.power_state(set_id, i)
		var rank := int(st["rank"])
		var v := _card(list, Game.POWER_SETS[set_id]["glow"])
		var r := _row(v)
		var nm: String = hero.powers.slots[i]["name"] if hero and hero.powers else names[i]
		var n := UIKit.label(nm.to_upper(), 34, Game.POWER_SETS[set_id]["glow"])
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(n)
		r.add_child(UIKit.label("RANK %d%s" % [rank, " (MAX)" if rank >= Rpg.MAX_RANK else ""], 30, UIKit.GOLD))
		var b := UIKit.bar(UIKit.GOLD, 16)
		b.value = 1.0 if rank >= Rpg.MAX_RANK else float(st["xp"]) / Rpg.rank_needed(rank)
		v.add_child(b)
		v.add_child(_text("+%d%% damage  ·  %d%% faster recharge" % [(rank - 1) * 5, (rank - 1) * 2], 21))
		v.add_child(_text(("★ " if rank >= Rpg.PERK_RANK else "Rank %d unlocks: " % Rpg.PERK_RANK) + Rpg.perk_text(i), 21, Color(0.6, 1.0, 0.7) if rank >= Rpg.PERK_RANK else Color(0.62, 0.58, 0.75)))


# --- Missions ---------------------------------------------------------------------

func _missions_page() -> void:
	var list := _scroll(_body)
	var ch := Rpg.next_chapter()
	if not ch.is_empty() and not Rpg.has_mission(ch["id"]):
		var v := _card(list, UIKit.GOLD)
		v.add_child(UIKit.label("★ STORY: %s" % String(ch["title"]).to_upper(), 30, UIKit.GOLD))
		var where: String = Island.style(ch["style"])["name"]
		v.add_child(_text("Find %s in %s." % [ch["contact"], where] if Game.level >= int(ch["level"]) else "Opens at level %d with %s in %s." % [int(ch["level"]), ch["contact"], where], 22))
	for m in Rpg.missions.duplicate():
		var v := _card(list, UIKit.GOLD if m["story"] else Color(0.45, 0.85, 1.0))
		var r := _row(v)
		var n := UIKit.label("%s%s" % ["★ " if m["story"] else "", String(m["title"]).to_upper()], 30, Color(1, 1, 1))
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(n)
		r.add_child(UIKit.label("%d / %d" % [int(m["have"]), int(m["count"])], 28, UIKit.GOLD))
		var drop := UIKit.button("DROP", Color(1, 1, 1), 18)
		drop.pressed.connect(func() -> void: Rpg.abandon(m))
		r.add_child(drop)
		v.add_child(_text(m["text"], 21, DIM, 1380))
		v.add_child(_text(_reward(m), 20, Color(0.6, 1.0, 0.7)))
	if Rpg.missions.is_empty():
		list.add_child(_text("No missions right now. Talk to anyone with a ! over their head.", 22))
	list.add_child(_text("Missions finished: %d" % Rpg.missions_finished, 20, Color(0.62, 0.58, 0.75)))


# --- Role -------------------------------------------------------------------------

func _role_page() -> void:
	var list := _scroll(_body)
	var cost := Rpg.role_cost()
	list.add_child(_text("Your role decides how you fight and how the city pays for it. " + ("Your first one is free." if cost == 0 else "Changing it costs %d Clout." % cost), 22, DIM, 1400))
	for id in Roles.LIST:
		var ro: Dictionary = Roles.LIST[id]
		var v := _card(list, ro["color"])
		var r := _row(v)
		var n := UIKit.label(String(ro["name"]).to_upper(), 34, ro["color"])
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(n)
		if Rpg.role == id:
			r.add_child(UIKit.label("THIS IS YOU", 26, UIKit.GOLD))
		else:
			var b := UIKit.button("CHOOSE" if cost == 0 else "CHOOSE  %d" % cost, UIKit.GOLD, 22)
			b.disabled = Rpg.clout < cost
			b.modulate.a = 0.45 if b.disabled else 1.0
			b.pressed.connect(func() -> void: Rpg.set_role(id))
			r.add_child(b)
		v.add_child(_text(ro["text"], 21, Color(1, 1, 1)))
		v.add_child(_text("%s  ·  %s" % [ro["good"], ro["cost"]], 20, Color(0.6, 1.0, 0.7), 1380))


# --- Sidekick ----------------------------------------------------------------------

func _sidekick_page() -> void:
	var list := _scroll(_body)
	var d := Rpg.ensure_sidekick()
	var pw: Dictionary = SidekickRoll.POWERS[d["power"]]
	var hb: Dictionary = SidekickRoll.HABITS[d["habit"]]
	var v := _card(list, UIKit.GOLD)
	var r := _row(v)
	var n := UIKit.label(String(d["name"]).to_upper(), 40, UIKit.GOLD)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(n)
	r.add_child(UIKit.label("FRIENDS LV %d OF %d" % [Sidekick.bond_of(d), Sidekick.BOND_MAX], 26, Color(1.0, 0.7, 0.9)))
	v.add_child(_text("%s, %s. %s" % [SidekickRoll.CREATURES[d["kind"]]["name"], SidekickRoll.size_word(d["feet"]), d["origin"]], 22, Color(1, 1, 1), 1380))
	var a := _card(list, pw["color"])
	a.add_child(UIKit.label("POWER: %s" % String(pw["name"]).to_upper(), 30, pw["color"]))
	a.add_child(_text(pw["text"], 21, Color(1, 1, 1), 1380))
	var b := _card(list, Color(1.0, 0.5, 0.4))
	b.add_child(UIKit.label("PROBLEM: %s" % String(hb["name"]).to_upper(), 30, Color(1.0, 0.6, 0.45)))
	b.add_child(_text(hb["text"], 21, Color(1, 1, 1), 1380))
	var c := _card(list, Color(0.5, 0.85, 1.0))
	c.add_child(UIKit.label("WORKING TOGETHER", 30, Color(0.6, 0.88, 1.0)))
	c.add_child(_text("Fight and fix things side by side to become better friends. Each level they hit 8% harder and misbehave less. When it's quiet they repair damage near you. Press T to throw them at whatever you're looking at. The heavy ones leave a hole, and it's your hole.", 21, Color(1, 1, 1), 1380))
	var w := _card(list, Color(0.7, 0.65, 0.85))
	var wr := _row(w)
	var wl := UIKit.label("NOT WORKING OUT?", 28, Color(0.85, 0.8, 1.0))
	wl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wr.add_child(wl)
	var cost := Rpg.swap_price()
	var go := UIKit.button("ROLL A NEW ONE  %d" % cost, UIKit.GOLD, 22)
	go.disabled = Rpg.clout < cost
	go.modulate.a = 0.45 if go.disabled else 1.0
	go.pressed.connect(func() -> void: Rpg.swap_sidekick())
	wr.add_child(go)
	w.add_child(_text("Costs Clout, and you start over as strangers. A new game gives you a new one for free.", 20, DIM, 1380))


# --- Record: what you owe and what you've earned ------------------------------------

func _record_page() -> void:
	var list := _scroll(_body)
	var owe := Rpg.debt > 0
	var v := _card(list, Color(1.0, 0.45, 0.35) if owe else Color(0.45, 1.0, 0.55))
	var r := _row(v)
	var n := UIKit.label("CITY DEBT  %s" % Game.money(Rpg.debt), 36, Color(1.0, 0.6, 0.45) if owe else Color(0.45, 1.0, 0.55))
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(n)
	if owe:
		var c := mini(Rpg.clout, Rpg.debt_price())
		var b := UIKit.button("PAY  %d CLOUT" % c, UIKit.GOLD, 24)
		b.disabled = c <= 0
		b.modulate.a = 0.45 if b.disabled else 1.0
		b.pressed.connect(func() -> void: Rpg.buy_out_debt())
		r.add_child(b)
	v.add_child(_text("Half of the XP you earn from fighting goes to the city until this is paid. City jobs pay it down faster, and you keep all of that XP." if owe else "You don't owe anybody anything. Things you break and leave broken end up here.", 21, DIM, 1380))
	var yr := YearBook.year()
	var sofar := YearBook.grade(yr, Rpg.debt)
	var yv := _card(list, YearBook.COLORS[sofar["grade"]].lightened(0.25))
	var yh := _row(yv)
	var yn := UIKit.label("YEAR %d REPORT CARD  ·  %d OF 12 MONTHS" % [int(yr["num"]), int(yr["months"])], 30, UIKit.GOLD)
	yn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	yh.add_child(yn)
	yh.add_child(UIKit.label("ON TRACK FOR: %s" % sofar["grade"] if int(yr["months"]) > 0 else "NOTHING GRADED YET", 28, YearBook.COLORS[sofar["grade"]].lightened(0.35) if int(yr["months"]) > 0 else DIM))
	if int(yr["months"]) > 0:
		yv.add_child(_text("  ·  ".join((sofar["subjects"] as Array).map(func(q: Dictionary) -> String: return "%s: %s" % [q["name"], q["grade"]])), 20, Color(1, 1, 1), 1380))
	yv.add_child(_text("Each day you finish is a month. After December the mayor grades you. An A gets you a statue. An F gets you jail.", 19, DIM, 1380))
	if not Rpg.nemeses.is_empty() or not Rpg.jail.is_empty():
		list.add_child(UIKit.label("ARCH-NEMESES", 28, UIKit.GOLD))
	for nd in Rpg.nemeses:
		var pink := Color(1.0, 0.55, 0.88)
		var nv := _card(list, pink)
		if int(nd["met"]) == 0:
			nv.add_child(UIKit.label("SOMEBODY OUT THERE HATES YOU", 28, pink))
			nv.add_child(_text("You haven't met yet. Press R on patrol and see who turns up.", 20))
			continue
		var nr := _row(nv)
		var nl := UIKit.label(String(nd["name"]).to_upper(), 28, pink)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nr.add_child(nl)
		nr.add_child(UIKit.label("BEATEN %d OF %d  ·  GOT AWAY %d" % [int(nd["beaten"]), Nemesis.STRIKES, int(nd["escaped"])], 22, UIKit.GOLD))
		nv.add_child(_text(nd["grudge"], 20, Color(1, 1, 1), 1380))
		var facts: Array[String] = []
		for g in nd["gadgets"]:
			facts.append("Has %s" % {"giant": "become a giant", "lawyers": "lawyers", "decoys": "copies", "speedy": "roller skates"}[g])
		if int(nd["learned"]) >= 0 and nd["learned_set"] == Game.build["primary"]:
			var hh := get_tree().get_first_node_in_group("heroes") as Hero
			if hh and hh.powers:
				facts.append("Takes half damage from %s" % hh.powers.slots[int(nd["learned"])]["name"])
		if not facts.is_empty():
			nv.add_child(_text("  ·  ".join(facts), 19, DIM, 1380))
	if not Rpg.jail.is_empty():
		list.add_child(_text("In jail: %s" % ", ".join(Rpg.jail), 20))
	list.add_child(UIKit.label("BADGES  %d / %d" % [Rpg.badges.size(), Rpg.BADGES.size()], 28, UIKit.GOLD))
	for bd in Rpg.BADGES:
		var have: bool = Rpg.badges.has(bd["id"])
		var cv := _card(list, UIKit.GOLD if have else Color(0.3, 0.24, 0.48))
		var cr := _row(cv)
		var bn := UIKit.label(String(bd["name"]).to_upper(), 26, UIKit.GOLD if have else Color(0.62, 0.58, 0.75))
		bn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cr.add_child(bn)
		if have and Rpg.title == bd["name"]:
			cr.add_child(UIKit.label("YOUR TITLE", 22, Color(0.6, 1.0, 0.7)))
		elif have:
			var tb := UIKit.button("USE AS TITLE", Color(1, 1, 1), 18)
			tb.pressed.connect(func() -> void:
				Rpg.title = bd["name"]
				Rpg.changed.emit())
			cr.add_child(tb)
		else:
			var now := int(Rpg.tallies.get(bd["key"], 0))
			var need := int(bd["need"])
			cr.add_child(UIKit.label("%s / %s" % [Game.money(now), Game.money(need)] if need >= 100000 else "%d / %d" % [now, need], 22, DIM))
		cv.add_child(_text(bd["text"], 19))


static func _reward(m: Dictionary) -> String:
	if m["event"] == "site":
		return "Reward: %d XP  ·  %d to %d Clout  ·  %s deposit: the less you break, the more you keep" % [int(m["xp"]), int(int(m["clout"]) * 0.4), int(m["clout"]) * 2, Game.money(int(m["deposit"]))]
	var s := "Reward: %d XP  ·  %d Clout" % [int(m["xp"]), int(m["clout"])]
	if String(m["rarity"]) != "":
		s += "  ·  %s gear" % String(Rpg.RARITY[m["rarity"]]["name"]).to_lower()
	return s


func _contact_page() -> void:
	var list := _scroll(_body)
	list.add_child(_text("%s  ·  %s" % [contact.job, Rpg.standing_name(contact.contact_name)], 22, Color(0.55, 0.9, 1.0)))
	list.add_child(UIKit.label("\"%s\"" % contact.hello, 32, Color(1, 1, 1)))
	var full := Rpg.missions.size() >= Rpg.MAX_MISSIONS
	if full:
		list.add_child(_text("You have %d missions already. Finish or drop one first (press I)." % Rpg.MAX_MISSIONS, 21, Color(1.0, 0.7, 0.55)))
	for m in Rpg.offers_for(contact.contact_name):
		var v := _card(list, UIKit.GOLD if m["story"] else Color(0.45, 0.85, 1.0))
		var r := _row(v)
		var n := UIKit.label("%s%s" % ["★ STORY: " if m["story"] else "", String(m["title"]).to_upper()], 32, UIKit.GOLD if m["story"] else Color(1, 1, 1))
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		r.add_child(n)
		var b := UIKit.button("ACCEPT", UIKit.GOLD, 26)
		var no: bool = full or (m["event"] == "site" and not Rpg.site_mission().is_empty())
		b.disabled = no
		b.modulate.a = 0.45 if no else 1.0
		b.pressed.connect(func() -> void: Rpg.accept(m))
		r.add_child(b)
		v.add_child(_text(m["text"], 22, DIM, 1380))
		v.add_child(_text(_reward(m), 21, Color(0.6, 1.0, 0.7)))
	list.add_child(UIKit.label("FOR THE ROAD", 28, UIKit.GOLD))
	var shop := HBoxContainer.new()
	shop.add_theme_constant_override("separation", 12)
	list.add_child(shop)
	for id in Rpg.PICKUP_ORDER:
		var pk: Dictionary = Rpg.PICKUPS[id]
		var price := Rpg.pickup_price(id)
		var cv := _card(shop, pk["color"])
		cv.add_child(UIKit.label("%s  ×%d" % [pk["name"], int(Rpg.pickups.get(id, 0))], 24, pk["color"]))
		var tx := _text(pk["text"], 18, DIM, 280)
		tx.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cv.add_child(tx)
		var bb := UIKit.button("BUY  %d" % price, UIKit.GOLD, 20)
		bb.disabled = Rpg.clout < price or int(Rpg.pickups.get(id, 0)) >= Rpg.PICKUP_MAX
		bb.modulate.a = 0.45 if bb.disabled else 1.0
		bb.pressed.connect(func() -> void: Rpg.buy_pickup(id))
		cv.add_child(bb)
