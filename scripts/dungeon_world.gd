class_name DungeonWorld
extends Node3D
## Streams the endless dungeon in 32 m chunks around the player. Each chunk's
## plan comes from ChunkLayout; this turns it into batched geometry (one
## MultiMesh per mesh), simple box collision, lights, props and ambience.

const CH := ChunkLayout.CH
const CELL := ChunkLayout.CELL
const CHUNK_SIZE := CH * CELL
const LOAD_RADIUS := 50.0
const UNLOAD_RADIUS := 78.0
const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

var world_seed := 1
var chunks := {}            # Vector2i -> Node3D
var layouts := {}           # Vector2i -> ChunkLayout
var collected := {}         # pickup id -> true
var _shape_cache := {}

# per-build scratch
var _batch := {}
var _body: StaticBody3D
var _root: Node3D
var _rng := RandomNumberGenerator.new()
var _L: ChunkLayout
var _ox := 0
var _oz := 0


func _ready() -> void:
	# every floor in the dungeon sits at y = 0: one infinite plane holds them all
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	ground.add_child(cs)
	add_child(ground)


func layout(c: Vector2i) -> ChunkLayout:
	if not layouts.has(c):
		layouts[c] = ChunkLayout.new(world_seed, c.x, c.y)
	return layouts[c]


func chunk_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CHUNK_SIZE), floori(p.z / CHUNK_SIZE))


func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


func _dist_to_chunk(p: Vector3, c: Vector2i) -> float:
	var x0 := c.x * CHUNK_SIZE
	var z0 := c.y * CHUNK_SIZE
	var dx := maxf(maxf(x0 - p.x, 0.0), p.x - (x0 + CHUNK_SIZE))
	var dz := maxf(maxf(z0 - p.z, 0.0), p.z - (z0 + CHUNK_SIZE))
	return sqrt(dx * dx + dz * dz)


## Global cell query. Returns the room dictionary (or {}) and open flag.
func is_open_world(g: Vector2i) -> bool:
	var c := Vector2i(floori(float(g.x) / CH), floori(float(g.y) / CH))
	var L := layout(c)
	return L.is_open(g.x - c.x * CH, g.y - c.y * CH)


func room_key_at(p: Vector3) -> String:
	var g := cell_of(p)
	var c := Vector2i(floori(float(g.x) / CH), floori(float(g.y) / CH))
	var L := layout(c)
	var r := L.room_at(g.x - c.x * CH, g.y - c.y * CH)
	if r.is_empty():
		return ""
	return "%d_%d_%d" % [c.x, c.y, r.id]


## {key, kind, center} of the room containing p, or {} in a corridor.
func room_info(p: Vector3) -> Dictionary:
	var g := cell_of(p)
	var c := Vector2i(floori(float(g.x) / CH), floori(float(g.y) / CH))
	var L := layout(c)
	var r := L.room_at(g.x - c.x * CH, g.y - c.y * CH)
	if r.is_empty():
		return {}
	var rect: Rect2i = r.rect
	var ctr := Vector3((c.x * CH + rect.position.x + rect.size.x * 0.5) * CELL, 0, (c.y * CH + rect.position.y + rect.size.y * 0.5) * CELL)
	return {"key": "%d_%d_%d" % [c.x, c.y, r.id], "kind": r.kind, "center": ctr}


func lair_center(c: Vector2i) -> Vector3:
	var rect := Rect2i(2, 2, 4, 4)
	return Vector3((c.x * CH + rect.position.x + rect.size.x * 0.5) * CELL, 0, (c.y * CH + rect.position.y + rect.size.y * 0.5) * CELL)


func decay_at(p: Vector3) -> float:
	var c := chunk_of(p)
	return layout(c).decay


## Pick an open cell centre between min_d and max_d metres away.
## Breadth-first flood over walkable cells from p, through loaded chunks only.
## Returns {dist: {cell: steps}, parent: {cell: next cell toward p}}.
## Following parent from any reached cell walks the real corridors back to p.
func flow_from(p: Vector3, max_steps: int) -> Dictionary:
	var start := cell_of(p)
	var dist := {start: 0}
	var parent := {}
	var q: Array[Vector2i] = [start]
	var h := 0
	while h < q.size():
		var g: Vector2i = q[h]
		h += 1
		var d: int = dist[g]
		if d >= max_steps:
			continue
		var c := Vector2i(floori(float(g.x) / CH), floori(float(g.y) / CH))
		if not chunks.has(c):
			continue
		var L := layout(c)
		for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = g + o
			if dist.has(n):
				continue
			# ask the cell's own chunk: across a border only portals connect
			if not L.is_open(n.x - c.x * CH, n.y - c.y * CH):
				continue
			dist[n] = d + 1
			parent[n] = g
			q.append(n)
	return {"dist": dist, "parent": parent}


func cell_center(g: Vector2i) -> Vector3:
	return Vector3((g.x + 0.5) * CELL, 0, (g.y + 0.5) * CELL)


func find_open_spot(from: Vector3, min_d: float, max_d: float) -> Variant:
	var g0 := cell_of(from)
	var r := int(ceil(max_d / CELL))
	var cands := []
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var g := g0 + Vector2i(dx, dz)
			var p := Vector3((g.x + 0.5) * CELL, 0, (g.y + 0.5) * CELL)
			var d := Vector2(p.x - from.x, p.z - from.z).length()
			if d < min_d or d > max_d:
				continue
			if not chunks.has(Vector2i(floori(float(g.x) / CH), floori(float(g.y) / CH))):
				continue
			if is_open_world(g):
				cands.append(p)
	if cands.is_empty():
		return null
	return cands[randi() % cands.size()]


func update_streaming(pos: Vector3, build_all := false) -> void:
	var pc := chunk_of(pos)
	var wanted := []
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var c := pc + Vector2i(dx, dy)
			if chunks.has(c):
				continue
			var d := _dist_to_chunk(pos, c)
			if d < LOAD_RADIUS:
				wanted.append([d, c])
	wanted.sort_custom(func(a, b): return a[0] < b[0])
	for w in wanted:
		var c: Vector2i = w[1]
		var node := _build_chunk(c)
		chunks[c] = node
		add_child(node)
		if not build_all:
			break
	for c in chunks.keys():
		if _dist_to_chunk(pos, c) > UNLOAD_RADIUS:
			chunks[c].queue_free()
			chunks.erase(c)
	# keep the layout cache from growing forever
	if layouts.size() > 120:
		for c in layouts.keys():
			if not chunks.has(c) and _dist_to_chunk(pos, c) > UNLOAD_RADIUS * 1.5:
				layouts.erase(c)


# ---------------------------------------------------------------- building

func _cell_center(i: int, j: int) -> Vector3:
	return Vector3((_ox + i + 0.5) * CELL, 0, (_oz + j + 0.5) * CELL)


func _pick(base: int) -> int:
	var r := _rng.randf()
	if r < 0.62:
		return base
	if r < 0.9:
		return clampi(base + (1 if _rng.randf() < 0.5 else -1), 0, 5)
	return clampi(_rng.randi_range(base - 2, base + 2), 0, 5)


func _add(asset: String, variant: int, xf: Transform3D, shadows := true, role := "") -> void:
	var key := "%s|%d|%s|%s" % [asset, variant, role, shadows]
	if not _batch.has(key):
		_batch[key] = {"mesh": Assets.get_mesh(asset, variant, role), "xf": [], "shadows": shadows}
	_batch[key].xf.append(xf)


func _box(size: Vector3, xf: Transform3D) -> void:
	var key := "b%s" % size
	if not _shape_cache.has(key):
		var s := BoxShape3D.new()
		s.size = size
		_shape_cache[key] = s
	var cs := CollisionShape3D.new()
	cs.shape = _shape_cache[key]
	cs.transform = xf
	_body.add_child(cs)


func _cyl(radius: float, height: float, pos: Vector3) -> void:
	var key := "c%.2f_%.2f" % [radius, height]
	if not _shape_cache.has(key):
		var s := CylinderShape3D.new()
		s.radius = radius
		s.height = height
		_shape_cache[key] = s
	var cs := CollisionShape3D.new()
	cs.shape = _shape_cache[key]
	cs.position = pos + Vector3(0, height * 0.5, 0)
	_body.add_child(cs)


static func _yaw(a: float) -> Basis:
	return Basis(Vector3.UP, a)


## Basis whose local +Z points along d (horizontal grid direction).
static func _face(d: Vector2i) -> Basis:
	return _yaw(atan2(float(d.x), float(d.y)))


func _build_chunk(c: Vector2i) -> Node3D:
	_L = layout(c)
	_ox = c.x * CH
	_oz = c.y * CH
	_rng.seed = hash([world_seed, "dress", c.x, c.y])
	_batch = {}
	_root = Node3D.new()
	_root.name = "Chunk_%d_%d" % [c.x, c.y]
	_body = StaticBody3D.new()
	_root.add_child(_body)

	var posts := {}          # Vector2i vertex -> height
	var wall_slots := []     # [i, j, d] open cell edges against rock

	for j in CH:
		for i in CH:
			if not _L.is_open(i, j):
				continue
			var center := _cell_center(i, j)
			var h := _L.height_at(i, j)
			var base := _L.variant_at(i, j)
			var is_room := _L.zone(i, j) >= 2
			# floor and ceiling
			var floor_asset := "floor_4x4"
			if not is_room and _rng.randf() < 0.08:
				floor_asset = "floor_4x4_grate"
			_add(floor_asset, _pick(base), Transform3D(_yaw(_rng.randi_range(0, 3) * PI * 0.5), center), false)
			var ceil_basis := Basis(Vector3.RIGHT, PI) * _yaw(_rng.randi_range(0, 3) * PI * 0.5)
			_add("floor_4x4", _pick(base), Transform3D(ceil_basis, center + Vector3(0, h, 0)), false, "ceiling")

			for d: Vector2i in DIRS:
				var ni := i + d.x
				var nj := j + d.y
				var edge := center + Vector3(d.x, 0, d.y) * (CELL * 0.5)
				var basis := _yaw(PI * 0.5) if d.x != 0 else Basis.IDENTITY
				if not _L.is_open(ni, nj):
					_wall(edge, basis, h, base, d)
					wall_slots.append([i, j, d])
					_mark_posts(posts, i, j, d, h)
				elif (d.x > 0 or d.y > 0) and _L.in_range(ni, nj) and _L.zone(i, j) != _L.zone(ni, nj):
					var h2 := maxf(h, _L.height_at(ni, nj))
					_doorway(edge, basis, h2, base)
					_mark_posts(posts, i, j, d, h2)

	for v: Vector2i in posts:
		var ph: float = posts[v]
		var p := Vector3((_ox + v.x) * CELL, 0, (_oz + v.y) * CELL)
		var var_base := _L.corridor_variant
		var y := 0.0
		while y < ph - 0.1:
			_add("wall_corner_post_4", _pick(var_base), Transform3D(_yaw(0), p + Vector3(0, y, 0)))
			y += 4.0
		_box(Vector3(0.7, ph, 0.7), Transform3D(Basis.IDENTITY, p + Vector3(0, ph * 0.5, 0)))

	_dress_rooms(wall_slots)
	_dress_corridors(wall_slots)
	_place_torches(wall_slots)
	if _L.is_entrance:
		_build_entrance()
	_flush()
	return _root


func _mark_posts(posts: Dictionary, i: int, j: int, d: Vector2i, h: float) -> void:
	var a: Vector2i
	var b: Vector2i
	if d == Vector2i(0, -1):
		a = Vector2i(i, j); b = Vector2i(i + 1, j)
	elif d == Vector2i(0, 1):
		a = Vector2i(i, j + 1); b = Vector2i(i + 1, j + 1)
	elif d == Vector2i(-1, 0):
		a = Vector2i(i, j); b = Vector2i(i, j + 1)
	else:
		a = Vector2i(i + 1, j); b = Vector2i(i + 1, j + 1)
	for v in [a, b]:
		posts[v] = maxf(posts.get(v, 0.0), h)


func _wall(edge: Vector3, basis: Basis, h: float, base: int, d: Vector2i) -> void:
	var v := _pick(base)
	if h > 8.5:
		_add("wall_4x10_max", v, Transform3D(basis, edge))
	elif h > 4.5:
		if _rng.randf() < 0.08:
			_add("wall_window_4x4", v, Transform3D(basis, edge))
			_add("wall_4x4", _pick(base), Transform3D(basis, edge + Vector3(0, 4, 0)))
			_maybe_eyes(edge, d)
		else:
			_add("wall_4x8_tall", v, Transform3D(basis, edge))
	else:
		if _rng.randf() < 0.07:
			_add("wall_window_4x4", v, Transform3D(basis, edge))
			_maybe_eyes(edge, d)
		else:
			_add("wall_4x4", v, Transform3D(basis, edge))
	_box(Vector3(4.0, h, 0.6), Transform3D(basis, edge + Vector3(0, h * 0.5, 0)))


func _maybe_eyes(edge: Vector3, d: Vector2i) -> void:
	if _rng.randf() > 0.35 + _L.decay * 0.3:
		return
	var eyes := Node3D.new()
	eyes.set_script(preload("res://scripts/watcher_eyes.gd"))
	eyes.position = edge + Vector3(d.x, 0, d.y) * 1.6 + Vector3(_rng.randf_range(-0.3, 0.3), 2.1, 0)
	eyes.basis = _face(-d)
	_root.add_child(eyes)


func _doorway(edge: Vector3, basis: Basis, h: float, base: int) -> void:
	_add("wall_doorway_4x4", _pick(base), Transform3D(basis, edge))
	var y := 4.0
	while y < h - 0.1:
		_add("wall_4x4", _pick(base), Transform3D(basis, edge + Vector3(0, y, 0)))
		y += 4.0
	_box(Vector3(1.2, 4.0, 0.6), Transform3D(basis, edge + basis * Vector3(-1.4, 2.0, 0)))
	_box(Vector3(1.2, 4.0, 0.6), Transform3D(basis, edge + basis * Vector3(1.4, 2.0, 0)))
	_box(Vector3(1.6, h - 2.6, 0.6), Transform3D(basis, edge + basis * Vector3(0, 2.6 + (h - 2.6) * 0.5, 0)))


func _cell_has_doorway(i: int, j: int) -> bool:
	for d: Vector2i in DIRS:
		if _L.is_open(i + d.x, j + d.y) and _L.zone(i, j) != _L.zone(i + d.x, j + d.y):
			return true
	return false


# ---------------------------------------------------------------- dressing

func _room_world_rect(r: Dictionary) -> Rect2:
	var rect: Rect2i = r.rect
	return Rect2((_ox + rect.position.x) * CELL, (_oz + rect.position.y) * CELL, rect.size.x * CELL, rect.size.y * CELL)


func _barrel_cluster(p: Vector3, base: int) -> void:
	var n := _rng.randi_range(2, 4)
	for k in n:
		var off := Vector3(_rng.randf_range(-0.7, 0.7), 0, _rng.randf_range(-0.7, 0.7))
		var asset := "barrel" if _rng.randf() < 0.6 else "barrel_open"
		var bp := p + off
		_add(asset, _pick(base), Transform3D(_yaw(_rng.randf() * TAU), bp))
		_cyl(0.36, 0.9, bp)


func _corner_spots(r: Dictionary) -> Array:
	var rect: Rect2i = r.rect
	var spots := []
	var corners := [
		[rect.position.x, rect.position.y, Vector3(1, 0, 1)],
		[rect.end.x - 1, rect.position.y, Vector3(-1, 0, 1)],
		[rect.position.x, rect.end.y - 1, Vector3(1, 0, -1)],
		[rect.end.x - 1, rect.end.y - 1, Vector3(-1, 0, -1)]]
	for cr in corners:
		if _cell_has_doorway(cr[0], cr[1]):
			continue
		var center := _cell_center(cr[0], cr[1])
		spots.append(center - (cr[2] as Vector3) * 0.95)
	spots.shuffle()
	return spots


func _dress_rooms(wall_slots: Array) -> void:
	for r: Dictionary in _L.rooms:
		if r.kind == "entrance":
			continue
		var base: int = r.variant
		var rect: Rect2i = r.rect
		var wr := _room_world_rect(r)
		var h: float = 8.0 if r.tall else 4.0
		var center := Vector3(wr.get_center().x, 0, wr.get_center().y)
		var big := rect.size.x >= 3 and rect.size.y >= 3

		# colonnade on the interior grid vertices one cell in from the walls
		if big:
			var vxs := [rect.position.x + 1, rect.end.x - 1]
			var vzs := [rect.position.y + 1, rect.end.y - 1]
			for vx in vxs:
				for vz in vzs:
					var p := Vector3((_ox + vx) * CELL, 0, (_oz + vz) * CELL)
					if _rng.randf() < 0.15:
						_add("pillar_round_broken", _pick(base), Transform3D(_yaw(_rng.randf() * TAU), p))
						_cyl(0.7, 1.4, p)
					else:
						_add("pillar_round_8" if r.tall else "pillar_round_4", _pick(base), Transform3D(_yaw(_rng.randf() * TAU), p))
						if h > 8.5:
							_add("pillar_round_4", _pick(base), Transform3D(_yaw(_rng.randf() * TAU), p + Vector3(0, 8, 0)))
						_cyl(0.5, h, p)

		var corners := _corner_spots(r)
		var room_walls := wall_slots.filter(func(s): return _L.zone(s[0], s[1]) == 2 + r.id)

		match r.kind:
			"store":
				for k in mini(corners.size(), _rng.randi_range(1, 3)):
					_barrel_cluster(corners[k], base)
			"cells":
				for s in room_walls:
					if _rng.randf() < 0.45:
						_shackles(s, base)
				for k in _rng.randi_range(1, 3):
					_hanging_chain(center + Vector3(_rng.randf_range(-wr.size.x * 0.35, wr.size.x * 0.35), 0, _rng.randf_range(-wr.size.y * 0.35, wr.size.y * 0.35)), h, base)
			"shrine":
				if not big:
					_brazier(center)
				else:
					_brazier(center + Vector3(-1.4, 0, 0))
					_brazier(center + Vector3(1.4, 0, 0))
				if corners.size() > 0 and _rng.randf() < 0.6:
					var p: Vector3 = corners[0]
					_add("pillar_round_broken", _pick(base), Transform3D(_yaw(_rng.randf() * TAU), p))
					_cyl(0.7, 1.4, p)
			"refectory":
				var n := _rng.randi_range(3, 7)
				for k in n:
					var p := center + Vector3(_rng.randf_range(-wr.size.x * 0.3, wr.size.x * 0.3), 0, _rng.randf_range(-wr.size.y * 0.3, wr.size.y * 0.3))
					if big and _near_pillar(p, rect):
						continue
					if _rng.randf() < 0.5:
						_add("chair", _pick(base), Transform3D(_yaw(_rng.randf() * TAU), p))
						_box(Vector3(0.45, 1.0, 0.45), Transform3D(Basis.IDENTITY, p + Vector3(0, 0.5, 0)))
					elif _rng.randf() < 0.6:
						_add("stool", _pick(base), Transform3D(_yaw(_rng.randf() * TAU), p))
					else:  # knocked over
						_add("stool", _pick(base), Transform3D(_yaw(_rng.randf() * TAU) * Basis(Vector3.BACK, PI * 0.5), p + Vector3(0, 0.2, 0)))
				if corners.size() > 0:
					_barrel_cluster(corners[0], base)
			"lich":
				_lich_lair(r, center, wr, base, room_walls, corners)
			"hall":
				for k in _rng.randi_range(2, 4):
					_hanging_chain(center + Vector3(_rng.randf_range(-wr.size.x * 0.4, wr.size.x * 0.4), 0, _rng.randf_range(-wr.size.y * 0.4, wr.size.y * 0.4)), h, base)
				if _rng.randf() < 0.5:
					_brazier(center)
			_:
				if corners.size() > 0 and _rng.randf() < 0.6:
					_barrel_cluster(corners[0], base)
				if room_walls.size() > 0 and _rng.randf() < 0.4:
					_shackles(room_walls[_rng.randi_range(0, room_walls.size() - 1)], base)

		# oil, mist and drips
		var pid := "%d_%d_%d" % [_L.cx, _L.cy, r.id]
		if not collected.has(pid) and _rng.randf() < lerpf(0.55, 0.35, _L.decay):
			var spot := center + Vector3(_rng.randf_range(-1.0, 1.0), 0, _rng.randf_range(-1.0, 1.0))
			if corners.size() > 1:
				spot = (corners[1] as Vector3).lerp(center, 0.25)
			var f := OilFlask.new()
			f.position = spot
			f.setup(pid)
			_root.add_child(f)
		if _rng.randf() < 0.25 + _L.decay * 0.35:
			_mist(center, Vector3(wr.size.x, 1.6, wr.size.y))
		if base == 4 or base == 2 or _rng.randf() < 0.2:
			_drips(center + Vector3(_rng.randf_range(-1.5, 1.5), h - 0.05, _rng.randf_range(-1.5, 1.5)))


func _lich_lair(r: Dictionary, center: Vector3, wr: Rect2, base: int, room_walls: Array, corners: Array) -> void:
	var rune := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(9.5, 9.5)
	rune.mesh = pm
	var rm := ShaderMaterial.new()
	rm.shader = preload("res://shaders/rune_circle.gdshader")
	rune.material_override = rm
	rune.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rune.position = center + Vector3(0, 0.03, 0)
	rune.add_to_group("rune_circle")
	_root.add_child(rune)
	# ghost-fire braziers at the four quarters of the circle
	for d in [Vector3(5.4, 0, 0), Vector3(-5.4, 0, 0), Vector3(0, 0, 5.4), Vector3(0, 0, -5.0)]:
		var p: Vector3 = center + d
		_add("barrel_open", _pick(base), Transform3D(_yaw(_rng.randf() * TAU), p))
		_cyl(0.4, 0.9, p)
		var t := Torch.new()
		t.position = p
		t.setup(true, true)
		_root.add_child(t)
	# the Hollow King's throne against the north wall, raised on a step
	var step_o := center + Vector3(0, 0, -5.9)
	_add("steps_small_3", _pick(base), Transform3D(Basis.IDENTITY, step_o))
	_box(Vector3(2.0, 0.6, 1.2), Transform3D(Basis.IDENTITY, step_o + Vector3(0, 0.3, -0.6)))
	var throne := Transform3D(_yaw(PI).scaled(Vector3.ONE * 2.1), step_o + Vector3(0, 0.6, -0.75))
	_add("chair", _pick(base + 2), throne)
	_box(Vector3(0.95, 2.1, 0.95), Transform3D(Basis.IDENTITY, step_o + Vector3(0, 1.6, -0.75)))
	for k in 7:
		_hanging_chain(center + Vector3(_rng.randf_range(-6.5, 6.5), 0, _rng.randf_range(-6.5, 6.5)), 10.0, base)
	for s in room_walls:
		if _rng.randf() < 0.4:
			_shackles(s, base)
	for k in mini(corners.size(), 2):
		var p: Vector3 = corners[k]
		_add("pillar_round_broken", _pick(base + 1), Transform3D(_yaw(_rng.randf() * TAU), p))
		_cyl(0.7, 1.4, p)
	_mist(center, Vector3(wr.size.x, 1.8, wr.size.y))


func _near_pillar(p: Vector3, rect: Rect2i) -> bool:
	for vx in [rect.position.x + 1, rect.end.x - 1]:
		for vz in [rect.position.y + 1, rect.end.y - 1]:
			var q := Vector3((_ox + vx) * CELL, 0, (_oz + vz) * CELL)
			if Vector2(p.x - q.x, p.z - q.z).length() < 1.2:
				return true
	return false


func _shackles(slot: Array, base: int) -> void:
	var d: Vector2i = slot[2]
	var center := _cell_center(slot[0], slot[1])
	var edge := center + Vector3(d.x, 0, d.y) * (CELL * 0.5 - 0.3)
	var along := Vector3(-d.y, 0, d.x) * _rng.randf_range(-1.1, 1.1)
	_add("chain_wall_shackles", _pick(base), Transform3D(_face(-d), edge + along))


func _hanging_chain(p: Vector3, h: float, base: int) -> void:
	var asset := "chain_long" if _rng.randf() < 0.6 else "chain_short"
	_add(asset, _pick(base), Transform3D(_yaw(_rng.randf() * TAU), Vector3(p.x, h, p.z)), true, "chain")


func _brazier(p: Vector3) -> void:
	_add("barrel_open", _pick(_L.corridor_variant), Transform3D(_yaw(_rng.randf() * TAU), p))
	_cyl(0.4, 0.9, p)
	var t := Torch.new()
	t.position = p
	t.setup(true)
	_root.add_child(t)


func _mist(center: Vector3, size: Vector3) -> void:
	var fv := FogVolume.new()
	fv.size = size
	fv.position = center + Vector3(0, size.y * 0.5 - 0.2, 0)
	fv.material = Assets.mist_material
	_root.add_child(fv)


func _drips(p: Vector3) -> void:
	var gp := GPUParticles3D.new()
	gp.amount = 5
	gp.lifetime = 1.2
	gp.process_material = Assets.drip_process
	gp.draw_pass_1 = Assets.drip_mesh
	gp.position = p
	gp.visibility_aabb = AABB(Vector3(-2, -9, -2), Vector3(4, 10, 4))
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_root.add_child(gp)
	var marker := Marker3D.new()
	marker.position = Vector3(p.x, 0.05, p.z)
	marker.add_to_group("drip_source")
	_root.add_child(marker)


func _dress_corridors(wall_slots: Array) -> void:
	for j in CH:
		for i in CH:
			if _L.zone(i, j) != ChunkLayout.CORRIDOR:
				continue
			var center := _cell_center(i, j)
			var base := _L.corridor_variant
			var roll := _rng.randf()
			if roll < 0.07:
				_hanging_chain(center + Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)), 4.0, base)
			elif roll < 0.11:
				var slots := wall_slots.filter(func(s): return s[0] == i and s[1] == j)
				if slots.size() > 0:
					_shackles(slots[0], base)
			elif roll < 0.14:
				var slots2 := wall_slots.filter(func(s): return s[0] == i and s[1] == j)
				if slots2.size() > 0:
					var d: Vector2i = slots2[0][2]
					var p := center + Vector3(d.x, 0, d.y) * 1.2 + Vector3(-d.y, 0, d.x) * _rng.randf_range(-1, 1)
					_add("barrel" if _rng.randf() < 0.5 else "stool", _pick(base), Transform3D(_yaw(_rng.randf() * TAU), p))
					_cyl(0.36, 0.9, p)
	for de: Vector2i in _L.dead_ends:
		_dead_end(de)


func _dead_end(de: Vector2i) -> void:
	var open_dir := Vector2i.ZERO
	for d: Vector2i in DIRS:
		if _L.is_open(de.x + d.x, de.y + d.y):
			open_dir = d
	var center := _cell_center(de.x, de.y)
	var base := _L.corridor_variant
	if _rng.randf() < 0.5:
		# stairs climbing into a collapsed ceiling: the way up is gone
		var origin := center + Vector3(open_dir.x, 0, open_dir.y) * (CELL * 0.5)
		var basis := _face(open_dir)
		_add("stairs_4w_2h", _pick(base + 1), Transform3D(basis, origin))
		var ang := atan2(2.0, 4.0)
		var ramp_basis := basis * Basis(Vector3.RIGHT, ang)
		var mid := origin + basis * Vector3(0, 1.0, -2.0) + Vector3(0, -0.1, 0)
		_box(Vector3(4.0, 0.2, sqrt(20.0)), Transform3D(ramp_basis, mid))
		var top := origin + basis * Vector3(0, 2.0, -3.3)
		_add("pillar_round_broken", _pick(base + 1), Transform3D(_yaw(_rng.randf() * TAU), top))
	else:
		# a bare alcove with someone's manacles still on the wall
		var back := -open_dir
		_shackles([de.x, de.y, back], base)
		if _rng.randf() < 0.5:
			_hanging_chain(center, 4.0, base)
		if _rng.randf() < 0.5:
			_mist(center, Vector3(4, 1.4, 4))


func _place_torches(wall_slots: Array) -> void:
	var placed: Array[Vector3] = []
	var room_chance := lerpf(0.9, 0.45, _L.decay)
	var corridor_chance := lerpf(0.22, 0.05, _L.decay)
	var slots := wall_slots.duplicate()
	# deterministic order (shuffle() would use the global RNG)
	slots.sort_custom(func(a, b): return hash([a, _L.cx, _L.cy]) < hash([b, _L.cx, _L.cy]))
	var lit_rooms := {}
	for s in slots:
		var z := _L.zone(s[0], s[1])
		var chance := corridor_chance
		if z >= 2:
			if lit_rooms.has(z):
				chance = 0.12
			else:
				chance = room_chance
		if _rng.randf() > chance:
			continue
		var d: Vector2i = s[2]
		var center := _cell_center(s[0], s[1])
		var p := center + Vector3(d.x, 0, d.y) * (CELL * 0.5 - 0.62) + Vector3(0, 2.35, 0)
		var too_close := false
		for q in placed:
			if q.distance_to(p) < 9.0:
				too_close = true
				break
		if too_close:
			continue
		placed.append(p)
		lit_rooms[z] = true
		var t := Torch.new()
		t.position = p
		t.basis = _face(-d)
		t.setup(false)
		_root.add_child(t)


func _build_entrance() -> void:
	# a collapsed stair against the north wall of the first room: no way back up
	var r: Dictionary = _L.rooms[0]
	var rect: Rect2i = r.rect
	var mid_i := rect.position.x + 1
	var cell_c := _cell_center(mid_i, rect.position.y)
	var origin := cell_c + Vector3(0, 0, CELL * 0.5)
	_add("stairs_4w_2h_railed", 3, Transform3D(Basis.IDENTITY, origin))
	var ramp_basis := Basis(Vector3.RIGHT, atan2(2.0, 4.0))
	_box(Vector3(4.0, 0.2, sqrt(20.0)), Transform3D(ramp_basis, origin + Vector3(0, 0.9, -2.0)))
	_box(Vector3(0.3, 2.6, 4.0), Transform3D(Basis.IDENTITY, origin + Vector3(-2.15, 1.3, -2.0)))
	_box(Vector3(0.3, 2.6, 4.0), Transform3D(Basis.IDENTITY, origin + Vector3(2.15, 1.3, -2.0)))
	_add("pillar_round_broken", 5, Transform3D(_yaw(0.7), origin + Vector3(-0.8, 2.0, -3.2)))
	_add("pillar_round_broken", 4, Transform3D(_yaw(2.4), origin + Vector3(1.0, 2.0, -3.4)))
	var wr := _room_world_rect(r)
	var c := Vector3(wr.get_center().x, 0, wr.get_center().y)
	_brazier(c + Vector3(-3.2, 0, 1.6))
	_brazier(c + Vector3(3.2, 0, 1.6))
	_add("chain_long", 2, Transform3D(Basis.IDENTITY, c + Vector3(-1.5, 8, 3.5)), true, "chain")
	_add("chain_long", 3, Transform3D(_yaw(1.0), c + Vector3(2.0, 8, 4.5)), true, "chain")
	_barrel_cluster(Vector3(wr.position.x + 1.1, 0, wr.end.y - 1.1), 2)
	_mist(c, Vector3(wr.size.x, 1.4, wr.size.y))


func spawn_point() -> Vector3:
	var L := layout(Vector2i.ZERO)
	var rect: Rect2i = L.rooms[0].rect
	return Vector3((rect.position.x + rect.size.x * 0.5) * CELL, 0.05, (rect.position.y + rect.size.y * 0.5) * CELL + 2.5)


func _flush() -> void:
	for key in _batch:
		var e: Dictionary = _batch[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = e.mesh
		mm.instance_count = e.xf.size()
		for k in e.xf.size():
			mm.set_instance_transform(k, e.xf[k])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if e.shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_root.add_child(mmi)
	_batch = {}
