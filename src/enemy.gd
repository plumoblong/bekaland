extends NPCEntity
class_name Enemy

var _has_aggro : bool = false
var _is_attacking : bool = false
#var _is_backing : bool = false

@export var aggro_distance : float = 30.0
@export var aggro_move_speed : float = 12.0
#@export var rot_speed_min : float = 1.5
#@export var rot_speed_max : float = 3.0

var _normal_move_speed : float

@export var sfx : EntitySFX

#var _rot_speed : float

func enemy_setup() -> void:
	_npc_ent_setup()
	_normal_move_speed = movement.move_speed

func enemy_update(delta: float) -> void:
	
	if not player.health.alive:
		return
	
	_npc_update(delta)
	
	if _has_aggro:
		rotate_to(_G.game.player.global_position, 4.0 * delta)
	else:
		_has_aggro = distance_to_player < aggro_distance
		if sfx:
			sfx.play_idle_sound()
	
	_is_attacking = distance_to_player < attacking.attack_range
	
	if _is_attacking and health.alive:
		attacking.attack(_G.game.player)
	
	var is_moving : bool = is_wandering() if not _has_aggro else true
	movement.wish_dir = Vector2(0.0, -1.0 * float(is_moving))
	movement.move_speed = aggro_move_speed if _has_aggro else _normal_move_speed
