class_name Goblin
extends CharacterBody3D
## A rare goblin scavenging the halls. It potters about until it sees you,
## then shrieks and comes at you with a rusty knife. Two sword hits kill it.

signal died

enum State { WANDER, CHASE, SEARCH, WINDUP, STRIKE, RECOVER, STAGGER, DEAD }

# tunables: subclasses (mushroom, snail) override these in _init()
var walk_speed := 1.1
var run_speed := 3.3
var sight := 15.0
var reach := 1.5
var damage := 22.0
var windup := 0.45
var lunge := 2.5
var voice := "goblin"        # Sfx prefix: _chatter, _screech, _hurt, _death
var display_name := "A GOBLIN'S KNIFE FOUND YOU"   # death screen title
var eye_height := 1.0
var body_radius := 0.32
var body_height := 1.15

var player: Player
var hp := 2
var state := State.WANDER
var _t := 0.0
var _state_t := 0.0
var _gait := 0.0
var _wander_dir := Vector3.ZERO
var _wander_t := 0.0
var _last_seen := Vector3.ZERO
## Waypoints (cell centres) leading toward the player, set by the encounter
## director. While wandering, the monster follows them instead of drifting.
var prowl := PackedVector3Array()
var prowl_speed := 1.7
var met := false             # has it ever noticed the player?
var _stuck_t := 0.0
var _knock := Vector3.ZERO
var _chatter_t := 3.0
var _fade := 0.0
var _struck := false

var _rig: Node3D
var _body: Node3D
var _head: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _leg_l: Node3D
var _leg_r: Node3D
var _skin: StandardMaterial3D
var _mats: Array[StandardMaterial3D] = []


func _ready() -> void:
	add_to_group("monster")
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = body_radius
	cap.height = maxf(body_height, body_radius * 2.0)
	cs.shape = cap
	cs.position.y = cap.height * 0.5
	add_child(cs)
	floor_snap_length = 0.4
	_build()
	_wander_t = 0.0
	_t = randf() * 10.0


func _mat(c: Color, rough := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	_mats.append(m)
	return m


func _piece(parent: Node3D, mesh: Mesh, pos: Vector3, scl: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func _build() -> void:
	_skin = _mat(Color(0.07, 0.13, 0.05), 0.5)
	_skin.rim_enabled = true
	_skin.rim = 0.2
	_skin.rim_tint = 0.3
	var rag := _mat(Color(0.16, 0.12, 0.09), 0.95)
	var blade := _mat(Color(0.32, 0.25, 0.2), 0.45)
	blade.metallic = 0.6
	var eye := StandardMaterial3D.new()
	eye.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye.albedo_color = Color(2.4, 1.8, 0.3)

	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 16
	sphere.rings = 8
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.5
	capsule.height = 1.0 + 0.001
	capsule.radial_segments = 12
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.5
	cone.height = 1.0
	cone.radial_segments = 8
	var box := BoxMesh.new()

	_rig = Node3D.new()
	add_child(_rig)
	_body = Node3D.new()
	_body.position.y = 0.62
	_rig.add_child(_body)
	# hunched torso and pot belly, wrapped in a filthy rag
	_piece(_body, capsule, Vector3(0, 0.12, 0.04), Vector3(0.42, 0.62, 0.36), _skin, Vector3(0.45, 0, 0))
	_piece(_body, sphere, Vector3(0, -0.02, 0.05), Vector3(0.44, 0.38, 0.4), _skin)
	_piece(_body, capsule, Vector3(0, -0.1, 0.02), Vector3(0.47, 0.26, 0.42), rag)

	_head = Node3D.new()
	_head.position = Vector3(0, 0.42, 0.2)
	_body.add_child(_head)
	_piece(_head, sphere, Vector3.ZERO, Vector3(0.32, 0.29, 0.34), _skin)
	_piece(_head, sphere, Vector3(0, -0.06, 0.15), Vector3(0.24, 0.16, 0.2), _skin)             # jutting jaw
	_piece(_head, cone, Vector3(0, 0.0, 0.2), Vector3(0.07, 0.16, 0.07), _skin, Vector3(1.4, 0, 0))  # long nose
	for s in [-1.0, 1.0]:
		_piece(_head, cone, Vector3(s * 0.22, 0.06, -0.02), Vector3(0.09, 0.34, 0.05), _skin, Vector3(0.2, 0, -s * 1.25))  # ears
		_piece(_head, sphere, Vector3(s * 0.085, 0.04, 0.16), Vector3(0.05, 0.035, 0.03), eye)
		_piece(_head, box, Vector3(s * 0.035, -0.1, 0.22), Vector3(0.012, 0.025, 0.01), _mat(Color(0.55, 0.5, 0.35), 0.5))  # teeth

	for s in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(s * 0.22, 0.26, 0.1)
		_body.add_child(arm)
		_piece(arm, capsule, Vector3(0, -0.26, 0), Vector3(0.08, 0.55, 0.08), _skin)
		_piece(arm, sphere, Vector3(0, -0.54, 0.02), Vector3(0.11, 0.1, 0.11), _skin)
		if s > 0.0:
			_arm_r = arm
			# a rusty, crooked knife
			_piece(arm, box, Vector3(0, -0.56, 0.18), Vector3(0.03, 0.03, 0.12), rag)
			_piece(arm, box, Vector3(0, -0.56, 0.38), Vector3(0.015, 0.06, 0.3), blade, Vector3(0.12, 0, 0))
		else:
			_arm_l = arm
	for s in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(s * 0.12, 0.6, 0)
		_rig.add_child(leg)
		_piece(leg, capsule, Vector3(0, -0.3, 0), Vector3(0.11, 0.6, 0.11), _skin)
		_piece(leg, box, Vector3(0, -0.58, 0.07), Vector3(0.12, 0.05, 0.22), _skin)
		if s > 0.0:
			_leg_r = leg
		else:
			_leg_l = leg
	for c in _rig.find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _eye_pos() -> Vector3:
	return global_position + Vector3.UP * eye_height


func _can_see(target: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(_eye_pos(), target)
	q.exclude = [get_rid(), player.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _set_state(s: State) -> void:
	if s == State.CHASE:
		met = true
	state = s
	_state_t = 0.0


func take_hit(from_dir: Vector3) -> void:
	if state == State.DEAD:
		return
	hp -= 1
	_knock = from_dir.normalized() * 4.5
	_skin.emission_enabled = true
	_skin.emission = Color(0.5, 0.05, 0.02)
	if hp <= 0:
		_set_state(State.DEAD)
		Sfx.play_at(voice + "_death", _eye_pos(), 0.0, randf_range(0.9, 1.1))
		collision_layer = 0
		died.emit()
	else:
		_set_state(State.STAGGER)
		Sfx.play_at(voice + "_hurt", _eye_pos(), 0.0, randf_range(0.95, 1.15))


func _physics_process(delta: float) -> void:
	_t += delta
	_state_t += delta
	if not is_on_floor():
		velocity.y -= 20.0 * delta
	_skin.emission = _skin.emission.lerp(Color.BLACK, 1.0 - exp(-6.0 * delta))

	var to_p := player.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	var want := Vector3.ZERO
	var face := Vector3.ZERO

	match state:
		State.WANDER when not prowl.is_empty():
			var to_w := prowl[0] - global_position
			to_w.y = 0.0
			if to_w.length() < 0.9:
				prowl.remove_at(0)
			want = to_w.normalized() * walk_speed * prowl_speed
			face = to_w
			# wedged on a pillar or a crate: skip ahead to the next waypoint
			_stuck_t = _stuck_t + delta if get_real_velocity().length() < 0.25 else 0.0
			if _stuck_t > 1.2:
				_stuck_t = 0.0
				prowl.remove_at(0)
			_chatter_t -= delta
			if _chatter_t <= 0.0:
				_chatter_t = randf_range(3.0, 7.0)
				Sfx.play_at(voice + "_chatter", _eye_pos(), -6.0, randf_range(0.9, 1.2))
			var noticed_p := dist < 4.0 or (dist < sight and dist < player.light_radius() + 6.0)
			if noticed_p and _can_see(player.global_position + Vector3.UP * 1.4):
				_last_seen = player.global_position
				prowl.clear()
				_set_state(State.CHASE)
				Sfx.play_at(voice + "_screech", _eye_pos(), 2.0, randf_range(0.95, 1.1))
		State.WANDER:
			_wander_t -= delta
			if _wander_t <= 0.0:
				_wander_t = randf_range(1.5, 4.0)
				_wander_dir = Vector3.ZERO if randf() < 0.4 else Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
			want = _wander_dir * walk_speed
			face = _wander_dir
			if get_slide_collision_count() > 0:
				_wander_dir = -_wander_dir
			_chatter_t -= delta
			if _chatter_t <= 0.0:
				_chatter_t = randf_range(4.0, 9.0)
				Sfx.play_at(voice + "_chatter", _eye_pos(), -8.0, randf_range(0.9, 1.2))
			# it notices you if you are close, or if your light is on it
			var noticed := dist < 4.0 or (dist < sight and dist < player.light_radius() + 6.0)
			if noticed and _can_see(player.global_position + Vector3.UP * 1.4):
				_last_seen = player.global_position
				_set_state(State.CHASE)
				Sfx.play_at(voice + "_screech", _eye_pos(), 2.0, randf_range(0.95, 1.1))
		State.CHASE, State.SEARCH:
			var sees := _can_see(player.global_position + Vector3.UP * 1.4)
			if sees:
				_last_seen = player.global_position
				if state == State.SEARCH:
					_set_state(State.CHASE)
			elif state == State.CHASE:
				_set_state(State.SEARCH)
			var goal := _last_seen - global_position
			goal.y = 0.0
			if state == State.SEARCH and (goal.length() < 0.6 or _state_t > 7.0):
				_set_state(State.WANDER)
			else:
				want = goal.normalized() * run_speed
				face = goal
			if sees and dist < reach:
				_set_state(State.WINDUP)
		State.WINDUP:
			face = to_p
			if _state_t > windup:
				_set_state(State.STRIKE)
				_struck = false
		State.STRIKE:
			face = to_p
			want = to_p.normalized() * lunge if _state_t < 0.12 else Vector3.ZERO
			if not _struck and _state_t > 0.1:
				_struck = true
				if dist < reach + 0.35 and player.health > 0.0:
					player.last_attacker = display_name
					player.take_damage(damage, global_position)
				else:
					Sfx.play_at("swing", _eye_pos(), -6.0, 1.4)
			if _state_t > 0.25:
				_set_state(State.RECOVER)
		State.RECOVER:
			face = to_p
			want = -to_p.normalized() * 0.8
			if _state_t > 0.6:
				_set_state(State.CHASE)
		State.STAGGER:
			face = to_p
			if _state_t > 0.55:
				_set_state(State.CHASE)
		State.DEAD:
			_fade += delta
			if _fade > 2.5:
				for m in _mats:
					m.albedo_color.a = clampf(1.0 - (_fade - 2.5) / 1.5, 0.0, 1.0)
			if _fade > 4.2:
				queue_free()

	_knock = _knock.move_toward(Vector3.ZERO, delta * 14.0)
	var k := 1.0 - exp(-10.0 * delta)
	velocity.x = lerpf(velocity.x, want.x, k) + _knock.x * delta * 10.0
	velocity.z = lerpf(velocity.z, want.z, k) + _knock.z * delta * 10.0
	move_and_slide()
	if face.length() > 0.05 and state != State.DEAD:
		rotation.y = lerp_angle(rotation.y, atan2(face.x, face.z), 1.0 - exp(-9.0 * delta))
	_animate(delta)


func _animate(delta: float) -> void:
	var hs := Vector2(velocity.x, velocity.z).length()
	_gait += delta * hs * 5.5
	var swing := sin(_gait) * clampf(hs / run_speed, 0.0, 1.0)
	var k := 1.0 - exp(-14.0 * delta)
	_leg_l.rotation.x = swing * 0.9
	_leg_r.rotation.x = -swing * 0.9
	_rig.position.y = absf(sin(_gait)) * 0.06 * clampf(hs, 0.0, 1.0)
	var arm_r := -swing * 0.7
	var lean := 0.15 + hs * 0.06
	var head_x := sin(_t * 1.7) * 0.08
	match state:
		State.WINDUP:
			arm_r = lerpf(-0.3, -2.6, clampf(_state_t / 0.35, 0.0, 1.0))
			lean = -0.1
		State.STRIKE:
			arm_r = lerpf(-2.6, 1.2, clampf(_state_t / 0.12, 0.0, 1.0))
			lean = 0.5
		State.STAGGER:
			lean = -0.4
			head_x = -0.4
		State.WANDER:
			head_x += sin(_t * 0.6) * 0.2
	_arm_r.rotation.x = lerpf(_arm_r.rotation.x, arm_r, k)
	_arm_l.rotation.x = lerpf(_arm_l.rotation.x, swing * 0.7, k)
	_head.rotation.x = lerpf(_head.rotation.x, head_x, k)
	_head.rotation.y = sin(_t * 0.9) * 0.25 if state == State.WANDER else 0.0
	if state == State.DEAD:
		# topple backwards and lie still
		_rig.rotation.x = lerpf(_rig.rotation.x, -1.45, 1.0 - exp(-5.0 * delta))
		_rig.position.y = lerpf(_rig.position.y, 0.15, 1.0 - exp(-5.0 * delta))
	else:
		_body.rotation.x = lerpf(_body.rotation.x, lean, k)
