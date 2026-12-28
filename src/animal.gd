extends NPCEntity
class_name Animal

@export var scared_move_speed : float = 15.0
@export var scare_time : float = 4.0

var _is_scared : bool = false
var _normal_move_speed : float

func _ready() -> void:
	_npc_ent_setup()
	_normal_move_speed = movement.move_speed
	npc_damaged.connect(_damaged)
	
func _physics_process(delta: float) -> void:
	
	_npc_update(delta)
	var is_moving : bool = is_wandering() if not _is_scared else true
	
	movement.wish_dir = Vector2(0.0, -1.0 * float(is_moving))
	movement.move_speed = scared_move_speed if _is_scared else _normal_move_speed

func _damaged(_value : float, _type : Health.DamageType) -> void:
	scare()
	
func scare() -> void:
	_is_scared = true
	rotate_random()
	await get_tree().create_timer(scare_time).timeout
	_is_scared = false
