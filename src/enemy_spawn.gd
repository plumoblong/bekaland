extends Node
class_name Spawner

@export var entity_lut : Array[PackedScene] = [
	preload("res://scene/pig.tscn"),
	preload("res://scene/ghoul.tscn")
]

enum NpcType {
	PIG = 0,
	GHOUL = 1,
}

@export var entities_node : Node

@export var entity_spawn_timer : Timer

@export var entity_spawn_time_max : float = 15.0
@export var entity_spawn_time_min : float = 5.0

@export var animal_spawn_hour_max : float = 16.0
@export var animal_spawn_hour_min : float = 8.0

@export var enemy_spawn_hour_max : float = 21.0
@export var enemy_spawn_hour_min : float = 6.0

var _animals_can_spawn : bool = false
var _enemies_can_spawn : bool = false

const _SPAWN_RANGE : float = 400.0
const ENTITY_LIMIT : int = 32

var _game : Game

const VEC_ARRAY : PackedVector3Array = [
	Vector3(-0.447, 0.0, 0.894),
	Vector3(0.894, 0.0, -0.447),
	Vector3(-0.707, 0.0,  -0.707),
	Vector3(0.243, 0.0, -0.970),
	Vector3(-0.997, 0.0,  0.078),
	Vector3(0.554, 0.0, 0.832),
	Vector3(-0.164, 0.0, -0.986),
	Vector3(0.933, 0.0, 0.359),
]

var _current_vec : int = 0

func _ready() -> void:
	entity_spawn_timer.timeout.connect(_spawn_entity)
	_game = get_parent()

func _process(_delta: float) -> void:
	_animals_can_spawn = _game.get_hour() in range(animal_spawn_hour_min, animal_spawn_hour_max)
	_enemies_can_spawn = _game.get_hour() in range(enemy_spawn_hour_min, enemy_spawn_hour_max)
	
func _spawn_entity() -> void:
	if _animals_can_spawn:
		_spawn_animal()
	elif _enemies_can_spawn:
		_spawn_enemy()
	
	entity_spawn_timer.start(_get_entity_spawn_time())

func _get_vector() -> Vector3:
	if _current_vec > 6:
		_current_vec = 0
	else:
		_current_vec += 1
		
	return VEC_ARRAY[_current_vec] 

func _get_spawn_pos(offset : Vector3, mult : float = 1.0) -> Array:
	
	var v : Vector3 = _get_vector()
	var r : float = randf_range(mult * 0.5, mult)
	var o : Vector3 = Vector3(offset.x, 0.0, offset.z)
	
	var pos : Vector3 = Vector3(v.x * r, 0.0, v.z * r) + o
	
	var final : Vector3 = _game.generation.find_position_in_height_range(pos, 0.3, 0.8)
	
	var biome : Biome = _game.generation.get_biome_at(final)
	
	return [final, biome]

func _spawn_animal() -> void:
	
	if entities_node.get_child_count() > ENTITY_LIMIT:
		return
		
	var query : Array = _get_spawn_pos(_game.player.global_position, _SPAWN_RANGE)
	
	var pos : Vector3 = query[0]
	
	if is_nan(pos.x) or is_nan(pos.y) or is_nan(pos.z):
		_T.echo("Animal spawn position is NAN", true)
		return
	
	var biome : Biome = query[1]
	
	if biome == null:
		return
	
	if biome.animals.is_empty():
		return
	
	var entity : CharacterEntity = entity_lut[biome.pick_animal()].instantiate()
	entities_node.add_child(entity)
	entity.global_position = pos
	
	_T.echo(str(entity) + " spawned at " + str(pos))
	
	#_T.execute_command("tp", [entity.global_position.x, entity.global_position.y, entity.global_position.z])

func _spawn_enemy() -> void:
	
	if entities_node.get_child_count() > ENTITY_LIMIT  and _enemies_can_spawn:
		return
		
	var query : Array = _get_spawn_pos(_game.player.global_position, _SPAWN_RANGE)
	
	var pos : Vector3 = query[0]
	
	if is_nan(pos.x) or is_nan(pos.y) or is_nan(pos.z):
		_T.echo("Animal spawn position is NAN", true)
		return
	
	var biome : Biome = query[1]
	
	if biome == null:
		return
	
	if biome.enemies.is_empty():
		return
	
	var entity : CharacterEntity = entity_lut[biome.pick_enemy()].instantiate()
	entity.global_position = pos
	entities_node.add_child(entity, true)
	
	_T.echo(str(entity.name) + " spawned at " + str(pos))

func _get_entity_spawn_time() -> float:
	return randf_range(entity_spawn_time_min, entity_spawn_time_max)
