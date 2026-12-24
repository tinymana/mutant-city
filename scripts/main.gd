extends Node3D
## The game scene: dusk lighting, a procedural district, the hero, the Threat Director,
## city jobs and the HUD. You patrol the district, help and repair, and every so often an
## event erupts (a mugging, a gang raid, Big Mo, a titan). End the patrol from the pause menu.

## The island, and the part of it you're in right now.
var city: City
var district: District
var hero: Hero
var director: ThreatDirector
var volunteers: Volunteers
var jobs: CityJobs
var hud: Hud
var life: CityLife
var pulse: CityPulse
var _sky: ShaderMaterial
var _sun: DirectionalLight3D
var _env: Environment
var _spent := false
var _dusk := -1.0


func _ready() -> void:
	if Game.career.is_empty():
		Game.load_career()
	Game.reset_stats()
	if Game.district_seed == 0:
		Game.new_district()
	_environment()
	city = City.new()
	city.name = "City"
	add_child(city)
	city.setup(Game.district_seed, Game.district_style)
	district = city.active
	hero = Hero.new()
	hero.name = "Hero"
	hero.position = district.hero_spawn
	add_child(hero)
	city.hero = hero
	director = ThreatDirector.new()
	director.name = "ThreatDirector"
	director.hero = hero
	director.district = district
	add_child(director)
	jobs = CityJobs.new()
	jobs.name = "CityJobs"
	jobs.hero = hero
	jobs.district = district
	add_child(jobs)
	director.jobs = jobs
	volunteers = Volunteers.new()
	volunteers.name = "Volunteers"
	volunteers.jobs = jobs
	volunteers.district = district
	volunteers.hero = hero
	add_child(volunteers)
	life = CityLife.new()
	life.name = "CityLife"
	life.district = district
	life.hero = hero
	life.jobs = jobs
	add_child(life)
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.bind(self)
	life.start()
	pulse = CityPulse.new()
	pulse.name = "CityPulse"
	pulse.district = district
	pulse.hero = hero
	pulse.jobs = jobs
	pulse.director = director
	add_child(pulse)
	_meet(district)
	pulse.start()
	city.arrived.connect(_meet)
	city.leaving.connect(_let_go)
	city.entered.connect(_enter)
	jobs.job_done.connect(func(t: String, _xp: int) -> void:
		director.threat = maxf(0.0, director.threat - 2.0))
	director.event_ended.connect(func(_kind: String, won: bool) -> void:
		Game.bump("events_won" if won else "events_lost"))
	Net.enter(self)
	if Net.client():
		director.stage = "patrol"
		director.stage_changed.emit("patrol", "PATROL · " + district.district_name.to_upper(), "In a friend's city")
	elif Game.mode == "titan" and not Net.active:
		hero.arm.spring_length = 9.0
		director.start_titan()
	else:
		director.start()
		if Game.mode == "invasion" and not Net.active:
			get_tree().create_timer(4.0).timeout.connect(func() -> void:
				if director.stage == "patrol":
					director.begin_event("invasion"))
		if YearBook.jailed():
			life.go_to_jail()
		elif int(Game.career.get("probation", 0)) > 0:
			get_tree().create_timer(9.0).timeout.connect(func() -> void: hud.show_caption("You're on probation for %d more month%s. Everything you break costs 25%% extra." % [int(Game.career["probation"]), "" if int(Game.career["probation"]) == 1 else "s"], 7.0))


## A district finished building nearby: fill it with people who know you.
func _meet(d: District) -> void:
	d.floors_lost.connect(func(n: int) -> void: director.threat = minf(100.0, director.threat + n))
	d.traffic.jammed.connect(jobs.add_traffic_job)
	life.move_in(d)
	if int(Game.career.get("statue", 0)) > 0:
		Statue.put(d, hero.avatar.look, Game.build.get("gender", "male"), int(Game.career["statue"]))
	pulse.move_in(d)


## One is being packed away: nobody may hold on to anything in it.
func _let_go(d: District) -> void:
	pulse.move_out(d)
	jobs.move_out(d)
	life.move_out(d)
	director.move_out(d)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Enemy and e.district == d:
			e.district = district


## You crossed the street into somewhere else.
func _enter(d: District) -> void:
	pulse.leave()
	district = d
	director.district = d
	jobs.district = d
	life.district = d
	volunteers.district = d
	pulse.enter(d)
	jobs.move_in()
	life.settle(d)
	director.settle()
	if is_instance_valid(director.titan):
		director.titan.district = d
	hud.welcome(d)


func _environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var mat := Comic.scenery("sky")
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.sky_material = mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.44, 0.4, 0.72)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 4.0
	env.tonemap_exposure = 1.25
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.18
	env.adjustment_contrast = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.6, 0.38, 0.62)
	env.fog_density = 0.0022
	env.fog_sun_scatter = 0.12
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.75
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.95
	_sky = mat
	_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.82, 0.66)
	sun.light_energy = 1.35
	sun.rotation_degrees = Vector3(-38, -35, 0)
	_sun = sun
	sun.shadow_enabled = true
	add_child(sun)
	Gfx.use(env, sun)


## Evening falls as your hero runs out of energy for the day; when it's gone, you go home.
func _process(_delta: float) -> void:
	if hero == null or _sky == null:
		return
	var f := clampf(1.0 - hero.day_energy / 100.0, 0.0, 1.0)
	f = f * f
	# Only touch the sky when it has visibly moved: each change re-renders its reflections.
	if absf(f - _dusk) > 0.01:
		_dusk = f
		_sky.set_shader_parameter("top_color", Color(0.16, 0.12, 0.42).lerp(Color(0.03, 0.03, 0.14), f))
		_sky.set_shader_parameter("mid_color", Color(0.62, 0.32, 0.6).lerp(Color(0.16, 0.12, 0.36), f))
		_sky.set_shader_parameter("horizon_color", Color(1.0, 0.56, 0.42).lerp(Color(0.62, 0.24, 0.34), f))
		_sky.set_shader_parameter("cloud_color", Color(0.42, 0.26, 0.52).lerp(Color(0.12, 0.1, 0.26), f))
		_sky.set_shader_parameter("cloud_lit", Color(1.0, 0.6, 0.5).lerp(Color(0.42, 0.24, 0.42), f))
		_sky.set_shader_parameter("night", f)
		_env.fog_light_color = Color(0.6, 0.38, 0.62).lerp(Color(0.2, 0.15, 0.36), f)
	_sun.light_energy = lerpf(1.35, 0.5, f)
	_sun.light_color = Color(1.0, 0.82, 0.66).lerp(Color(0.62, 0.62, 1.0), f)
	_env.ambient_light_energy = lerpf(0.55, 0.45, f)
	if hero.day_energy <= 0.0 and not _spent and Game.mode != "titan" and Game.day_ends:
		_spent = true
		hud.show_caption("You're spent. Time to head home…")
		get_tree().create_timer(2.5).timeout.connect(hud.go_home)


func _exit_tree() -> void:
	if Net.main == self:
		Net.exit_city()
