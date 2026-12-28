@tool
extends StaticBody3D
class_name Chunk

#a little slice of the world...

const VERTICES_PER_SIDE : int = 8
const SIZE : float = 128.0
const SAVE_UNMODIFIED_CHUNKS : bool = false
const _STRUCTURE_CLEAR_RADIUS : float = 12.0

@export var mesh_instance : MeshInstance3D
@export var water : Water

@export var hitbox : CollisionShape3D

@export var object_data : Dictionary[String, Vector3]
@export var decoration_parent : Node3D

var _foliage_unused_pool : Dictionary[String, Array] = {}
var _foliage_pending : Array[Node3D] = [] 

#const _STEEPNESS : float = 0.8

var _chunk_rng : RandomNumberGenerator = RandomNumberGenerator.new()

var chunk_position : Vector2i = Vector2i.ZERO

var min_point_height : float = 0.0
var max_point_height : float = 0.0

var _dimension : Dimension
var biome : Biome

var _point_heights : PackedFloat32Array = PackedFloat32Array()

var _structure_rule : StructureRule = null
var _structure_pos : Vector3
var _structure_yaw : float

var _dimension_key : String = ""
var _has_content : bool = false
var _on_disk : bool = false
var _saved_signature : int = 0

func _ready() -> void:
	add_to_group(_G.GROUP_CAN_PLACE)

func generate_mesh() -> void:
	
	_dimension = _G.generation.get_dimension()
	_dimension_key = _G.generation.get_dimension_key()
	
	biome = _pick_biome()
	_cache_point_heights()
	
	# A saved chunk brings its own objects, so nothing is generated for it
	var saved : ChunkData = _F.load_chunk(_dimension_key, chunk_position)
	_on_disk = saved != null
	_structure_rule = null
	if saved == null:
		_plan_structure()
	
	var st : SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	_add_vertices(st, 0.0, saved == null)
	_add_indices(st)
	
	if saved == null:
		_spawn_structure()
	else:
		_restore_objects(saved)
	
	if _dimension.generate_ceiling:
		# Ceiling vertices come right after the floor's, so its indices start at N*N
		_add_vertices(st, _dimension.ceiling_level, false)
		_add_indices(st, VERTICES_PER_SIDE * VERTICES_PER_SIDE, true)
	
	water.position.y = _dimension.sea_level
	
	var wt : Water.WaterType = Water.WaterType.LAVA if _dimension.water_is_lava else (Water.WaterType.ICE if biome.frozen_water else Water.WaterType.WATER)
	
	water.set_type(wt)

	st.generate_normals()
	
	var mesh : ArrayMesh = st.commit()
	
	mesh_instance.mesh = mesh
	hitbox.shape = mesh.create_trimesh_shape()
	
	_has_content = true
	_saved_signature = _collect_objects().signature()
	$Label3D.text = biome.biome_name

func get_point_heights() -> PackedFloat32Array:
	return _point_heights

func set_chunk_position(pos : Vector2i = Vector2i.ZERO) -> void:
	
	save_objects()
	_clear_foliages()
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
			st.set_color(biome.surface_color_gradient.sample(py))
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
	return _G.generation.pick_biome(_dimension, chunk_position)

func _plan_structure() -> void:
	_structure_rule = null
	var gen : Generation = _G.generation

	# Shared structures first, so every dimension makes the same choice for this chunk
	for shared_pass : bool in [true, false]:
		for r : StructureRule in biome.structure_rules:
			var group : String = gen.get_structure_group(r.spawn_id)
			if gen.is_group_shared(group) != shared_pass:
				continue

			var site : Generation.StructureSite = gen.get_structure_site(chunk_position, group)
			if site == null:
				continue

			_structure_rule = r
			_structure_pos = Vector3(site.position.x, get_local_height(site.position.x, site.position.y), site.position.y)
			_structure_yaw = site.yaw
			return  # one structure per chunk

func _spawn_structure() -> void:
	if _structure_rule != null:
		_spawn(_structure_rule.spawn_id, _structure_pos, _structure_yaw)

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
	return _G.generation.get_point_height(x + chunk_position.x * int(quads), z + chunk_position.y * int(quads))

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
	
func _generate_decorations(x : float, z : float, ) -> void:
	var half : float = SIZE * 0.5
	var cx : float
	var cy : float
	var cz : float

	for r : FoliageRule in biome.foliage_rules:
		if _chunk_rng.randf() < r.chance:
			cx = x + _chunk_rng.randf_range(r.jitter_min, r.jitter_max)
			cz = z + _chunk_rng.randf_range(r.jitter_min, r.jitter_max)
			
			if absf(cx) > half or absf(cz) > half:
				continue
				
			if _structure_rule != null:
				var dx : float = cx - _structure_pos.x
				var dz : float = cz - _structure_pos.z
				if dx * dx + dz * dz < _STRUCTURE_CLEAR_RADIUS * _STRUCTURE_CLEAR_RADIUS:
					continue
					
			cy = get_local_height(cx, cz)
			
			if r.accepts_height(cy / _dimension.terrain_max_height):
				_spawn(r.spawn_id, Vector3(cx, cy, cz))

func _get_surface_color(local_y : float) -> Color:
	var py : float = local_y/ _dimension.terrain_max_height
	return biome.surface_color_gradient.sample(py)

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
	_queue_node(n)

func _queue_node(n : Node3D) -> void:
	_foliage_pending.append(n)

	# One deferred call per batch instead of one per node
	if _foliage_pending.size() == 1:
		_flush_pending_foliage.call_deferred()

func _flush_pending_foliage() -> void:
	if _foliage_pending.is_empty():
		return
	for n : Node3D in _foliage_pending:
		decoration_parent.add_child(n)  # _ready runs here, for new and recycled nodes alike
		if n.has_meta("foliage_type") and n.has_method("set_color"):
			n.set_color(_get_surface_color(n.position.y))
	_foliage_pending.clear()
	# compare later saves against what the chunk looks like after _ready()
	_saved_signature = _collect_objects().signature()

func _clear_foliages() -> void:
	# Nodes that were spawned but never added to the tree yet
	for n : Node3D in _foliage_pending:
		_dispose(n)
	_foliage_pending.clear()

	for n : Node3D in decoration_parent.get_children():
		decoration_parent.remove_child(n)
		_dispose(n)

func _dispose(n : Node3D) -> void:
	if n.is_queued_for_deletion():
		return  # already being freed (chopped this frame), don't pool it
	if n.has_meta("foliage_type"):
		_recycle(n)
	else:
		n.queue_free()   # placeables: their state is in the chunk save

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

func save_objects() -> void:
	if not _has_content:
		return

	var data : ChunkData = _collect_objects()
	var signature : int = data.signature()
	if signature == _saved_signature and (_on_disk or not SAVE_UNMODIFIED_CHUNKS):
		return

	_F.save_chunk(_dimension_key, chunk_position, data)
	_saved_signature = signature
	_on_disk = true

func _collect_objects() -> ChunkData:
	var data : ChunkData = ChunkData.new()
	for n : Node in decoration_parent.get_children():
		_collect_node(data, n)
	for n : Node3D in _foliage_pending:
		_collect_node(data, n)
	return data

func _collect_node(data : ChunkData, n : Node) -> void:
	var n3 : Node3D = n as Node3D
	if n3 == null or n3.is_queued_for_deletion():
		return

	if n3.has_meta("placeable_id"):
		var extra : Dictionary = {}
		if n3.has_method("get_save_data"):
			extra = n3.call("get_save_data")
		data.add_placeable(int(n3.get_meta("placeable_id")), str(n3.get_meta("uid", "")), n3.position, n3.rotation, extra)
	elif n3.has_meta("foliage_type"):
		data.add_foliage(str(n3.get_meta("foliage_type")), n3.position, n3.rotation.y)

func _restore_objects(data : ChunkData) -> void:
	var lut : Dictionary = _G.generation.foliage_lut
	for i : int in range(data.foliage_position.size()):
		var type : String = data.foliage_types[data.foliage_type_index[i]]
		if lut.has(type):   # types that no longer exist are dropped
			_spawn(type, data.foliage_position[i], data.foliage_yaw[i])

	for i : int in range(data.placeable_ids.size()):
		var p : Placeable = _G.generation.game.get_placeable(data.placeable_ids[i] as Game.Placeables)
		if p == null:
			continue
		p.set_meta("uid", data.placeable_uids[i])   # before it enters the tree, so _ready() sees it
		p.position = data.placeable_position[i]
		p.rotation = data.placeable_rotation[i]
		if p.has_method("load_save_data"):
			p.call("load_save_data", data.placeable_extra[i])
		_queue_node(p)

## Adds a player placed object to this chunk so it saves and unloads with it. Position and rotation are global.
func add_placeable(p : Node3D, world_pos : Vector3, world_rot : Vector3) -> void:
	decoration_parent.add_child(p, true)
	p.position = world_pos - Vector3(chunk_position.x * SIZE, 0.0, chunk_position.y * SIZE)
	p.rotation = world_rot
