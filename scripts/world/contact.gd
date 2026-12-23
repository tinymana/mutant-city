class_name Contact
extends Node3D
## Someone who knows someone: a named resident with missions for you. They stand in the
## plaza and on street corners with a "!" over their head (a gold star for the story).

const REACH := 3.6

var contact_name := ""
var job := ""
var hello := ""
var avatar: Avatar
var _mark: Label3D
var _name: Label3D
var _t := 0.0
var _look_t := 0.0


func setup(entry: Array, outfits: Array) -> void:
	contact_name = entry[0]
	job = entry[1]
	hello = entry[2]
	add_to_group("contacts")
	# The same face every visit.
	var r := RandomNumberGenerator.new()
	r.seed = hash(contact_name)
	avatar = Avatar.new()
	add_child(avatar)
	avatar.build(entry[3], Avatar.random_civilian_look(r, entry[3], outfits))
	avatar.play("idle", 0.0)
	_mark = _label(150, 3.05)
	_name = _label(46, 2.35)
	_name.text = "%s\n%s" % [contact_name, job]
	refresh_mark()


func _label(size: int, y: float) -> Label3D:
	var l := Label3D.new()
	l.font = Comic.font()
	l.font_size = size
	l.outline_size = int(size * 0.25)
	l.outline_modulate = Comic.INK
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.008
	l.position.y = y
	add_child(l)
	return l


func refresh_mark() -> void:
	var story := false
	for o in Rpg.offers_for(contact_name):
		if o["story"]:
			story = true
	_mark.text = "★" if story else "!"
	_mark.modulate = Color(1.0, 0.8, 0.15) if story else Color(0.45, 0.85, 1.0)
	_mark.no_depth_test = story


func _process(delta: float) -> void:
	_t += delta
	_mark.position.y = 3.05 + sin(_t * 3.0) * 0.1
	_look_t -= delta
	if _look_t > 0.0:
		return
	_look_t = 0.3
	var hero := get_tree().get_first_node_in_group("heroes") as Node3D
	if hero and hero.global_position.distance_to(global_position) < 9.0:
		var to := hero.global_position - global_position
		var tw := create_tween()
		tw.tween_property(avatar, "rotation:y", avatar.rotation.y + angle_difference(avatar.rotation.y, atan2(to.x, to.z)), 0.25)
		avatar.look_at_point(hero.global_position + Vector3.UP * 1.6, 0.0, 0.8)
	else:
		avatar.look_at_point(global_position, 0.0, 0.0)
