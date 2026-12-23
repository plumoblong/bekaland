extends Node
class_name Generation

# Manages chunks and stuff
# Regards - plumoblong

var foliage_lut : Dictionary[String, Variant] = {
	"tree": load("res://scene/tree.tscn"),
	"grass": load("res://scene/long_grass.tscn"),
	"shrub": load("res://scene/shrub.tscn"),
	"flower": load("res://scene/flower.tscn"),
	"small_rock": load("res://scene/small_rock.tscn"),
	"cave_entrance" : load("res://scene/cave_entrance.tscn"),
	"cave_exit": load("res://scene/cave_exit.tscn"),
	"rock": load("res://scene/rock.tscn"),
	"cactus": load("res://scene/cactus.tscn"),
	"structure_test" : load("res://scene/structure_test.tscn")
}

@export var dimensions_lut : Array[Dimension] = [
	
]

@export var chunk_parent : Node3D
@export var game : Game

var _current_dimension : int = 0

var rng : RandomNumberGenerator = RandomNumberGenerator.new()


const CHUNK_SCENE : PackedScene = preload("res://src/chunk.tscn")

var _chunk_to_position : Dictionary[Chunk, Vector2i]  = {}
var _position_to_chunk : Dictionary[Vector2i, Chunk]  = {}

var _chunks : Array[Chunk] = []
var _render_distance : int = 5

var _player_chunk_pos : Vector2i
var _generate_queue : Dictionary[Chunk, Vector2i] = {}
const CHUNKS_PER_FRAME : int = 1

const _REFINE_SPACING : float = 4.0   # world units between samples when refining toward the input
const _REFINE_MAX_STEPS : int = 32

func get_dimension() -> Dimension:
	return dimensions_lut[_current_dimension]

func set_dimension(id : int) -> void:
	_current_dimension = id
	
func _update_render_distance() -> void:
	
	_chunks.clear()
	
	match _F.get_config_entry("render_distance"):
		_F.ConfigEntry.RENDER_DISTANCE_NORMAL:
			_render_distance = 7
		_F.ConfigEntry.RENDER_DISTANCE_FAR:
			_render_distance = 12
		_F.ConfigEntry.RENDER_DISTANCE_LOW:
			_render_distance = 1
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

func _setup_seed() -> void:
	
	seed(Time.get_unix_time_from_system())
	rng.seed = randi() if _G.world_seed.is_empty() else int(_G.world_seed)
	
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
	_update_player_chunk()
	_update_chunk_generation()

func _get_chunk_positon_at(pos : Vector3) -> Vector2i:
	return Vector2i(roundi(pos.x / float(Chunk.SIZE)), roundi(pos.z / float(Chunk.SIZE)))

func get_height_xz(x : float, z : float) -> float:
	var chunk : Chunk = _position_to_chunk.get(Vector2i(roundi(x / Chunk.SIZE), roundi(z / Chunk.SIZE)))
	if chunk == null:
		return NAN
	return chunk.get_height_xz(x, z)

func find_position_in_height_range(pos : Vector3, min_height : float, max_height : float) -> Vector3:
	var n : int = Chunk.VERTICES_PER_SIDE
	var step : float = Chunk.SIZE / float(n - 1)
	var half : float = Chunk.SIZE * 0.5

	# Best candidate so far: lowest "violation" (how far outside the range, 0 = inside), then closest
	var best_v : float = INF
	var best_d2 : float = INF
	var best_x : float = pos.x
	var best_z : float = pos.z
	var best_h : float = 0.0

	for chunk : Chunk in _chunks:
		var heights : PackedFloat32Array = chunk.get_point_heights()
		if heights.is_empty():
			continue  # not generated yet

		var ox : float = chunk.chunk_position.x * Chunk.SIZE
		var oz : float = chunk.chunk_position.y * Chunk.SIZE

		# Skip the whole chunk if it can't beat the current best
		var v_lb : float = maxf(maxf(min_height - chunk.max_point_height, chunk.min_point_height - max_height), 0.0)
		if v_lb > best_v:
			continue
		var cdx : float = maxf(absf(pos.x - ox) - half, 0.0)
		var cdz : float = maxf(absf(pos.z - oz) - half, 0.0)
		if v_lb == best_v and cdx * cdx + cdz * cdz >= best_d2:
			continue

		for x : int in range(n):
			var wx : float = ox - half + float(x) * step
			var dx2 : float = (wx - pos.x) * (wx - pos.x)
			for z : int in range(n):
				var h : float = heights[x * n + z]
				var v : float = maxf(maxf(min_height - h, h - max_height), 0.0)
				if v > best_v:
					continue

				var wz : float = oz - half + float(z) * step
				var d2 : float = dx2 + (wz - pos.z) * (wz - pos.z)
				if v < best_v or d2 < best_d2:
					best_v = v
					best_d2 = d2
					best_x = wx
					best_z = wz
					best_h = h

	if best_v == INF:
		return pos  # no chunks loaded

	var height_scale : float = get_dimension().terrain_max_height

	if best_v == 0.0:
		# The best vertex is in range, but the true closest point can lie between vertices.
		# Walk from the input toward that vertex and take the first spot that's in range.
		var lo : float = min_height * height_scale
		var hi : float = max_height * height_scale
		var steps : int = clampi(ceili(sqrt(best_d2) / _REFINE_SPACING), 1, _REFINE_MAX_STEPS)

		for i : int in range(steps):
			var t : float = float(i) / float(steps)
			var x : float = lerpf(pos.x, best_x, t)
			var z : float = lerpf(pos.z, best_z, t)
			var y : float = get_height_xz(x, z)  # NAN where no chunk is loaded: fails both checks
			if y >= lo and y <= hi:
				return Vector3(x, y, z)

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
