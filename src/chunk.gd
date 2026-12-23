@tool
extends StaticBody3D
class_name Chunk

#a little slice of the world...

const VERTICES_PER_SIDE : int = 8
const SIZE : float = 128.0

@export var mesh_instance : MeshInstance3D
@export var water : Water

@export var hitbox : CollisionShape3D

@export var object_data : Dictionary[String, Vector3]
@export var decoration_parent : Node3D

var _foliage_unused_pool : Dictionary[String, Array] = {}
var _foliage_pending : Array[Node3D] = [] 

#const _STEEPNESS : float = 0.8

const _CLIMATE_CONTRAST : float = 1.6

var _chunk_rng : RandomNumberGenerator = RandomNumberGenerator.new()
var _structure_rng : RandomNumberGenerator = RandomNumberGenerator.new()

var chunk_position : Vector2i = Vector2i.ZERO

var min_point_height : float = 0.0
var max_point_height : float = 0.0

var _dimension : Dimension
var _biome : Biome

var _point_heights : PackedFloat32Array = PackedFloat32Array()

const _STRUCTURE_MARGIN : float = 16.0   # keep structures this far from the chunk edge
const _STRUCTURE_ATTEMPTS : int = 2      # random spots tried to find an acceptable height

func _ready() -> void:
	add_to_group(_G.GROUP_CAN_PLACE)

func generate_mesh() -> void:
	
	_dimension = _G.generation.get_dimension()
	
	_biome = _pick_biome()
	_cache_point_heights()
	
	var st : SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	_add_vertices(st)
	_add_indices(st)
	
	_generate_structure()
	
	if _dimension.generate_ceiling:
		# Ceiling vertices come right after the floor's, so its indices start at N*N
		_add_vertices(st, _dimension.ceiling_level, false)
		_add_indices(st, VERTICES_PER_SIDE * VERTICES_PER_SIDE, true)
	
	water.position.y = _dimension.sea_level
	
	var wt : Water.WaterType = Water.WaterType.LAVA if _dimension.water_is_lava else (Water.WaterType.ICE if _biome.frozen_water else Water.WaterType.WATER)
	
	water.set_type(wt)

	st.generate_normals()
	
	var mesh : ArrayMesh = st.commit()
	
	mesh_instance.mesh = mesh
	hitbox.shape = mesh.create_trimesh_shape()

func get_point_heights() -> PackedFloat32Array:
	return _point_heights

func set_chunk_position(pos : Vector2i = Vector2i.ZERO) -> void:
	
	_clear_foliages()
	_structure_rng.seed = hash([chunk_position, _G.generation.rng.seed, "structure"])
	
	#decoration_parent.position = Vector3(-64.0, _height_offset, -64.0)
	decoration_parent.position = Vector3.ZERO
	
	_G.generation.update_chunk_position(self, pos, chunk_position)
	chunk_position = pos
	
	#mesh_instance.mesh = null
	#hitbox.shape = null
	
	_chunk_rng.seed = hash(chunk_position) + _G.generation.rng.seed
	
	set_deferred("global_position", Vector3(chunk_position.x * SIZE, 0.0, chunk_position.y * SIZE))

	generate_mesh()
	#global_position = Vector3(chunk_position.x * quads, 0.0, chunk_position.y * quads)

func _add_vertices(st: SurfaceTool, y_offset : float = 0.0, decorate : bool = true) -> void:
	var quads : float = float(VERTICES_PER_SIDE) - 1.0
	var step : float = SIZE / quads
	var half_size : float = SIZE * 0.5
	
	var px : float
	var pz : float
	var py : float
	var uv : Vector2
	
	for x : int in range(VERTICES_PER_SIDE):
		for z : int in range(VERTICES_PER_SIDE):
			px = float(x) * step - half_size
			pz = float(z) * step - half_size
			py = _point_heights[x * VERTICES_PER_SIDE + z]
			uv = Vector2(float(x) / quads, float(z) / quads)
			st.set_uv(uv)
			st.set_color(_biome.surface_color_gradient.sample(py))
			st.add_vertex(Vector3(px, py * _dimension.terrain_max_height + y_offset, pz))
			
			if decorate:
				_generate_decorations(px, pz)

#func _get_biome() -> Biome:
#	return _dimension.biomes[_current_biome]

func _cache_point_heights() -> void:
	var quads : float = float(VERTICES_PER_SIDE - 1)
	_point_heights.resize(VERTICES_PER_SIDE * VERTICES_PER_SIDE)
	min_point_height = INF
	max_point_height = -INF

	for x : int in range(VERTICES_PER_SIDE):
		for z : int in range(VERTICES_PER_SIDE):
			var h : float = _get_point_height(x, z, quads)
			_point_heights[x * VERTICES_PER_SIDE + z] = h
			min_point_height = minf(min_point_height, h)
			max_point_height = maxf(max_point_height, h)

func _pick_biome() -> Biome:
	var quads : float = float(VERTICES_PER_SIDE - 1)

	# Chunk center in the same noise coordinates the height uses
	var cx : float = chunk_position.x * quads + quads * 0.5
	var cz : float = chunk_position.y * quads + quads * 0.5

	var temperature : float = clampf(_dimension.temperature_noise.get_noise_2d(cx, cz)  * _CLIMATE_CONTRAST * 0.5 + 0.5, 0.0, 1.0)
	var moisture : float = clampf(_dimension.moisture_noise.get_noise_2d(cx, cz)  * _CLIMATE_CONTRAST * 0.5 + 0.5, 0.0, 1.0)

	var best : Biome = null
	var best_dist : float = INF

	for b : Biome in _dimension.biomes:
		var dt : float = temperature - b.temperature
		var dm : float = moisture - b.moisture
		var d : float = dt * dt + dm * dm
		if d < best_dist:
			best_dist = d
			best = b

	return best

func _add_indices(st: SurfaceTool, offset : int = 0, flip : bool = false) -> void:
	var quads_per_side : int = VERTICES_PER_SIDE - 1

	for z: int in range(quads_per_side):
		for x: int in range(quads_per_side):
			var a: int = offset + z * VERTICES_PER_SIDE + x
			var b: int = a + 1
			var c: int = a + VERTICES_PER_SIDE
			var d: int = c + 1

			if flip:
				# Reverse of the floor's order, so the ceiling faces down
				st.add_index(a)
				st.add_index(b)
				st.add_index(c)

				st.add_index(b)
				st.add_index(d)
				st.add_index(c)
			else:
				st.add_index(a)
				st.add_index(c)
				st.add_index(b)

				st.add_index(b)
				st.add_index(c)
				st.add_index(d)

func get_height_at(world_pos : Vector3) -> float:
	var local : Vector3 = to_local(world_pos)
	return to_global(Vector3(local.x, get_local_height(local.x, local.z), local.z)).y
	
func get_height_xz(world_x : float, world_z : float) -> float:
	return get_local_height(world_x - chunk_position.x * SIZE, world_z - chunk_position.y * SIZE)

func _vertex_height(x : int, z : int) -> float:
	return _point_heights[x * VERTICES_PER_SIDE + z] * _dimension.terrain_max_height

func _get_point_height(x : int, z : int, quads : float) -> float:
	var cx : float = x + chunk_position.x * quads
	var cz : float = z + chunk_position.y * quads

	var c : float = _dimension.base_noise.get_noise_2d(cx, cz)    # continents (very low frequency)
	var sn : float = _dimension.select_noise.get_noise_2d(cx, cz) # where mountains are
	var ln : float = _dimension.low_noise.get_noise_2d(cx, cz)    # small bumps
	var hn : float = _dimension.high_noise.get_noise_2d(cx, cz)   # mountain relief

	# Continent profile: flat ocean floor -> steep coast -> gently rising land.
	# The coast crosses 0 at c ≈ 0.1, so land covers roughly 35% of the world.
	var shore : float = smoothstep(-0.15 - _dimension.land_offset, 0.25 - _dimension.land_offset, c)   # 0 = ocean, 1 = inland
	var continent : float = lerpf(-0.35, 0.15, shore) + c * 0.1

	# Mountains only inland, in the regions the selector picks (0 on plains, 1 deep in ranges)
	var rugged : float = smoothstep(0.1 - _dimension.peaks_offset, 0.6, sn) * shore
	var peaks : float = rugged * (hn * 0.5 + 0.5) * 0.8

	# Slight bumps everywhere, big rough relief only on the high points
	return continent + ln * _dimension.bumpiness + peaks

func get_local_height(local_x : float, local_z : float) -> float:
	var quads : float = float(VERTICES_PER_SIDE - 1)
	var step : float = SIZE / quads

	var fx : float = clampf((local_x + SIZE * 0.5) / step, 0.0, quads)
	var fz : float = clampf((local_z + SIZE * 0.5) / step, 0.0, quads)

	var x0 : int = mini(int(fx), VERTICES_PER_SIDE - 2)
	var z0 : int = mini(int(fz), VERTICES_PER_SIDE - 2)
	var tx : float = fx - x0
	var tz : float = fz - z0

	var a : float = lerpf(_vertex_height(x0, z0), _vertex_height(x0 + 1, z0), tx)
	var b : float = lerpf(_vertex_height(x0, z0 + 1), _vertex_height(x0 + 1, z0 + 1), tx)
	return lerpf(a, b, tz)
	
func _generate_structure() -> void:
	var half : float = SIZE * 0.5 - _STRUCTURE_MARGIN
	var cx : float
	var cz : float
	var cy : float
	
	for r : StructureRule in _biome.structure_rules:
		if _structure_rng.randf() * 4.0 >= r.chance:
			continue

		for i : int in range(_STRUCTURE_ATTEMPTS):
			cx = _structure_rng.randf_range(-half, half)
			cz = _structure_rng.randf_range(-half, half)
			cy = get_local_height(cx, cz)

			if r.accepts_height(cy / _dimension.terrain_max_height):
				_spawn(r.spawn_id, Vector3(cx, cy, cz), _structure_rng.randf() * TAU)
				return  # one structure per chunk
				
func _generate_decorations(x : float, z : float, ) -> void:
	var half : float = SIZE * 0.5
	var cx : float
	var cy : float
	var cz : float

	for r : FoliageRule in _biome.foliage_rules:
		if _chunk_rng.randf() < r.chance:
			cx = x + _chunk_rng.randf_range(r.jitter_min, r.jitter_max)
			cz = z + _chunk_rng.randf_range(r.jitter_min, r.jitter_max)
			
			if absf(cx) > half or absf(cz) > half:
				continue
				
			cy = get_local_height(cx, cz)
			
			if r.accepts_height(cy / _dimension.terrain_max_height):
				_spawn(r.spawn_id, Vector3(cx, cy, cz))

func _spawn(type : String, pos : Vector3, yaw : float = 0.0) -> void:
	var n : Node3D
	var pooled : Array = _foliage_unused_pool.get(type, [])

	if pooled.is_empty():
		n = _G.generation.foliage_lut[type].instantiate()
		n.set_meta("foliage_type", type)
	else:
		n = pooled.pop_back()
		n.request_ready()  # recycled node: run _ready again when it re-enters the tree
		#n.set_color(_color)
		if n.has_method("set_color"):
			n.set_color(_get_surface_color(n.position.y))

	n.position = pos
	n.rotation.y = yaw
	_foliage_pending.append(n)

	# One deferred call per batch instead of one per node
	if _foliage_pending.size() == 1:
		_flush_pending_foliage.call_deferred()

func _flush_pending_foliage() -> void:
	for n : Node3D in _foliage_pending:
		decoration_parent.add_child(n)  # _ready runs here, for new and recycled nodes alike
		if n.has_method("set_color"):
			n.set_color(_get_surface_color(n.position.y))
		#n.set_color(_color)
	_foliage_pending.clear()

func _get_surface_color(local_y : float) -> Color:
	var py : float = local_y/ _dimension.terrain_max_height
	return _biome.surface_color_gradient.sample(py)

func _clear_foliages() -> void:
	# Nodes that were spawned but never added to the tree yet
	for n : Node3D in _foliage_pending:
		_recycle(n)
	_foliage_pending.clear()

	for n : Node3D in decoration_parent.get_children():
		decoration_parent.remove_child(n)
		_recycle(n)

func _recycle(n : Node3D) -> void:
	var type : String = n.get_meta("foliage_type")
	if not _foliage_unused_pool.has(type):
		_foliage_unused_pool[type] = []
	_foliage_unused_pool[type].append(n)

func _notification(what : int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for arr : Array in _foliage_unused_pool.values():
			for n : Node in arr:
				if is_instance_valid(n):
					n.free()
