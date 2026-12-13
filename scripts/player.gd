class_name Player
extends CharacterBody3D
## First-person explorer carrying an oil lantern. Weighty movement, head bob
## tied to footsteps, a lantern that lags behind the view and sputters when
## the oil runs low.

signal stepped(strength: float)
signal lantern_toggled(on: bool)
signal hurt(amount: float)
signal killed

const WALK := 2.6
const RUN := 4.6
const CROUCH := 1.3
const EYE := 1.62
const EYE_CROUCH := 1.0
const MAX_OIL := 100.0
const OIL_DRAIN := 0.5    # per second while lit

var enabled := false
var sensitivity := 0.0022
var oil := MAX_OIL
var lantern_on := true
var stamina := 1.0
var dread := 0.0
var health := 100.0
var last_attacker := ""
var has_spell := false
const SPELL_COST := 6.0
var _spell_cd := 0.0
var _flare := 0.0
const MAX_HEALTH := 100.0
var sword: Node3D
var _attack_t := -1.0
var _attack_hit := false
var _since_hurt := 99.0
var shake := 0.0

var head: Node3D
var camera: Camera3D
var hand: Node3D
var lantern_light: OmniLight3D
var flame: MeshInstance3D
var flame_mat: ShaderMaterial
var dust: GPUParticles3D

var _yaw := 0.0
var _pitch := 0.0
var _bob := 0.0
var _step_sign := 1.0
var _t := 0.0
var _sway := Vector2.ZERO
var _noise := FastNoiseLite.new()
var _roll := 0.0
var _light_energy := 0.0
var _exhausted := false


func _ready() -> void:
	_noise.frequency = 1.0
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.75
	col.shape = cap
	col.position.y = 0.875
	add_child(col)
	floor_max_angle = deg_to_rad(50.0)
	floor_snap_length = 0.45
	safe_margin = 0.02

	head = Node3D.new()
	head.position.y = EYE
	add_child(head)
	camera = Camera3D.new()
	camera.fov = 72.0
	camera.near = 0.04
	camera.far = 110.0
	head.add_child(camera)
	camera.current = true
	_build_lantern()
	_build_sword()

	dust = GPUParticles3D.new()
	dust.amount = 260
	dust.lifetime = 9.0
	dust.preprocess = 9.0
	dust.process_material = Assets.dust_process
	dust.draw_pass_1 = Assets.dust_mesh
	dust.visibility_aabb = AABB(Vector3(-10, -5, -10), Vector3(20, 10, 20))
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust.position.y = 1.5
	add_child(dust)


func set_yaw(y: float) -> void:
	_yaw = y
	rotation.y = y


func _build_lantern() -> void:
	hand = Node3D.new()
	hand.position = Vector3(-0.3, -0.34, -0.62)
	hand.scale = Vector3.ONE * 0.85
	camera.add_child(hand)
	var iron := Assets.iron_material()

	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.07
	bm.bottom_radius = 0.078
	bm.height = 0.035
	bm.radial_segments = 12
	base.mesh = bm
	base.position.y = -0.1
	base.material_override = iron
	hand.add_child(base)
	var cap := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.018
	cm.bottom_radius = 0.078
	cm.height = 0.07
	cm.radial_segments = 12
	cap.mesh = cm
	cap.position.y = 0.11
	cap.material_override = iron
	hand.add_child(cap)
	for k in 4:
		var bar := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(0.01, 0.19, 0.01)
		bar.mesh = b
		var a := k * PI * 0.5 + PI * 0.25
		bar.position = Vector3(cos(a) * 0.066, 0.0, sin(a) * 0.066)
		bar.material_override = iron
		hand.add_child(bar)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.035
	tm.outer_radius = 0.045
	tm.rings = 12
	tm.ring_segments = 6
	ring.mesh = tm
	ring.rotation.x = PI * 0.5
	ring.position.y = 0.175
	ring.material_override = iron
	hand.add_child(ring)
	var glass := MeshInstance3D.new()
	var gm := CylinderMesh.new()
	gm.top_radius = 0.06
	gm.bottom_radius = 0.06
	gm.height = 0.17
	gm.radial_segments = 14
	glass.mesh = gm
	glass.material_override = Assets.glass_material
	hand.add_child(glass)
	flame = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.1)
	flame.mesh = q
	flame_mat = Assets.make_flame_material(3.0, 1.3)
	flame.material_override = flame_mat
	flame.position.y = -0.03
	hand.add_child(flame)
	for c in hand.get_children():
		if c is GeometryInstance3D:
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# render layer 2: the lantern is not lit by its own flame (it would blow out)
			(c as VisualInstance3D).layers = 2

	lantern_light = OmniLight3D.new()
	lantern_light.light_color = Color(1.0, 0.76, 0.52)
	lantern_light.omni_range = 10.0
	lantern_light.omni_attenuation = 2.1
	lantern_light.shadow_enabled = true
	lantern_light.shadow_bias = 0.04
	lantern_light.shadow_normal_bias = 1.0
	lantern_light.light_size = 0.05
	lantern_light.light_volumetric_fog_energy = 0.15
	lantern_light.position = Vector3(0, 0.02, 0)
	lantern_light.light_cull_mask = 0xFFFFF & ~2
	hand.add_child(lantern_light)


func _build_sword() -> void:
	sword = Node3D.new()
	camera.add_child(sword)
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.55, 0.56, 0.58)
	steel.metallic = 0.45
	steel.roughness = 0.38
	steel.rim_enabled = true
	steel.rim = 0.25
	var dark := Assets.iron_material()
	var parts := [
		# [size, position] — blade along +Y, grip at the origin
		[Vector3(0.045, 0.72, 0.008), Vector3(0, 0.47, 0), steel],      # blade
		[Vector3(0.012, 0.7, 0.014), Vector3(0, 0.46, 0), steel],       # fuller ridge
		[Vector3(0.2, 0.025, 0.035), Vector3(0, 0.1, 0), dark],         # crossguard
		[Vector3(0.03, 0.17, 0.03), Vector3(0, 0.0, 0), Assets.wood_material()],  # grip
		[Vector3(0.045, 0.04, 0.045), Vector3(0, -0.1, 0), dark],       # pommel
	]
	for p in parts:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = p[0]
		mi.mesh = b
		mi.position = p[1]
		mi.material_override = p[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		sword.add_child(mi)
	# tapered tip
	var tip := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.045, 0.09, 0.008)
	tip.mesh = pm
	tip.position = Vector3(0, 0.875, 0)
	tip.material_override = steel
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sword.add_child(tip)


func attack() -> void:
	if _attack_t >= 0.0:
		return
	_attack_t = 0.0
	_attack_hit = false
	Sfx.play_2d("swing", -6.0, randf_range(0.9, 1.1))


## Soulfire: the Hollow King's grimoire teaches you to pour lantern oil into
## a bolt of pale blue fire that lights every hall it passes through.
func cast_spell() -> void:
	if not has_spell or _spell_cd > 0.0:
		return
	if oil < SPELL_COST:
		Sfx.play_2d("douse", -8.0, 1.6)
		return
	oil -= SPELL_COST
	_spell_cd = 0.75
	_flare = 1.0
	Sfx.play_2d("spell_cast", -3.0, randf_range(0.95, 1.05))
	var pr := Projectile.new()
	var fwd := -camera.global_basis.z
	pr.vel = fwd * 17.0
	pr.from_player = true
	pr.shooter = self
	pr.hits = 2
	pr.life = 3.2
	pr.color = Color(0.45, 0.7, 1.0)
	pr.palette = 2
	pr.light_energy = 4.0
	pr.light_range = 9.0
	get_tree().current_scene.add_child(pr)
	pr.global_position = hand.global_position + fwd * 0.3 + Vector3.UP * 0.05


func take_damage(amount: float, from: Vector3) -> void:
	if health <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	_since_hurt = 0.0
	shake = maxf(shake, 0.7)
	var away := global_position - from
	away.y = 0.0
	velocity += away.normalized() * 3.0
	Sfx.play_2d("hit", -2.0, randf_range(0.7, 0.85), "Master")
	hurt.emit(amount)
	if health <= 0.0:
		killed.emit()


func _sword_pose(delta: float, amp: float) -> void:
	var rest_pos := Vector3(0.3, -0.4, -0.55)
	var rest_rot := Vector3(deg_to_rad(-34), deg_to_rad(-8), deg_to_rad(8))
	var pos := rest_pos
	var rot := rest_rot
	if _attack_t >= 0.0:
		_attack_t += delta / 0.5
		var a := _attack_t
		if a < 0.28:
			# wind up: draw back and up over the shoulder
			var w := smoothstep(0.0, 1.0, a / 0.28)
			pos = rest_pos.lerp(Vector3(0.42, -0.2, -0.35), w)
			rot = rest_rot.lerp(Vector3(deg_to_rad(10), deg_to_rad(-20), deg_to_rad(-55)), w)
		elif a < 0.5:
			# the cut: a hard diagonal slash across the body
			var w := smoothstep(0.0, 1.0, (a - 0.28) / 0.22)
			pos = Vector3(0.42, -0.2, -0.35).lerp(Vector3(-0.3, -0.5, -0.45), w)
			rot = Vector3(deg_to_rad(10), deg_to_rad(-20), deg_to_rad(-55)).lerp(Vector3(deg_to_rad(-85), deg_to_rad(25), deg_to_rad(75)), w)
			if not _attack_hit and a > 0.38:
				_attack_hit = true
				_resolve_hit()
		else:
			var w := smoothstep(0.0, 1.0, (a - 0.5) / 0.5)
			pos = Vector3(-0.3, -0.5, -0.45).lerp(rest_pos, w)
			rot = Vector3(deg_to_rad(-85), deg_to_rad(25), deg_to_rad(75)).lerp(rest_rot, w)
		if _attack_t >= 1.0:
			_attack_t = -1.0
	else:
		pos += Vector3(-sin(_bob) * 0.012 * amp - _sway.x * 0.5, -absf(cos(_bob)) * 0.012 * amp + _sway.y * 0.5, 0)
		rot += Vector3(_sway.y * 1.5, 0, -_sway.x * 2.0)
	sword.position = pos
	sword.rotation = rot


func _resolve_hit() -> void:
	var fwd := -camera.global_basis.z
	var origin := camera.global_position
	var landed := false
	for g in get_tree().get_nodes_in_group("monster"):
		var gob := g as Goblin
		if gob.state == Goblin.State.DEAD:
			continue
		var to := gob.global_position + Vector3.UP * 0.7 - origin
		if to.length() > 2.5:
			continue
		var flat_to := Vector3(to.x, 0, to.z).normalized()
		var flat_fwd := Vector3(fwd.x, 0, fwd.z).normalized()
		if flat_to.dot(flat_fwd) < 0.55:
			continue
		gob.take_hit(flat_to)
		landed = true
	if landed:
		Sfx.play_2d("hit", 0.0, randf_range(1.0, 1.15))
		shake = maxf(shake, 0.35)


func _unhandled_input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		attack()
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		cast_spell()
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * sensitivity
		_pitch = clampf(_pitch - event.relative.y * sensitivity, deg_to_rad(-85), deg_to_rad(85))
		_sway += Vector2(event.relative.x, event.relative.y) * 0.00035
	if event.is_action_pressed("lantern"):
		toggle_lantern()


func toggle_lantern() -> void:
	if not lantern_on and oil <= 0.0:
		Sfx.play_2d("douse", -12.0, 1.4)
		return
	lantern_on = not lantern_on
	Sfx.play_2d("ignite" if lantern_on else "douse", -6.0, randf_range(0.9, 1.1))
	lantern_toggled.emit(lantern_on)


func add_oil(amount: float) -> void:
	oil = minf(oil + amount, MAX_OIL)


func light_radius() -> float:
	if not lantern_on or oil <= 0.0:
		return 0.0
	return lantern_light.omni_range


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= 20.0 * delta
	var input := Vector2.ZERO
	var crouch := false
	var run := false
	if enabled:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
		crouch = Input.is_action_pressed("crouch")
		run = Input.is_action_pressed("sprint") and input.y < -0.1 and not crouch and not _exhausted
	var speed := CROUCH if crouch else (RUN if run else WALK)
	speed *= lerpf(1.0, 0.85, dread)
	if run and input.length() > 0.1:
		stamina = maxf(stamina - delta / 7.0, 0.0)
		if stamina <= 0.0:
			_exhausted = true
			Sfx.play_2d("breath", -8.0, randf_range(0.9, 1.05), "Master")
	else:
		stamina = minf(stamina + delta / 5.0, 1.0)
		if _exhausted and stamina > 0.4:
			_exhausted = false

	rotation.y = _yaw
	head.rotation.x = _pitch
	var dir := (transform.basis * Vector3(input.x, 0, input.y))
	if dir.length() > 1.0:
		dir = dir.normalized()
	var target := dir * speed
	var accel := 10.0 if dir.length() > 0.05 else 12.0
	var k := 1.0 - exp(-accel * delta)
	velocity.x = lerpf(velocity.x, target.x, k)
	velocity.z = lerpf(velocity.z, target.z, k)
	move_and_slide()

	head.position.y = lerpf(head.position.y, EYE_CROUCH if crouch else EYE, 1.0 - exp(-9.0 * delta))

	var hspeed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and hspeed > 0.25:
		_bob += delta * hspeed * 4.2
		var s := signf(sin(_bob))
		if s != _step_sign:
			_step_sign = s
			stepped.emit(clampf(hspeed / RUN, 0.2, 1.0) * (0.5 if crouch else 1.0))
	else:
		# settle to the nearest footfall
		_bob = lerpf(_bob, roundf(_bob / PI) * PI, 1.0 - exp(-6.0 * delta))
	_roll = lerpf(_roll, -input.x * 0.018, 1.0 - exp(-6.0 * delta))


func _process(delta: float) -> void:
	_t += delta
	var hspeed := Vector2(velocity.x, velocity.z).length()
	var amp := clampf(hspeed / WALK, 0.0, 1.6)
	# head bob: lowest at each footfall, swaying side to side
	var bob_y := (absf(sin(_bob)) - 0.5) * 0.05 * amp
	var bob_x := cos(_bob) * 0.025 * amp
	# idle breathing, quicker under dread
	var breath_rate := lerpf(1.3, 3.2, dread)
	var breath := sin(_t * breath_rate) * 0.006 * (1.0 + dread)
	shake = move_toward(shake, 0.0, delta * 0.8)
	var sh := shake * shake
	var shake_v := Vector3(_noise.get_noise_2d(_t * 25.0, 0.0), _noise.get_noise_2d(0.0, _t * 25.0), 0) * sh * 0.08
	var dread_wobble := Vector2(_noise.get_noise_2d(_t * 0.7, 3.0), _noise.get_noise_2d(7.0, _t * 0.6)) * dread * dread * 0.03
	camera.position = Vector3(bob_x, bob_y + breath, 0) + shake_v
	camera.rotation = Vector3(breath * 0.6 + dread_wobble.y + shake_v.y * 0.3, dread_wobble.x, _roll + bob_x * 0.15 + dread_wobble.x * 0.5)
	camera.fov = lerpf(camera.fov, 72.0 + (3.0 if hspeed > WALK + 0.5 else 0.0) - dread * 4.0, 1.0 - exp(-4.0 * delta))

	# lantern lags the view, swings with each step
	_sway = _sway.lerp(Vector2.ZERO, 1.0 - exp(-7.0 * delta))
	var swing := sin(_bob) * 0.012 * amp
	hand.position = Vector3(-0.3 - _sway.x * 0.6 + swing, -0.34 + _sway.y * 0.6 - absf(cos(_bob)) * 0.01 * amp, -0.62)
	hand.rotation = Vector3(_sway.y * 2.0, 0, -_sway.x * 2.5 + swing * 3.0)

	_sword_pose(delta, amp)
	_spell_cd -= delta
	_flare = move_toward(_flare, 0.0, delta * 3.0)
	_since_hurt += delta
	if _since_hurt > 6.0 and health > 0.0:
		health = minf(health + delta * 2.5, MAX_HEALTH)

	# oil and the flame
	if lantern_on:
		oil = maxf(oil - OIL_DRAIN * delta, 0.0)
		if oil <= 0.0:
			lantern_on = false
			Sfx.play_2d("douse", -4.0, 0.8)
			lantern_toggled.emit(false)
	var ok := clampf(oil / MAX_OIL, 0.0, 1.0)
	var sputter := 1.0
	if lantern_on and ok < 0.18:
		var dying := 1.0 - ok / 0.18
		sputter = 1.0 - dying * 0.6 * absf(_noise.get_noise_1d(_t * 14.0)) * 2.0
		if randf() < delta * dying * 3.0:
			sputter *= 0.2
	var n := _noise.get_noise_1d(_t * 8.0) * 0.6 + _noise.get_noise_1d(_t * 21.0 + 40.0) * 0.4
	var target_e := 0.0
	if lantern_on:
		target_e = lerpf(0.9, 2.1, sqrt(ok)) * (1.0 + 0.1 * n) * sputter
	_light_energy = lerpf(_light_energy, target_e, 1.0 - exp(-(30.0 if target_e < _light_energy else 8.0) * delta))
	lantern_light.light_energy = _light_energy + _flare * 4.0
	lantern_light.light_color = Color(1.0, 0.76, 0.52).lerp(Color(0.5, 0.75, 1.0), _flare)
	lantern_light.omni_range = lerpf(4.5, 11.0, sqrt(ok))
	lantern_light.position = Vector3(n * 0.006, 0.02, 0)
	flame.visible = _light_energy > 0.05
	flame_mat.set_shader_parameter("sputter", clampf(_light_energy / 1.5, 0.0, 1.0))
	Assets.glass_material.albedo_color = Color(0.9, 0.42, 0.12, clampf(_light_energy * 0.1, 0.02, 0.22))
