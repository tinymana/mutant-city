extends Node
## Graphics quality: LOW, MEDIUM or HIGH, saved between sessions. Starts on HIGH and steps
## itself down if the game can't keep a smooth frame rate, until you pick one yourself in
## the pause menu.

signal changed(level: int)

const NAMES := ["LOW", "MEDIUM", "HIGH"]
## 3D is drawn at most this many lines tall, then sharpened up to the screen (Retina
## screens have far more pixels than a game needs to draw).
const LINES := [800, 1080, 1440]

var level := 2
## True until the player chooses: only then may the game change it.
var auto := true
var file := "user://settings.cfg"
var _slow := 0.0
var _settle := 6.0
var _env: Environment
var _sun: DirectionalLight3D


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var c := ConfigFile.new()
	if c.load(file) == OK:
		level = clampi(int(c.get_value("graphics", "level", 2)), 0, 2)
		auto = bool(c.get_value("graphics", "auto", true))
	get_viewport().size_changed.connect(_scale)
	_scale()


func use(env: Environment, sun: DirectionalLight3D) -> void:
	_env = env
	_sun = sun
	_settle = 6.0
	_slow = 0.0
	apply()


func set_level(l: int, by_player := true) -> void:
	level = clampi(l, 0, 2)
	if by_player:
		auto = false
	if Game.day_ends:
		var c := ConfigFile.new()
		c.load(file)
		c.set_value("graphics", "level", level)
		c.set_value("graphics", "auto", auto)
		c.save(file)
	apply()
	_scale()
	changed.emit(level)


func lights() -> bool:
	return level >= 1


func apply() -> void:
	if _env == null:
		return
	_env.ssao_enabled = level >= 1
	_env.ssao_radius = 1.6
	_env.ssao_intensity = 2.2
	_env.ssao_light_affect = 0.25
	_env.ssr_enabled = level >= 2
	_env.ssr_max_steps = 48
	_env.volumetric_fog_enabled = level >= 2
	_env.volumetric_fog_density = 0.006
	_env.volumetric_fog_albedo = Color(0.75, 0.6, 0.85)
	_env.volumetric_fog_length = 110.0
	_env.volumetric_fog_ambient_inject = 0.15
	_env.volumetric_fog_sky_affect = 0.0
	if is_instance_valid(_sun):
		_sun.directional_shadow_max_distance = [70.0, 130.0, 170.0][level]
		_sun.shadow_blur = 0.7


func _scale() -> void:
	var vp := get_viewport()
	var h := float(DisplayServer.window_get_size().y)
	var s := clampf(float(LINES[level]) / maxf(h, 1.0), 0.45, 1.0)
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR if s < 0.99 else Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = s
	vp.msaa_3d = Viewport.MSAA_4X if level == 2 else Viewport.MSAA_2X


## Watches the frame rate while you play: under 40 for four seconds steps quality down.
func _process(delta: float) -> void:
	if not auto or level == 0 or not Game.day_ends or get_tree().paused or not is_instance_valid(_sun) or not _sun.is_inside_tree():
		return
	_settle -= delta
	if _settle > 0.0:
		return
	_slow = _slow + delta if Engine.get_frames_per_second() < 40.0 else maxf(0.0, _slow - delta * 2.0)
	if _slow > 4.0:
		_slow = 0.0
		_settle = 6.0
		set_level(level - 1, false)
		Rpg.feed.emit("Graphics set to %s to keep things smooth (change it in the pause menu)." % NAMES[level], Color(0.8, 0.8, 0.9))
