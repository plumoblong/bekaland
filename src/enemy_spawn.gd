extends Node
class_name Spawner

@export var entity_lut : Array[PackedScene] = [
	null,
	preload("res://scene/pig.tscn"),
	preload("res://scene/enemy.tscn"),
]

enum NpcType {
	NONE = 0,
	PIG = 1,
	GHOUL = 2,
}

@export var entities_node : Node

@export var entity_spawn_timer : Timer

@export var entity_spawn_time_max : float = 2.0
@export var entity_spawn_time_min : float = 1.0

@export var animal_spawn_hour_max : int = 18
@export var animal_spawn_hour_min : int = 7

@export var enemy_spawn_hour_max : int = 5
@export var enemy_spawn_hour_min : int = 20

var _animals_can_spawn : bool = false
var _enemies_can_spawn : bool = false

const _SPAWN_RANGE : float = 400.0
const ENTITY_LIMIT : int = 10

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
	_animals_can_spawn = _game.hour_in_range(animal_spawn_hour_min, animal_spawn_hour_max)
	_enemies_can_spawn = _game.hour_in_range(enemy_spawn_hour_min, enemy_spawn_hour_max)
	
func _spawn_entity() -> void:
	if _animals_can_spawn:
		_spawn(false)
	elif _enemies_can_spawn:
		_spawn(true)
	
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

func _spawn(is_enemy : bool = false) -> void:
	
	if entities_node.get_child_count() > ENTITY_LIMIT:
		return
		
	var query : Array = _get_spawn_pos(_game.player.global_position, _SPAWN_RANGE)
	
	var pos : Vector3 = query[0]
	
	if is_nan(pos.x) or is_nan(pos.y) or is_nan(pos.z):
		_T.echo("Entity spawn position is NAN", true)
		return
	
	var biome : Biome = query[1]
	
	var picked_entity : NpcType
	
	if biome == null:
		return
	
	if not is_enemy:
		if biome.animals.is_empty():
			return
		
		picked_entity = biome.pick_animal()
	
	else:
		if biome.enemies.is_empty():
			_T.echo("No enemies in " + biome.biome_name)
			return
		
		picked_entity = biome.pick_enemy()
		
	if picked_entity == null or picked_entity == NpcType.NONE:
		_T.echo("No entity was picked")
		return
	
	var entity : CharacterEntity = spawn_entity(picked_entity, pos)
	
	_T.echo(entity.name + " spawned at " + str(pos))
	
	#_T.execute_command("tp", [entity.global_position.x, entity.global_position.y, entity.global_position.z])

func spawn_entity(type : NpcType, pos : Vector3) -> CharacterEntity:
	var entity : CharacterEntity = entity_lut[type].instantiate()
	entities_node.add_child(entity)
	entity.global_position = pos
	entity.check_entity_water()
	
	if entity is NPCEntity: # dead ones linger for a second, dont save them
		entity.connect("npc_died", entity.set_meta.bind("dead", true))
	
	return entity

## [{"type": "PIG", "pos": [x, y, z]}, ...]
func get_entity_save_data() -> Array:
	var result : Array = []
	
	for n : Node in entities_node.get_children():
		if n.is_queued_for_deletion() or n.has_meta("dead"):
			continue
		
		var type : int = _get_npc_type(n)
		if type == NpcType.NONE:
			continue
		
		# position (not global_position) still works while the scene is closing
		var p : Vector3 = n.position
		result.append({"type": NpcType.find_key(type), "pos": [p.x, p.y, p.z]})
	
	return result

func _get_npc_type(n : Node) -> int:
	for i : int in range(1, entity_lut.size()):
		if entity_lut[i] and entity_lut[i].resource_path == n.scene_file_path:
			return i
	return NpcType.NONE

func _get_entity_spawn_time() -> float:
	return randf_range(entity_spawn_time_min, entity_spawn_time_max) * min(3.0, float(entities_node.get_child_count()))
