class_name OilFlask
extends Node3D
## A small flask of lamp oil, glowing faintly amber where it lies.

var pid := ""
var amount := 40.0
var _t := 0.0
var _body: Node3D
var _light: OmniLight3D


func setup(p_id: String) -> void:
	pid = p_id
	add_to_group("pickup")
	_t = randf() * 10.0
	_body = Node3D.new()
	add_child(_body)
	var bottle := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.09
	bm.height = 0.17
	bm.radial_segments = 12
	bm.rings = 6
	bottle.mesh = bm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.5, 0.25, 0.05, 0.7)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.emission_enabled = true
	gm.emission = Color(1.0, 0.5, 0.12)
	gm.emission_energy_multiplier = 1.4
	gm.roughness = 0.05
	gm.metallic_specular = 1.0
	gm.rim_enabled = true
	gm.rim = 0.6
	bottle.material_override = gm
	bottle.position.y = 0.09
	_body.add_child(bottle)
	var neck := MeshInstance3D.new()
	var nm := CylinderMesh.new()
	nm.top_radius = 0.022
	nm.bottom_radius = 0.03
	nm.height = 0.07
	nm.radial_segments = 8
	neck.mesh = nm
	neck.material_override = gm
	neck.position.y = 0.2
	_body.add_child(neck)
	var cork := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.02
	cm.bottom_radius = 0.022
	cm.height = 0.035
	cm.radial_segments = 8
	cork.mesh = cm
	cork.material_override = Assets.wood_material()
	cork.position.y = 0.25
	_body.add_child(cork)

	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.55, 0.2)
	_light.light_energy = 0.45
	_light.omni_range = 2.2
	_light.position.y = 0.25
	_light.distance_fade_enabled = true
	_light.distance_fade_begin = 20.0
	_light.distance_fade_length = 6.0
	add_child(_light)


func _process(delta: float) -> void:
	_t += delta
	_light.light_energy = 0.35 + 0.15 * sin(_t * 2.3) + 0.05 * sin(_t * 7.1)
	_body.rotation.y += delta * 0.3
