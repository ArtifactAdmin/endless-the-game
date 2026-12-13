extends Node3D
## A pair of pale eyes in the black behind a barred window. They blink,
## and they are gone when you come close.

var _t := 0.0
var _next_blink := 2.0
var _eyes: Array[MeshInstance3D] = []
var _gone := false


func _ready() -> void:
	var m := SphereMesh.new()
	m.radius = 0.018
	m.height = 0.03
	m.radial_segments = 8
	m.rings = 4
	for x in [-0.07, 0.07]:
		var e := MeshInstance3D.new()
		e.mesh = m
		e.material_override = Assets.eye_material
		e.position = Vector3(x, 0, 0)
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(e)
		_eyes.append(e)
	_next_blink = randf_range(1.0, 4.0)


func _process(delta: float) -> void:
	if _gone:
		return
	_t += delta
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_to(global_position) < 5.5:
		_gone = true
		visible = false
		return
	_next_blink -= delta
	var shown := true
	if _next_blink < 0.0:
		shown = false
		if _next_blink < -0.12:
			_next_blink = randf_range(1.5, 5.0)
	for e in _eyes:
		e.visible = shown
