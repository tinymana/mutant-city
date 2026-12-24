extends Node
## Every sound and song. Most effects come free: the comic words that pop up in the world
## ("KRUNCH!") each have a matching sound. Music follows what's going on.
## The files are made by tools/make_audio.py.

const WORDS := {
	"boom1": ["KA-BOOM", "KA-BOOOM", "BOOM", "BA-DOOM", "GAS TANK", "KA-BLAM"],
	"boom2": ["KA-THOOM", "KA-THOOOOM", "KRA-THOOOOOM", "KRA-KOOM", "KRAKOOM", "KA-VOOM"],
	"crumble": ["CRUMBLE", "KRAK", "KRUNCH", "CHUNK", "CRUNCH", "SMASH", "KA-RUNCH"],
	"crash": ["KRASH", "KA-CHUNK", "KLANG"],
	"clang": ["CLANG", "CLANK", "KLUNK", "CLONK", "BONK", "THUNK"],
	"glass": ["KRSSH"],
	"water": ["SPLOOSH", "SPA-LOOOSH", "FSSSSH"],
	"creak": ["KREEEK", "KREEEAK", "TIMBERRR"],
	"land_big": ["THOOM", "WHUMP"],
	"teleport": ["BAMF"],
	"leap": ["WHOOSH", "WHOOOSH", "BOING"],
	"sonicboom": ["ZOOM", "SURGE"],
	"gravity": ["VWOOOOOOSH", "VWOOOOM"],
	"fire_cone": ["FWOOOM"],
	"zap": ["FRZZZT", "BZZZT"],
	"hammer": ["TAP TAP"],
	"fixed": ["GOOD AS NEW", "VOLUNTEERS FIXED IT", "TRAFFIC CLEARED", "SMOOTH", "WE'RE OPEN", "ALL BETTER", "SAVED"],
	"cheer": ["THANK YOU", "OUR HERO", "IT'S A HERO", "LOOKING GOOD"],
	"oof": ["OW", "OOF", "AAARGH", "HRRNGH", "MY BACK", "HEAVE", "HEAVE-HO"],
	"punch_big": ["K.O.", "WHAM", "KNOCKOUT", "WEAK SPOT"],
	"siren": ["WEE-OO! WEE-OO"],
	"horn": ["HONK", "HONK! HONK", "BEEP BEEP", "BEEEP"],
	"screech": ["SCREEECH"],
	"bark": ["WOOF", "BORK", "ARF ARF"],
	"flap": ["FLAP FLAP FLAP"],
	"roar": ["SKRRRAAAONK", "RRRAAAGH", "RRRAAAAAWNK", "GRAAAWWRR", "HRRRAAK"],
	"stomp": ["RRUMBLE…", "DOOM"],
	"deny": ["LOW ENDURANCE", "ALMOST"],
	"dash": ["DODGED"],
	"stamp": ["LOOK WHAT YOU DID", "SAW THAT COMING", "REPOSSESSED"],
	"win": ["FOILED"],
	"shield": ["COVERED", "HELD"],
	"alert": ["RED HAND", "GET 'IM", "HEY"],
	"pickup": ["BACK IN IT"],
	"gulp": [],
}
## How many versions some sounds have (one is picked each time).
const MANY := {"crumble": 3, "punch": 3, "glass": 2, "step": 4, "oof": 3, "boom": 2}
## Quieter or louder than normal, in decibels.
const TRIM := {"step": -17.0, "punch": -5.0, "crumble": -4.0, "flap": -12.0, "bark": -8.0, "click": -10.0, "open": -9.0, "coin": -9.0,
	"cheer": -8.0, "siren": -7.0, "horn": -13.0, "clang": -8.0, "swing": -14.0, "jump": -12.0, "land": -9.0, "land_big": -3.0, "dash": -8.0,
	"collapse": 3.0, "boom1": 1.0, "boom2": 2.0, "sonicboom": 0.0, "roar": 4.0, "stomp": 1.0, "deny": -9.0, "hammer": -8.0, "pickup": -8.0,
	"loot": -6.0, "fixed": -7.0, "oof": -7.0, "screech": -10.0, "glass": -7.0, "creak": -6.0, "stamp": -4.0, "beep": -6.0}
const VOICES := 26

var file := "user://settings.cfg"
var sfx_on := 1.0
var music_on := 0.7
var _bank := {}
var _by_word := {}
var _pool: Array[AudioStreamPlayer3D] = []
var _flat: Array[AudioStreamPlayer] = []
var _last := {}
var _next := 0
var _next_flat := 0
var _music: Array[AudioStreamPlayer] = []
var _deck := 0
var song := ""
var _wind: AudioStreamPlayer
var _city: AudioStreamPlayer
var _step := 0.0
var _hero: Hero
## How many sounds have been asked for (the tests listen to this).
var played := 0
var last_name := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for b in ["Sfx", "Music"]:
		if AudioServer.get_bus_index(b) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, b)
			AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	for w in WORDS:
		for t in WORDS[w]:
			_by_word[t] = w
	for i in VOICES:
		var p := AudioStreamPlayer3D.new()
		p.bus = "Sfx"
		p.unit_size = 14.0
		p.max_distance = 170.0
		p.attenuation_filter_cutoff_hz = 9000.0
		p.panning_strength = 0.8
		add_child(p)
		_pool.append(p)
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.bus = "Sfx"
		add_child(p)
		_flat.append(p)
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Music"
		p.volume_db = -60.0
		add_child(p)
		_music.append(p)
	_wind = _loop("wind")
	_city = _loop("city")
	var c := ConfigFile.new()
	if c.load(file) == OK:
		sfx_on = clampf(float(c.get_value("sound", "sfx", 1.0)), 0.0, 1.0)
		music_on = clampf(float(c.get_value("sound", "music", 0.7)), 0.0, 1.0)
	_levels()
	Game.leveled_up.connect(func(_l: int) -> void: play("levelup"))
	Rpg.item_looted.connect(func(_i: Dictionary) -> void: play("loot"))
	Rpg.badge_earned.connect(func(_b: Dictionary) -> void: play("win", -3.0))
	Rpg.pickup_used.connect(func(id: String) -> void: play("heal" if id in ["hotdog", "coffee"] else "shield"))


func _loop(nm: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = "Sfx"
	p.volume_db = -70.0
	var s := _stream(nm) as AudioStreamOggVorbis
	if s:
		s.loop = true
		p.stream = s
	add_child(p)
	return p


func _stream(nm: String, folder := "sfx") -> AudioStream:
	var key := folder + "/" + nm
	if not _bank.has(key):
		var path := "res://assets/audio/%s.ogg" % key
		_bank[key] = load(path) if ResourceLoader.exists(path) else null
	return _bank[key]


func _levels() -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Sfx"), linear_to_db(maxf(0.0001, sfx_on)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(maxf(0.0001, music_on * 0.6)))


func set_volume(kind: String, v: float) -> void:
	if kind == "sfx":
		sfx_on = v
	else:
		music_on = v
	_levels()
	if Game.day_ends:
		var c := ConfigFile.new()
		c.load(file)
		c.set_value("sound", "sfx", sfx_on)
		c.set_value("sound", "music", music_on)
		c.save(file)


## Next notch: 100, 70, 40, off, and round again.
func cycle(kind: String) -> void:
	var v := sfx_on if kind == "sfx" else music_on
	set_volume(kind, 1.0 if v < 0.1 else (0.7 if v > 0.9 else (0.4 if v > 0.6 else 0.0)))
	play("click")


func label(kind: String) -> String:
	var v := sfx_on if kind == "sfx" else music_on
	return "OFF" if v < 0.05 else "%d%%" % int(round(v * 100))


# --- Playing ----------------------------------------------------------------------

func _pick(nm: String) -> String:
	return nm + str(randi_range(1, MANY[nm])) if MANY.has(nm) else nm


func _too_soon(nm: String, gap: float) -> bool:
	var now := Time.get_ticks_msec()
	if now - int(_last.get(nm, -9999)) < int(gap * 1000.0):
		return true
	_last[nm] = now
	return false


## A sound somewhere in the world.
func at(nm: String, pos: Vector3, db := 0.0, pitch := 1.0) -> void:
	if _too_soon(nm, 0.045):
		return
	var s := _stream(_pick(nm))
	if s == null:
		return
	played += 1
	last_name = nm
	var p := _pool[_next]
	# Prefer a free voice; otherwise take the oldest.
	for i in VOICES:
		var q := _pool[(_next + i) % VOICES]
		if not q.playing:
			p = q
			break
	_next = (_next + 1) % VOICES
	p.stream = s
	p.global_position = pos
	p.volume_db = float(TRIM.get(nm, -3.0)) + db
	p.pitch_scale = pitch * randf_range(0.93, 1.07)
	p.play()


## A sound for you alone: menus, rewards, warnings.
func play(nm: String, db := 0.0, pitch := 1.0) -> void:
	if _too_soon("ui_" + nm, 0.05):
		return
	var s := _stream(_pick(nm))
	if s == null:
		return
	played += 1
	last_name = nm
	var p := _flat[_next_flat]
	_next_flat = (_next_flat + 1) % _flat.size()
	p.stream = s
	p.volume_db = float(TRIM.get(nm, -4.0)) + db
	p.pitch_scale = pitch
	p.play()


## The sound of a comic word, if it has one.
func word(text: String, pos: Vector3) -> void:
	var k := text.rstrip("!").strip_edges()
	var nm: String = _by_word.get(k, "")
	if nm != "":
		at(nm, pos)


# --- Music and atmosphere -----------------------------------------------------------

func music(nm: String) -> void:
	if nm == song:
		return
	song = nm
	_deck = 1 - _deck
	var p := _music[_deck]
	if nm == "":
		return
	var s := _stream(nm, "music") as AudioStreamOggVorbis
	if s == null:
		return
	s.loop = true
	p.stream = s
	p.volume_db = -40.0
	p.play()


## Which song fits right now.
func _choose() -> String:
	var m := get_tree().current_scene
	if m == null or not m.get("director"):
		return "patrol" if m and m.name != "Main" else song
	if m.life and m.life.site:
		return "fight" if m.life.site.clock > 0.0 and not m.life.site.done else "indoor"
	var d: ThreatDirector = m.director
	match d.stage:
		"nemesis":
			return "nemesis"
		"titan":
			return "titan"
		"event", "boss":
			return "invasion" if d.is_invasion() else "fight"
	if d.event_kind == "titan" and d.stage != "patrol" and d.stage != "cleanup":
		return "titan"
	return "patrol"


func _process(delta: float) -> void:
	for i in 2:
		var goal := 0.0 if (i == _deck and song != "") else -60.0
		_music[i].volume_db = move_toward(_music[i].volume_db, goal, delta * (45.0 if goal == 0.0 else 28.0))
		if _music[i].playing and _music[i].volume_db <= -59.0:
			_music[i].stop()
	if Engine.get_process_frames() % 15 == 0:
		music(_choose())
	var m := get_tree().current_scene
	_hero = m.hero if m and m.get("hero") is Hero else null
	var air := -70.0
	var hum := -70.0
	if is_instance_valid(_hero) and not get_tree().paused:
		var v := _hero.velocity.length()
		air = lerpf(-46.0, -9.0, clampf((v - 9.0) / 38.0, 0.0, 1.0)) if v > 9.0 else -70.0
		_wind.pitch_scale = clampf(0.8 + v / 70.0, 0.8, 1.6)
		hum = -21.0 - clampf(_hero.global_position.y / 9.0, 0.0, 14.0) if _hero.global_position.x < 2000.0 else -70.0
		_footsteps(delta, Vector2(_hero.velocity.x, _hero.velocity.z).length())
	_fade(_wind, air, delta)
	_fade(_city, hum, delta)


func _fade(p: AudioStreamPlayer, goal: float, delta: float) -> void:
	p.volume_db = move_toward(p.volume_db, goal, delta * 60.0)
	if p.volume_db > -65.0 and not p.playing and p.stream:
		p.play()
	elif p.volume_db <= -65.0 and p.playing:
		p.stop()


func _footsteps(delta: float, speed: float) -> void:
	if not _hero.is_on_floor() or _hero.flying or _hero.tumbling or _hero.downed or speed < 1.0:
		_step = 0.12
		return
	_step -= delta
	if _step <= 0.0:
		_step = clampf(2.1 / speed, 0.1, 0.5) if speed > 3.0 else 0.52
		at("step", _hero.global_position, clampf((speed - 6.0) * 0.4, 0.0, 6.0))
