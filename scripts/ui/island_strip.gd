class_name IslandStrip
extends Control
## The island at a glance: five districts from north to south, you, your friends, and
## where the trouble is.

const ROW := 40.0
const WIDE := 36.0

var main: Node
var _t := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(240, ROW * 5 + 10)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = 0.1
		queue_redraw()


func _spot(p: Vector3) -> Vector2:
	return Vector2(5.0 + clampf(p.x / City.WIDE + 0.5, 0.06, 0.94) * WIDE, 5.0 + clampf(p.z / (City.DEEP * 5.0) + 0.5, 0.01, 0.99) * ROW * 5.0)


func _dot(p: Vector2, r: float, c: Color) -> void:
	draw_circle(p, r + 2.0, Comic.INK)
	draw_circle(p, r, c)


func _draw() -> void:
	if main == null or not is_instance_valid(main) or main.get("city") == null or main.hero == null:
		return
	var here: String = main.city.active.style_id
	draw_rect(Rect2(0, 0, WIDE + 10.0, ROW * 5 + 10.0), Comic.INK)
	for i in City.ORDER.size():
		var st := Island.style(City.ORDER[i])
		var on: bool = City.ORDER[i] == here
		var c: Color = st["color"]
		draw_rect(Rect2(5, 5 + i * ROW, WIDE, ROW - 2.0), c if on else c.darkened(0.55))
		var f := Comic.font()
		var at := Vector2(WIDE + 20.0, 5 + i * ROW + ROW * 0.5 + 5.0)
		var words: String = String(st["name"]).to_upper()
		draw_string_outline(f, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 24 if on else 20, 6, Comic.INK)
		draw_string(f, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 24 if on else 20, c.lightened(0.3) if on else Color(0.8, 0.78, 0.88))
	var trouble: Vector3 = main.director.event_position()
	if trouble != Vector3.ZERO:
		_dot(_spot(trouble), 4.0, Color(1.0, 0.25, 0.2))
	if main.life.door and is_instance_valid(main.life.door):
		_dot(_spot(main.life.door.global_position), 3.5, Color(1.0, 0.8, 0.2))
	for id in Net.remotes:
		var r: RemoteHero = Net.remote(id)
		if r and r.global_position.x < 2000.0:
			_dot(_spot(r.global_position), 4.0, Color(0.5, 1.0, 0.6))
	var h: Hero = main.hero
	if h.global_position.x < 2000.0:
		# You: an arrow pointing where you're looking.
		var p := _spot(h.global_position)
		var look := -h.camera.global_transform.basis.z
		var d := Vector2(look.x, look.z).normalized()
		var side := d.orthogonal()
		for k in [[9.5, Comic.INK], [6.5, Color.WHITE]]:
			draw_colored_polygon(PackedVector2Array([p + d * k[0], p - d * k[0] * 0.7 + side * k[0] * 0.75, p - d * k[0] * 0.7 - side * k[0] * 0.75]), k[1])
