extends Node
class_name Attacking

@export var default_attack_damage : float = 0.1
@export var damage_multiplier : float = 1.0
@export var default_damage_type : Health.DamageType = Health.DamageType.GENERIC

@export var attacking_cooldown : float = 0.5
@export var cooldown_timer : Timer

@export var attack_range : float = 7.0

var _can_attack : bool = true

signal attack_successful(object : Node3D)
signal cooldown_reset

func _ready() -> void:
	cooldown_timer.timeout.connect(_cooldown_timer_timeout)

func can_attack() -> bool:
	return _can_attack

func get_cooldown_progress() -> float:
	return cooldown_timer.time_left / attacking_cooldown
	
func attack(object : Node3D, item : Item = null) -> void:
	
	if not _can_attack:
		return
	
	if get_parent().global_position.distance_to(object.global_position) < attack_range:
		
		if object.is_in_group(_G.GROUP_DESTROYABLE):
			#var o : WorldDestroyable = object as WorldDestroyable
			object.damage_with_item(item)
			await object.health.damaged
			attack_successful.emit(object)
			
		elif object.is_in_group(_G.GROUP_ENTITY):
			#var o : CharacterEntity = object as CharacterEntity
			object.health.hurt_with_item(item, _get_damage_type(item), get_damage(item), get_parent().global_position)
			await object.health.damaged
			attack_successful.emit(object)
	else:
		return
		
	cooldown_timer.start(attacking_cooldown)
	_can_attack = false

func get_damage(item : Item = null) -> float:
	if item:
		return item.attack_damage * damage_multiplier
	return default_attack_damage * damage_multiplier

func _get_damage_type(item : Item = null) -> Health.DamageType:
	if item:
		return item.attack_type
	return default_damage_type

func _cooldown_timer_timeout() -> void:
	_can_attack = true
	cooldown_reset.emit()
