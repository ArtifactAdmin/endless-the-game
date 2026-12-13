class_name Shade
extends Node3D
## The thing that follows you through the dark. It watches from beyond your
## light and flees it; if your flame dies it comes for you, through the walls.

signal caught

enum State { RISING, WATCHING, HUNTING, FLEEING, GONE }

var state := State.RISING
var dissolve := 1.0
var life := 12.0
var speed := 1.3
var _mats: Array[ShaderMaterial] = []
var _eyes: Array[MeshInstance3D] = []
var _t := 0.0
var _hum: AudioStreamPlayer3D


func _ready() -> void:
	add_to_group("shade")
	var mat := ShaderMaterial.new()
	mat.shader = Assets.shade_shader
	_mats.append(mat)
	# a tall, too-thin figure: body, hunched head, long arms
	_part(CapsuleMesh.new(), Vector3(0, 1.15, 0), Vector3(0.36, 1.9, 0.26), Vector3.ZERO, mat)
	_part(SphereMesh.new(), Vector3(0, 2.18, 0.08), Vector3(0.3, 0.38, 0.3), Vector3(0.3, 0, 0), mat)
	_part(CapsuleMesh.new(), Vector3(-0.26, 1.05, 0.05), Vector3(0.1, 1.55, 0.1), Vector3(0.1, 0, -0.12), mat)
	_part(CapsuleMesh.new(), Vector3(0.26, 1.05, 0.05), Vector3(0.1, 1.55, 0.1), Vector3(0.1, 0, 0.12), mat)
	_part(CylinderMesh.new(), Vector3(0, 0.25, 0), Vector3(0.6, 0.5, 0.5), Vector3.ZERO, mat)
	var em := SphereMesh.new()
	em.radius = 0.022
	em.height = 0.03
	for x in [-0.065, 0.065]:
		var e := MeshInstance3D.new()
		e.mesh = em
		e.material_override = Assets.eye_material
		e.position = Vector3(x, 2.2, 0.22)
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(e)
		_eyes.append(e)
	_hum = AudioStreamPlayer3D.new()
	_hum.stream = Sfx.streams.shade_hum
	_hum.bus = "World"
	_hum.volume_db = -4.0
	_hum.unit_size = 4.0
	_hum.max_distance = 30.0
	_hum.position.y = 1.6
	add_child(_hum)
	_hum.play()
	life = randf_range(9.0, 16.0)
	_apply()


func _part(mesh: PrimitiveMesh, pos: Vector3, scl: Vector3, rot: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	if mesh is CapsuleMesh:
		mesh.radius = 0.5
		mesh.height = 1.0
	elif mesh is SphereMesh:
		mesh.radius = 0.5
		mesh.height = 1.0
	elif mesh is CylinderMesh:
		mesh.top_radius = 0.25
		mesh.bottom_radius = 0.5
		mesh.height = 1.0
	mi.mesh = mesh
	mi.position = pos
	mi.scale = scl
	mi.rotation = rot
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _apply() -> void:
	for m in _mats:
		m.set_shader_parameter("dissolve", dissolve)
	for e in _eyes:
		e.visible = dissolve < 0.6
	_hum.volume_db = lerpf(-4.0, -40.0, dissolve)


func flee() -> void:
	if state != State.FLEEING and state != State.GONE:
		state = State.FLEEING
		Sfx.play_at("whisper", global_position + Vector3.UP * 1.8, -2.0, randf_range(0.8, 1.0))


func update(delta: float, player_pos: Vector3, in_light: bool, lantern_dark: bool) -> void:
	_t += delta
	var to_p := player_pos - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	if dist > 0.01:
		var target_yaw := atan2(to_p.x, to_p.z)
		rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-3.0 * delta))
	# drift slightly, like something suspended rather than standing
	position.y = sin(_t * 0.8) * 0.04

	match state:
		State.RISING:
			dissolve = move_toward(dissolve, 0.0, delta * 0.45)
			if dissolve <= 0.0:
				state = State.WATCHING
			if in_light:
				flee()
		State.WATCHING:
			life -= delta
			if in_light:
				flee()
			elif lantern_dark:
				state = State.HUNTING
				Sfx.play_2d("stinger", -4.0)
			elif life <= 0.0:
				state = State.FLEEING
		State.HUNTING:
			if in_light or not lantern_dark:
				flee()
			else:
				speed = minf(speed + delta * 0.12, 3.6)
				global_position += to_p.normalized() * speed * delta
				if dist < 1.0:
					state = State.GONE
					caught.emit()
		State.FLEEING:
			dissolve = move_toward(dissolve, 1.0, delta * 1.6)
			global_position -= to_p.normalized() * delta * 2.0
			if dissolve >= 1.0:
				state = State.GONE
	_apply()
