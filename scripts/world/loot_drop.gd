class_name LootDrop
extends Node3D
## Loot an enemy dropped: a spinning crate in a beam of its rarity's color. Walk or fly near
## it and it zips to you. Left alone for a while, it's sent to your bag anyway.

const PULL := 7.0
const LIFE := 45.0

var item: Dictionary = {}
var _t := 0.0
var _vel := Vector3.ZERO
var _box: MeshInstance3D
var _floor := 0.0
var _taken := false


static func spawn(from: Node3D, it: Dictionary) -> LootDrop:
	var l := LootDrop.new()
	l.item = it
	var scene := from.get_tree().current_scene
	if scene == null:
		return null
	scene.add_child(l)
	l.global_position = from.global_position + Vector3.UP * 1.2
	var hit := Combat.ray(from, l.global_position, l.global_position + Vector3.DOWN * 60.0, Combat.WORLD)
	l._floor = (hit["position"] as Vector3).y if not hit.is_empty() else 0.0
	l._vel = Vector3(randf_range(-2.5, 2.5), 6.0, randf_range(-2.5, 2.5))
	return l


func _ready() -> void:
	add_to_group("loot")
	var r: Dictionary = Rpg.RARITY[item["rarity"]]
	var c: Color = r["color"]
	_box = Comic.box(self, Vector3.ONE * 0.5, c, Vector3.ZERO)
	var tier := Rpg.RARITY_ORDER.find(item["rarity"])
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.06 + tier * 0.03
	cm.bottom_radius = 0.12 + tier * 0.05
	cm.height = 3.0 + tier * 2.5
	cm.radial_segments = 8
	beam.mesh = cm
	beam.material_override = Comic.glow_material(Color(c.r, c.g, c.b, 0.45))
	beam.position.y = cm.height * 0.5
	add_child(beam)


func _physics_process(delta: float) -> void:
	_t += delta
	_box.rotation += Vector3(0.8, 2.4, 0.0) * delta
	var hero := get_tree().get_first_node_in_group("heroes") as Hero
	if hero and _t > 0.5 and (hero.global_position.distance_to(global_position) < PULL or _t > LIFE):
		var to := hero.global_position + Vector3.UP - global_position
		if to.length() < 1.2 or _t > LIFE:
			_take()
			return
		global_position += to.normalized() * minf(to.length(), (14.0 + _t * 4.0) * delta)
		return
	_vel.y -= 18.0 * delta
	global_position += _vel * delta
	if global_position.y < _floor + 0.45:
		global_position.y = _floor + 0.45
		_vel = Vector3.ZERO


func _take() -> void:
	if _taken:
		return
	_taken = true
	var r: Dictionary = Rpg.RARITY[item["rarity"]]
	Comic.burst(get_tree(), global_position, r["color"], 14, 4.0, 0.3, 0.4)
	if item["rarity"] != "common":
		Comic.sfx(get_tree(), global_position + Vector3.UP * 1.5, String(r["name"]).to_upper() + "!", r["color"], 90)
	Rpg.give_item(item)
	queue_free()
