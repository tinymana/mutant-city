extends Node3D
## The game scene: dusk lighting, a procedural district, the hero, the Threat Director,
## city jobs and the HUD. You patrol the district, help and repair, and every so often an
## event erupts (a mugging, a gang raid, Big Mo, a titan). End the patrol from the pause menu.

var district: District
var hero: Hero
var director: ThreatDirector
var volunteers: Volunteers
var jobs: CityJobs
var hud: Hud
var life: CityLife
var _sky: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _env: Environment
var _spent := false


func _ready() -> void:
	Game.reset_stats()
	if Game.district_seed == 0:
		Game.new_district()
	_environment()
	district = District.new()
	district.name = "District"
	add_child(district)
	district.generate(Island.seed_for(Game.district_style, Game.district_seed), Game.district_style)
	hero = Hero.new()
	hero.name = "Hero"
	hero.position = district.hero_spawn
	add_child(hero)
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
	if district.traffic:
		district.traffic.jammed.connect(jobs.add_traffic_job)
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
	district.floors_lost.connect(func(n: int) -> void: director.threat = minf(100.0, director.threat + n))
	jobs.job_done.connect(func(t: String, _xp: int) -> void:
		director.threat = maxf(0.0, director.threat - 2.0))
	director.event_ended.connect(func(_kind: String, won: bool) -> void:
		Game.bump("events_won" if won else "events_lost"))
	if Game.mode == "titan":
		hero.arm.spring_length = 9.0
		director.start_titan()
	else:
		director.start()


func _environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.24, 0.17, 0.46)
	mat.sky_horizon_color = Color(0.98, 0.58, 0.55)
	mat.sky_curve = 0.12
	mat.ground_horizon_color = Color(0.6, 0.42, 0.55)
	mat.ground_bottom_color = Color(0.12, 0.08, 0.18)
	mat.sun_angle_max = 12.0
	sky.sky_material = mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.36, 0.6)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.45, 0.66)
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.0
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_bloom = 0.05
	_sky = mat
	_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.86, 0.74)
	sun.light_energy = 1.25
	sun.rotation_degrees = Vector3(-38, -35, 0)
	_sun = sun
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	add_child(sun)


## Evening falls as your hero runs out of energy for the day; when it's gone, you go home.
func _process(_delta: float) -> void:
	if hero == null or _sky == null:
		return
	var f := clampf(1.0 - hero.day_energy / 100.0, 0.0, 1.0)
	f = f * f
	_sky.sky_top_color = Color(0.24, 0.17, 0.46).lerp(Color(0.07, 0.06, 0.2), f)
	_sky.sky_horizon_color = Color(0.98, 0.58, 0.55).lerp(Color(0.85, 0.35, 0.3), f)
	_sun.light_energy = lerpf(1.25, 0.55, f)
	_sun.light_color = Color(1.0, 0.86, 0.74).lerp(Color(1.0, 0.6, 0.45), f)
	_env.ambient_light_energy = lerpf(0.5, 0.36, f)
	if hero.day_energy <= 0.0 and not _spent and Game.mode != "titan" and Game.day_ends:
		_spent = true
		hud.show_caption("You're spent. Time to head home…")
		get_tree().create_timer(2.5).timeout.connect(hud.go_home)
