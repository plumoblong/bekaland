extends Node
class_name Spawner

const ENEMIES : Array[PackedScene] = [
	preload("res://scene/ghoul.tscn")
]

const ANIMALS : Array[PackedScene] = [
	preload("res://scene/pig.tscn")
]

@export var animals_node : Node
@export var enemies_node : Node

@export var animal_spawn_timer : Timer

@export var animal_spawn_time_max : float = 5.0
@export var animal_spawn_time_min : float = 1.0

@export var animal_spawn_hour_max : float = 16.0
@export var animal_spawn_hour_min : float = 8.0

var _animals_can_spawn : bool = false

const ANIMAL_SPAWN_RANGE : float = 400.0
const ANIMAL_LIMIT : int = 10
const ENEMY_LIMIT : int = 10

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
	animal_spawn_timer.timeout.connect(_spawn_animal)
	_game = get_parent()

func _process(_delta: float) -> void:
	_animals_can_spawn = _game.get_hour() in range(animal_spawn_hour_min, animal_spawn_hour_max)
	if _animals_can_spawn:
		_update_animal_spawns()

func _update_animal_spawns() -> void:
	if animal_spawn_timer.is_stopped():
		animal_spawn_timer.start()

func _get_vector() -> Vector3:
	if _current_vec > 6:
		_current_vec = 0
	else:
		_current_vec += 1
		
	return VEC_ARRAY[_current_vec] 

func _get_spawn_pos(offset : Vector3, mult : float = 1.0) -> Vector3:
	
		
	var v : Vector3 = _get_vector()
	var r : float = randf_range(mult * 0.5, mult)
	var o : Vector3 = Vector3(offset.x, 0.0, offset.z)
	
	var pos : Vector3 = Vector3(v.x * r, 0.0, v.z * r) + o
	
	var final : Vector3 = _game.generation.find_position_in_height_range(pos, 0.3, 0.8)
	
	print(final, " pig position")
	return final

func _spawn_animal() -> void:
	var pos : Vector3 = _get_spawn_pos(_game.player.global_position, ANIMAL_SPAWN_RANGE)
	
	if is_nan(pos.x) or is_nan(pos.y) or is_nan(pos.z):
		print("pig position is NaN")
		return
	
	if animals_node.get_child_count() < ANIMAL_LIMIT:
		var animal_scene : PackedScene = ANIMALS.pick_random()
		var animal : Animal = animal_scene.instantiate()
		animals_node.add_child(animal)
		animal.global_position = pos
	
	if _animals_can_spawn:
		var t : float = _get_animal_spawn_time()
		animal_spawn_timer.start(t)

func _get_animal_spawn_time() -> float:
	return randf_range(animal_spawn_time_min, animal_spawn_time_max) * animals_node.get_child_count()
