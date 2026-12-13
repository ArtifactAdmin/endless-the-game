class_name Projectile
extends Node3D
## A bolt of witch-fire: glowing core, trailing motes and its own light, so
## it lights the halls it flies through. Used by the lich and by the player's
## Soulfire spell.

var vel := Vector3.ZERO
var damage := 15.0
var hits := 1                 # sword-hit equivalents dealt to monsters
var from_player := false
var shooter: Node3D
var target: Node3D
var homing := 0.0
var life := 5.0
var color := Color(0.35, 1.0, 0.55)
var palette := 1
var light_energy := 2.6
var light_range := 6.0
var killer_text := "THE HOLLOW KING UNMADE YOU"

var _light: OmniLight3D
var _trail: GPUParticles3D
var _t := 0.0
var _dead := false


func _ready() -> void:
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.09
	sm.height = 0.18
	sm.radial_segments = 10
	sm.rings = 5
	core.mesh = sm
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.albedo_color = Color(color.r * 3.0 + 0.6, color.g * 3.0 + 0.6, color.b * 3.0 + 0.6)
	core.material_override = cm
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(core)
	var flame := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.45, 0.45)
	flame.mesh = q
	flame.material_override = Assets.make_flame_material(3.5, 3.0, palette)
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flame)

	_light = OmniLight3D.new()
	_light.light_color = color
	_light.light_energy = light_energy
	_light.omni_range = light_range
	_light.omni_attenuation = 1.4
	_light.light_volumetric_fog_energy = 1.0
	add_child(_light)

	_trail = GPUParticles3D.new()
	_trail.amount = 40
	_trail.lifetime = 0.6
	_trail.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.08
	pm.spread = 180.0
	pm.initial_velocity_min = 0.1
	pm.initial_velocity_max = 0.5
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.5
	pm.scale_max = 1.3
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([Color(color.r * 3.0, color.g * 3.0, color.b * 3.0, 1.0), Color(color.r, color.g, color.b, 0.0)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	_trail.process_material = pm
	_trail.draw_pass_1 = Assets.ember_mesh
	_trail.visibility_aabb = AABB(Vector3(-30, -30, -30), Vector3(60, 60, 60))
	add_child(_trail)


func _physics_process(delta: float) -> void:
	if _dead:
		return
	_t += delta
	life -= delta
	_light.light_energy = light_energy * (0.85 + 0.15 * sin(_t * 30.0))
	if homing > 0.0 and is_instance_valid(target):
		var want := (target.global_position + Vector3.UP * 1.3 - global_position).normalized()
		var spd := vel.length()
		vel = vel.normalized().lerp(want, clampf(homing * delta, 0.0, 1.0)).normalized() * spd
	var from := global_position
	var to := from + vel * delta
	var q := PhysicsRayQueryParameters3D.create(from, to)
	var ex: Array[RID] = []
	if is_instance_valid(shooter) and shooter is CollisionObject3D:
		ex.append((shooter as CollisionObject3D).get_rid())
	q.exclude = ex
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var col: Object = hit.collider
		if from_player and col is Goblin:
			for i in hits:
				(col as Goblin).take_hit(vel)
		elif not from_player and col is Player:
			var pl := col as Player
			pl.last_attacker = killer_text
			pl.take_damage(damage, from)
		_explode(hit.position)
		return
	global_position = to
	if from_player:
		# the shade cannot abide this fire
		for s in get_tree().get_nodes_in_group("shade"):
			if (s as Node3D).global_position.distance_to(global_position) < 3.5:
				s.flee()
	if life <= 0.0:
		_explode(global_position)


func _explode(at: Vector3) -> void:
	_dead = true
	global_position = at
	Sfx.play_at("bolt_hit", at, -2.0, randf_range(0.9, 1.15) * (1.2 if from_player else 1.0))
	for c in get_children():
		if c is MeshInstance3D:
			c.visible = false
	_trail.emitting = false
	var burst := GPUParticles3D.new()
	burst.one_shot = true
	burst.amount = 40
	burst.lifetime = 0.9
	burst.explosiveness = 1.0
	burst.local_coords = false
	var pm := ParticleProcessMaterial.new()
	pm.spread = 180.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 4.5
	pm.gravity = Vector3(0, -2.0, 0)
	pm.damping_min = 2.0
	pm.damping_max = 4.0
	pm.color_ramp = (_trail.process_material as ParticleProcessMaterial).color_ramp
	burst.process_material = pm
	burst.draw_pass_1 = Assets.ember_mesh
	add_child(burst)
	burst.emitting = true
	var tw := create_tween()
	tw.tween_property(_light, "light_energy", light_energy * 3.0, 0.05)
	tw.tween_property(_light, "light_energy", 0.0, 0.6)
	tw.tween_interval(0.5)
	tw.tween_callback(queue_free)
