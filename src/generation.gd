extends Node
class_name Generation

# Manages chunks and stuff
# Regards - plumoblong

@export var dimensions_lut : Array[Dimension] = [
	
]

@export var chunk_parent : Node3D

var _current_dimension : int = 0

const CHUNK_SCENE : PackedScene = preload("res://src/chunk.tscn")

var _chunk_to_position : Dictionary[Chunk, Vector2i]  = {}
var _position_to_chunk : Dictionary[Vector2i, Chunk]  = {}

var _chunks : Array[Chunk] = []
var _render_distance : int = 5

func get_dimension() -> Dimension:
	return dimensions_lut[_current_dimension]

func set_dimension(id : int) -> void:
	_current_dimension = id

func _update_render_distance() -> void:
	
	_chunks.clear()
	
	match _F.get_config_entry("render_distance"):
		_F.ConfigEntry.RENDER_DISTANCE_NORMAL:
			_render_distance = 5
		_F.ConfigEntry.RENDER_DISTANCE_FAR:
			_render_distance = 8
		_F.ConfigEntry.RENDER_DISTANCE_LOW:
			_render_distance = 3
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

func _ready() -> void:
	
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

func _update_player_chunk() -> void:
	var player_chunk_pos : Vector2i
	player_chunk_pos.x = floori(_G.game.player.global_position.x / float(Chunk.SIZE))
	player_chunk_pos.y = floori(_G.game.player.global_position.z / float(Chunk.SIZE))
	for chunk in _chunks:
		var chunk_position = _chunk_to_position[chunk]
			
		var new_chunk_x : int = int(posmod(chunk_position.x - player_chunk_pos.x + _render_distance / 2, _render_distance) + player_chunk_pos.x - _render_distance / 2)
		var new_chunk_z : int = int(posmod(chunk_position.y - player_chunk_pos.y + _render_distance / 2, _render_distance) + player_chunk_pos.y - _render_distance / 2)
			
		if new_chunk_x != chunk_position.x or new_chunk_z != chunk_position.y:
			if _position_to_chunk.has(chunk_position):
				_position_to_chunk.erase(chunk_position)
				
			var new_pos : Vector2i = Vector2i(new_chunk_x, new_chunk_z)
			
			_chunk_to_position[chunk] = new_pos
			_position_to_chunk[new_pos] = chunk
				
			chunk.set_chunk_position.call_deferred(new_pos)
