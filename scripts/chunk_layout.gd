class_name ChunkLayout
extends RefCounted
## Pure data: the floor plan of one chunk, derived only from (seed, cx, cy).
## Chunk edges carry "portals" hashed from the shared edge, so two neighbouring
## chunks always agree on where they connect. Every portal and every room is
## carved through to a hub, so the infinite grid is always fully connected.

const CH := 8          # cells per chunk side
const CELL := 4.0      # metres per cell
const EMPTY := 0
const CORRIDOR := 1    # rooms are 2 + room index

const KINDS := ["hall", "store", "cells", "shrine", "refectory", "plain"]

var world_seed: int
var cx: int
var cy: int
var grid := PackedInt32Array()
var rooms: Array = []        # [{rect: Rect2i, tall: bool, kind: String, variant: int}]
var portals := {"w": [], "e": [], "n": [], "s": []}
var dead_ends: Array = []    # Vector2i
var corridor_variant := 1
var decay := 0.0
var is_entrance := false
var is_lair := false
var rng := RandomNumberGenerator.new()


func _init(p_seed: int, p_cx: int, p_cy: int) -> void:
	world_seed = p_seed
	cx = p_cx
	cy = p_cy
	grid.resize(CH * CH)
	grid.fill(EMPTY)
	rng.seed = hash([world_seed, "chunk", cx, cy])
	is_entrance = cx == 0 and cy == 0
	is_lair = not is_entrance and is_lair_chunk(world_seed, cx, cy)
	_compute_decay()
	_generate()


## The lich's lair: one is always two chunks from the start (direction set by
## the seed), and further out roughly one chunk in seventeen holds another.
static func forced_lair(p_seed: int) -> Vector2i:
	var dirs := [Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2),
		Vector2i(2, 1), Vector2i(-1, 2), Vector2i(1, -2), Vector2i(-2, -1)]
	return dirs[posmod(hash([p_seed, "lairdir"]), dirs.size())]


static func is_lair_chunk(p_seed: int, ccx: int, ccy: int) -> bool:
	if Vector2i(ccx, ccy) == forced_lair(p_seed):
		return true
	if maxi(absi(ccx), absi(ccy)) < 4:
		return false
	var r := RandomNumberGenerator.new()
	r.seed = hash([p_seed, "lair", ccx, ccy])
	return r.randf() < 0.06


static func decay_at(p_seed: int, ccx: int, ccy: int) -> float:
	var dist := Vector2(ccx, ccy).length()
	var r := RandomNumberGenerator.new()
	r.seed = hash([p_seed, "decay", ccx, ccy])
	return clampf(dist / 14.0 + r.randf_range(-0.12, 0.12), 0.0, 1.0)


func _compute_decay() -> void:
	decay = decay_at(world_seed, cx, cy)
	corridor_variant = _base_variant()


func _base_variant() -> int:
	return clampi(roundi(1.0 + decay * 4.0 + rng.randf_range(-1.0, 1.0)), 0, 5)


func idx(i: int, j: int) -> int:
	return j * CH + i


func in_range(i: int, j: int) -> bool:
	return i >= 0 and j >= 0 and i < CH and j < CH


func cell(i: int, j: int) -> int:
	return grid[idx(i, j)]


## Whether a cell is walkable. Cells just outside the chunk are open only where
## a portal crosses the edge (the neighbour's matching portal cell).
func is_open(i: int, j: int) -> bool:
	if in_range(i, j):
		return grid[idx(i, j)] != EMPTY
	if i == -1:
		return portals.w.has(j)
	if i == CH:
		return portals.e.has(j)
	if j == -1:
		return portals.n.has(i)
	if j == CH:
		return portals.s.has(i)
	return false


func zone(i: int, j: int) -> int:
	if in_range(i, j):
		return grid[idx(i, j)]
	return CORRIDOR if is_open(i, j) else EMPTY


func room_at(i: int, j: int) -> Dictionary:
	var z := zone(i, j)
	if z >= 2:
		return rooms[z - 2]
	return {}


func height_at(i: int, j: int) -> float:
	var r := room_at(i, j)
	if not r.is_empty() and r.kind == "lich":
		return 10.0
	if not r.is_empty() and r.tall:
		return 8.0
	return 4.0


func variant_at(i: int, j: int) -> int:
	var r := room_at(i, j)
	if not r.is_empty():
		return r.variant
	return corridor_variant


func _side_portals(kind: String, a: int, b: int) -> Array:
	var r := RandomNumberGenerator.new()
	r.seed = hash([world_seed, "edge", kind, a, b])
	var n := 1 if r.randf() < 0.55 else 2
	var res := []
	var guard := 0
	while res.size() < n and guard < 50:
		guard += 1
		var p := r.randi_range(1, CH - 2)
		if not res.has(p) and not res.has(p - 1) and not res.has(p + 1):
			res.append(p)
	return res


func _open(p: Vector2i) -> void:
	if grid[idx(p.x, p.y)] == EMPTY:
		grid[idx(p.x, p.y)] = CORRIDOR


func _carve_l(a: Vector2i, b: Vector2i) -> void:
	var p := a
	var horizontal_first := rng.randf() < 0.5
	_open(p)
	while p != b:
		if (horizontal_first and p.x != b.x) or p.y == b.y:
			p.x += signi(b.x - p.x)
		else:
			p.y += signi(b.y - p.y)
		_open(p)


func _carve(a: Vector2i, b: Vector2i) -> void:
	# sometimes wander through a midpoint so corridors bend more than once
	if rng.randf() < 0.45:
		var mid := Vector2i(rng.randi_range(1, CH - 2), rng.randi_range(1, CH - 2))
		_carve_l(a, mid)
		_carve_l(mid, b)
	else:
		_carve_l(a, b)


func _room_center(r: Dictionary) -> Vector2i:
	var rect: Rect2i = r.rect
	return Vector2i(rect.position.x + rect.size.x / 2, rect.position.y + rect.size.y / 2)


func _add_room(rect: Rect2i, kind: String) -> void:
	var tall := rect.size.x >= 3 and rect.size.y >= 3
	if not tall and rect.size.x * rect.size.y >= 6:
		tall = rng.randf() < 0.3
	var room := {"rect": rect, "tall": tall, "kind": kind, "variant": _base_variant(), "id": rooms.size()}
	rooms.append(room)
	for j in range(rect.position.y, rect.end.y):
		for i in range(rect.position.x, rect.end.x):
			grid[idx(i, j)] = 2 + room.id


func _generate() -> void:
	portals.w = _side_portals("x", cx, cy)
	portals.e = _side_portals("x", cx + 1, cy)
	portals.n = _side_portals("z", cx, cy)
	portals.s = _side_portals("z", cx, cy + 1)

	if is_entrance:
		_add_room(Rect2i(2, 2, 3, 3), "entrance")
		rooms[0].tall = true
		rooms[0].variant = 1

	if is_lair:
		_add_room(Rect2i(2, 2, 4, 4), "lich")
	var target := 1 if is_lair else rng.randi_range(2, 4)
	for attempt in 60:
		if rooms.size() >= target:
			break
		var big := rng.randf() < 0.3
		var w := rng.randi_range(3, 4) if big else rng.randi_range(2, 3)
		var h := rng.randi_range(3, 4) if big else rng.randi_range(2, 3)
		if w > CH - 2 or h > CH - 2:
			continue
		var x := rng.randi_range(1, CH - 1 - w)
		var z := rng.randi_range(1, CH - 1 - h)
		var rect := Rect2i(x, z, w, h)
		var ok := true
		for o in rooms:
			if rect.intersects((o.rect as Rect2i).grow(1)):
				ok = false
				break
		if not ok:
			continue
		var kind: String = KINDS[rng.randi_range(0, KINDS.size() - 1)]
		if big and rng.randf() < 0.5:
			kind = "hall"
		_add_room(rect, kind)
	if rooms.is_empty():
		_add_room(Rect2i(3, 3, 2, 2), "plain")

	var hub := _room_center(rooms[0])
	# portals: step one cell inward, then carve to the hub
	for j in portals.w:
		grid[idx(0, j)] = CORRIDOR
		_carve(Vector2i(1, j), hub)
	for j in portals.e:
		grid[idx(CH - 1, j)] = CORRIDOR
		_carve(Vector2i(CH - 2, j), hub)
	for i in portals.n:
		grid[idx(i, 0)] = CORRIDOR
		_carve(Vector2i(i, 1), hub)
	for i in portals.s:
		grid[idx(i, CH - 1)] = CORRIDOR
		_carve(Vector2i(i, CH - 2), hub)
	# every other room joins an earlier one (so all reach the hub)
	for k in range(1, rooms.size()):
		var other: Dictionary = rooms[rng.randi_range(0, k - 1)]
		_carve(_room_center(rooms[k]), _room_center(other))

	# short spurs that go nowhere: alcoves, collapsed stairs, dead ends
	for s in rng.randi_range(0, 2):
		var cands := []
		for j in range(1, CH - 1):
			for i in range(1, CH - 1):
				if grid[idx(i, j)] == CORRIDOR:
					cands.append(Vector2i(i, j))
		if cands.is_empty():
			break
		var p: Vector2i = cands[rng.randi_range(0, cands.size() - 1)]
		var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		var d: Vector2i = dirs[rng.randi_range(0, 3)]
		var length := rng.randi_range(2, 3)
		for step in length:
			var q := p + d
			if q.x < 1 or q.y < 1 or q.x > CH - 2 or q.y > CH - 2:
				break
			if grid[idx(q.x, q.y)] != EMPTY:
				break
			# do not run alongside other open space (keeps spurs as clean dead ends)
			var side := Vector2i(d.y, d.x)
			if is_open(q.x + side.x, q.y + side.y) or is_open(q.x - side.x, q.y - side.y):
				break
			grid[idx(q.x, q.y)] = CORRIDOR
			p = q

	for j in CH:
		for i in CH:
			if grid[idx(i, j)] != CORRIDOR:
				continue
			var n := 0
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if is_open(i + d.x, j + d.y):
					n += 1
			if n == 1:
				dead_ends.append(Vector2i(i, j))
