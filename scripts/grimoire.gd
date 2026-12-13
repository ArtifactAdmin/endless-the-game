class_name Grimoire
extends Node3D
## The Hollow King's spellbook, hanging in the air where he fell.

var _book: Node3D
var _t := 0.0
var _light: OmniLight3D


func _ready() -> void:
	add_to_group("grimoire")
	_book = Node3D.new()
	_book.position.y = 1.1
	add_child(_book)
	var cover := StandardMaterial3D.new()
	cover.albedo_color = Color(0.08, 0.12, 0.07)
	cover.roughness = 0.6
	var pages := StandardMaterial3D.new()
	pages.albedo_color = Color(0.55, 0.5, 0.38)
	pages.roughness = 0.9
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.5, 0.36, 0.12)
	gold.metallic = 0.8
	gold.roughness = 0.35
	var rune := StandardMaterial3D.new()
	rune.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rune.albedo_color = Color(0.6, 2.6, 1.2)
	var parts := [
		[Vector3(0.3, 0.025, 0.4), Vector3(0, 0.045, 0), cover],     # front board
		[Vector3(0.3, 0.025, 0.4), Vector3(0, -0.045, 0), cover],    # back board
		[Vector3(0.28, 0.07, 0.38), Vector3(0.01, 0, 0), pages],      # page block
		[Vector3(0.03, 0.115, 0.4), Vector3(-0.145, 0, 0), cover],   # spine
		[Vector3(0.06, 0.12, 0.05), Vector3(0.15, 0, 0), gold],       # clasp
		[Vector3(0.12, 0.004, 0.12), Vector3(0.01, 0.06, 0), rune],   # sigil on the cover
	]
	for p in parts:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = p[0]
		mi.mesh = b
		mi.position = p[1]
		mi.material_override = p[2]
		_book.add_child(mi)
	_book.rotation.x = 0.3

	_light = OmniLight3D.new()
	_light.light_color = Color(0.4, 1.0, 0.6)
	_light.light_energy = 1.4
	_light.omni_range = 4.5
	_light.light_volumetric_fog_energy = 2.0
	_light.position.y = 1.1
	add_child(_light)

	var motes := GPUParticles3D.new()
	motes.amount = 24
	motes.lifetime = 2.0
	motes.process_material = Assets.ghost_ember_process
	motes.draw_pass_1 = Assets.ember_mesh
	motes.position.y = 0.9
	add_child(motes)


func _process(delta: float) -> void:
	_t += delta
	_book.rotation.y += delta * 0.7
	_book.position.y = 1.1 + sin(_t * 1.6) * 0.08
	_light.light_energy = 1.2 + sin(_t * 2.3) * 0.3
