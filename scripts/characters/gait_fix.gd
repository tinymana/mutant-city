class_name GaitFix
extends SkeletonModifier3D
## Tidies the walk and run clips on our body. The stock run sits ~15% low (a deep crouch
## with the hips pushed back) and its knees splay outward (bow-legged). This raises the hips
## part of the way back to standing height, keeps the feet a bit closer under the body, and
## re-solves each leg with two-bone IK so the foot still lands where the clip put it while
## the knee points straight ahead.

## 0..1, how much to apply (the avatar fades it out during other moves).
var amount := 1.0
## Share of the clip's crouch to take back out.
var raise := 0.55
## How much to pull the feet in toward the hips.
var narrow := 0.45

var _ids := {}
var _ok := false
var _F := Vector3.BACK
var _R := Vector3.LEFT
var _hips_h := 1.0
var _len := {}
var _head_fwd := Vector3.BACK


func _process_modification_with_delta(_delta: float) -> void:
	if amount <= 0.001:
		return
	var sk := get_skeleton()
	if sk == null:
		return
	if not _ok and not _setup(sk):
		return
	var hb: int = _ids["Hips"]
	var hp := sk.get_bone_pose_position(hb)
	var drop := _hips_h - hp.y
	_level_head(sk)
	if drop <= 0.005:
		return
	var lift := drop * raise * amount
	# Where the feet are now (before the hips move), and how they should face.
	var feet := {}
	for side in ["Left", "Right"]:
		var fb: int = _ids[side + "Foot"]
		feet[side] = sk.get_bone_global_pose(fb)
	var hips_g := sk.get_bone_global_pose(hb).origin
	sk.set_bone_pose_position(hb, hp + Vector3.UP * lift)
	for side in ["Left", "Right"]:
		var s := -1.0 if side == "Left" else 1.0
		var up: int = _ids[side + "UpperLeg"]
		var lo: int = _ids[side + "LowerLeg"]
		var fb: int = _ids[side + "Foot"]
		var old_foot: Transform3D = feet[side]
		var t := old_foot.origin
		# Pull the foot toward the hip's line (only sideways), so the feet land under you.
		var hip_joint := sk.get_bone_global_pose(up).origin
		var lateral := (t - hips_g).dot(_R)
		var want := (hip_joint - hips_g + Vector3.UP * 0.0).dot(_R) * 0.8
		# Only while moving: standing poses keep their own stance.
		t += _R * (want - lateral) * narrow * amount * smoothstep(0.02, 0.1, drop)
		_solve(sk, up, lo, t, s)
		# Keep the foot's own angle as the clip had it.
		var pg := sk.get_bone_global_pose(lo).basis.orthonormalized()
		sk.set_bone_pose_rotation(fb, (pg.inverse() * old_foot.basis.orthonormalized()).get_rotation_quaternion())


## The clips crane the head back (the eyes end up on the sky). Bring it most of the way
## back to level, shared between neck and head.
func _level_head(sk: Skeleton3D) -> void:
	var hb: int = _ids["Head"]
	var nb: int = _ids["Neck"]
	var g := sk.get_bone_global_pose(hb).basis.orthonormalized()
	var fwd: Vector3 = g * _head_fwd
	var pitch := asin(clampf(fwd.y, -1.0, 1.0))
	var fix := -(pitch - clampf(pitch, -0.08, 0.08)) * 0.85 * amount
	if absf(fix) < 0.005:
		return
	for pair in [[nb, 0.4], [hb, 0.6]]:
		var bone: int = pair[0]
		var gb := sk.get_bone_global_pose(bone).basis.orthonormalized()
		var nbasis := Basis(Quaternion(_R, -fix * float(pair[1]))) * gb
		var parent := sk.get_bone_parent(bone)
		var pg := sk.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
		sk.set_bone_pose_rotation(bone, (pg.inverse() * nbasis).get_rotation_quaternion())


## Two-bone IK: thigh and shin reach for `target`, the knee bending forward.
func _solve(sk: Skeleton3D, up: int, lo: int, target: Vector3, _side: float) -> void:
	var a: float = _len[up]
	var b: float = _len[lo]
	var h := sk.get_bone_global_pose(up).origin
	var to := target - h
	var c := clampf(to.length(), absf(a - b) + 0.001, a + b - 0.001)
	if to.length() < 0.001:
		return
	var dir := to.normalized()
	var cos_a := clampf((a * a + c * c - b * b) / (2.0 * a * c), -1.0, 1.0)
	var sin_a := sqrt(1.0 - cos_a * cos_a)
	# The knee bends toward the front of the body.
	var pole := _F - dir * _F.dot(dir)
	if pole.length() < 0.01:
		pole = Vector3.UP - dir * dir.y
	pole = pole.normalized()
	var knee := h + dir * (a * cos_a) + pole * (a * sin_a)
	var foot := h + dir * c
	_point(sk, up, lo, (knee - h).normalized())
	var k_now := sk.get_bone_global_pose(lo).origin
	_point(sk, lo, _ids["%sFoot" % ("Left" if up == _ids["LeftUpperLeg"] else "Right")], (foot - k_now).normalized())


func _point(sk: Skeleton3D, bone: int, child: int, target: Vector3) -> void:
	var g := sk.get_bone_global_pose(bone)
	var d := sk.get_bone_global_pose(child).origin - g.origin
	if d.length() < 0.0001:
		return
	d = d.normalized()
	if d.dot(target) < -0.999:
		return
	var nb := Basis(Quaternion(d, target)) * g.basis.orthonormalized()
	var parent := sk.get_bone_parent(bone)
	var pg := sk.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	sk.set_bone_pose_rotation(bone, (pg.inverse() * nb).get_rotation_quaternion())


func _setup(sk: Skeleton3D) -> bool:
	for n in ["Head", "Neck", "Hips", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot", "RightToes", "LeftUpperArm", "RightUpperArm"]:
		_ids[n] = sk.find_bone(n)
		if int(_ids[n]) < 0:
			return false
	for side in ["Left", "Right"]:
		var up: int = _ids[side + "UpperLeg"]
		var lo: int = _ids[side + "LowerLeg"]
		var fb: int = _ids[side + "Foot"]
		_len[up] = sk.get_bone_global_rest(up).origin.distance_to(sk.get_bone_global_rest(lo).origin)
		_len[lo] = sk.get_bone_global_rest(lo).origin.distance_to(sk.get_bone_global_rest(fb).origin)
	var r := sk.get_bone_global_rest(_ids["RightUpperArm"]).origin - sk.get_bone_global_rest(_ids["LeftUpperArm"]).origin
	r.y = 0.0
	var f := sk.get_bone_global_rest(_ids["RightToes"]).origin - sk.get_bone_global_rest(_ids["RightFoot"]).origin
	f.y = 0.0
	if r.length() < 0.01 or f.length() < 0.001:
		return false
	_R = r.normalized()
	_F = (f - _R * f.dot(_R)).normalized()
	_hips_h = sk.get_bone_rest(_ids["Hips"]).origin.y
	# The head's "forward" in its own frame, from the rest pose.
	_head_fwd = sk.get_bone_global_rest(_ids["Head"]).basis.orthonormalized().inverse() * _F
	_ok = true
	return true
