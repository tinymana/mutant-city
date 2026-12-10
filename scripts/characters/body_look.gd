class_name BodyLook
extends SkeletonModifier3D
## Turns the upper body and head toward a point, over whatever animation is playing.
## `torso` (0..1) lets the spine twist (blasting sideways while running one way); `head`
## (0..1) lets the neck and head follow on top. The turn is shared out over the spine,
## chest, neck and head so it bends naturally, and it eases in and out instead of snapping.

var target := Vector3.ZERO
var torso := 0.0
var head := 0.0

var _yaw := 0.0
var _pitch := 0.0
var _ids := {}
var _ready_axes := false
var _F := Vector3.BACK
var _R := Vector3.LEFT

const TORSO_YAW := 1.05
const HEAD_YAW := 1.15
const TORSO_BONES := [["Spine", 0.25], ["Chest", 0.3], ["UpperChest", 0.45]]
const HEAD_BONES := [["Neck", 0.4], ["Head", 0.6]]


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if not _ready_axes and not _axes(sk):
		return
	var want_yaw := 0.0
	var want_pitch := 0.0
	if torso + head > 0.001:
		var p := sk.global_transform.affine_inverse() * target
		var hb: int = _ids.get("Head", -1)
		var origin := sk.get_bone_global_pose(hb).origin if hb >= 0 else Vector3.UP * 1.5
		var d := p - origin
		if d.length() > 0.05:
			d = d.normalized()
			var hd := Vector3(d.x, 0.0, d.z)
			if hd.length() > 0.01:
				hd = hd.normalized()
				want_yaw = atan2(_F.cross(hd).dot(Vector3.UP), _F.dot(hd))
			want_pitch = asin(clampf(d.y, -1.0, 1.0))
		var lim := TORSO_YAW * torso + HEAD_YAW * head
		# Something right behind you: don't wrench the neck round, just look over a shoulder.
		if absf(want_yaw) > lim + 0.6:
			want_yaw = signf(want_yaw) * lim * 0.5
		want_yaw = clampf(want_yaw, -lim, lim)
		want_pitch = clampf(want_pitch, -0.7, 0.75) * clampf(torso + head, 0.0, 1.0)
	var k := 1.0 - exp(-9.0 * delta)
	_yaw = lerpf(_yaw, want_yaw, k)
	_pitch = lerpf(_pitch, want_pitch, k)
	if absf(_yaw) < 0.002 and absf(_pitch) < 0.002:
		return
	# The torso takes its share first, the head the rest.
	var torso_yaw := clampf(_yaw, -TORSO_YAW * torso, TORSO_YAW * torso) if torso > 0.0 else 0.0
	var head_yaw := _yaw - torso_yaw
	var torso_pitch := _pitch * (0.45 if torso > 0.0 else 0.0)
	var head_pitch := _pitch - torso_pitch
	for b in TORSO_BONES:
		_turn(sk, b[0], torso_yaw * b[1], torso_pitch * b[1])
	for b in HEAD_BONES:
		_turn(sk, b[0], head_yaw * b[1], head_pitch * b[1])


func _turn(sk: Skeleton3D, name: String, yaw: float, pitch: float) -> void:
	var bone: int = _ids.get(name, -1)
	if bone < 0:
		return
	var q := Quaternion(Vector3.UP, yaw) * Quaternion(_R, pitch)
	var g := sk.get_bone_global_pose(bone)
	var nb := Basis(q) * g.basis.orthonormalized()
	var parent := sk.get_bone_parent(bone)
	var pg := sk.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	sk.set_bone_pose_rotation(bone, (pg.inverse() * nb).get_rotation_quaternion())


func _axes(sk: Skeleton3D) -> bool:
	for n in ["Spine", "Chest", "UpperChest", "Neck", "Head"]:
		_ids[n] = sk.find_bone(n)
	var ra := sk.find_bone("RightUpperArm")
	var la := sk.find_bone("LeftUpperArm")
	var ft := sk.find_bone("RightFoot")
	var toe := sk.find_bone("RightToes")
	if ra < 0 or la < 0 or ft < 0 or toe < 0:
		return false
	var r := sk.get_bone_global_rest(ra).origin - sk.get_bone_global_rest(la).origin
	r.y = 0.0
	var f := sk.get_bone_global_rest(toe).origin - sk.get_bone_global_rest(ft).origin
	f.y = 0.0
	if r.length() < 0.01 or f.length() < 0.001:
		return false
	_R = r.normalized()
	_F = (f - _R * f.dot(_R)).normalized()
	_ready_axes = true
	return true
