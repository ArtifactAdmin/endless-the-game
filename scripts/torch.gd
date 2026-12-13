class_name Torch
extends Node3D
## A wall sconce or a burning brazier: flame billboard, embers, smoke,
## a flickering shadowed light that wavers (so shadows waver too) and crackle.

var light: OmniLight3D
var flame_mat: ShaderMaterial
var base_energy := 3.0
var light_home := Vector3.ZERO
var safe_radius := 3.2
var _t := 0.0
var _noise := FastNoiseLite.new()
var _gust := 0.0
var _crackle: AudioStreamPlayer3D


func setup(brazier: bool, ghost := false) -> void:
	_t = randf() * 100.0
	_noise.seed = randi()
	_noise.frequency = 1.0
	add_to_group("torch")
	var flame_h := 0.55
	var flame_w := 0.32
	var flame_y := 0.0
	if brazier:
		flame_h = 1.05
		flame_w = 0.7
		flame_y = 0.9
		base_energy = 4.2
		safe_radius = 4.0
	else:
		_build_sconce()
	var flame := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(flame_w, flame_h)
	flame.mesh = q
	flame_mat = Assets.make_flame_material(4.0 if brazier else 3.4, 0.7 if ghost else 1.0, 1 if ghost else 0)
	flame.material_override = flame_mat
	flame.position = Vector3(0, flame_y + flame_h * 0.42, 0)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flame)

	var embers := GPUParticles3D.new()
	embers.amount = 14 if brazier else 7
	embers.lifetime = 2.2
	embers.process_material = Assets.ghost_ember_process if ghost else Assets.ember_process
	embers.draw_pass_1 = Assets.ember_mesh
	embers.position = Vector3(0, flame_y + 0.12, 0)
	embers.visibility_aabb = AABB(Vector3(-1, -0.5, -1), Vector3(2, 3, 2))
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(embers)

	var smoke := GPUParticles3D.new()
	smoke.amount = 10 if brazier else 6
	smoke.lifetime = 3.5
	smoke.process_material = Assets.smoke_process
	smoke.draw_pass_1 = Assets.smoke_mesh
	smoke.position = Vector3(0, flame_y + flame_h * 0.8, 0)
	smoke.visibility_aabb = AABB(Vector3(-1, -0.5, -1), Vector3(2, 3.5, 2))
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(smoke)

	light = OmniLight3D.new()
	light.light_color = Color(0.35, 1.0, 0.55) if ghost else Color(1.0, 0.62, 0.36)
	light.light_energy = base_energy
	light.omni_range = 13.0 if brazier else 10.0
	light.omni_attenuation = 1.9
	light.shadow_enabled = true
	light.shadow_bias = 0.06
	light.shadow_normal_bias = 1.2
	light.light_size = 0.12
	light.light_volumetric_fog_energy = 1.6
	light.light_specular = 0.7
	light.distance_fade_enabled = true
	light.distance_fade_begin = 34.0
	light.distance_fade_length = 10.0
	light.distance_fade_shadow = 24.0
	if ghost:
		base_energy = 2.2
		light.light_volumetric_fog_energy = 0.6
	light_home = Vector3(0, flame_y + flame_h * 0.5, 0)
	light.position = light_home
	add_child(light)

	var crackle := AudioStreamPlayer3D.new()
	crackle.stream = Sfx.streams.crackle
	crackle.bus = "World"
	crackle.volume_db = -6.0 if brazier else -10.0
	crackle.unit_size = 2.0
	crackle.max_distance = 16.0
	crackle.attenuation_filter_cutoff_hz = 3000.0
	crackle.position = light_home
	add_child(crackle)
	_crackle = crackle


func _ready() -> void:
	if _crackle:
		_crackle.play(randf() * 3.5)


func _build_sconce() -> void:
	var iron := Assets.iron_material()
	var arm := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.06, 0.06, 0.34)
	arm.mesh = b
	arm.position = Vector3(0, -0.2, -0.15)
	arm.rotation.x = deg_to_rad(-25)
	arm.material_override = iron
	add_child(arm)
	var plate := MeshInstance3D.new()
	var pb := BoxMesh.new()
	pb.size = Vector3(0.16, 0.3, 0.03)
	plate.mesh = pb
	plate.position = Vector3(0, -0.28, -0.31)
	plate.material_override = iron
	add_child(plate)
	var cup := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.1
	c.bottom_radius = 0.04
	c.height = 0.14
	c.radial_segments = 10
	cup.mesh = c
	cup.position = Vector3(0, -0.06, 0)
	cup.material_override = iron
	add_child(cup)
	var stick := MeshInstance3D.new()
	var s := CylinderMesh.new()
	s.top_radius = 0.03
	s.bottom_radius = 0.025
	s.height = 0.3
	s.radial_segments = 6
	stick.mesh = s
	stick.position = Vector3(0, -0.1, 0)
	stick.material_override = Assets.wood_material()
	add_child(stick)


func _process(delta: float) -> void:
	_t += delta
	if randf() < delta * 0.25:
		_gust = randf_range(0.25, 0.6)
	_gust = move_toward(_gust, 0.0, delta * 1.2)
	var n := _noise.get_noise_1d(_t * 7.0) * 0.6 + _noise.get_noise_1d(_t * 19.0 + 50.0) * 0.4
	light.light_energy = base_energy * (0.86 + 0.16 * n - _gust * 0.35)
	light.position = light_home + Vector3(
		_noise.get_noise_1d(_t * 5.0 + 10.0), _noise.get_noise_1d(_t * 4.0 + 20.0) * 0.6, _noise.get_noise_1d(_t * 5.0 + 30.0)) * 0.05
	flame_mat.set_shader_parameter("sputter", 1.0 - _gust * 0.4)
