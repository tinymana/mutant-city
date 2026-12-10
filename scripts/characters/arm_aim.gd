class_name ArmAim
extends SkeletonModifier3D
## Straightens one arm (shoulder, elbow, hand) and points it along a world direction,
## blended over whatever animation is playing. Heroes use it to throw power blasts and
## to fly fist-first; the gang uses it to punch, shoot and throw.

## "Right" or "Left".
@export var side := "Right"
## World-space direction the arm should point.
var target_dir := Vector3.FORWARD
## 0 = animation only, 1 = arm fully aimed.
var amount := 0.0

var _bones := PackedInt32Array()


func _process_modification_with_delta(_delta: float) -> void:
	_aim()


func _aim() -> void:
	if amount <= 0.001:
		return
	var sk := get_skeleton()
	if sk == null:
		return
	if _bones.is_empty():
		for n in ["UpperArm", "LowerArm", "Hand"]:
			_bones.append(sk.find_bone(side + n))
	if _bones.has(-1):
		return
	var t := (sk.global_transform.basis.inverse() * target_dir).normalized()
	if t.length() < 0.5:
		return
	_point(sk, _bones[0], _bones[1], t)
	_point(sk, _bones[1], _bones[2], t)


func _point(sk: Skeleton3D, bone: int, child: int, t: Vector3) -> void:
	var g := sk.get_bone_global_pose(bone)
	var c := sk.get_bone_global_pose(child)
	var d := c.origin - g.origin
	if d.length() < 0.0001:
		return
	d = d.normalized()
	if d.dot(t) < -0.999:
		return
	var q := Quaternion.IDENTITY.slerp(Quaternion(d, t), clampf(amount, 0.0, 1.0))
	var new_basis := Basis(q) * g.basis.orthonormalized()
	var parent := sk.get_bone_parent(bone)
	var pg := sk.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	sk.set_bone_pose_rotation(bone, (pg.inverse() * new_basis).get_rotation_quaternion())
