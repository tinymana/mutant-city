class_name AirPose
extends SkeletonModifier3D
## A superhero's body in the air, driven by the jump itself rather than a canned clip:
##   rise - driving knee up, one fist punching up, the other arm swung back
##   apex - a light tuck at the top of the jump
##   fall - legs reaching for the ground, arms out for balance
##   land - a quick crouch as you touch down (hips drop, knees bend, arms forward)
## The weights blend (rise + apex + fall share one "in the air" amount; land is separate).

var rise := 0.0
var apex := 0.0
var fall := 0.0
var land := 0.0
var air := 0.0

var _ids := {}
var _axes_ready := false
var _F := Vector3.BACK
var _R := Vector3.LEFT
var _hips_rest := Vector3.ZERO

const CHAIN := [
	["Spine", "Chest"], ["Chest", "UpperChest"],
	["LeftUpperLeg", "LeftLowerLeg"], ["LeftLowerLeg", "LeftFoot"],
	["RightUpperLeg", "RightLowerLeg"], ["RightLowerLeg", "RightFoot"],
	["LeftUpperArm", "LeftLowerArm"], ["LeftLowerArm", "LeftHand"],
	["RightUpperArm", "RightLowerArm"], ["RightLowerArm", "RightHand"],
]


func _process_modification_with_delta(_delta: float) -> void:
	var w := clampf(air + land, 0.0, 1.0)
	if w <= 0.001:
		return
	var sk := get_skeleton()
	if sk == null:
		return
	if not _axes_ready and not _find_axes(sk):
		return
	var U := Vector3.UP
	var F := _F
	var R := _R
	var poses := []
	var weights := []
	if air > 0.001:
		poses.append(_rise(U, F, R))
		weights.append(rise * air)
		poses.append(_apex(U, F, R))
		weights.append(apex * air)
		poses.append(_fall(U, F, R))
		weights.append(fall * air)
	if land > 0.001:
		poses.append(_land(U, F, R))
		weights.append(land)
	var total := 0.0
	for x in weights:
		total += x
	if total <= 0.001:
		return
	# The landing crouch drops the hips; the bent legs keep the feet near the ground.
	var hb: int = _ids.get("Hips", -1)
	if hb >= 0 and land > 0.001:
		var hp := sk.get_bone_pose_position(hb)
		sk.set_bone_pose_position(hb, hp - Vector3.UP * 0.26 * land * _hips_rest.y)
	for pair in CHAIN:
		var b: int = _ids.get(pair[0], -1)
		var ch: int = _ids.get(pair[1], -1)
		if b < 0 or ch < 0:
			continue
		var dir := Vector3.ZERO
		for i in poses.size():
			var d: Vector3 = (poses[i] as Dictionary).get(pair[0], Vector3.ZERO)
			dir += d * weights[i]
		if dir.length() < 0.001:
			continue
		_point(sk, b, ch, dir.normalized(), clampf(total, 0.0, 1.0))


func _rise(U: Vector3, F: Vector3, R: Vector3) -> Dictionary:
	return {
		"Spine": (U + F * 0.05).normalized(), "Chest": (U + F * 0.08).normalized(),
		"RightUpperLeg": (-U * 0.35 + F * 0.95).normalized(), "RightLowerLeg": (-U - F * 0.15).normalized(),
		"LeftUpperLeg": (-U - F * 0.3 - R * 0.05).normalized(), "LeftLowerLeg": (-U * 0.6 - F * 0.8).normalized(),
		"RightUpperArm": (U * 0.85 + F * 0.45 + R * 0.12).normalized(), "RightLowerArm": (U * 0.95 + F * 0.2).normalized(),
		"LeftUpperArm": (-U * 0.55 - F * 0.55 - R * 0.35).normalized(), "LeftLowerArm": (-U * 0.35 - F * 0.75 - R * 0.2).normalized(),
	}


func _apex(U: Vector3, F: Vector3, R: Vector3) -> Dictionary:
	return {
		"Spine": (U + F * 0.12).normalized(), "Chest": (U + F * 0.15).normalized(),
		"RightUpperLeg": (-U * 0.45 + F * 0.8 + R * 0.1).normalized(), "RightLowerLeg": (-U - F * 0.45).normalized(),
		"LeftUpperLeg": (-U * 0.6 + F * 0.6 - R * 0.1).normalized(), "LeftLowerLeg": (-U - F * 0.55).normalized(),
		"RightUpperArm": (-U * 0.15 + F * 0.2 + R * 0.85).normalized(), "RightLowerArm": (U * 0.2 + F * 0.35 + R * 0.6).normalized(),
		"LeftUpperArm": (-U * 0.15 + F * 0.2 - R * 0.85).normalized(), "LeftLowerArm": (U * 0.2 + F * 0.35 - R * 0.6).normalized(),
	}


func _fall(U: Vector3, F: Vector3, R: Vector3) -> Dictionary:
	return {
		"Spine": (U - F * 0.04).normalized(), "Chest": (U - F * 0.08).normalized(),
		"RightUpperLeg": (-U + F * 0.28 + R * 0.12).normalized(), "RightLowerLeg": (-U - F * 0.12).normalized(),
		"LeftUpperLeg": (-U + F * 0.05 - R * 0.12).normalized(), "LeftLowerLeg": (-U - F * 0.32).normalized(),
		"RightUpperArm": (R * 0.85 + U * 0.4 + F * 0.1).normalized(), "RightLowerArm": (R * 0.55 + U * 0.75).normalized(),
		"LeftUpperArm": (-R * 0.85 + U * 0.4 + F * 0.1).normalized(), "LeftLowerArm": (-R * 0.55 + U * 0.75).normalized(),
	}


func _land(U: Vector3, F: Vector3, R: Vector3) -> Dictionary:
	return {
		"Spine": (U + F * 0.2).normalized(), "Chest": (U + F * 0.32).normalized(),
		"RightUpperLeg": (-U * 0.55 + F * 0.8 + R * 0.18).normalized(), "RightLowerLeg": (-U - F * 0.42).normalized(),
		"LeftUpperLeg": (-U * 0.55 + F * 0.8 - R * 0.18).normalized(), "LeftLowerLeg": (-U - F * 0.42).normalized(),
		"RightUpperArm": (-U * 0.55 + F * 0.6 + R * 0.35).normalized(), "RightLowerArm": (-U * 0.25 + F * 0.9).normalized(),
		"LeftUpperArm": (-U * 0.55 + F * 0.6 - R * 0.35).normalized(), "LeftLowerArm": (-U * 0.25 + F * 0.9).normalized(),
	}


func _find_axes(sk: Skeleton3D) -> bool:
	for pair in CHAIN:
		for n in pair:
			_ids[n] = sk.find_bone(n)
	_ids["Hips"] = sk.find_bone("Hips")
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
	var hb: int = _ids["Hips"]
	_hips_rest = sk.get_bone_rest(hb).origin if hb >= 0 else Vector3.UP
	_axes_ready = true
	return true


func _point(sk: Skeleton3D, bone: int, child: int, target: Vector3, amount: float) -> void:
	var g := sk.get_bone_global_pose(bone)
	var d := sk.get_bone_global_pose(child).origin - g.origin
	if d.length() < 0.0001:
		return
	d = d.normalized()
	if d.dot(target) < -0.999:
		return
	var q := Quaternion.IDENTITY.slerp(Quaternion(d, target), clampf(amount, 0.0, 1.0))
	var nb := Basis(q) * g.basis.orthonormalized()
	var parent := sk.get_bone_parent(bone)
	var pg := sk.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	sk.set_bone_pose_rotation(bone, (pg.inverse() * nb).get_rotation_quaternion())
