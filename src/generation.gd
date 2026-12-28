extends Node
class_name Generation

# Manages chunks and stuff
# Regards - plumoblong

signal dimension_changed(dim : Dimension)

var foliage_lut : Dictionary[String, Variant] = {
	"tree": load("res://scene/tree.tscn"),
	"tree_spruce": load("res://scene/tree_spruce.tscn"),
	
	"grass": load("res://scene/long_grass.tscn"),
	"shrub": load("res://scene/shrub.tscn"),
	
	"flower": load("res://scene/flower.tscn"),
	"glow_flower": load("res://scene/glow_flower.tscn"),

	"cave_entrance" : load("res://scene/cave_entrance.tscn"),
	"cave_exit": load("res://scene/cave_exit.tscn"),
	
	"small_rock": load("res://scene/small_rock.tscn"),
	"rock": load("res://scene/rock.tscn"),
	
	"iron_ore": load("res://scene/iron_ore.tscn"),
	"gold_ore": load("res://scene/gold_ore.tscn"),
	
	"cactus": load("res://scene/cactus.tscn"),
	
	"structure_test" : load("res://scene/structure_test.tscn")
}

@export var dimensions_lut : Array[Dimension] = [
	
]

enum WorldType {
	ISLAND,
	CAVE,
}

@export var chunk_parent : Node3D
@export var game : Game

var current_dimension : int = 0

var rng : RandomNumberGenerator = RandomNumberGenerator.new()

const CHUNK_SCENE : PackedScene = preload("res://scene/chunk.tscn")

var _chunk_to_position : Dictionary[Chunk, Vector2i]  = {}
var _position_to_chunk : Dictionary[Vector2i, Chunk]  = {}

var _chunks : Array[Chunk] = []
var _render_distance : int = 5

var _player_chunk_pos : Vector2i
var _generate_queue : Dictionary[Chunk, Vector2i] = {}
const CHUNKS_PER_FRAME : int = 1

const _REFINE_SPACING : float = 4.0   # world units between samples when refining toward the input
const _REFINE_MAX_STEPS : int = 32

const _LATTICE_STEP : float = Chunk.SIZE / (Chunk.VERTICES_PER_SIDE - 1.0)
const _LATTICE_HALF : float = Chunk.SIZE * 0.5

const _CLIMATE_CONTRAST : float = 1.6

const _STRUCTURE_MARGIN : float = 16.0   # keep structures this far from the chunk edge
const _STRUCTURE_ATTEMPTS : int = 2      # random spots tried to find an acceptable height

const STRUCTURE_GROUPS : Dictionary[String, String] = {
	"cave_entrance": "cave_portal",
	"cave_exit": "cave_portal",
}

const _GRID_ATTEMPTS : int = 24   # candidate spots tried per grid cell

var _grid_distances : Dictionary[String, Vector2] = {}   # group -> (minimal, maximum); (0, 0) = off
var _grid_sites : Dictionary[String, Dictionary] = {}    # group -> { cell -> StructureSite or null }

var _group_dimensions : Dictionary[String, Array] = {}

class StructureSite:
	var position : Vector2   # chunk-local x/z
	var yaw : float
	var chunk : Vector2i
	
var _is_updating_chunks : bool = false
	
func is_updating_chunks() -> bool:
	return _is_updating_chunks

func get_dimension() -> Dimension:
	return dimensions_lut[current_dimension]

func set_dimension(id : WorldType = WorldType.ISLAND) -> void:
	if id == current_dimension:
		return
	save_all_chunks() # while current_dimension is still the old one
	current_dimension = id
	dimension_changed.emit(dimensions_lut[current_dimension])
	_update_render_distance()

func _update_render_distance() -> void:
	
	_is_updating_chunks = true
	
	_chunk_to_position.clear()
	_position_to_chunk.clear()
	
	_generate_queue.clear()
	
	for i : Chunk in _chunks:
		i.queue_free()
	
	_chunks.clear()
	
	match _F.get_config_entry("render_distance"):
		_F.ConfigEntry.RENDER_DISTANCE_NORMAL:
			_render_distance = 8
		_F.ConfigEntry.RENDER_DISTANCE_FAR:
			_render_distance = 14
		_F.ConfigEntry.RENDER_DISTANCE_LOW:
			_render_distance = 5
		_:
			_render_distance = int(_F.get_config_entry("render_distance") * 0.02)
			
	for i in range(_render_distance * _render_distance):
		var chunk : Chunk = CHUNK_SCENE.instantiate() as Chunk
		chunk_parent.add_child.call_deferred(chunk)
		_chunks.append(chunk)
		
	for x : int in range(_render_distance):
		for y : int in range(_render_distance):
			var index : int = (y * _render_distance) + x;
			var half_rd : int = floori(float(_render_distance) / 2.0)
			_chunks[index].set_chunk_position(Vector2i(x - half_rd, y - half_rd))
	
	_is_updating_chunks = false
	
func get_dimension_key() -> String:
	var key : String = WorldType.keys()[current_dimension]
	return key.to_lower()

func save_all_chunks() -> void:
	for chunk : Chunk in _chunks:
		chunk.save_objects()

## Adds a placeable to whichever chunk is under world_pos. False if that chunk isn't loaded.
func place_in_chunk(p : Node3D, world_pos : Vector3, world_rot : Vector3) -> bool:
	var chunk : Chunk = _position_to_chunk.get(_get_chunk_positon_at(world_pos))
	if chunk == null:
		return false
	chunk.add_placeable(p, world_pos, world_rot)
	return true

func _setup_seed() -> void:
	seed(Time.get_unix_time_from_system())

	var meta : Dictionary = _F.load_world()
	if meta.has("seed"):
		rng.seed = int(meta["seed"])   # continuing a saved world
	else:
		rng.seed = randi() if _G.world_seed.is_empty() else int(_G.world_seed)
		_F.save_world({"seed": rng.seed})

	for i : Dimension in dimensions_lut:
		i.randomize_noise_seed(rng)

func _ready() -> void:
	
	_setup_seed()
	_G.generation = self
	_update_render_distance()

func update_chunk_position(chunk : Chunk, current_position : Vector2i, previous_position : Vector2i) -> void:
	var chunk_at_position : Chunk = _position_to_chunk.get(previous_position)
	if chunk_at_position != null and chunk_at_position == chunk:
		chunk.mesh_instance.mesh = null
		_position_to_chunk.erase(previous_position)
	_chunk_to_position[chunk] = current_position
	_position_to_chunk[current_position] = chunk

func _physics_process(_delta: float) -> void:
	_update_chunk_generation()
	_update_player_chunk()

func _get_chunk_positon_at(pos : Vector3) -> Vector2i:
	return Vector2i(roundi(pos.x / float(Chunk.SIZE)), roundi(pos.z / float(Chunk.SIZE)))

func add_placeable(placeable : Placeable, pos : Vector3, rot : Vector3) -> void:
	var c : Chunk = _position_to_chunk.get(_get_chunk_positon_at(pos))
	c.add_placeable(placeable, pos, rot)
	
	
func get_biome_at(pos : Vector3) -> Biome:
	var cp : Vector2i = _get_chunk_positon_at(pos)
	
	var chunk : Chunk = _position_to_chunk.get(cp)
	
	if chunk == null:
		return null
		
	return chunk.biome

func get_height_xz(x : float, z : float) -> float:
	var chunk : Chunk = _position_to_chunk.get(Vector2i(roundi(x / Chunk.SIZE), roundi(z / Chunk.SIZE)))
	if chunk == null:
		return NAN
	return chunk.get_height_xz(x, z)

func get_point_height(gx : int, gz : int, dim : Dimension = null) -> float:
	if dim == null:
		dim = get_dimension()
	var cx : float = gz
	var cz : float = gx

	var c : float = dim.base_noise.get_noise_2d(cx, cz)    # continents (very low frequency)
	var sn : float = dim.select_noise.get_noise_2d(cx, cz) # where mountains are
	var ln : float = dim.low_noise.get_noise_2d(cx, cz)    # small bumps
	var hn : float = dim.high_noise.get_noise_2d(cx, cz)   # mountain relief

	var shore : float = smoothstep(-0.15 - dim.land_offset, 0.25 - dim.land_offset, c)
	var continent : float = lerpf(-0.35, 0.15, shore) + c * 0.1

	var rugged : float = smoothstep(0.1 - dim.peaks_offset, 0.6, sn) * shore
	var peaks : float = rugged * (hn * 0.5 + 0.5) * 0.8

	return continent + ln * dim.bumpiness + peaks

func _noise_surface_height(dim : Dimension, wx : float, wz : float) -> float:
	var fx : float = (wx + _LATTICE_HALF) / _LATTICE_STEP
	var fz : float = (wz + _LATTICE_HALF) / _LATTICE_STEP
	var gx : int = floori(fx)
	var gz : int = floori(fz)
	var tx : float = fx - gx
	var tz : float = fz - gz

	var a : float = lerpf(get_point_height(gx, gz, dim), get_point_height(gx + 1, gz, dim), tx)
	var b : float = lerpf(get_point_height(gx, gz + 1, dim), get_point_height(gx + 1, gz + 1, dim), tx)
	return lerpf(a, b, tz)

func pick_biome(dim : Dimension, chunk_pos : Vector2i) -> Biome:
	var quads : float = float(Chunk.VERTICES_PER_SIDE - 1)
	var cx : float = chunk_pos.x * quads + quads * 0.5
	var cz : float = chunk_pos.y * quads + quads * 0.5

	var temperature : float = clampf(dim.temperature_noise.get_noise_2d(cx, cz) * _CLIMATE_CONTRAST * 0.5 + 0.5, 0.0, 1.0)
	var moisture : float = clampf(dim.moisture_noise.get_noise_2d(cx, cz) * _CLIMATE_CONTRAST * 0.5 + 0.5, 0.0, 1.0)

	var best : Biome = null
	var best_dist : float = INF

	for b : Biome in dim.biomes:
		var dt : float = temperature - b.temperature
		var dm : float = moisture - b.moisture
		var d : float = dt * dt + dm * dm
		if d < best_dist:
			best_dist = d
			best = b

	return best


func _lattice_height(gx : int, gz : int) -> float:
	if _is_updating_chunks:
		return NAN
		
	var n : int = Chunk.VERTICES_PER_SIDE
	var quads : int = n - 1
	var cxi : int = floori(float(gx) / quads)
	var czi : int = floori(float(gz) / quads)

	var chunk : Chunk = _position_to_chunk.get(Vector2i(cxi, czi))
	if chunk != null:
		var heights : PackedFloat32Array = chunk.get_point_heights()
		if not heights.is_empty():
			return heights[(gx - cxi * quads) * n + (gz - czi * quads)]

	return get_point_height(gx, gz)

func _surface_height(wx : float, wz : float) -> float:
	var fx : float = (wx + _LATTICE_HALF) / _LATTICE_STEP
	var fz : float = (wz + _LATTICE_HALF) / _LATTICE_STEP
	var gx : int = floori(fx)
	var gz : int = floori(fz)
	var tx : float = fx - gx
	var tz : float = fz - gz

	var a : float = lerpf(_lattice_height(gx, gz), _lattice_height(gx + 1, gz), tx)
	var b : float = lerpf(_lattice_height(gx, gz + 1), _lattice_height(gx + 1, gz + 1), tx)
	return lerpf(a, b, tz)
	
func find_position_in_height_range(pos : Vector3, min_height : float, max_height : float, max_radius : float = 512.0) -> Vector3:
	if _is_updating_chunks:
		return Vector3(NAN, NAN, NAN)
		
	var height_scale : float = get_dimension().terrain_max_height

	var ix : int = roundi((pos.x + _LATTICE_HALF) / _LATTICE_STEP)
	var iz : int = roundi((pos.z + _LATTICE_HALF) / _LATTICE_STEP)
	var rings : int = ceili(max_radius / _LATTICE_STEP)

	var best_v : float = INF   # how far outside the range (0 = inside)
	var best_d2 : float = INF
	var best_x : float = pos.x
	var best_z : float = pos.z
	var best_h : float = 0.0

	for k : int in range(rings + 1):
		# Only the square ring at distance k around the input
		for j : int in range(-k, k + 1):
			var i_step : int = 1 if absi(j) == k else 2 * k
			for i : int in range(-k, k + 1, i_step):
				var gx : int = ix + i
				var gz : int = iz + j
				var h : float = _lattice_height(gx, gz)
				var v : float = maxf(maxf(min_height - h, h - max_height), 0.0)
				if v > best_v:
					continue

				var wx : float = gx * _LATTICE_STEP - _LATTICE_HALF
				var wz : float = gz * _LATTICE_STEP - _LATTICE_HALF
				var d2 : float = (wx - pos.x) * (wx - pos.x) + (wz - pos.z) * (wz - pos.z)
				if v < best_v or d2 < best_d2:
					best_v = v
					best_d2 = d2
					best_x = wx
					best_z = wz
					best_h = h

		# Nothing in a later ring can be closer than (k + 0.5) * step
		if best_v == 0.0:
			var reach : float = (k + 0.5) * _LATTICE_STEP
			if best_d2 <= reach * reach:
				break

	if best_v == 0.0:
		# The closest point can lie between vertices: walk from the input toward the best vertex
		var steps : int = clampi(ceili(sqrt(best_d2) / _REFINE_SPACING), 1, _REFINE_MAX_STEPS)
		for s : int in range(steps):
			var t : float = float(s) / float(steps)
			var x : float = lerpf(pos.x, best_x, t)
			var z : float = lerpf(pos.z, best_z, t)
			var h : float = _surface_height(x, z)
			if h >= min_height and h <= max_height:
				return Vector3(x, h * height_scale, z)

	return Vector3(best_x, best_h * height_scale, best_z)

func _update_player_chunk() -> void:
	_player_chunk_pos = _get_chunk_positon_at(game.player.global_position)
	
	var chunk_position : Vector2i
	var new_chunk_x : int
	var new_chunk_z : int
	var new_pos : Vector2i
	
	for chunk in _chunks:
		# Where this chunk is headed (or already is), including queued moves
		chunk_position = _chunk_to_position[chunk]
			
		new_chunk_x = int(posmod(chunk_position.x - _player_chunk_pos.x + _render_distance / 2, _render_distance) + _player_chunk_pos.x - _render_distance / 2)
		new_chunk_z = int(posmod(chunk_position.y - _player_chunk_pos.y + _render_distance / 2, _render_distance) + _player_chunk_pos.y - _render_distance / 2)
			
		if new_chunk_x != chunk_position.x or new_chunk_z != chunk_position.y:
			new_pos = Vector2i(new_chunk_x, new_chunk_z)
			_chunk_to_position[chunk] = new_pos

			if new_pos == chunk.chunk_position:
				# Player turned around before it moved: it's already there
				_generate_queue.erase(chunk)
			else:
				_generate_queue[chunk] = new_pos

func _update_chunk_generation() -> void:
	for i : int in range(CHUNKS_PER_FRAME):
		if _generate_queue.is_empty():
			
			return
		
		var _best : Chunk = null
		var _best_dist : int = 0x7FFFFFFF
		var d : int
		
		for chunk : Chunk in _generate_queue:
			d = (_generate_queue[chunk] - _player_chunk_pos).length_squared()
			if d < _best_dist:
				_best_dist = d
				_best = chunk

		var pos : Vector2i = _generate_queue[_best]
		_generate_queue.erase(_best)
		_best.set_chunk_position(pos)

func get_structure_group(spawn_id : String) -> String:
	if STRUCTURE_GROUPS.has(spawn_id):
		return STRUCTURE_GROUPS[spawn_id]
	return spawn_id

func _find_group_rule(biome : Biome, group : String) -> StructureRule:
	for r : StructureRule in biome.structure_rules:
		if get_structure_group(r.spawn_id) == group:
			return r
	return null

# Dimensions that have this structure group in at least one biome
func _get_group_dimensions(group : String) -> Array:
	if not _group_dimensions.has(group):
		var list : Array[Dimension] = []
		for d : Dimension in dimensions_lut:
			for b : Biome in d.biomes:
				if _find_group_rule(b, group) != null:
					list.append(d)
					break
		_group_dimensions[group] = list
	return _group_dimensions[group]

func is_group_shared(group : String) -> bool:
	return _get_group_dimensions(group).size() > 1
	
func _get_group_distances(group : String) -> Vector2:
	if not _grid_distances.has(group):
		var d_min : float = 0.0
		var d_max : float = INF

		for d : Dimension in _get_group_dimensions(group):
			for b : Biome in d.biomes:
				var r : StructureRule = _find_group_rule(b, group)
				if r == null:
					continue
				d_min = maxf(d_min, r.minimal_distance)
				if r.maximum_distance > 0.0:
					d_max = minf(d_max, r.maximum_distance)

		var result : Vector2 = Vector2.ZERO
		if d_max < INF or d_min > 0.0:
			if d_max == INF:
				d_max = d_min * 2.0   # only a minimum was given
			result = Vector2(d_min, maxf(d_max, d_min))
		_grid_distances[group] = result
	return _grid_distances[group]

func _get_grid_site(chunk_pos : Vector2i, group : String, dist : Vector2) -> StructureSite:
	var cell_size : float = (dist.x + dist.y) * 0.5
	var half : float = Chunk.SIZE * 0.5

	# Grid cells that overlap this chunk
	var x0 : int = floori((chunk_pos.x * Chunk.SIZE - half) / cell_size)
	var x1 : int = floori((chunk_pos.x * Chunk.SIZE + half) / cell_size)
	var z0 : int = floori((chunk_pos.y * Chunk.SIZE - half) / cell_size)
	var z1 : int = floori((chunk_pos.y * Chunk.SIZE + half) / cell_size)

	for cx : int in range(x0, x1 + 1):
		for cz : int in range(z0, z1 + 1):
			var site : StructureSite = _get_cell_site(group, Vector2i(cx, cz), dist)
			if site != null and site.chunk == chunk_pos:
				return site

	return null

func _get_cell_site(group : String, cell : Vector2i, dist : Vector2) -> StructureSite:
	if not _grid_sites.has(group):
		_grid_sites[group] = {}
	var cache : Dictionary = _grid_sites[group]

	if not cache.has(cell):
		cache[cell] = _compute_cell_site(group, cell, dist)   # null is cached too
	return cache[cell]

func _compute_cell_site(group : String, cell : Vector2i, dist : Vector2) -> StructureSite:
	var dims : Array = _get_group_dimensions(group)
	var cell_size : float = (dist.x + dist.y) * 0.5
	var inner : float = Chunk.SIZE * 0.5 - _STRUCTURE_MARGIN

	var site_rng : RandomNumberGenerator = RandomNumberGenerator.new()
	site_rng.seed = hash([rng.seed, cell, group])

	for i : int in range(_GRID_ATTEMPTS):
		# Spots in [min/2, max/2] inside the cell guarantee the distances to every neighbouring cell
		var wx : float = cell.x * cell_size + site_rng.randf_range(dist.x * 0.5, dist.y * 0.5)
		var wz : float = cell.y * cell_size + site_rng.randf_range(dist.x * 0.5, dist.y * 0.5)

		# Keep clear of chunk edges, like the per-chunk structures
		var chunk : Vector2i = Vector2i(roundi(wx / Chunk.SIZE), roundi(wz / Chunk.SIZE))
		var lx : float = wx - chunk.x * Chunk.SIZE
		var lz : float = wz - chunk.y * Chunk.SIZE
		if absf(lx) > inner or absf(lz) > inner:
			continue

		# Biome rule and height range must hold in every dimension that has this structure
		var ok : bool = true
		for d : Dimension in dims:
			var r : StructureRule = _find_group_rule(pick_biome(d, chunk), group)
			if r == null or not r.accepts_height(_noise_surface_height(d, wx, wz)):
				ok = false
				break

		if ok:
			var site : StructureSite = StructureSite.new()
			site.chunk = chunk
			site.position = Vector2(lx, lz)
			site.yaw = site_rng.randf() * TAU
			return site

	return null
	
## The site for a structure group in a chunk, or null. Gives the same answer in every dimension.
func get_structure_site(chunk_pos : Vector2i, group : String) -> StructureSite:
	var dims : Array = _get_group_dimensions(group)
	if dims.is_empty():
		return null
		
	var dist : Vector2 = _get_group_distances(group)
	if dist.y > 0.0:
		return _get_grid_site(chunk_pos, group, dist)

	var site_rng : RandomNumberGenerator = RandomNumberGenerator.new()
	site_rng.seed = hash([rng.seed, chunk_pos, group])
	var roll : float = site_rng.randf() * 4.0   # same scale as StructureRule.chance

	# Every participating dimension needs the structure in this chunk's biome.
	# The lowest chance wins, so all dimensions agree.
	var rules : Array[StructureRule] = []
	var chance : float = INF
	for d : Dimension in dims:
		var r : StructureRule = _find_group_rule(pick_biome(d, chunk_pos), group)
		if r == null:
			return null
		rules.append(r)
		chance = minf(chance, r.chance)

	if roll >= chance:
		return null

	var half : float = Chunk.SIZE * 0.5 - _STRUCTURE_MARGIN
	for i : int in range(_STRUCTURE_ATTEMPTS):
		var lx : float = site_rng.randf_range(-half, half)
		var lz : float = site_rng.randf_range(-half, half)

		# The spot must satisfy the height rule in every dimension
		var ok : bool = true
		for k : int in range(dims.size()):
			var h : float = _noise_surface_height(dims[k], chunk_pos.x * Chunk.SIZE + lx, chunk_pos.y * Chunk.SIZE + lz)
			if not rules[k].accepts_height(h):
				ok = false
				break

		if ok:
			var site : StructureSite = StructureSite.new()
			site.position = Vector2(lx, lz)
			site.yaw = site_rng.randf() * TAU
			return site

	return null
