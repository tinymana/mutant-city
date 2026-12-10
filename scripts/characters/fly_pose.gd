class_name FlyPose
extends SkeletonModifier3D
## Flight poses, posed bone by bone over whatever animation is playing (there is no flying
## clip). Two poses blend by `hover` and `cruise`:
##   hover  - upright, one knee raised, arms loose and out, like a hero floating over a street
##   cruise - legs together and straight, slight arch, head tipped back to look ahead; the
##            body itself is turned horizontal by the hero, so "down" here is behind them.
## Directions are in the skeleton's own frame: U = up the body, F = the way the chest faces,
## R = toward the right shoulder. Each bone is swung so it points along its target.

var hover := 0.0
var cruise := 0.0
## 0..1 extra: arms swept back along the body (afterburner).
var boost := 0.0
## Time, for a lazy drift of the limbs while hovering.
var t := 0.0

var _ids := {}
var _axes_ready := false
var _F := Vector3.BACK
var _R := Vector3.LEFT

const CHAIN := [
	["Spine", "Chest"], ["Chest", "UpperChest"], ["UpperChest", "Neck"], ["Neck", "Head"],
	["LeftUpperLeg", "LeftLowerLeg"], ["LeftLowerLeg", "LeftFoot"],
	["RightUpperLeg", "RightLowerLeg"], ["RightLowerLeg", "RightFoot"],
	["LeftUpperArm", "LeftLowerArm"], ["LeftLowerArm", "LeftHand"],
	["RightUpperArm", "RightLowerArm"], ["RightLowerArm", "RightHand"],
]


func _process_modification_with_delta(delta: float) -> void:
	t += delta
	var w := clampf(hover + cruise, 0.0, 1.0)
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
	var h := hover / maxf(hover + cruise, 0.001)
	var c := 1.0 - h
	var bob := sin(t * 1.7)
	var targets := {}
	# Spine: a gentle arch when cruising, head back to see where you're going.
	targets["Spine"] = (U - F * 0.05 * c).normalized()
	targets["Chest"] = (U - F * 0.12 * c).normalized()
	targets["UpperChest"] = (U - F * 0.2 * c).normalized()
	targets["Neck"] = (U - F * (0.45 * c - 0.05 * h)).normalized()
	targets["Head"] = (U - F * (0.9 * c - 0.05 * h)).normalized()
	# Legs.
	var hover_r_up := (-U + F * (0.55 + 0.05 * bob) + R * 0.08).normalized()
	var hover_r_lo := (-U - F * 0.35 + R * 0.04).normalized()
	var hover_l_up := (-U + F * 0.12 - R * 0.1).normalized()
	var hover_l_lo := (-U - F * 0.18 - R * 0.06).normalized()
	var cruise_r_up := (-U - F * 0.08 + R * 0.05).normalized()
	var cruise_r_lo := (-U - F * 0.22 + R * 0.04).normalized()
	var cruise_l_up := (-U - F * 0.04 - R * 0.05).normalized()
	var cruise_l_lo := (-U - F * 0.12 - R * 0.04).normalized()
	targets["RightUpperLeg"] = hover_r_up.slerp(cruise_r_up, c)
	targets["RightLowerLeg"] = hover_r_lo.slerp(cruise_r_lo, c)
	targets["LeftUpperLeg"] = hover_l_up.slerp(cruise_l_up, c)
	targets["LeftLowerLeg"] = hover_l_lo.slerp(cruise_l_lo, c)
	# Arms: loose and out while hovering; by the sides when cruising, swept back on boost.
	for side in [1.0, -1.0]:
		var s: float = side
		var name := "Right" if s > 0.0 else "Left"
		var hu := (-U + R * s * (0.6 + 0.05 * bob) + F * 0.15).normalized()
		var hl := (-U + R * s * 0.25 + F * 0.55).normalized()
		var cu := (-U + R * s * 0.22 - F * 0.1).normalized()
		var cl := (-U + R * s * 0.1 - F * 0.05).normalized()
		var bu := (-U + R * s * 0.12 - F * 0.45).normalized()
		cu = cu.slerp(bu, boost)
		cl = cl.slerp(bu, boost)
		targets[name + "UpperArm"] = hu.slerp(cu, c)
		targets[name + "LowerArm"] = hl.slerp(cl, c)
	for pair in CHAIN:
		var b: int = _ids.get(pair[0], -1)
		var ch: int = _ids.get(pair[1], -1)
		if b < 0 or ch < 0:
			continue
		_point(sk, b, ch, targets[pair[0]], w)


func _find_axes(sk: Skeleton3D) -> bool:
	for pair in CHAIN:
		for n in pair:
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
