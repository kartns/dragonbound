extends SkeletonModifier3D
## Map view: bends the hero's upper body into a turn, on top of the walk / run clips.
## `twist` (radians) turns the chest, neck and head toward where he is going, so he looks into the
## turn before his feet follow; `bend` (radians) leans the spine sideways into the curve.
## beast3d.gd sets both every frame; the bones are the animation library's names (hero_rig.py).

var twist := 0.0
var bend := 0.0

# how much of the twist / bend each bone takes (the rest of the body follows through the parents)
const TWIST := {"spine_01": 0.12, "spine_02": 0.15, "spine_03": 0.18, "neck_01": 0.2, "Head": 0.35}
const BEND := {"spine_01": 0.35, "spine_02": 0.35, "spine_03": 0.3}

var ids := {}  # bone name -> index, found once


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for b in TWIST.keys() + BEND.keys():
		var i := sk.find_bone(b)
		if i >= 0:
			ids[b] = i


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or ids.is_empty() or (absf(twist) < 0.001 and absf(bend) < 0.001):
		return
	# the axes in skeleton space (the model faces +Z, Y is up); each bone turns about them in its own frame
	for b in ["spine_01", "spine_02", "spine_03", "neck_01", "Head"]:
		if not ids.has(b):
			continue
		var i: int = ids[b]
		var a := twist * float(TWIST.get(b, 0.0))
		var c := bend * float(BEND.get(b, 0.0))
		var g := sk.get_bone_global_pose(i).basis.orthonormalized()
		var q := sk.get_bone_pose_rotation(i)
		if a != 0.0:
			q = q * Quaternion((g.inverse() * Vector3.UP).normalized(), a)
		if c != 0.0:
			q = q * Quaternion((g.inverse() * Vector3.BACK).normalized(), c)
		sk.set_bone_pose_rotation(i, q)
