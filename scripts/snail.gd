class_name SnailMonster
extends Goblin
## A great cave snail, waist-high, its shell a lumpy coil of stone-brown.
## Painfully slow, so you can always walk away, but it takes four hits and
## rears up to slam down hard if you let it close.

var _stalks: Array[Node3D] = []
var _foot: Node3D
var _shell: Node3D
var _eye_mat: StandardMaterial3D


func _init() -> void:
	walk_speed = 0.3
	run_speed = 1.2
	reach = 1.75
	damage = 20.0
	windup = 0.85
	lunge = 1.2
	hp = 4
	sight = 12.0
	voice = "snail"
	display_name = "THE GREAT SNAIL CRUSHED YOU"
	eye_height = 0.75
	body_radius = 0.42
	body_height = 0.9


func _lp(parent: Node3D, mesh: PrimitiveMesh, pos: Vector3, scl: Vector3, mat: Material, rot := Vector3.ZERO, jitter := 0.0) -> MeshInstance3D:
	return _piece(parent, Assets.low_poly(mesh, jitter, randi()), pos, scl, mat, rot)


func _build() -> void:
	# glistening grey-green flesh, wet enough to catch the lantern
	_skin = _mat(Color(0.13, 0.14, 0.1), 0.32)
	_skin.metallic_specular = 0.6
	_skin.rim_enabled = true
	_skin.rim = 0.4
	var shell := _mat(Color(0.3, 0.19, 0.1), 0.55)
	var band := _mat(Color(0.14, 0.09, 0.05), 0.7)
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_eye_mat.albedo_color = Color(2.0, 2.2, 0.8)

	var cap := CapsuleMesh.new()
	cap.radius = 0.5
	cap.height = 1.0 + 0.001
	cap.radial_segments = 7
	cap.rings = 2
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	ball.radial_segments = 8
	ball.rings = 4
	var small_ball := SphereMesh.new()
	small_ball.radius = 0.5
	small_ball.height = 1.0
	small_ball.radial_segments = 5
	small_ball.rings = 3
	var torus := TorusMesh.new()
	torus.inner_radius = 0.3
	torus.outer_radius = 0.5
	torus.rings = 9
	torus.ring_segments = 5
	var rod := CylinderMesh.new()
	rod.top_radius = 0.35
	rod.bottom_radius = 0.5
	rod.height = 1.0
	rod.radial_segments = 5
	rod.rings = 1

	_rig = Node3D.new()
	add_child(_rig)
	_body = Node3D.new()
	_rig.add_child(_body)

	# the foot: a long, flattened slug body along +Z
	_foot = Node3D.new()
	_body.add_child(_foot)
	_lp(_foot, cap, Vector3(0, 0.2, 0.0), Vector3(0.6, 1.9, 0.44), _skin, Vector3(PI * 0.5, 0, 0), 0.03)
	_lp(_foot, cap, Vector3(0, 0.08, -0.05), Vector3(0.72, 2.0, 0.2), _skin, Vector3(PI * 0.5, 0, 0), 0.02)  # spreading skirt

	# neck rising at the front, head on top
	_head = Node3D.new()
	_head.position = Vector3(0, 0.22, 0.65)
	_body.add_child(_head)
	_lp(_head, cap, Vector3(0, 0.22, 0.02), Vector3(0.34, 0.6, 0.34), _skin, Vector3(0.35, 0, 0), 0.02)
	for s in [-1.0, 1.0]:
		var st := Node3D.new()
		st.position = Vector3(s * 0.08, 0.45, 0.1)
		st.rotation = Vector3(0.45, 0, -s * 0.35)
		_head.add_child(st)
		_lp(st, rod, Vector3(0, 0.17, 0), Vector3(0.05, 0.34, 0.05), _skin)
		_piece(st, small_ball, Vector3(0, 0.36, 0), Vector3(0.07, 0.07, 0.07), _eye_mat)
		_stalks.append(st)
	# small lower feelers
	for s in [-1.0, 1.0]:
		_lp(_head, rod, Vector3(s * 0.1, 0.1, 0.2), Vector3(0.035, 0.14, 0.035), _skin, Vector3(1.2, 0, -s * 0.5))

	# the shell: a coil seen side-on (torus about X) wrapped round a lumpy core
	_shell = Node3D.new()
	_shell.position = Vector3(0, 0.62, -0.18)
	_body.add_child(_shell)
	_lp(_shell, ball, Vector3.ZERO, Vector3(0.6, 0.78, 0.82), shell, Vector3.ZERO, 0.05)
	# a logarithmic coil of lumps winding in toward the centre, banded light/dark
	var steps := 18
	for i in steps:
		var th := i * 0.62
		var fall := exp(-0.17 * th)
		var r := 0.4 * fall
		var p := Vector3(0.2 + 0.11 * (1.0 - fall), sin(th) * r, cos(th) * r)
		var sz := 0.3 * fall + 0.04
		for side in [1.0, -1.0]:
			var q := Vector3(p.x * side, p.y, p.z)
			_lp(_shell, small_ball, q, Vector3(sz * 0.7, sz, sz), band if i % 3 == 0 else shell, Vector3(th, 0, 0), 0.01)

	for c in _rig.find_children("*", "MeshInstance3D", true, false):
		(c as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func _animate(delta: float) -> void:
	var hs := Vector2(velocity.x, velocity.z).length()
	_gait += delta * (0.6 + hs * 4.0)
	var k := 1.0 - exp(-8.0 * delta)
	# muscular waves running along the foot
	_foot.scale = Vector3(1.0 - sin(_gait) * 0.04, 1.0, 1.0 + sin(_gait) * 0.07)
	_shell.position.y = 0.62 + sin(_gait) * 0.015
	var rear := 0.0
	var stalk_len := 1.0
	var head_x := sin(_t * 0.7) * 0.08
	for i in _stalks.size():
		_stalks[i].rotation.x = 0.45 + sin(_t * 1.6 + i * 1.7) * 0.18
		_stalks[i].rotation.y = sin(_t * 1.1 + i) * 0.25
	match state:
		State.WINDUP:
			rear = -0.42 * clampf(_state_t / windup, 0.0, 1.0)
			head_x = -0.5
		State.STRIKE:
			rear = 0.22
			head_x = 0.45
		State.RECOVER:
			rear = 0.05
		State.STAGGER:
			stalk_len = 0.25
		State.DEAD:
			# withdraws into its shell and tips over
			stalk_len = 0.0
			_head.scale = _head.scale.lerp(Vector3.ONE * 0.2, 1.0 - exp(-3.0 * delta))
			_foot.scale = _foot.scale.lerp(Vector3(0.7, 0.5, 0.5), 1.0 - exp(-3.0 * delta))
			_rig.rotation.z = lerpf(_rig.rotation.z, 0.5, 1.0 - exp(-2.0 * delta))
	for st in _stalks:
		st.scale = st.scale.lerp(Vector3.ONE * maxf(stalk_len, 0.05), 1.0 - exp(-10.0 * delta))
	if state != State.DEAD:
		# rear up from the back of the foot, then slam down
		_body.rotation.x = lerpf(_body.rotation.x, rear, k)
		_body.position.z = -sin(-_body.rotation.x) * 0.3
		_head.rotation.x = lerpf(_head.rotation.x, head_x, k)
