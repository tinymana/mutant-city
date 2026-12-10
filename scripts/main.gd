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
	volunteers = Volunteers.new()
	volunteers.name = "Volunteers"
	volunteers.jobs = jobs
	volunteers.district = district
	volunteers.hero = hero
	add_child(volunteers)
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.bind(self)
	district.floors_lost.connect(func(n: int) -> void: director.threat = minf(100.0, director.threat + n))
	jobs.job_done.connect(func(t: String, _xp: int) -> void:
		director.threat = maxf(0.0, director.threat - 2.0))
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
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.86, 0.74)
	sun.light_energy = 1.25
	sun.rotation_degrees = Vector3(-38, -35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	add_child(sun)
