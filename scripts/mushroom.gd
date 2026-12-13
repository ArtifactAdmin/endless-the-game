class_name MushroomMonster
extends Goblin
## A waddling fungal thing: crimson cap freckled with glowing spots that light
## its own little pool of the dark. It hops at you and headbutts, bursting
## spores. Weak, slow to wind up, and it often comes in pairs.

var _cap: Node3D
var _glow: OmniLight3D
var _spores: GPUParticles3D
var _spot_mat: StandardMaterial3D
var _glow_base := 0.55


func _init() -> void:
	walk_speed = 0.7
	run_speed = 2.5
	reach = 1.3
	damage = 14.0
	windup = 0.6
	lunge = 3.6
	hp = 2
	voice = "mushroom"
	display_name = "THE FUNGUS CLAIMED YOU"
	eye_height = 0.75
	body_radius = 0.32
	body_height = 1.05


func _lp(parent: Node3D, mesh: PrimitiveMesh, pos: Vector3, scl: Vector3, mat: Material, rot := Vector3.ZERO, jitter := 0.0) -> MeshInstance3D:
	return _piece(parent, Assets.low_poly(mesh, jitter, randi()), pos, scl, mat, rot)


func _build() -> void:
	var hue := randf_range(-0.04, 0.04)
	_skin = _mat(Color(0.6, 0.55, 0.45), 0.85)
	var cap_mat := _mat(Color.from_hsv(0.98 + hue, 0.8, 0.42), 0.5)
	cap_mat.rim_enabled = true
	cap_mat.rim = 0.3
	var gill_mat := _mat(Color(0.28, 0.2, 0.17), 0.9)
	_spot_mat = _mat(Color(0.75, 0.95, 0.85), 0.6)
	_spot_mat.emission_enabled = true
	_spot_mat.emission = Color(0.4, 1.0, 0.75)
	_spot_mat.emission_energy_multiplier = 1.6
	var eye := StandardMaterial3D.new()
	eye.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye.albedo_color = Color(0.6, 2.2, 1.6)
	eye.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mats.append(eye)
	var dark := _mat(Color(0.05, 0.03, 0.03), 1.0)

	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	cyl.radial_segments = 6
	cyl.rings = 1
	var taper := CylinderMesh.new()
	taper.top_radius = 0.36
	taper.bottom_radius = 0.5
	taper.height = 1.0
	taper.radial_segments = 7
	taper.rings = 2
	var dome := SphereMesh.new()
	dome.radius = 0.5
	dome.height = 0.5
	dome.is_hemisphere = true
	dome.radial_segments = 8
	dome.rings = 3
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 6
	ball.rings = 3

	_rig = Node3D.new()
	add_child(_rig)
	_body = Node3D.new()
	_body.position.y = 0.18
	_rig.add_child(_body)
	# squat, lumpy stalk
	_lp(_body, taper, Vector3(0, 0.33, 0), Vector3(0.5, 0.66, 0.46), _skin, Vector3.ZERO, 0.04)
	var mouth := MeshInstance3D.new()
	var mb := BoxMesh.new()
	mb.size = Vector3(0.16, 0.035, 0.04)
	mouth.mesh = mb
	mouth.material_override = dark
	mouth.position = Vector3(0, 0.36, 0.215)
	_body.add_child(mouth)
	for s in [-1.0, 1.0]:
		_piece(_body, ball, Vector3(s * 0.085, 0.5, 0.205), Vector3(0.075, 0.06, 0.04), eye)

	_head = Node3D.new()
	_head.position = Vector3(0, 0.66, 0)
	_body.add_child(_head)
	_cap = _head
	_lp(_head, dome, Vector3(0, 0.0, 0), Vector3(1.25, 0.95, 1.25), cap_mat, Vector3.ZERO, 0.06)
	_lp(_head, cyl, Vector3(0, 0.0, 0), Vector3(1.15, 0.05, 1.15), gill_mat)
	for k in randi_range(9, 13):
		var ang := randf() * TAU
		var el := randf_range(0.2, 1.3)
		var d := Vector3(cos(ang) * cos(el), sin(el) * 0.76, sin(ang) * cos(el))
		var sz := randf_range(0.045, 0.085)
		_lp(_head, ball, d * 0.6, Vector3(sz, sz * 0.5, sz), _spot_mat, Vector3(randf(), randf(), 0))

	for s in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(s * 0.24, 0.42, 0.02)
		arm.rotation.z = s * 0.5
		_body.add_child(arm)
		_lp(arm, taper, Vector3(0, -0.13, 0), Vector3(0.1, 0.28, 0.1), _skin)
		if s > 0.0:
			_arm_r = arm
		else:
			_arm_l = arm
		var leg := Node3D.new()
		leg.position = Vector3(s * 0.13, 0.2, 0)
		_rig.add_child(leg)
		_lp(leg, taper, Vector3(0, -0.1, 0.03), Vector3(0.16, 0.22, 0.2), _skin)
		if s > 0.0:
			_leg_r = leg
		else:
			_leg_l = leg

	_glow = OmniLight3D.new()
	_glow.light_color = Color(0.4, 1.0, 0.75)
	_glow.light_energy = _glow_base
	_glow.omni_range = 3.0
	_glow.omni_attenuation = 1.6
	_glow.light_volumetric_fog_energy = 1.2
	_glow.position.y = 1.15
	add_child(_glow)

	_spores = GPUParticles3D.new()
	_spores.one_shot = true
	_spores.emitting = false
	_spores.amount = 40
	_spores.lifetime = 2.4
	_spores.explosiveness = 0.9
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.35
	pm.direction = Vector3(0, 0.4, 1)
	pm.spread = 70.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 2.2
	pm.gravity = Vector3(0, -0.15, 0)
	pm.damping_min = 1.5
	pm.damping_max = 2.5
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	_spores.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.03, 0.03)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.albedo_color = Color(0.5, 1.4, 1.0, 0.8)
	qm.albedo_texture = Assets.ember_mesh.material.albedo_texture
	q.material = qm
	_spores.draw_pass_1 = q
	_spores.position = Vector3(0, 0.95, 0.15)
	_spores.local_coords = false
	add_child(_spores)

	for c in _rig.find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _animate(delta: float) -> void:
	var hs := Vector2(velocity.x, velocity.z).length()
	_gait += delta * hs * 7.0
	var moving := clampf(hs / 1.0, 0.0, 1.0)
	var k := 1.0 - exp(-12.0 * delta)
	# waddle: hop, squash on landing, cap wobbling on top
	var hop := absf(sin(_gait)) * 0.11 * moving
	var squash := (1.0 - absf(sin(_gait))) * 0.08 * moving
	var sy := 1.0 - squash
	var cap_x := sin(_t * 1.3) * 0.05
	var cap_z := sin(_gait) * 0.14 * moving + sin(_t * 0.9) * 0.04
	_leg_l.rotation.x = sin(_gait) * 0.6 * moving
	_leg_r.rotation.x = -sin(_gait) * 0.6 * moving
	_arm_l.rotation.x = -sin(_gait) * 0.5 * moving
	_arm_r.rotation.x = sin(_gait) * 0.5 * moving
	_glow.light_energy = _glow_base * (0.85 + 0.15 * sin(_t * 2.1))
	match state:
		State.WINDUP:
			# crouch, cap reared back, spots flaring
			var w := clampf(_state_t / windup, 0.0, 1.0)
			sy = lerpf(1.0, 0.72, w)
			cap_x = -0.45 * w
			_spot_mat.emission_energy_multiplier = lerpf(1.6, 5.0, w)
			_glow.light_energy = _glow_base * lerpf(1.0, 3.0, w)
		State.STRIKE:
			sy = 1.22
			cap_x = 0.55
			if not _spores.emitting and _state_t < 0.05:
				_spores.restart()
				Sfx.play_at("mushroom_hurt", _eye_pos(), -4.0, 1.6)
		State.STAGGER:
			sy = 0.85
			cap_x = -0.3
		State.DEAD:
			# deflates and collapses, glow guttering out
			_body.scale = _body.scale.lerp(Vector3(1.4, 0.25, 1.4), 1.0 - exp(-3.0 * delta))
			_cap.rotation.z = lerpf(_cap.rotation.z, 0.6, 1.0 - exp(-3.0 * delta))
			_glow.light_energy = move_toward(_glow.light_energy, 0.0, delta * 0.4)
			_spot_mat.emission_energy_multiplier = move_toward(_spot_mat.emission_energy_multiplier, 0.0, delta)
			return
	if state != State.WINDUP:
		_spot_mat.emission_energy_multiplier = lerpf(_spot_mat.emission_energy_multiplier, 1.6, k)
	_rig.position.y = hop
	_body.scale = _body.scale.lerp(Vector3(1.0 + (1.0 - sy) * 0.6, sy, 1.0 + (1.0 - sy) * 0.6), k)
	_cap.rotation.x = lerpf(_cap.rotation.x, cap_x, k)
	_cap.rotation.z = lerpf(_cap.rotation.z, cap_z, k)
