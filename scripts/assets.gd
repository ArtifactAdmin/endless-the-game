extends Node
## Autoload "Assets": loads kit meshes from the GLB exports, rebuilds them with
## the dungeon surface shader, and owns the shared effect resources.

const GLB_DIR := "res://dungeon-assets/exports/glb/"
const SUFFIX := ["", "_v1", "_v2", "_v3", "_v4", "_v5"]

var surface_shader: Shader = preload("res://shaders/dungeon_surface.gdshader")
var flame_shader: Shader = preload("res://shaders/flame.gdshader")
var shade_shader: Shader = preload("res://shaders/shade.gdshader")

var noise_tex: NoiseTexture2D
var ember_process: ParticleProcessMaterial
var ember_mesh: QuadMesh
var ghost_ember_process: ParticleProcessMaterial
var smoke_process: ParticleProcessMaterial
var smoke_mesh: QuadMesh
var dust_process: ParticleProcessMaterial
var dust_mesh: QuadMesh
var drip_process: ParticleProcessMaterial
var drip_mesh: QuadMesh
var mist_material: FogMaterial
var glass_material: StandardMaterial3D
var eye_material: StandardMaterial3D

var _mesh_cache := {}
var _mat_cache := {}


func _ready() -> void:
	noise_tex = NoiseTexture2D.new()
	noise_tex.width = 512
	noise_tex.height = 512
	noise_tex.seamless = true
	noise_tex.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.006
	fn.fractal_octaves = 5
	fn.fractal_gain = 0.55
	noise_tex.noise = fn
	_build_effects()


## Mesh for a kit asset at a decay variant (0..5). `role` swaps the material
## behaviour: "" (natural), "ceiling" or "chain".
func get_mesh(asset: String, variant: int, role := "") -> Mesh:
	variant = clampi(variant, 0, 5)
	var key: String = asset + SUFFIX[variant] + "|" + role
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var ps: PackedScene = load(GLB_DIR + asset + SUFFIX[variant] + ".glb")
	var root := ps.instantiate()
	var mi := _find_mesh(root)
	var src: Mesh = mi.mesh
	var mesh := ArrayMesh.new()
	for i in src.get_surface_count():
		mesh.add_surface_from_arrays(src.surface_get_primitive_type(i), src.surface_get_arrays(i))
		mesh.surface_set_material(i, _convert(src.surface_get_material(i), role, variant))
	root.free()
	_mesh_cache[key] = mesh
	return mesh


func iron_material() -> Material:
	return get_mesh("chain_short", 1).surface_get_material(0)


func wood_material() -> Material:
	return get_mesh("stool", 4).surface_get_material(0)


func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r:
			return r
	return null


func _convert(src: Material, role: String, variant: int) -> Material:
	var std := src as StandardMaterial3D
	var mname := src.resource_name
	var kind := 0
	if mname.begins_with("stone_floor"):
		kind = 1
	elif mname.begins_with("wood"):
		kind = 2
	elif mname.begins_with("iron"):
		kind = 3
	if role == "ceiling":
		kind = 4
	elif role == "chain":
		kind = 5
	var key := "%s|%d" % [mname, kind]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var sm := ShaderMaterial.new()
	sm.shader = surface_shader
	sm.set_shader_parameter("albedo_tex", std.albedo_texture)
	sm.set_shader_parameter("normal_tex", std.normal_texture)
	sm.set_shader_parameter("noise_tex", noise_tex)
	sm.set_shader_parameter("roughness_base", std.roughness)
	sm.set_shader_parameter("metallic_base", std.metallic)
	sm.set_shader_parameter("normal_depth", 1.4 if kind != 3 else 0.8)
	sm.set_shader_parameter("surface_kind", kind)
	sm.set_shader_parameter("decay", variant / 5.0)
	_mat_cache[key] = sm
	return sm


func make_flame_material(intensity: float, speed: float, palette := 0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = flame_shader
	m.set_shader_parameter("palette", palette)
	m.set_shader_parameter("intensity", intensity)
	m.set_shader_parameter("speed", speed)
	m.set_shader_parameter("seed", randf() * 10.0)
	return m


func _gradient(stops: Array) -> GradientTexture1D:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for s in stops:
		offs.append(s[0])
		cols.append(s[1])
	g.offsets = offs
	g.colors = cols
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


func _soft_dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	return t


func _build_effects() -> void:
	var dot := _soft_dot()

	# embers rising from flames
	ember_process = ParticleProcessMaterial.new()
	ember_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	ember_process.emission_sphere_radius = 0.08
	ember_process.direction = Vector3.UP
	ember_process.spread = 25.0
	ember_process.initial_velocity_min = 0.4
	ember_process.initial_velocity_max = 1.1
	ember_process.gravity = Vector3(0, 0.35, 0)
	ember_process.damping_min = 0.3
	ember_process.damping_max = 0.8
	ember_process.turbulence_enabled = true
	ember_process.turbulence_noise_strength = 1.6
	ember_process.turbulence_noise_scale = 2.5
	ember_process.turbulence_influence_min = 0.08
	ember_process.turbulence_influence_max = 0.2
	ember_process.scale_min = 0.4
	ember_process.scale_max = 1.0
	ember_process.color_ramp = _gradient([[0.0, Color(3.0, 1.4, 0.4, 1)], [0.5, Color(2.0, 0.5, 0.1, 0.9)], [1.0, Color(0.6, 0.05, 0.0, 0)]])
	ghost_ember_process = ember_process.duplicate()
	ghost_ember_process.color_ramp = _gradient([[0.0, Color(0.8, 2.5, 1.2, 1)], [0.5, Color(0.2, 1.4, 0.5, 0.9)], [1.0, Color(0.0, 0.3, 0.1, 0)]])
	ember_mesh = QuadMesh.new()
	ember_mesh.size = Vector2(0.025, 0.025)
	var em := StandardMaterial3D.new()
	em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	em.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	em.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	em.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	em.vertex_color_use_as_albedo = true
	em.albedo_texture = dot
	em.disable_fog = true
	ember_mesh.material = em

	# thin smoke curling off the flames
	smoke_process = ParticleProcessMaterial.new()
	smoke_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	smoke_process.emission_sphere_radius = 0.05
	smoke_process.direction = Vector3.UP
	smoke_process.spread = 10.0
	smoke_process.initial_velocity_min = 0.3
	smoke_process.initial_velocity_max = 0.6
	smoke_process.gravity = Vector3(0, 0.15, 0)
	smoke_process.turbulence_enabled = true
	smoke_process.turbulence_noise_strength = 0.6
	smoke_process.turbulence_noise_scale = 1.5
	smoke_process.scale_min = 0.6
	smoke_process.scale_max = 1.0
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.3))
	sc.add_point(Vector2(1, 1.6))
	var sct := CurveTexture.new()
	sct.curve = sc
	smoke_process.scale_curve = sct
	smoke_process.angle_min = -180.0
	smoke_process.angle_max = 180.0
	smoke_process.color_ramp = _gradient([[0.0, Color(0.1, 0.1, 0.1, 0.0)], [0.2, Color(0.12, 0.11, 0.1, 0.35)], [1.0, Color(0.05, 0.05, 0.05, 0.0)]])
	smoke_mesh = QuadMesh.new()
	smoke_mesh.size = Vector2(0.35, 0.35)
	var smm := StandardMaterial3D.new()
	smm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smm.vertex_color_use_as_albedo = true
	smm.albedo_texture = dot
	smm.roughness = 1.0
	smoke_mesh.material = smm

	# dust motes hanging in the air: lit, so they only show inside light
	dust_process = ParticleProcessMaterial.new()
	dust_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	dust_process.emission_box_extents = Vector3(7, 2.5, 7)
	dust_process.gravity = Vector3(0, -0.01, 0)
	dust_process.initial_velocity_min = 0.0
	dust_process.initial_velocity_max = 0.05
	dust_process.spread = 180.0
	dust_process.turbulence_enabled = true
	dust_process.turbulence_noise_strength = 0.4
	dust_process.turbulence_noise_scale = 3.0
	dust_process.turbulence_noise_speed_random = 0.3
	dust_process.turbulence_influence_min = 0.02
	dust_process.turbulence_influence_max = 0.06
	dust_process.scale_min = 0.4
	dust_process.scale_max = 1.2
	dust_process.color_ramp = _gradient([[0.0, Color(1, 1, 1, 0)], [0.2, Color(1, 1, 1, 1)], [0.8, Color(1, 1, 1, 1)], [1.0, Color(1, 1, 1, 0)]])
	dust_mesh = QuadMesh.new()
	dust_mesh.size = Vector2(0.012, 0.012)
	var dm := StandardMaterial3D.new()
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	dm.vertex_color_use_as_albedo = true
	dm.albedo_color = Color(0.9, 0.85, 0.75)
	dm.albedo_texture = dot
	dm.roughness = 0.6
	dust_mesh.material = dm

	# water dripping from the ceiling
	drip_process = ParticleProcessMaterial.new()
	drip_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	drip_process.emission_box_extents = Vector3(1.2, 0.0, 1.2)
	drip_process.direction = Vector3.DOWN
	drip_process.spread = 0.0
	drip_process.initial_velocity_min = 0.0
	drip_process.initial_velocity_max = 0.2
	drip_process.gravity = Vector3(0, -9.8, 0)
	drip_mesh = QuadMesh.new()
	drip_mesh.size = Vector2(0.012, 0.09)
	var drm := StandardMaterial3D.new()
	drm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	drm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	drm.albedo_color = Color(0.6, 0.7, 0.8, 0.8)
	drm.albedo_texture = dot
	drm.metallic_specular = 1.0
	drm.roughness = 0.05
	drip_mesh.material = drm

	# low ground mist
	mist_material = FogMaterial.new()
	mist_material.density = 0.9
	mist_material.albedo = Color(0.55, 0.6, 0.68)
	mist_material.height_falloff = 1.6
	mist_material.edge_fade = 0.6
	var n3 := NoiseTexture3D.new()
	n3.width = 48
	n3.height = 24
	n3.depth = 48
	n3.seamless = true
	var nf := FastNoiseLite.new()
	nf.frequency = 0.06
	nf.fractal_octaves = 3
	n3.noise = nf
	mist_material.density_texture = n3

	glass_material = StandardMaterial3D.new()
	glass_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glass_material.albedo_color = Color(0.9, 0.42, 0.12, 0.25)
	glass_material.disable_fog = true
	glass_material.cull_mode = BaseMaterial3D.CULL_DISABLED

	eye_material = StandardMaterial3D.new()
	eye_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye_material.albedo_color = Color(2.2, 2.0, 1.6)
	eye_material.disable_fog = true


## Flat-shaded low-poly version of a primitive mesh: every triangle gets its
## own face normal. `jitter` nudges vertices by a hash of their position, so
## shared corners move together and the surface stays closed but lumpy.
func low_poly(src: PrimitiveMesh, jitter := 0.0, seed := 0) -> ArrayMesh:
	var arrays := src.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if jitter > 0.0:
		for i in verts.size():
			var p := verts[i]
			var key := Vector3i(roundi(p.x * 1000.0), roundi(p.y * 1000.0), roundi(p.z * 1000.0))
			var h := hash([key, seed])
			var off := Vector3(float(h & 1023), float((h >> 10) & 1023), float((h >> 20) & 1023)) / 1023.0 - Vector3.ONE * 0.5
			verts[i] = p + off * jitter
	var out_v := PackedVector3Array()
	var out_n := PackedVector3Array()
	for t in range(0, idx.size(), 3):
		var a := verts[idx[t]]
		var b := verts[idx[t + 1]]
		var c := verts[idx[t + 2]]
		var n := (b - a).cross(c - a)
		if n.length_squared() < 1e-12:
			continue
		n = n.normalized()
		if n.dot(norms[idx[t]] + norms[idx[t + 1]] + norms[idx[t + 2]]) < 0.0:
			n = -n
		out_v.append_array([a, b, c])
		out_n.append_array([n, n, n])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = out_v
	arr[Mesh.ARRAY_NORMAL] = out_n
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
