class_name Lich
extends Goblin
## Vael-Mor, the Hollow King: a wizard who outlived his flesh, doomed to drift
## these halls forever. He rises from his circle when you enter, keeps his
## distance, hurls homing witch-fire, blasts you away when you get close,
## and blinks across the hall when pressed. Drops his grimoire on death.

signal health_changed(frac: float)

enum P { RISING, DRIFT, CAST, NOVA, BLINK_OUT, BLINK_IN, DYING }

const MAX_HP := 14

var phase := P.RISING
var lair_center := Vector3.ZERO
var lair_half := 6.2
var _p_t := 0.0
var _cast_cd := 2.5
var _nova_cd := 4.0
var _blink_cd := 10.0
var _recent_hits := 0.0
var _orbit := 1.0
var _rise := 0.0
var _volleys := 0

var _bone: StandardMaterial3D
var _robe: StandardMaterial3D
var _eye_mat: StandardMaterial3D
var _orb_mat: StandardMaterial3D
var _orb_light: OmniLight3D
var _eye_light: OmniLight3D
var _staff: Node3D
var _robe_node: Node3D
var _jaw: Node3D
var _crown: Node3D
var _smoke: GPUParticles3D
var _nova_ring: MeshInstance3D
var _nova_mat: StandardMaterial3D
var _parts_fall: Array = []


func _init() -> void:
	hp = MAX_HP
	voice = "lich"
	display_name = "THE HOLLOW KING UNMADE YOU"
	eye_height = 2.6
	body_radius = 0.55
	body_height = 2.9


func _lp(parent: Node3D, mesh: PrimitiveMesh, pos: Vector3, scl: Vector3, mat: Material, rot := Vector3.ZERO, jitter := 0.0) -> MeshInstance3D:
	return _piece(parent, Assets.low_poly(mesh, jitter, randi()), pos, scl, mat, rot)


func _build() -> void:
	_bone = _mat(Color(0.6, 0.56, 0.46), 0.75)
	_bone.rim_enabled = true
	_bone.rim = 0.5
	_bone.rim_tint = 0.2
	_skin = _bone
	_robe = _mat(Color(0.07, 0.045, 0.09), 0.95)
	_robe.cull_mode = BaseMaterial3D.CULL_DISABLED
	var gold := _mat(Color(0.45, 0.33, 0.12), 0.35)
	gold.metallic = 0.8
	var wood := _mat(Color(0.12, 0.08, 0.06), 0.8)
	var socket := _mat(Color(0.0, 0.0, 0.0), 1.0)
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_eye_mat.albedo_color = Color(0.8, 3.0, 1.3)
	_orb_mat = StandardMaterial3D.new()
	_orb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_orb_mat.albedo_color = Color(0.6, 2.5, 1.1)

	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 8
	ball.rings = 4
	var rod := CylinderMesh.new()
	rod.top_radius = 0.5
	rod.bottom_radius = 0.5
	rod.height = 1.0
	rod.radial_segments = 5
	rod.rings = 1
	var cone := CylinderMesh.new()
	cone.top_radius = 0.18
	cone.bottom_radius = 0.5
	cone.height = 1.0
	cone.radial_segments = 8
	cone.rings = 3
	cone.cap_bottom = false
	var spike := PrismMesh.new()
	spike.size = Vector3(1, 1, 1)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.42
	torus.outer_radius = 0.5
	torus.rings = 9
	torus.ring_segments = 4
	var box := BoxMesh.new()

	# everything hangs off a 1.35x scaler: he should loom, nearly three metres
	var scaler := Node3D.new()
	scaler.scale = Vector3.ONE * 1.35
	add_child(scaler)
	_rig = Node3D.new()
	scaler.add_child(_rig)
	_body = Node3D.new()
	_body.position.y = 1.25
	_rig.add_child(_body)

	# tattered robe hanging from the waist, frayed by vertex jitter
	_robe_node = _lp(_body, cone, Vector3(0, -0.55, 0), Vector3(1.15, 1.2, 1.0), _robe, Vector3.ZERO, 0.09)
	_lp(_body, cone, Vector3(0, -0.75, 0.02), Vector3(1.3, 0.9, 1.15), _robe, Vector3(0, 0.4, 0), 0.12)
	# spine, ribs, pelvis
	_lp(_body, rod, Vector3(0, 0.3, -0.06), Vector3(0.06, 0.7, 0.06), _bone)
	for k in 4:
		var y := 0.22 + k * 0.1
		var w := 0.36 - absf(k - 1.2) * 0.04
		_lp(_body, torus, Vector3(0, y, 0.01), Vector3(w, 0.5, w * 0.75), _bone, Vector3(0.15, 0, 0))
	_lp(_body, box, Vector3(0, -0.02, 0), Vector3(0.3, 0.1, 0.16), _bone)
	# mantle over the shoulders
	_lp(_body, cone, Vector3(0, 0.6, -0.02), Vector3(0.62, 0.3, 0.5), _robe, Vector3.ZERO, 0.05)

	_head = Node3D.new()
	_head.position = Vector3(0, 0.88, 0.04)
	_body.add_child(_head)
	_lp(_head, ball, Vector3(0, 0.02, 0), Vector3(0.27, 0.29, 0.31), _bone, Vector3.ZERO, 0.015)
	_lp(_head, ball, Vector3(0, -0.06, 0.1), Vector3(0.2, 0.16, 0.16), _bone)
	for s in [-1.0, 1.0]:
		_piece(_head, ball, Vector3(s * 0.065, 0.02, 0.135), Vector3(0.085, 0.07, 0.05), socket)
		_piece(_head, ball, Vector3(s * 0.065, 0.02, 0.15), Vector3(0.035, 0.035, 0.03), _eye_mat)
	_piece(_head, spike, Vector3(0, -0.04, 0.16), Vector3(0.04, 0.05, 0.03), socket, Vector3(0, 0, PI))
	_jaw = Node3D.new()
	_jaw.position = Vector3(0, -0.11, 0.02)
	_head.add_child(_jaw)
	_lp(_jaw, box, Vector3(0, -0.03, 0.08), Vector3(0.17, 0.05, 0.14), _bone)
	# a crown of black gold, too large now for the skull it sits on
	_crown = Node3D.new()
	_crown.position = Vector3(0, 0.15, 0)
	_crown.rotation.z = 0.12
	_head.add_child(_crown)
	_lp(_crown, rod, Vector3.ZERO, Vector3(0.3, 0.06, 0.3), gold)
	for k in 7:
		var a := k * TAU / 7.0
		_lp(_crown, spike, Vector3(cos(a) * 0.14, 0.07, sin(a) * 0.14), Vector3(0.05, 0.12, 0.02), gold, Vector3(0, -a + PI * 0.5, 0))

	_eye_light = OmniLight3D.new()
	_eye_light.light_color = Color(0.4, 1.0, 0.6)
	_eye_light.light_energy = 0.8
	_eye_light.omni_range = 2.5
	_eye_light.position = Vector3(0, 0.02, 0.3)
	_head.add_child(_eye_light)

	for s in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(s * 0.26, 0.58, 0)
		_body.add_child(arm)
		_lp(arm, ball, Vector3.ZERO, Vector3(0.12, 0.12, 0.12), _bone)
		_lp(arm, rod, Vector3(0, -0.2, 0), Vector3(0.035, 0.4, 0.035), _bone)
		_lp(arm, rod, Vector3(0, -0.52, 0.06), Vector3(0.03, 0.36, 0.03), _bone, Vector3(0.25, 0, 0))
		_lp(arm, ball, Vector3(0, -0.72, 0.12), Vector3(0.07, 0.1, 0.05), _bone)
		for f in 3:
			_lp(arm, rod, Vector3((f - 1) * 0.02, -0.8, 0.14), Vector3(0.01, 0.12, 0.01), _bone)
		# loose sleeve
		_lp(arm, cone, Vector3(0, -0.3, 0.02), Vector3(0.22, 0.55, 0.22), _robe, Vector3(PI, 0, 0), 0.04)
		if s > 0.0:
			_arm_r = arm
		else:
			_arm_l = arm
	# the staff: crooked wood ending in claws gripping a burning green orb
	_staff = Node3D.new()
	_staff.position = Vector3(0, -0.74, 0.14)
	_arm_r.add_child(_staff)
	_lp(_staff, rod, Vector3(0, 0.15, 0), Vector3(0.035, 2.1, 0.035), wood, Vector3(0.03, 0, 0.02))
	for k in 3:
		var a := k * TAU / 3.0
		_lp(_staff, spike, Vector3(cos(a) * 0.06, 1.25, sin(a) * 0.06), Vector3(0.03, 0.16, 0.03), wood, Vector3(sin(a) * 0.35, 0, -cos(a) * 0.35))
	_piece(_staff, ball, Vector3(0, 1.3, 0), Vector3(0.13, 0.13, 0.13), _orb_mat)
	_orb_light = OmniLight3D.new()
	_orb_light.light_color = Color(0.35, 1.0, 0.55)
	_orb_light.light_energy = 2.0
	_orb_light.omni_range = 7.0
	_orb_light.omni_attenuation = 1.6
	_orb_light.shadow_enabled = true
	_orb_light.light_volumetric_fog_energy = 0.6
	_orb_light.position = Vector3(0, 1.3, 0)
	_staff.add_child(_orb_light)

	_smoke = GPUParticles3D.new()
	_smoke.amount = 60
	_smoke.lifetime = 2.0
	_smoke.local_coords = false
	var spm: ParticleProcessMaterial = Assets.smoke_process.duplicate()
	spm.emission_sphere_radius = 0.5
	spm.color_ramp = Assets._gradient([[0.0, Color(0.05, 0.1, 0.07, 0.0)], [0.2, Color(0.08, 0.2, 0.12, 0.45)], [1.0, Color(0.02, 0.05, 0.03, 0.0)]])
	_smoke.process_material = spm
	_smoke.draw_pass_1 = Assets.smoke_mesh
	_smoke.position.y = 0.4
	_smoke.amount_ratio = 0.3
	add_child(_smoke)

	_nova_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.9
	tm.outer_radius = 1.0
	tm.rings = 32
	tm.ring_segments = 6
	_nova_ring.mesh = tm
	_nova_mat = StandardMaterial3D.new()
	_nova_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_nova_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_nova_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_nova_mat.albedo_color = Color(0.5, 2.5, 1.2, 0.0)
	_nova_ring.material_override = _nova_mat
	_nova_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_nova_ring.position.y = 0.6
	_nova_ring.visible = false
	add_child(_nova_ring)

	for c in _rig.find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_rig.position.y = -2.6
	Sfx.play_at("lich_laugh", global_position + Vector3.UP * 2.0, 3.0, 0.9)


func _set_phase(p: P) -> void:
	phase = p
	_p_t = 0.0


func is_active() -> bool:
	return phase != P.DYING


func take_hit(from_dir: Vector3) -> void:
	if phase == P.RISING or phase == P.BLINK_OUT or phase == P.DYING:
		return
	hp -= 1
	health_changed.emit(float(hp) / MAX_HP)
	_bone.emission_enabled = true
	_bone.emission = Color(0.3, 1.0, 0.5)
	_recent_hits += 1.0
	_knock = from_dir.normalized() * 2.0
	if hp <= 0:
		_die()
		return
	Sfx.play_at("lich_hurt", _eye_pos(), 0.0, randf_range(0.9, 1.1))
	if _recent_hits >= 3.0 and phase != P.NOVA:
		_set_phase(P.BLINK_OUT)
		Sfx.play_at("blink", _eye_pos(), 0.0, 1.0)


func _die() -> void:
	_set_phase(P.DYING)
	state = State.DEAD
	collision_layer = 0
	Sfx.play_at("lich_death", _eye_pos(), 4.0, 1.0)
	_smoke.amount_ratio = 1.0
	died.emit()


func _physics_process(delta: float) -> void:
	_t += delta
	_p_t += delta
	_recent_hits = maxf(_recent_hits - delta * 0.8, 0.0)
	_bone.emission = _bone.emission.lerp(Color.BLACK, 1.0 - exp(-5.0 * delta))
	var to_p := player.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	var enraged := hp <= MAX_HP / 2
	var want := Vector3.ZERO
	_cast_cd -= delta
	_nova_cd -= delta
	_blink_cd -= delta

	match phase:
		P.RISING:
			_rise = minf(_p_t / 3.2, 1.0)
			_rig.position.y = lerpf(-2.6, 0.0, 1.0 - pow(1.0 - _rise, 3.0))
			_smoke.amount_ratio = 1.0
			if _rise >= 1.0:
				_smoke.amount_ratio = 0.3
				_set_phase(P.DRIFT)
		P.DRIFT:
			# hold a casting distance and circle, staying inside the lair
			var radial := to_p.normalized()
			var tangent := Vector3(-radial.z, 0, radial.x) * _orbit
			var ideal := 7.0
			want = tangent * 1.3 - radial * clampf(ideal - dist, -1.5, 1.5) * 1.2
			var off := global_position - lair_center
			off.y = 0.0
			if off.length() > lair_half:
				want += -off.normalized() * 2.5
			if get_slide_collision_count() > 0 and randf() < 0.05:
				_orbit = -_orbit
			if dist < 3.4 and _nova_cd <= 0.0:
				_set_phase(P.NOVA)
				Sfx.play_at("nova_charge", _eye_pos(), 2.0, 1.0)
			elif _blink_cd <= 0.0:
				_set_phase(P.BLINK_OUT)
				Sfx.play_at("blink", _eye_pos(), 0.0, 1.0)
			elif _cast_cd <= 0.0 and _can_see(player.global_position + Vector3.UP * 1.4):
				_set_phase(P.CAST)
				Sfx.play_at("lich_cast", _eye_pos(), 0.0, randf_range(0.9, 1.1))
		P.CAST:
			_orb_light.light_energy = lerpf(2.0, 7.0, clampf(_p_t / 0.7, 0.0, 1.0))
			if _p_t >= 0.7:
				var spread := [0.0]
				if enraged:
					spread = [-0.22, 0.0, 0.22]
				elif _volleys % 3 == 2:
					spread = [-0.15, 0.15]
				for a in spread:
					_fire(a)
				_volleys += 1
				_cast_cd = randf_range(1.4, 1.9) if enraged else randf_range(2.2, 2.9)
				_orb_light.light_energy = 2.0
				_set_phase(P.DRIFT)
		P.NOVA:
			var w := clampf(_p_t / 1.0, 0.0, 1.0)
			_eye_light.light_energy = lerpf(0.8, 6.0, w)
			_orb_light.light_energy = lerpf(2.0, 9.0, w)
			if _p_t >= 1.0:
				_nova_ring.visible = true
				_nova_ring.scale = Vector3.ONE * 0.5
				_nova_mat.albedo_color.a = 1.0
				Sfx.play_at("nova_blast", _eye_pos(), 4.0, 1.0)
				if dist < 5.0:
					player.last_attacker = display_name
					player.take_damage(24.0, global_position)
					player.velocity += to_p.normalized() * 9.0
				_nova_cd = randf_range(6.0, 8.0)
				_eye_light.light_energy = 0.8
				_orb_light.light_energy = 2.0
				_set_phase(P.DRIFT)
		P.BLINK_OUT:
			var w := clampf(_p_t / 0.45, 0.0, 1.0)
			_rig.scale = Vector3(1.0 - w * 0.8, 1.0 + w * 0.6, 1.0 - w * 0.8)
			_smoke.amount_ratio = 1.0
			if _p_t >= 0.45:
				_rig.visible = false
				global_position = _blink_spot()
				_recent_hits = 0.0
				_blink_cd = randf_range(8.0, 12.0)
				_set_phase(P.BLINK_IN)
				Sfx.play_at("blink", _eye_pos(), -2.0, 1.3)
		P.BLINK_IN:
			_rig.visible = true
			var w := clampf(_p_t / 0.4, 0.0, 1.0)
			_rig.scale = Vector3(0.2 + w * 0.8, 1.6 - w * 0.6, 0.2 + w * 0.8)
			if _p_t >= 0.4:
				_rig.scale = Vector3.ONE
				_smoke.amount_ratio = 0.3
				_cast_cd = minf(_cast_cd, 0.6)
				_set_phase(P.DRIFT)
		P.DYING:
			_animate_death(delta)
			return

	# the shockwave ring expands and fades
	if _nova_ring.visible:
		_nova_ring.scale += Vector3.ONE * delta * 9.0
		_nova_mat.albedo_color.a = maxf(_nova_mat.albedo_color.a - delta * 2.2, 0.0)
		if _nova_mat.albedo_color.a <= 0.0:
			_nova_ring.visible = false

	_knock = _knock.move_toward(Vector3.ZERO, delta * 8.0)
	velocity = velocity.lerp(want, 1.0 - exp(-3.0 * delta)) + _knock * delta * 6.0
	velocity.y = 0.0
	move_and_slide()
	global_position.y = 0.0
	if dist > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(to_p.x, to_p.z), 1.0 - exp(-4.0 * delta))
	_animate(delta)


func _blink_spot() -> Vector3:
	for i in 12:
		var a := randf() * TAU
		var r := randf_range(2.0, lair_half)
		var p := lair_center + Vector3(cos(a) * r, 0, sin(a) * r)
		if p.distance_to(player.global_position) > 5.5:
			return p
	return lair_center


func _fire(angle: float) -> void:
	var orb := _staff.to_global(Vector3(0, 1.3, 0))
	var aim := (player.global_position + Vector3.UP * 1.3 - orb).normalized()
	aim = aim.rotated(Vector3.UP, angle)
	var pr := Projectile.new()
	pr.vel = aim * 8.5
	pr.damage = 14.0
	pr.shooter = self
	pr.target = player
	pr.homing = 1.1
	pr.life = 4.5
	get_tree().current_scene.add_child(pr)
	pr.global_position = orb


func _animate(delta: float) -> void:
	var k := 1.0 - exp(-8.0 * delta)
	# hovering, swaying like something hung on a string
	_body.position.y = 1.25 + sin(_t * 1.3) * 0.08
	_body.rotation.z = sin(_t * 0.7) * 0.05
	_robe_node.rotation.y = sin(_t * 1.1) * 0.15
	_jaw.rotation.x = lerpf(_jaw.rotation.x, 0.0, k)
	var arm_r := Vector3(0.0, 0.0, 0.15)
	var arm_l := Vector3(0.2, 0.0, -0.15)
	var head_x := sin(_t * 0.5) * 0.08
	match phase:
		P.CAST:
			arm_r = Vector3(-1.3 * clampf(_p_t / 0.5, 0.0, 1.0), 0, 0.1)
			arm_l = Vector3(-1.0, 0, -0.3)
			_jaw.rotation.x = 0.35
		P.NOVA:
			var w := clampf(_p_t, 0.0, 1.0)
			arm_r = Vector3(-2.4 * w, 0, 0.3)
			arm_l = Vector3(-2.4 * w, 0, -0.5)
			head_x = -0.35 * w
			_jaw.rotation.x = 0.5 * w
		P.RISING:
			arm_l = Vector3(-1.6, 0, -0.6)
			head_x = -0.4 * (1.0 - _rise)
			_jaw.rotation.x = 0.45 * (1.0 - _rise)
	_arm_r.rotation = _arm_r.rotation.lerp(arm_r, k)
	_arm_l.rotation = _arm_l.rotation.lerp(arm_l, k)
	_head.rotation.x = lerpf(_head.rotation.x, head_x, k)
	_eye_light.light_energy = lerpf(_eye_light.light_energy, 0.8 + sin(_t * 3.0) * 0.2, 0.05)


func _animate_death(delta: float) -> void:
	# the robe empties, the bones clatter down, the crown rolls free
	var k := 1.0 - exp(-2.5 * delta)
	var w := clampf(_p_t / 2.5, 0.0, 1.0)
	_body.position.y = lerpf(_body.position.y, 0.15, k)
	_body.rotation.x = lerpf(_body.rotation.x, -0.9, k)
	_robe_node.scale = _robe_node.scale.lerp(Vector3(1.6, 0.15, 1.4), k)
	_head.position = _head.position.lerp(Vector3(0.35, -0.95, 0.5), k)
	_crown.position = _crown.position.lerp(Vector3(0.45, -0.1, 0.25), k)
	_crown.rotation.z = lerpf(_crown.rotation.z, 1.4, k)
	_arm_l.rotation = _arm_l.rotation.lerp(Vector3(-0.5, 0, -1.4), k)
	_arm_r.rotation = _arm_r.rotation.lerp(Vector3(-0.3, 0, 1.5), k)
	_eye_light.light_energy = lerpf(4.0, 0.0, w)
	_orb_light.light_energy = lerpf(6.0, 0.0, w)
	_eye_mat.albedo_color = Color(0.8, 3.0, 1.3).lerp(Color(0.02, 0.02, 0.02), w)
	_orb_mat.albedo_color = Color(0.6, 2.5, 1.1).lerp(Color(0.05, 0.08, 0.06), w)
	if _p_t > 2.0:
		_smoke.emitting = false
	if _p_t > 20.0:
		# leave the bones a while, then let the dark have them
		for m in _mats:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.albedo_color.a = maxf(m.albedo_color.a - delta * 0.5, 0.0)
		if _p_t > 22.5:
			queue_free()
