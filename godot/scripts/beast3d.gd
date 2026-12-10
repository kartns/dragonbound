extends SubViewport
## A beast's 3D model (a .glb made in Blender, see species "model" in game_data.json) rendered
## into a small transparent texture, so the 2D battle can draw it with draw_texture_rect in the
## same place and order as the drawn beasts. The model's feet are at its origin; it faces +Z
## (Blender's -Y). Optional child nodes "TailPivot" and "HeadPivot" are animated here, and every
## node whose name ends in "Fire" (an empty in Blender) gets an animated flame with embers.
## With opts "map": true it is the hero walking on the island instead: seen from the map's angle
## (30 degrees down, turned 45 degrees), turned with face(), legs ("LegPivotL" / "LegPivotR") swinging
## while `stride` is above 0.
## Use with: const Beast3D := preload("res://scripts/beast3d.gd")

const PX := 320  # texture size in pixels (square)
const VIEW_M := 1.7  # metres the camera shows from top to bottom
const Rules := preload("res://scripts/rules.gd")
const FIRE_SHADER := preload("res://shaders/beast_fire.gdshader")
const PORTRAIT_TURN := 35.0  # degrees, menus show the beast turned a little toward the viewer
const PLAYER_TURN := 100.0  # degrees, the player's beast looks toward the foe (species "model_turn" overrides)
const PLAYER_LOOK_UP := 10.0  # degrees the player's beast tilts its head up (species "model_look_up" overrides)
const ENEMY_TURN := 35.0  # degrees, a foe looks down-left toward the player's beast in front, mostly toward the camera
const FIRE_W := 0.3  # flame size in metres
const FIRE_H := 0.44
const MAP_PX := 160  # texture size on the map (drawn smaller, so it stays sharp)
const MAP_VIEW_M := 1.7
const WALK_SPEED := 14.0  # radians per second of the leg swing (two steps per swing, like the drawn people)
const LEG_SWING := 0.5  # radians
## A model with animations (the heroes, rigged by tools/nature_bake/hero_rig.py with clips from the
## Universal Animation Library) plays them instead: "Idle", "Walk", "Run" on the map, "Talk" while
## `talking`, and once each "Open", "PickUp", "Pray" (gesture()); in battle
## "Battle_Idle", and once each "Attack", "Skill", "Hit" and "Death" (act()). In menus the hero keeps
## the pose he was modelled in. (In Blender the loops end in "_Loop"; Godot's importer drops that and
## makes them loop.)
const WALK_ANIM_SPEED := 2.4  # the clips are for a real stride; the hero crosses a tile in 0.16 s
const RUN_ANIM_SPEED := 2.2
const ANIM_BLEND := 0.12  # seconds to blend from one clip into the next

## Views made ahead (main.gd _warm_models), by key: a portrait takes its own instead of
## building it, so the menu opens without a freeze.
static var spare := {}

var sp := ""
var view_m := VIEW_M  # metres the camera shows; "model_view" in the species (or opts) overrides
var model: Node3D
var cam: Camera3D
var light: DirectionalLight3D
var env: Environment
var tail: Node3D
var head: Node3D
var fires: Array[ShaderMaterial] = []
var wag_speed := 9.0  # species "tail_wag": [speed, amount in radians]; a dog wags fast, a cat sways its tail tip
var wag_amount := 0.35
var wings: Array[Node3D] = []  # "WingPivotL" / "WingPivotR" flutter around the body's long axis
var wing_base: Array[float] = []
var flap_speed := 5.0  # species "wing_flap": [speed, amount in radians]
var flap_amount := 0.12
var look_up := 0.0  # species "model_look_up" (degrees): the head tilts up toward the foe, who stands further back
var map_view := false  # opts "map": seen from the island map's angle
var legs: Array[Node3D] = []  # "LegPivotL" / "LegPivotR"
var stride := 0.0  # 0 standing .. 1 walking (map view)
var yaw := 0.0  # map view: where the model faces (radians), turned smoothly toward face()
var yaw_goal := 0.0
var yaw_vel := 0.0  # map view: how fast the body is turning (radians a second)
var lean := 0.0  # map view: the sideways lean into a turn (radians)
var last_t := -1.0  # animate(): the time of the last frame, for a frame-rate-free turn
var last_goal := 0.0  # yaw_goal on the last frame ...
var goal_vel := 0.0  # ... and how fast it is turning (a steady turn, such as walking in a circle)
const TURN_SPRING := 70.0  # map view: how hard the body swings toward where it is going (a damped spring)
const TURN_DAMP := 16.7  # ... and how much that swing is braked (critically: it settles without overshooting)
const GOAL_JUMP := 0.35  # radians in one frame: more is a new heading, not a steady turn
const TURN_ACCEL := 70.0  # radians a second, per second, at most: the turn starts and stops softly
const TURN_MAX := 11.0  # radians a second at most (a half turn in about 0.35 s)
const LEAN_K := 0.018  # sideways lean of the whole body per radian a second of turning ...
const LEAN_MAX := 0.12  # ... up to about 7 degrees
const TWIST_VEL := 0.045  # the chest, neck and head turn a little ahead into the turn, per radian a second ...
const TWIST_MAX := 0.3  # ... up to about 17 degrees in all (most of it in the head)
const BEND_K := 0.02  # the spine bends sideways into the curve per radian a second of turning ...
const BEND_MAX := 0.1  # ... up to about 6 degrees over the three spine bones
const POSE_EASE := 6.0  # how fast the lean, twist and bend follow (per second): slow, so they never jerk
const BodyBend := preload("res://scripts/body_bend.gd")
var bender: BodyBend  # body_bend.gd on the hero's skeleton (map view, rigged heroes only)
var anim: AnimationPlayer  # the model's clips, if it has any
var running := false  # map view: the hero runs (B held) instead of walking
var pace := 1.0  # map view: walk / run clip speed factor (a light push on the stick walks slower)
var portrait_view := false
var talking := false  # map view: a conversation is open
var gesturing := ""  # map view: a one-time clip playing (gesture()); walking ends it
var down := false  # battle: knocked out (the Death clip stays on its last frame)


## `flip` = faces left (the enemy side); otherwise faces right. `portrait` = for menus: a
## three-quarter view toward the viewer (PORTRAIT_TURN) instead of the battle turn, no head tilt.
## `opts` adds or overrides settings that otherwise come from the species (used for the hero, whose
## settings live in the class: "model_turn", "model_look_up", "tail_wag", "model_view").
func setup(species_id: String, path: String, flip: bool, portrait := false, opts := {}) -> void:
	sp = species_id
	var info: Dictionary = Rules.species(species_id).duplicate()
	info.merge(opts, true)
	map_view = bool(info.get("map", false))
	portrait_view = portrait
	view_m = MAP_VIEW_M if map_view else float(info.get("model_view", VIEW_M))
	size = Vector2i(MAP_PX, MAP_PX) if map_view else Vector2i(PX, PX)
	transparent_bg = true
	own_world_3d = true
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	env = Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	light = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, -30, 0)  # from the upper left, in front
	light.light_energy = 0.9
	add_child(light)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = view_m
	var k := view_m / VIEW_M  # a taller model (the hero with a staff) gets a bigger view, aimed higher
	cam.position = Vector3(0, 1.2 * k, 3.2)
	add_child(cam)
	cam.look_at(Vector3(0, 0.45 * k, 0))
	if map_view:
		# the map's iso angle: world +X runs down-right on screen and +Z down-left, like tile x and y
		cam.rotation_degrees = Vector3(-30, 45, 0)
		cam.position = Vector3(0, 0.6, 0) + cam.basis * Vector3(0, 0, 10)
		light.basis = cam.basis * Basis.from_euler(Vector3(deg_to_rad(-45), deg_to_rad(-30), 0))
	model = (load(path) as PackedScene).instantiate()
	# looking at the opponent: the player's beast (left, in front) turns past side-on toward the foe
	# further back (species "model_turn", default PLAYER_TURN); a foe (flip) turns toward the front
	var turn: float = float(info.get("model_turn", PLAYER_TURN))
	if portrait:
		turn = float(info.get("portrait_turn", PORTRAIT_TURN))  # e.g. turn the other way so a raised weapon does not hide the face
	elif flip:
		turn = ENEMY_TURN
	model.rotation_degrees.y = -turn if flip else turn
	if map_view:
		model.rotation.y = yaw
	add_child(model)
	_toon(model)
	tail = model.find_child("TailPivot", true, false)
	look_up = 0.0 if portrait or flip or map_view else deg_to_rad(float(info.get("model_look_up", PLAYER_LOOK_UP)))
	var wag: Array = info.get("tail_wag", [])
	if wag.size() == 2:
		wag_speed = float(wag[0])
		wag_amount = float(wag[1])
	head = model.find_child("HeadPivot", true, false)
	for wn in ["WingPivotL", "WingPivotR"]:
		var w := model.find_child(wn, true, false) as Node3D
		if w:
			wings.append(w)
			wing_base.append(w.rotation.z)
	for ln in ["LegPivotL", "LegPivotR"]:
		var l := model.find_child(ln, true, false) as Node3D
		if l:
			legs.append(l)
	var flap: Array = info.get("wing_flap", [])
	if flap.size() == 2:
		flap_speed = float(flap[0])
		flap_amount = float(flap[1])
	for n in model.find_children("*Fire", "Node3D", true, false):
		_add_fire(n)
	anim = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var sk := _find_skeleton(model)
	if map_view and sk:
		bender = BodyBend.new()
		sk.add_child(bender)
	if anim:
		if map_view:
			play("Idle")
		elif not portrait:
			play("Battle_Idle")


## Map view: play a one-time clip ("Open", "PickUp", "Pray"); idle again when it ends or he walks.
func gesture(clip: String) -> void:
	if anim == null or not anim.has_animation(clip):
		return
	anim.speed_scale = 1.0
	anim.play(clip, ANIM_BLEND)
	gesturing = clip


## Battle: play a one-time clip ("Attack", "Skill", "Hit", "Death"), then back to "Battle_Idle"
## (after "Death" the hero stays down).
func act(clip: String) -> void:
	if anim == null or not anim.has_animation(clip):
		return
	anim.speed_scale = 1.0
	anim.play(clip, ANIM_BLEND)
	anim.clear_queue()
	down = clip == "Death"
	if not down:
		anim.queue("Battle_Idle")


## Battle: knocked out or not. Down without having fallen (a battle that starts with the hero
## knocked out) shows the end of the Death clip; up again, he stands.
func set_down(is_down: bool) -> void:
	if anim == null or is_down == down:
		return
	down = is_down
	if down and anim.has_animation("Death"):
		anim.play("Death")
		anim.seek(anim.current_animation_length, true)
	elif not down:
		play("Battle_Idle")


## Play one of the model's clips (if it has it), blending from the one before.
func play(clip: String, speed := 1.0) -> void:
	if anim == null or not anim.has_animation(clip):
		return
	anim.speed_scale = speed
	if anim.current_animation != clip:
		anim.play(clip, ANIM_BLEND)


## A camera-facing flame quad whose bottom sits just below the node, and a few rising embers.
func _add_fire(at: Node3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = FIRE_SHADER
	mat.set_shader_parameter("seed", randf() * 10.0)
	var q := QuadMesh.new()
	q.size = Vector2(FIRE_W, FIRE_H)
	q.center_offset = Vector3(0, FIRE_H * 0.5 - 0.08, 0)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	at.add_child(mi)
	fires.append(mat)
	var em := CPUParticles3D.new()
	em.amount = 6
	em.lifetime = 0.7
	em.local_coords = false
	em.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	em.emission_sphere_radius = 0.04
	em.direction = Vector3.UP
	em.spread = 25.0
	em.gravity = Vector3(0, 0.5, 0)
	em.initial_velocity_min = 0.25
	em.initial_velocity_max = 0.45
	em.scale_amount_min = 0.6
	em.scale_amount_max = 1.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	em.scale_amount_curve = curve
	var dot := QuadMesh.new()
	dot.size = Vector2(0.035, 0.035)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dm.albedo_color = Color.WHITE
	dm.vertex_color_use_as_albedo = true
	dot.material = dm
	em.mesh = dot
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.9, 0.4))
	ramp.set_color(1, Color(0.9, 0.25, 0.05))
	em.color_ramp = ramp
	em.position = Vector3(0, 0.12, 0)
	at.add_child(em)


## Cartoon look: toon (banded) light on every material; the outline shell (a material whose
## name ends in "Outline", made in Blender with a flipped Solidify) is unshaded.
func _toon(n: Node) -> void:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m == null:
				continue
			m = m.duplicate()
			if m.resource_name.ends_with("Outline"):
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			else:
				m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
				m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
				m.roughness = 1.0
			mi.set_surface_override_material(i, m)
	for c in n.get_children():
		_toon(c)


## Idle motion and the white hit flash; call every frame while it is shown.
func animate(t: float, phase: float, flash: float) -> void:
	# the body stands still (owner's choice: no hopping up and down); only the tail and head move
	if tail:
		tail.rotation.z = sin(t * wag_speed + phase) * wag_amount
	if head:
		head.rotation.z = sin(t * 1.3 + phase) * 0.05
		head.rotation.x = -look_up
	for i in wings.size():
		# both wings lift together: the left one turns the other way round the body's axis
		var sgn := -1.0 if wings[i].name.ends_with("L") else 1.0
		wings[i].rotation.z = wing_base[i] + sgn * (0.5 + 0.5 * sin(t * flap_speed + phase)) * flap_amount
	if anim and map_view:  # the clips do the walking
		if gesturing != "" and (stride >= 0.3 or anim.current_animation != gesturing):
			gesturing = ""
		if gesturing != "":
			pass
		elif stride < 0.3:
			play("Talk" if talking else "Idle")
		elif running:
			play("Run", RUN_ANIM_SPEED * pace)
		else:
			play("Walk", WALK_ANIM_SPEED * pace)
	for i in legs.size():  # walking: the legs swing in turn and the body bobs a little with each step
		var swing := sin(t * WALK_SPEED) * LEG_SWING * stride
		legs[i].rotation.x = swing if i == 0 else -swing
	if map_view and anim == null:
		model.position.y = absf(sin(t * WALK_SPEED)) * 0.03 * stride
	if map_view:
		_turn(t)
	light.light_energy = 0.9 + flash * 3.0
	env.ambient_light_energy = 0.4 + flash * 2.0
	for m in fires:
		m.set_shader_parameter("flash", flash)


## Map view: the whole body swings round toward yaw_goal like a damped spring (it starts the turn
## quickly, eases into the new direction and never snaps), leaning into the turn while it walks and a
## little forward while it runs. Time-based, so it turns the same at any frame rate.
func _turn(t: float) -> void:
	var dt := clampf(t - last_t, 0.0, 0.05) if last_t >= 0.0 else 0.0
	last_t = t
	if dt > 0.0:
		var diff := wrapf(yaw_goal - yaw, -PI, PI)
		# the heading's own steady turn is followed too (the spring alone lagged behind it, so walking
		# in a circle he went a little sideways); a sudden new heading (a key press) is just a jump
		var step := wrapf(yaw_goal - last_goal, -PI, PI)
		last_goal = yaw_goal
		var gv := step / dt if absf(step) < GOAL_JUMP else 0.0
		goal_vel = lerpf(goal_vel, clampf(gv, -TURN_MAX, TURN_MAX), 1.0 - exp(-dt * 6.0))
		var acc := clampf(diff * TURN_SPRING + (goal_vel - yaw_vel) * TURN_DAMP, -TURN_ACCEL, TURN_ACCEL)
		yaw_vel += acc * dt
		yaw_vel = clampf(yaw_vel, -TURN_MAX, TURN_MAX)
		yaw = wrapf(yaw + yaw_vel * dt, -PI, PI)
		if absf(diff) < 0.002 and absf(yaw_vel) < 0.02:
			yaw = yaw_goal
			yaw_vel = 0.0
		var lean_goal := clampf(-yaw_vel * LEAN_K * (0.4 + stride), -LEAN_MAX, LEAN_MAX)
		lean = lerpf(lean, lean_goal, 1.0 - exp(-dt * POSE_EASE))
		if bender:
			var tw := clampf(yaw_vel * TWIST_VEL, -TWIST_MAX, TWIST_MAX)
			var bd := clampf(-yaw_vel * BEND_K * stride, -BEND_MAX, BEND_MAX)
			var k := 1.0 - exp(-dt * POSE_EASE)
			bender.twist = lerpf(bender.twist, tw, k)
			bender.bend = lerpf(bender.bend, bd, k)
	model.rotation = Vector3((0.07 if running else 0.025) * stride, yaw, lean)


func _find_skeleton(n: Node) -> Skeleton3D:
	for c in n.find_children("*", "Skeleton3D", true, false):
		return c as Skeleton3D
	return null


## How far the body still has to turn to face where it is going (radians, 0 .. PI).
func turn_left() -> float:
	return absf(wrapf(yaw_goal - yaw, -PI, PI))


## Map view: face along a tile direction (x runs down-right on screen, y down-left).
func face(dir: Vector2, instant := false) -> void:
	yaw_goal = atan2(float(dir.x), float(dir.y))
	if instant:
		yaw = yaw_goal
		yaw_vel = 0.0
		last_goal = yaw_goal
		goal_vel = 0.0


func px_per_m() -> float:
	return size.y / view_m


## Where the model's feet (its origin) land in the texture, in pixels.
func feet_px() -> Vector2:
	return cam.unproject_position(Vector3.ZERO)
