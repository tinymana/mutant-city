class_name Hud
extends CanvasLayer
## The in-game HUD, laid out like a comic page: an event bar across the top (waves, the boss,
## the repair phase), yellow caption boxes, health, power slots, XP, interaction prompts,
## plus the pause menu and the end-of-issue debrief.

var _gfx: Button
var _friends: Array = []
var _mood: Label
var _pickups: Array[Dictionary] = []
var _site_title := ""
var main: Node
var hero: Hero
var pad: TouchPad
var _event_box: PanelContainer
var _hp_box: PanelContainer
var _slot_row: Control
var _resume: Button
var _pickup_row: Control
var _event_title: Label
var _event_sub: Label
var _event_bar: ProgressBar
var _caption_box: PanelContainer
var _caption: Label
var _caption_t := 0.0
var _hp_bar: ProgressBar
var _hp_label: Label
var _slots: Array[Dictionary] = []
var _xp_bar: ProgressBar
var _xp_label: Label
var _prompt_box: PanelContainer
var _prompt: Label
var _prompt_bar: ProgressBar
var _repair_box: PanelContainer
var _repair_label: Label
var _jobs_t := 0.0
var _ko: Label
var _big: Label
var _hurt: ColorRect
var _pause: Control
var _debrief: Control
var _boss: Enemy
var _crosshair: Control
var _end_bar: ProgressBar
var _trust_bar: ProgressBar
var _trust_label: Label
var _target_box: PanelContainer
var _target_name: Label
var _target_rank: Label
var _target_bar: ProgressBar
var _bill_pending := 0
var wreck: WreckMeter
var sheet: HeroSheet
var _missions: VBoxContainer
var _mission_box: PanelContainer
var _feed: VBoxContainer
var _party: VBoxContainer
var _strip: IslandStrip
var _side_bar: ProgressBar
var _side_line: Label
var _hint_box: PanelContainer
var _hint: Label
var _day_bar: ProgressBar
var _day_warned := 0
var _going_home := false
var _bill_pos := Vector3.ZERO
var _bill_t := 0.0


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_hurt = ColorRect.new()
	_hurt.color = Color(0.9, 0.1, 0.1, 0.0)
	_hurt.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hurt)
	Game.fit(1.0)
	# Everything you read while playing stays clear of a phone's notch; menus cover it all.
	var full := root
	root = Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	full.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = Game.edge()
	root.offset_right = -Game.edge()
	_build_event_bar(root)
	_build_caption(root)
	_build_health(root)
	_build_slots(root)
	_build_pickups(root)
	_build_prompt(root)
	_build_repair(root)
	# The crosshair belongs to the screen's real middle.
	_build_crosshair(full)
	_build_target(root)
	wreck = WreckMeter.new()
	root.add_child(wreck)
	wreck.tier_up.connect(func(t: int) -> void:
		if hero:
			hero.shake(0.15 + 0.07 * t))
	_ko = UIKit.outlined("K.O.!", 180, Color(1, 1, 1))
	_center(root, _ko, Vector2(0, -60))
	_ko.visible = false
	_big = UIKit.outlined("", 110)
	_center(root, _big, Vector2(0, -180))
	_big.visible = false
	_build_missions(root)
	_build_feed(root)
	_build_party(root)
	_strip = IslandStrip.new()
	_strip.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_strip.position = Vector2(28, -486)
	root.add_child(_strip)
	_build_hint(root)
	if Game.touch:
		_phone_layout(root)
	root = full
	sheet = HeroSheet.new()
	root.add_child(sheet)
	sheet.closed.connect(func() -> void:
		_freeze(false)
		Game.grab_mouse())
	_pause = _build_pause(root)
	_debrief = Control.new()
	_debrief.set_anchors_preset(Control.PRESET_FULL_RECT)
	_debrief.visible = false
	root.add_child(_debrief)


## On a phone the thumbs own the bottom corners, so what you read moves to the top and
## what you press becomes round buttons. Keyboard-only panels go away.
func _phone_layout(root: Control) -> void:
	for c in [_slot_row, _pickup_row, _strip, _party, _mission_box, _hint_box]:
		c.visible = false
		c.modulate.a = 0.0
	_pin(_event_box, Control.PRESET_CENTER_TOP, Vector2(0, 14))
	_event_box.custom_minimum_size.x = 560
	_event_box.scale = Vector2.ONE * 1.22
	_event_box.pivot_offset_ratio = Vector2(0.5, 0)
	_mood.visible = false
	_event_sub.add_theme_font_size_override("font_size", 23)
	_hp_box.grow_vertical = Control.GROW_DIRECTION_END
	_pin(_hp_box, Control.PRESET_TOP_LEFT, Vector2(20, 18))
	_hp_box.custom_minimum_size.x = 350
	_hp_box.scale = Vector2.ONE * 1.22
	_hp_label.add_theme_font_size_override("font_size", 24)
	_hp_label.clip_text = true
	_trust_label.add_theme_font_size_override("font_size", 22)
	_trust_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_trust_label.custom_minimum_size.x = 300
	_pin(_target_box, Control.PRESET_CENTER_TOP, Vector2(0, 146))
	_target_box.scale = Vector2.ONE * 1.12
	_target_box.pivot_offset_ratio = Vector2(0.5, 0)
	_caption_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_caption_box.pivot_offset_ratio = Vector2(0.5, 0)
	_pin(_caption_box, Control.PRESET_CENTER_TOP, Vector2(0, 252))
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_font_size_override("font_size", 32)
	_pin(_repair_box, Control.PRESET_TOP_RIGHT, Vector2(-136, 18))
	_repair_label.add_theme_font_size_override("font_size", 27)
	_pin(_prompt_box, Control.PRESET_CENTER_BOTTOM, Vector2(-120, -146))
	_prompt_box.custom_minimum_size.x = 380
	_feed.grow_vertical = Control.GROW_DIRECTION_END
	_pin(_feed, Control.PRESET_TOP_RIGHT, Vector2(-136, 196))
	_big.add_theme_font_size_override("font_size", 84)
	_big.position.y += 70
	pad = TouchPad.new()
	pad.hud = self
	root.add_child(pad)


## Puts a panel at a corner or edge; it grows from there to fit what's in it.
func _pin(c: Control, corner: Control.LayoutPreset, off: Vector2) -> void:
	c.set_anchors_preset(corner)
	c.offset_left = off.x
	c.offset_right = off.x
	c.offset_top = off.y
	c.offset_bottom = off.y


## A menu is up, so the thumbs belong to it.
func busy_with_menu() -> bool:
	return _frozen() or sheet.visible or _debrief.visible or _pause.visible or _going_home


## Tapping what you read: your health opens your hero sheet, the top bar works the radio.
func tapped(at: Vector2) -> bool:
	if _box_has(_hp_box, at):
		_open_sheet()
		sheet.open()
		return true
	if _box_has(_event_box, at):
		Input.action_press("radio")
		get_tree().create_timer(0.08).timeout.connect(func() -> void: Input.action_release("radio"))
		return true
	return false


func _box_has(c: Control, at: Vector2) -> bool:
	return c.visible and (c.get_global_transform() * Rect2(Vector2.ZERO, c.size)).has_point(pad.get_global_transform() * at)


func bind(m: Node) -> void:
	main = m
	hero = m.hero
	hero.pad = pad
	if pad:
		pad.hero = hero
	hero.health_changed.connect(_on_health)
	hero.knocked_out.connect(func() -> void: _ko.visible = true)
	hero.revived.connect(func() -> void: _ko.visible = false)
	var d: ThreatDirector = m.director
	d.stage_changed.connect(_on_stage)
	d.progress_changed.connect(func(done: int, total: int) -> void: _event_bar.value = float(done) / maxf(1.0, total))
	d.caption.connect(show_caption)
	d.boss_spawned.connect(func(b: Enemy) -> void:
		_boss = b
		_event_bar.add_theme_stylebox_override("fill", _fill_style(UIKit.RED)))
	var j: CityJobs = m.jobs
	j.prompt.connect(_on_prompt)
	_repair_box.visible = true
	Game.xp_changed.connect(_on_xp)
	Game.trust_changed.connect(_on_trust)
	Game.collateral.connect(_on_collateral)
	Game.repaid.connect(_on_repaid)
	Game.headline.connect(show_caption)
	Rpg.feed.connect(add_feed)
	Rpg.debt_changed.connect(func(_d: int) -> void:
		_on_xp(Game.xp, Game.level, Game.xp_needed())
		_on_trust(Game.trust))
	Rpg.badge_earned.connect(func(b: Dictionary) -> void:
		_pop("NEW BADGE!")
		show_caption("\"%s\": %s." % [b["name"], b["text"]], 6.0))
	Rpg.changed.connect(_update_pickups)
	Rpg.changed.connect(_name_line)
	Game.covered.connect(func(amount: int, what: String, pos: Vector3) -> void:
		wreck.add(amount, what)
		Comic.sfx(get_tree(), pos + Vector3.UP * 2.5, "COVERED!", Color(0.6, 0.88, 1.0), 64))
	_strip.main = m
	m.life.site_opened.connect(_on_site_opened)
	m.life.site_closed.connect(_on_site_closed)
	_update_pickups()
	if Rpg.role == "":
		get_tree().create_timer(14.0).timeout.connect(func() -> void: show_caption(Game.say("Pick your hero role: press I and open ROLE. The first one is free.", "Pick your hero role: tap your health and open ROLE. The first one is free."), 7.0))
	if Rpg.debt > 0:
		add_feed("You owe the city %s. City jobs pay it down." % Game.money(Rpg.debt), Color(1.0, 0.6, 0.45))
	Rpg.changed.connect(_update_missions)
	Rpg.mission_updated.connect(func(_m: Dictionary) -> void: _update_missions())
	Rpg.mission_done.connect(_on_mission_done)
	Rpg.power_ranked.connect(_on_power_ranked)
	m.life.talk.connect(func(c: Contact) -> void:
		_open_sheet()
		sheet.open_contact(c))
	m.life.team_changed.connect(_update_party)
	_update_party()
	Rpg.sidekick_changed.connect(func() -> void: get_tree().create_timer(0.4).timeout.connect(meet_sidekick))
	get_tree().create_timer(2.0).timeout.connect(meet_sidekick)
	Net.lobby_changed.connect(_update_party)
	_update_missions()
	_on_trust(Game.trust)
	Game.leveled_up.connect(_on_level_up)
	_on_health(hero.hp, hero.max_hp)
	_on_xp(Game.xp, Game.level, Game.xp_needed())
	_name_slots()
	Rpg.changed.connect(_name_slots)
	_slots[3]["name"].text = Game.MOVEMENTS[Game.build["movement"]]["name"] if Game.build["movement"] != "none" else "Earn at LV %d" % Game.TRAVEL_LEVEL
	_name_line()


func _process(delta: float) -> void:
	if sheet.visible:
		if Input.is_action_just_pressed("pause") or Input.is_action_just_pressed("sheet"):
			sheet.close()
	elif Input.is_action_just_pressed("pause") and not _debrief.visible:
		toggle_pause()
	elif Input.is_action_just_pressed("sheet") and not _frozen() and not _debrief.visible:
		_open_sheet()
		sheet.open()
	if main and main.get("life"):
		var h: String = main.life.hint
		_hint_box.visible = h != "" and not _frozen() and not _prompt_box.visible and not Game.touch
		_hint.text = h
		if pad:
			_offer(h)
	# The team list makes room for whatever the caption is saying.
	var low := 118.0
	if _caption_t > 0.0 and _caption_box.visible:
		low = maxf(low, _caption_box.position.y + _caption_box.size.y + 18.0)
	_party.position.y = lerpf(_party.position.y, low, 1.0 - exp(-14.0 * delta))
	if _caption_t > 0.0:
		_caption_t -= delta
		if _caption_t <= 0.0:
			var tw := create_tween()
			tw.tween_property(_caption_box, "modulate:a", 0.0, 0.3)
	if _hurt.color.a > 0.0:
		_hurt.color.a = maxf(0.0, _hurt.color.a - delta * 1.5)
	if hero and hero.powers:
		for i in 3:
			var f := hero.powers.ready_fraction(i)
			_set_cooldown(_slots[i], f)
		var mf := 1.0
		if Game.build["movement"] == "none":
			mf = 0.0
		elif Game.build["movement"] == "teleport":
			mf = 1.0 - hero.blink_cd / 1.4
		elif Game.build["movement"] == "flight":
			mf = 1.0
			_slots[3]["key"].text = "F · FLYING" if hero.flying else "F"
		_set_cooldown(_slots[3], mf)
		for i in 2:
			_set_cooldown(_slots[4 + i], hero.powers.ready_fraction(3 + i) if hero.powers.slots[3 + i]["name"] != "" else 0.0)
	if _boss and is_instance_valid(_boss) and not _boss.dead:
		_event_bar.value = _boss.hp / _boss.max_hp
	for i in _pickups.size():
		var on := Rpg.pep_t if i == 2 else (Rpg.insured_t if i == 3 else 0.0)
		if on > 0.0:
			_pickups[i]["label"].text = "%s  %ds" % [Rpg.PICKUPS[Rpg.PICKUP_ORDER[i]]["name"], int(ceil(on))]
			_pickups[i]["on"] = true
		elif _pickups[i]["on"]:
			_pickups[i]["on"] = false
			_update_pickups()
	if main and main.director.stage == "nemesis" and is_instance_valid(main.director.nemesis):
		var nm: Nemesis = main.director.nemesis
		_event_sub.text = "Pinned on you: %s · leaves in %ds" % [Game.money(nm.pinned_total()), int(maxf(0.0, ThreatDirector.NEMESIS_TIME - main.director._event_t))]
	if main and main.director.event_kind == "invasion" and main.director.stage == "event":
		var td: ThreatDirector = main.director
		var on := td.aboard.size()
		var held := ("%d resident%s on board" % [on, "" if on == 1 else "s"]) if on > 0 else "nobody on board"
		if td._phase == 1:
			_event_sub.text = "Saucers: %d · %s" % [td.saucers_left(), held]
		else:
			_event_sub.text = "%s · leaves in %ds" % [held.left(1).to_upper() + held.substr(1), int(maxf(0.0, ThreatDirector.TOUR_TIME - td._event_t))]
	if main and main.life.site:
		var st: JobSite = main.life.site
		_on_prompt(st.prompt, st.prompt_frac)
		var secs := int(ceil(st.clock))
		_event_title.text = "%s  %d:%02d" % ["GET OUT!" if st.collapsing else "BOMBS", secs / 60, secs % 60] if st.clock > 0.0 else str(st.theme["name"])
		_event_bar.value = st.left_fraction()
		_event_bar.add_theme_stylebox_override("fill", _fill_style(UIKit.RED.lerp(Color(0.35, 0.85, 0.45), st.left_fraction())))
		if st.kind == "jail":
			_event_sub.text = "Chores left: %d" % st.goals_left() if not st.done else "You're free to go."
		else:
			_event_sub.text = ("Deposit left: %s of %s" % [Game.money(st.deposit - st.spent), Game.money(st.deposit)]) if st.spent <= st.deposit else "Over by %s!" % Game.money(st.spent - st.deposit)
	elif main and main.director.stage == "patrol":
		# On patrol the bar shows the district's threat level.
		var th: float = main.director.threat
		_event_bar.value = th / 100.0
		_event_bar.add_theme_stylebox_override("fill", _fill_style(Color(0.35, 0.85, 0.45).lerp(UIKit.RED, th / 100.0)))
		var wrecks: int = main.director.wreck_spots().size()
		_event_sub.text = "Threat: %s%s%s" % ["LOW" if th < 30.0 else ("RISING" if th < 60.0 else "HIGH"), (" · %d wreck%s drawing trouble" % [wrecks, "" if wrecks == 1 else "s"]) if wrecks > 0 else "", Game.say(" · R: radio", " · tap for radio")]
	if _side_bar and is_instance_valid(main.life.sidekick):
		var sk: Sidekick = main.life.sidekick
		_side_bar.value = 1.0 - sk.fast_t / Sidekick.FASTBALL
		_side_line.text = "Friends LV %d  ·  %s" % [sk.bond(), "T: THROW THEM" if sk.fast_t <= 0.0 else "ready in %ds" % int(ceil(sk.fast_t))]
	for fr in _friends:
		if is_instance_valid(fr[0]):
			(fr[1] as ProgressBar).value = fr[0].hp / fr[0].max_hp
	_jobs_t -= delta
	if main and _jobs_t <= 0.0:
		_jobs_t = 0.25
		_update_jobs()
	wreck.modulate.a = 0.0 if sheet.visible or _frozen() else 1.0
	_crosshair.visible = not _frozen() and not _debrief.visible
	if hero:
		_end_bar.value = hero.endurance / hero.max_endurance
		_day_bar.value = hero.day_energy / 100.0
		if hero.day_energy < 25.0 and _day_warned == 0:
			_day_warned = 1
			show_caption("The sun's going down and you're getting tired. Finish up, then head home (pause → GO HOME).")
		elif hero.day_energy < 8.0 and _day_warned == 1:
			_day_warned = 2
			show_caption("Running on empty…")
		_update_target_box()
	# Collateral: "-$150K" floats up where the damage happened (bunched up, not one per brick).
	if _bill_pending > 0:
		_bill_t -= delta
		if _bill_t <= 0.0:
			Comic.sfx(get_tree(), _bill_pos + Vector3.UP * 2.5, "-" + Game.money(_bill_pending), Color(1.0, 0.4, 0.35), 64)
			_bill_pending = 0


func _on_trust(t: float) -> void:
	_trust_bar.value = t / 100.0
	_trust_bar.add_theme_stylebox_override("fill", _fill_style(UIKit.RED.lerp(Color(0.36, 0.86, 0.42), t / 100.0)))
	var hurt := int(Game.stats.get("residents_hurt", 0))
	_trust_label.text = "TRUST %d%%" % int(round(t)) + ("   ·   OWED %s" % Game.money(Game.owed) if Game.owed > 0 else "") + ("   ·   HURT %d" % hurt if hurt > 0 else "") + ("   ·   DEBT %s" % Game.money(Rpg.debt) if Rpg.debt > 0 else "")


func _on_collateral(amount: int, what: String, pos: Vector3) -> void:
	if amount <= 0:
		return
	# Phony charges aren't your handiwork: no smash score for those.
	if not what in ["invoice", "framed"]:
		wreck.add(amount, what)
	if _bill_pending == 0:
		_bill_t = 0.35
	_bill_pending += amount
	_bill_pos = pos


func _on_repaid(amount: int, pos: Vector3) -> void:
	if amount > 0:
		var who := "VOLUNTEERS FIXED YOUR MESS" if Game.volunteer_fix else "PAID UP! +TRUST"
		Comic.sfx(get_tree(), pos + Vector3.UP * 3.2, who, Color(0.45, 1.0, 0.55), 70)


func _build_target(root: Control) -> void:
	_target_box = UIKit.pad(UIKit.panel(UIKit.NIGHT), 20, 12)
	_target_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_target_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_target_box.position.y = 136
	_target_box.custom_minimum_size = Vector2(360, 0)
	_target_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_target_box.visible = false
	root.add_child(_target_box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_target_box.add_child(v)
	var row := HBoxContainer.new()
	v.add_child(row)
	_target_name = UIKit.label("", 26, Color(1, 1, 1))
	_target_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_target_name)
	_target_rank = UIKit.label("", 18, Color(1, 1, 1))
	_target_rank.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_target_rank)
	_target_bar = UIKit.bar(Color(1, 1, 1), 12)
	v.add_child(_target_bar)


func _update_target_box() -> void:
	var t := hero.target
	if t == null or not hero.target_ok(t):
		_target_box.visible = false
		return
	var c: Dictionary = Hero.con_of(t)
	_target_box.visible = true
	_target_name.text = str(c["name"]).to_upper()
	_target_name.add_theme_color_override("font_color", c["color"])
	_target_rank.text = "%s · TAB" % c["rank"]
	_target_rank.add_theme_color_override("font_color", c["color"])
	_target_bar.value = float(t.get("hp")) / maxf(1.0, float(t.get("max_hp")))
	_target_bar.add_theme_stylebox_override("fill", _fill_style(c["color"]))


func _fill_style(c: Color) -> StyleBoxFlat:
	var fg := StyleBoxFlat.new()
	fg.bg_color = c
	fg.border_color = UIKit.INK
	fg.set_border_width_all(3)
	return fg


# --- The MMO side: missions, the feed, your team ----------------------------

func _open_sheet() -> void:
	_freeze(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _build_missions(root: Control) -> void:
	_mission_box = UIKit.pad(UIKit.panel(UIKit.NIGHT), 18, 12)
	_mission_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_mission_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_mission_box.position = Vector2(-28, 262)
	_mission_box.custom_minimum_size = Vector2(340, 0)
	_mission_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_mission_box)
	_missions = VBoxContainer.new()
	_missions.add_theme_constant_override("separation", 5)
	_mission_box.add_child(_missions)


func _update_missions() -> void:
	for c in _missions.get_children():
		_missions.remove_child(c)
		c.queue_free()
	_missions.add_child(UIKit.label("MISSIONS", 24, UIKit.GOLD))
	if Rpg.missions.is_empty():
		_missions.add_child(UIKit.label("Talk to someone with a !", 20, Color(0.85, 0.85, 0.95), false))
	for m in Rpg.missions.slice(0, 4):
		_missions.add_child(UIKit.label("%s%s   %d/%d" % ["★ " if m["story"] else "", m["title"], int(m["have"]), int(m["count"])], 20, Color(1.0, 0.85, 0.4) if m["story"] else Color(0.85, 0.93, 1.0), false))
	_mission_box.reset_size()


func _on_mission_done(m: Dictionary) -> void:
	_pop("MISSION COMPLETE!")
	if String(m.get("done", "")) != "":
		show_caption("%s: \"%s\"" % [m["contact"], m["done"]], 9.0)
	else:
		show_caption("%s done! +%d XP, +%d Clout" % [m["title"], int(m["xp"]), int(m["clout"])])


func _on_power_ranked(set_id: String, slot: int, rank: int) -> void:
	var nm: String = hero.powers.slots[slot]["name"] if set_id == hero.powers.set_id else "Power"
	add_feed("%s is now rank %d!" % [nm, rank], Color(1.0, 0.85, 0.2))
	if rank == Rpg.PERK_RANK:
		_pop("%s MASTERED!" % nm.to_upper())
		show_caption("%s: %s." % [nm, Rpg.perk_text(slot)], 6.0)


func _build_feed(root: Control) -> void:
	_feed = VBoxContainer.new()
	_feed.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_feed.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_feed.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_feed.position = Vector2(-28, -26)
	_feed.add_theme_constant_override("separation", 3)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_feed)


## The running log: loot, missions, rank-ups and the hero radio. Lines fade on their own.
func add_feed(text: String, color := Color(1, 1, 1)) -> void:
	var l := UIKit.label(text, 21, color, false)
	l.add_theme_color_override("font_outline_color", UIKit.INK)
	l.add_theme_constant_override("outline_size", 7)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(520, 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if Game.touch:
		l.add_theme_font_size_override("font_size", 26)
	_feed.add_child(l)
	while _feed.get_child_count() > (7 if not Game.touch else 2):
		var old := _feed.get_child(0)
		_feed.remove_child(old)
		old.queue_free()
	var tw := l.create_tween()
	tw.tween_interval(11.0)
	tw.tween_property(l, "modulate:a", 0.0, 1.5)
	tw.tween_callback(l.queue_free)


func _build_party(root: Control) -> void:
	_party = VBoxContainer.new()
	_party.position = Vector2(28, 118)
	_party.add_theme_constant_override("separation", 8)
	_party.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_party)


## Who you are, at a glance: your role and powers.
func _name_line() -> void:
	var who := Game.hero_name().to_upper()
	var bits: Array[String] = []
	if who != "":
		bits.append(who)
	if Rpg.role != "":
		bits.append(String(Roles.LIST[Rpg.role]["name"]))
	bits.append(Game.POWER_SETS[Game.build["primary"]]["name"])
	if Game.build["movement"] != "none":
		bits.append(Game.MOVEMENTS[Game.build["movement"]]["name"])
	_hp_label.text = " · ".join(bits)


func _build_pickups(root: Control) -> void:
	var row := HBoxContainer.new()
	_pickup_row = row
	row.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.position.y = -140
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(row)
	for i in Rpg.PICKUP_ORDER.size():
		var p := UIKit.pad(UIKit.panel(UIKit.NIGHT), 12, 6)
		p.custom_minimum_size = Vector2(150, 0)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(p)
		var l := UIKit.label("", 19, Rpg.PICKUPS[Rpg.PICKUP_ORDER[i]]["color"])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		p.add_child(l)
		_pickups.append({"panel": p, "label": l, "on": false})


func _update_pickups() -> void:
	for i in _pickups.size():
		if _pickups[i]["on"]:
			continue
		var id: String = Rpg.PICKUP_ORDER[i]
		var n := int(Rpg.pickups.get(id, 0))
		_pickups[i]["label"].text = "%d  %s ×%d" % [i + 1, Rpg.PICKUPS[id]["name"], n]
		(_pickups[i]["panel"] as Control).modulate.a = 1.0 if n > 0 else 0.45


func _on_site_opened(st: JobSite) -> void:
	_site_title = _event_title.text
	_event_title.text = st.theme["name"]
	# The city can wait a few minutes: no new trouble outside while you're in here.
	main.director.set_process(false)
	_boss = null
	if st.kind == "jail":
		_pop("YOU'RE IN JAIL!")
		show_caption("Do your chores and you're out. Break something and it's one more chore. Or break out at the front door, the expensive way.", 10.0)
		st.finished.connect(func(_r: Dictionary) -> void:
			_pop("YOU'RE FREE!")
			show_caption("Time served. The back door's open. Try to have a better year.", 8.0))
		return
	_pop({"boss": "WATCH THE FURNITURE!", "hostages": "SAVE THE HOSTAGES!", "bombs": "FIND THE BOMBS!", "escape": "GRAB IT AND GO!"}[st.kind])
	show_caption("You left a %s deposit at the door. What you break comes out of it. %s." % [Game.money(st.deposit), st.orders()], 8.0)
	st.finished.connect(func(r: Dictionary) -> void:
		_pop("GRADE %s: %s" % [r["grade"], r["text"]])
		if r.get("failed", false):
			show_caption("Broke %s of a %s deposit. No pay for this one.%s" % [Game.money(r["spent"]), Game.money(r["deposit"]), " The extra goes on your City Debt." if r["over"] > 0 else ""], 8.0)
			return
		show_caption("Broke %s of a %s deposit. %s" % [Game.money(r["spent"]), Game.money(r["deposit"]), "The extra goes on your City Debt." if r["over"] > 0 else "The rest is your bonus."], 8.0))


## Crossing into another district.
func welcome(d: District) -> void:
	var lv := Island.level_range(d.style_id)
	_pop(d.district_name.to_upper())
	show_caption("%s Villains here are level %d to %d." % [d.style["blurb"], lv.x, lv.y], 7.0)
	if main.director.stage == "patrol":
		_event_title.text = "PATROL · " + d.district_name.to_upper()


func _on_site_closed() -> void:
	main.director.set_process(true)
	_on_prompt("", 0.0)
	_event_title.text = _site_title


func _update_party() -> void:
	for c in _party.get_children():
		_party.remove_child(c)
		c.queue_free()
	var team: Array = main.life.team
	_friends.clear()
	_side_panel()
	if not Net.remotes.is_empty():
		_party.add_child(UIKit.outlined("FRIENDS", 28, Color(0.55, 1.0, 0.65)))
	for id in Net.remotes:
		var r: RemoteHero = Net.remote(id)
		if r == null:
			continue
		var p := UIKit.pad(UIKit.panel(UIKit.NIGHT), 16, 8)
		p.custom_minimum_size = Vector2(290, 0)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_party.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 4)
		p.add_child(v)
		v.add_child(UIKit.label("%s   LV %d" % [r.who.get("name", "Hero"), int(r.who.get("level", 1))], 23, Color(1, 1, 1)))
		var hb := UIKit.bar(Color(0.36, 0.86, 0.42), 12)
		v.add_child(hb)
		_friends.append([r, hb])
	if team.is_empty():
		return
	_party.add_child(UIKit.outlined("TEAM", 28, Color(0.5, 1.0, 0.6)))
	for a in team:
		var p := UIKit.pad(UIKit.panel(UIKit.NIGHT), 16, 8)
		p.custom_minimum_size = Vector2(290, 0)
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_party.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		p.add_child(v)
		v.add_child(UIKit.label("%s   LV %d" % [a.hero_name, a.level], 23, Color(1, 1, 1)))
		v.add_child(UIKit.label("%s  ·  %s" % [Game.POWER_SETS[a.power]["name"], a.group_name], 17, a.color, false))


## Your sidekick: who they are, how close you are, and when you can throw them again.
func _side_panel() -> void:
	_side_bar = null
	var d := Rpg.sidekick
	if d.is_empty():
		return
	var p := UIKit.pad(UIKit.panel(UIKit.NIGHT), 16, 8)
	p.custom_minimum_size = Vector2(290, 0)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_party.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	p.add_child(v)
	v.add_child(UIKit.label(String(d["name"]).to_upper(), 23, UIKit.GOLD))
	_side_line = UIKit.label("", 17, Color(1, 1, 1), false)
	v.add_child(_side_line)
	_side_bar = UIKit.bar(UIKit.GOLD, 10)
	v.add_child(_side_bar)


## The first time you meet.
func meet_sidekick() -> void:
	var d := Rpg.sidekick
	if d.is_empty() or int(d["met"]) > 0:
		return
	d["met"] = 1
	Rpg._dirty = true
	_pop("MEET %s!" % String(d["name"]).to_upper())
	show_caption("Your new sidekick is %s. %s Power: %s. Problem: %s %s" % [SidekickRoll.size_word(d["feet"]), d["origin"], SidekickRoll.POWERS[d["power"]]["name"], SidekickRoll.HABITS[d["habit"]]["text"], Game.say("Press T to throw them at something.", "Tap THROW to throw them at something.")], 11.0)


func _build_hint(root: Control) -> void:
	_hint_box = UIKit.panel(UIKit.PAPER)
	_hint_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint_box.position.y = -204
	_hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_box.visible = false
	root.add_child(_hint_box)
	_hint = UIKit.label("", 28, UIKit.VIOLET)
	_hint_box.add_child(_hint)


# --- Layout ---------------------------------------------------------------

func _center(root: Control, c: Label, offset: Vector2) -> void:
	c.set_anchors_preset(Control.PRESET_CENTER)
	c.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(c)
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH
	c.position += offset


func _build_event_bar(root: Control) -> void:
	var box := UIKit.panel(UIKit.PAPER)
	_event_box = box
	box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	box.custom_minimum_size = Vector2(620, 0)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.position.y = 18
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	box.add_child(v)
	var row := HBoxContainer.new()
	v.add_child(row)
	_event_title = UIKit.label("THE DOCKS", 40, UIKit.VIOLET)
	row.add_child(_event_title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	_event_sub = UIKit.label("", 20, UIKit.INK, false)
	_event_sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_event_sub)
	_event_bar = UIKit.bar(UIKit.GOLD, 20)
	v.add_child(_event_bar)
	_mood = UIKit.label("", 18, Color(0.35, 0.3, 0.45), false)
	v.add_child(_mood)


func _build_caption(root: Control) -> void:
	_caption_box = UIKit.panel(UIKit.GOLD)
	_caption_box.position = Vector2(28, 26)
	_caption_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_caption_box)
	_caption = UIKit.label("", 26)
	_caption_box.add_child(_caption)
	_caption_box.modulate.a = 0.0


func _build_health(root: Control) -> void:
	var box := UIKit.pad(UIKit.panel(UIKit.NIGHT), 20, 14)
	_hp_box = box
	box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.position = Vector2(26, -26)
	box.custom_minimum_size = Vector2(440, 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	box.add_child(v)
	_hp_label = UIKit.label("", 22, UIKit.GOLD)
	v.add_child(_hp_label)
	_hp_bar = UIKit.bar(Color(0.36, 0.86, 0.42), 26)
	v.add_child(_hp_bar)
	_end_bar = UIKit.bar(Color(0.35, 0.6, 1.0), 12)
	_end_bar.value = 1.0
	v.add_child(_end_bar)
	# Today's energy: when it runs out, the day is over.
	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 10)
	v.add_child(drow)
	var dl := UIKit.label("DAY", 20, Color(1.0, 0.75, 0.35))
	dl.custom_minimum_size = Vector2(58, 0)
	drow.add_child(dl)
	_day_bar = UIKit.bar(Color(1.0, 0.7, 0.25), 10)
	_day_bar.value = 1.0
	_day_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_day_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	drow.add_child(_day_bar)
	var xrow := HBoxContainer.new()
	xrow.add_theme_constant_override("separation", 10)
	v.add_child(xrow)
	_xp_label = UIKit.label("LV 1", 22, Color(1, 1, 1))
	_xp_label.custom_minimum_size = Vector2(58, 0)
	xrow.add_child(_xp_label)
	_xp_bar = UIKit.bar(UIKit.GOLD, 14)
	_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	xrow.add_child(_xp_bar)
	# City trust and the collateral bill.
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 10)
	v.add_child(trow)
	var tl := UIKit.label("TRUST", 20, Color(0.75, 0.9, 1.0))
	tl.custom_minimum_size = Vector2(58, 0)
	trow.add_child(tl)
	_trust_bar = UIKit.bar(Color(0.36, 0.86, 0.42), 12)
	_trust_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trust_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	trow.add_child(_trust_bar)
	# The numbers behind trust get their own line so the bar keeps its full width.
	_trust_label = UIKit.label("", 19, Color(0.85, 0.85, 0.95))
	_trust_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(_trust_label)


func _name_slots() -> void:
	for i in 3:
		_slots[i]["name"].text = hero.powers.slots[i]["name"]
	for i in 2:
		var nm: String = hero.powers.slots[3 + i]["name"]
		_slots[4 + i]["name"].text = nm if nm != "" else ("Pick one: I" if Game.level >= PoolPowers.slot_level(i) else "At level %d" % PoolPowers.slot_level(i))


func _build_slots(root: Control) -> void:
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	row.grow_horizontal = Control.GROW_DIRECTION_BOTH
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_slot_row = row
	row.position.y = -26
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(row)
	var keys := ["LMB", "RMB", "Q", "F", "X", "Z"]
	for i in 6:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UIKit.panel_style(UIKit.PAPER if i < 3 else (Color(0.85, 0.92, 1.0) if i == 3 else Color(0.93, 0.87, 1.0))))
		p.custom_minimum_size = Vector2(138, 92)
		row.add_child(p)
		var holder := Control.new()
		holder.custom_minimum_size = Vector2(110, 76)
		p.add_child(holder)
		var shade := ColorRect.new()
		shade.color = Color(0.11, 0.07, 0.21, 0.55)
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(shade)
		var key := UIKit.label(keys[i], 20, UIKit.RED)
		key.position = Vector2(0, -2)
		holder.add_child(key)
		var nm := UIKit.label("", 23, UIKit.INK)
		nm.position = Vector2(0, 26)
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD
		nm.custom_minimum_size = Vector2(112, 0)
		holder.add_child(nm)
		_slots.append({"panel": p, "holder": holder, "shade": shade, "key": key, "name": nm})
	# On screen the travel power goes last.
	row.move_child(_slots[3]["panel"], 5)


func _set_cooldown(slot: Dictionary, ready: float) -> void:
	var holder: Control = slot["holder"]
	var shade: ColorRect = slot["shade"]
	var h := holder.size.y + 16
	shade.position = Vector2(-14, -8)
	shade.size = Vector2(holder.size.x + 28, h * (1.0 - ready))
	(slot["panel"] as Control).modulate = Color(1, 1, 1) if ready >= 1.0 else Color(0.85, 0.85, 0.9)


func _build_prompt(root: Control) -> void:
	_prompt_box = UIKit.panel(UIKit.PAPER)
	_prompt_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_prompt_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_prompt_box.position.y = -204
	_prompt_box.custom_minimum_size = Vector2(440, 0)
	_prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_prompt_box)
	var v := VBoxContainer.new()
	_prompt_box.add_child(v)
	_prompt = UIKit.label("", 30, UIKit.VIOLET)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_prompt)
	_prompt_bar = UIKit.bar(Color(0.36, 0.86, 0.42), 16)
	v.add_child(_prompt_bar)
	_prompt_box.visible = false


func _build_repair(root: Control) -> void:
	_repair_box = UIKit.panel(UIKit.GOLD)
	_repair_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_repair_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_repair_box.position = Vector2(-28, 26)
	_repair_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_repair_box)
	_repair_label = UIKit.label("", 26)
	_repair_box.add_child(_repair_label)
	_repair_box.visible = false


func _build_crosshair(root: Control) -> void:
	_crosshair = Control.new()
	_crosshair.set_anchors_preset(Control.PRESET_CENTER)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_crosshair)
	for r in [Rect2(-12, -2, 9, 4), Rect2(3, -2, 9, 4), Rect2(-2, -12, 4, 9), Rect2(-2, 3, 4, 9)]:
		var outline := ColorRect.new()
		outline.color = UIKit.INK
		outline.position = r.position - Vector2(1.5, 1.5)
		outline.size = r.size + Vector2(3, 3)
		outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair.add_child(outline)
		var c := ColorRect.new()
		c.color = Color(1, 1, 1)
		c.position = r.position
		c.size = r.size
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_crosshair.add_child(c)


func _build_pause(root: Control) -> Control:
	var veil := ColorRect.new()
	veil.color = Color(0.05, 0.03, 0.1, 0.72)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.visible = false
	root.add_child(veil)
	var box := UIKit.pad(UIKit.panel(UIKit.PAPER), 40, 26)
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.custom_minimum_size = Vector2(620, 0)
	veil.add_child(box)
	var v: Container = VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	box.add_child(v)
	var title := UIKit.outlined("PAUSED", 80)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var help := UIKit.label(Game.say(
		"WASD move · Mouse look · Space jump (again to flip, at walls to wall-jump)\n" +
		"Shift sprint (along walls to wall-run) · Ctrl dodge roll\n" +
		"Left click basic power · Right click heavy · Q area power · Tab target\n" +
		"Powers cost endurance (blue bar) · Flying: Shift afterburner, Ctrl barrel roll\n" +
		"Careful! What YOU break costs trust until you fix it (rebuild, clear, help up)\n" +
		"F movement power · E talk or work (hold) · R radio (find trouble)\n" +
		"X, Z extra powers · 1-4 pick-me-ups · I hero sheet: role, gear, missions · G team up · T throw your sidekick\n" +
		"Esc pause · Controller supported",
		"Left thumb moves (push past the ring to sprint) · Drag on the right to look\n" +
		"You can drag from a power button too, to aim while you shoot\n" +
		"JUMP again in the air to flip, and at walls to wall-jump · Tap the top bar for the radio\n" +
		"Tap your health for your role, gear and missions\n" +
		"Careful! What YOU break costs trust until you fix it"), 20 if not Game.touch else 25, UIKit.INK, false)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(help)
	var resume := UIKit.button("RESUME")
	resume.pressed.connect(toggle_pause)
	v.add_child(resume)
	_resume = resume
	if Game.touch:
		# Two columns of buttons big enough for thumbs.
		var g := GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 18)
		g.add_theme_constant_override("v_separation", 18)
		v.add_child(g)
		v = g
	_gfx = UIKit.button("GRAPHICS: %s" % Gfx.NAMES[Gfx.level], Color(0.6, 0.88, 1.0))
	_gfx.pressed.connect(func() -> void: Gfx.set_level((Gfx.level + 1) % 3))
	Gfx.changed.connect(_gfx_changed)
	v.add_child(_gfx)
	for kind in ["sfx", "music"]:
		var nm: String = {"sfx": "SOUND", "music": "MUSIC"}[kind]
		var vb := UIKit.button("%s: %s" % [nm, Sound.label(kind)], Color(0.6, 0.88, 1.0))
		vb.pressed.connect(func() -> void:
			Sound.cycle(kind)
			vb.text = "%s: %s" % [nm, Sound.label(kind)])
		v.add_child(vb)
	var end := UIKit.button("GO HOME (END DAY)", UIKit.GOLD)
	end.pressed.connect(func() -> void:
		toggle_pause()
		go_home())
	v.add_child(end)
	var menu := UIKit.button("MAIN MENU", Color(1, 1, 1))
	menu.pressed.connect(_to_menu)
	v.add_child(menu)
	if not Game.touch:
		var quit := UIKit.button("QUIT GAME", Color(1, 1, 1))
		quit.pressed.connect(func() -> void: get_tree().quit())
		v.add_child(quit)
	else:
		var me := UIKit.button("HERO SHEET", UIKit.GOLD)
		me.pressed.connect(func() -> void:
			toggle_pause()
			_open_sheet()
			sheet.open())
		v.add_child(me)
		for b in v.get_children():
			(b as Button).add_theme_font_size_override("font_size", 40)
			(b as Control).custom_minimum_size = Vector2(500, 104)
		resume.custom_minimum_size.y = 120
		resume.add_theme_font_size_override("font_size", 52)
	return veil


## Menus stop the world when you play alone. In co-op the city keeps going, so they only
## take your hands off the controls.
func _freeze(on: bool) -> void:
	if Net.active:
		Net.menu = on
		get_tree().paused = false
	else:
		Net.menu = false
		get_tree().paused = on


func _frozen() -> bool:
	return get_tree().paused or Net.menu


func _gfx_changed(l: int) -> void:
	_gfx.text = "GRAPHICS: %s" % Gfx.NAMES[l]


func toggle_pause() -> void:
	Sound.play("open")
	var p := not _frozen()
	_freeze(p)
	_pause.visible = p
	if p:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Game.grab_mouse()
	if p:
		_resume.grab_focus()


func _to_menu() -> void:
	_freeze(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/title.tscn")


# --- Events ---------------------------------------------------------------

func _set_event(title: String, sub: String) -> void:
	_event_title.text = title
	_event_sub.text = sub


func _on_stage(stage: String, title: String, sub: String) -> void:
	_set_event(title, sub)
	if stage in ["event", "boss", "nemesis", "titan"]:
		Sound.play("alert")
	elif stage == "cleanup":
		Sound.play("lose" if title in ["THEY GOT AWAY", "TOO LATE"] else "win")
	match stage:
		"event":
			_event_bar.value = 0.0
			_event_bar.add_theme_stylebox_override("fill", _fill_style(UIKit.RED))
			_pop(title)
		"boss":
			_pop(title + "!")
		"nemesis":
			_pop(title + "!")
		"titan":
			_event_bar.value = 0.0
			_event_bar.add_theme_stylebox_override("fill", _fill_style(UIKit.RED))
			_pop(title + "!")
		"cleanup":
			_event_bar.value = 1.0
			_pop(title)


func show_caption(text: String, seconds := 3.5) -> void:
	_caption.text = text
	# Long lines wrap instead of running under the patrol bar.
	var wide := _caption.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x > 560.0
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wide else TextServer.AUTOWRAP_OFF
	_caption.custom_minimum_size.x = 560.0 if wide else 0.0
	_caption.size = Vector2(560.0 if wide else 0.0, 0.0)
	if pad:
		_pin(_caption_box, Control.PRESET_CENTER_TOP, Vector2(0, 252))
	else:
		_caption_box.reset_size()
		_caption_box.reset_size.call_deferred()
	_caption_box.modulate.a = 1.0
	_caption_t = seconds
	_caption_box.scale = Vector2(0.85, 0.85)
	var tw := create_tween()
	tw.tween_property(_caption_box, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _pop(text: String) -> void:
	_big.text = text
	_big.visible = true
	_big.modulate.a = 1.0
	_big.pivot_offset = _big.size * 0.5
	_big.scale = Vector2(0.4, 0.4)
	_big.rotation = -0.06
	var tw := create_tween()
	tw.tween_property(_big, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.1)
	tw.tween_property(_big, "modulate:a", 0.0, 0.3)
	tw.tween_callback(func() -> void: _big.visible = false)


func _on_health(hp: float, max_hp: float) -> void:
	var prev := _hp_bar.value
	_hp_bar.value = hp / max_hp
	if _hp_bar.value < prev - 0.01:
		_hurt.color.a = 0.28


func _on_xp(xp: int, level: int, needed: int) -> void:
	_xp_bar.value = float(xp) / maxf(1.0, needed)
	_xp_label.text = "LV %d" % level
	_xp_bar.add_theme_stylebox_override("fill", _fill_style(Color(1.0, 0.45, 0.35) if Rpg.debt > 0 else UIKit.GOLD))
	_xp_bar.tooltip_text = "%d / %d XP" % [xp, needed]


func _on_level_up(level: int) -> void:
	_pop("LEVEL UP! LV %d" % level)
	show_caption("Level %d! More health, more damage." % level)
	if Game.needs_travel_power():
		get_tree().create_timer(1.2).timeout.connect(_offer_travel_power)


## City of Heroes style: heroes without an inherited travel power earn one early.
func _offer_travel_power() -> void:
	if not Game.needs_travel_power() or _debrief.visible:
		return
	_freeze(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var veil := ColorRect.new()
	veil.color = Color(0.05, 0.03, 0.1, 0.72)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	get_child(0).add_child(veil)
	var box := UIKit.panel(UIKit.PAPER)
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.custom_minimum_size = Vector2(900, 0)
	veil.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	box.add_child(v)
	var title := UIKit.outlined("YOU EARNED A TRAVEL POWER!", 64)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	v.add_child(grid)
	var first: Button = null
	for id in Game.TRAVEL_POWERS:
		var b := UIKit.button("%s\n%s" % [Game.MOVEMENTS[id]["name"].to_upper(), Game.MOVEMENTS[id]["hint"]], Color(0.85, 0.92, 1.0), 24)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(420, 110)
		b.pressed.connect(func() -> void:
			Game.set_movement(id)
			hero.movement = id
			_slots[3]["name"].text = Game.MOVEMENTS[id]["name"]
			_hp_label.text = Game.build_line()
			veil.queue_free()
			_freeze(false)
			Game.grab_mouse()
			show_caption("%s unlocked! %s" % [Game.MOVEMENTS[id]["name"], Game.say("Press F to use it.", "It has its own button now.")]))
		grid.add_child(b)
		if first == null:
			first = b
	first.grab_focus()


## The job tracker: the nearest few city jobs with distance and direction, plus any event.
func _update_jobs() -> void:
	var lines: Array[String] = []
	var st: JobSite = main.life.site
	if st:
		var way := st.waypoint()
		_repair_label.text = "%s\n%s%s" % ["SERVING TIME" if st.kind == "jail" else "INDOOR JOB", st.orders(), "\n" + _direction(way) if way != Vector3.ZERO else ""]
		return
	var d: ThreatDirector = main.director
	var ev := d.event_position()
	if ev != Vector3.ZERO:
		lines.append("⚠ %s  %s" % [_event_title.text, _direction(ev)])
	var crew := d.nearest_crew()
	if crew != Vector3.ZERO and ev == Vector3.ZERO:
		lines.append("⚔ STREET CREW  %s" % _direction(crew))
	var dr: SiteDoor = main.life.door
	if dr and is_instance_valid(dr):
		lines.append("★ INDOOR JOB  %s" % _direction(dr.global_position))
	var near: Array[Dictionary] = main.jobs.nearest(3 if not Game.touch else 1)
	for jb in near:
		lines.append("%s  %s" % [CityJobs.title(jb["type"], int(jb["steps"])), _direction(jb["pos"])])
	if near.is_empty() and ev == Vector3.ZERO:
		lines.append(Game.say("All quiet. Explore, or press R.", "All quiet. Explore, or tap the top bar."))
	_repair_label.text = "CITY JOBS (%d)\n%s" % [main.jobs.jobs.size(), "\n".join(lines)]
	_mood.text = main.pulse.line() if main.get("pulse") else ""


func _direction(p: Vector3) -> String:
	var to := p - hero.global_position
	to.y = 0.0
	var dist := int(to.length())
	if dist < 6:
		return "HERE"
	var cam_fwd := -hero.camera.global_transform.basis.z
	var ang := wrapf(atan2(to.x, to.z) - atan2(cam_fwd.x, cam_fwd.z), -PI, PI)
	var arrows := ["↑", "↖", "←", "↙", "↓", "↘", "→", "↗"]
	var idx := int(round(ang / (PI / 4.0))) % 8
	return "%d m %s" % [dist, arrows[(idx + 8) % 8]]


func _on_repair_progress(done: int, total: int, time_left: float) -> void:
	_event_bar.value = float(done) / maxf(1.0, total)
	var t := maxi(0, int(ceil(time_left)))
	_repair_label.text = "REPAIR  %d:%02d\nCity restored %d%%\nEnter: finish early" % [t / 60, t % 60, int(100.0 * done / maxf(1.0, total))]


## Turns "E: TALK TO DOTTIE" into a button that says TALK.
func _offer(h: String) -> void:
	var on := _prompt_box.visible and _prompt.text != "" and _work != ""
	if on:
		pad.use_text = _work
		pad.use_action = "interact"
	elif h != "":
		pad.use_action = "team" if h.begins_with("G:") else "interact"
		var words := h.substr(3).split(" ")
		pad.use_text = {"GO": "GO IN", "TEAM": "TEAM UP", "WALK": "LEAVE"}.get(words[0], words[0])
	else:
		pad.use_text = ""


var _work := ""


func _on_prompt(text: String, fraction: float) -> void:
	_work = ""
	if Game.touch and text.begins_with("HOLD E: "):
		text = text.substr(8)
		_work = "HOLD"
	_prompt_box.visible = text != ""
	_prompt.text = text
	_prompt_bar.value = fraction


## The day is over: the news is written, the screen fades, and you're back at your base.
func go_home() -> void:
	if _going_home:
		return
	_going_home = true
	if main.life.site:
		main.life.site.leave()
	Game.end_day(main.district.district_name, main.jobs.done_count)
	_freeze(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var fade := ColorRect.new()
	fade.color = Color(0.03, 0.02, 0.08, 0.0)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	get_child(0).add_child(fade)
	var tw := fade.create_tween()
	tw.tween_property(fade, "color:a", 1.0, 0.9)
	tw.tween_callback(func() -> void: get_tree().change_scene_to_file("res://scenes/base.tscn"))


func show_debrief() -> void:
	_repair_box.visible = false
	_prompt_box.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_freeze(true)
	_debrief.visible = true
	for c in _debrief.get_children():
		c.queue_free()
	var veil := ColorRect.new()
	veil.color = Color(0.05, 0.03, 0.1, 0.78)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_debrief.add_child(veil)
	var box := UIKit.panel(UIKit.PAPER)
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.custom_minimum_size = Vector2(760, 0)
	_debrief.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	box.add_child(v)
	var title := UIKit.outlined("PATROL REPORT", 84)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var s := Game.stats
	var lines := [
		["Villain K.O.s", str(s.get("kos", 0))],
		["Damage dealt", str(s.get("damage", 0))],
		["Damage YOU caused", Game.money(int(s.get("collateral", 0)))],
		["Your damage fixed", Game.money(int(s.get("repaired", 0)))],
		["Still owed", Game.money(Game.owed)],
		["Residents YOU hurt", str(s.get("residents_hurt", 0))],
		["Volunteers fixed", str(s.get("volunteer_fixes", 0))],
		["Biggest wreck", WreckMeter.commas(int(s.get("biggest_wreck", 0)))],
		["City trust", "%d%%" % int(round(Game.trust))],
		["Floors knocked down", str(s.get("floors_lost", 0))],
		["Floors rebuilt", str(s.get("floors_rebuilt", 0))],
		["Wrecks cleared", str(s.get("cleared", 0))],
		["Street fixes", str(s.get("props_fixed", 0))],
		["Residents rescued", str(s.get("rescued", 0))],
		["Residents helped", str(s.get("helped", 0))],
		["Fires put out", str(s.get("fires_out", 0))],
		["Shelter visits", str(s.get("served", 0))],
		["City jobs done", str(main.jobs.done_count)],
		["Titans downed", str(s.get("titan_kills", 0))],
		["Eaten by titans", str(s.get("eaten", 0))],
		["XP earned", "+%d" % s.get("xp", 0)],
		["Hero level", "LV %d" % Game.level],
	]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	v.add_child(grid)
	for line in lines:
		var a := UIKit.label(line[0], 24, UIKit.INK, false)
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(a)
		grid.add_child(UIKit.label(line[1], 30, UIKit.VIOLET))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	var next := UIKit.button("CITY MAP")
	next.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next.pressed.connect(func() -> void:
		_freeze(false)
		get_tree().change_scene_to_file("res://scenes/city_map.tscn"))
	row.add_child(next)
	var again := UIKit.button("KEEP PATROLLING", Color(1, 1, 1))
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	again.pressed.connect(func() -> void:
		_debrief.visible = false
		_freeze(false)
		Game.grab_mouse())
	row.add_child(again)
	var menu := UIKit.button("MENU", Color(1, 1, 1))
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu.pressed.connect(_to_menu)
	row.add_child(menu)
	next.grab_focus()


func _restart() -> void:
	_freeze(false)
	get_tree().reload_current_scene()
