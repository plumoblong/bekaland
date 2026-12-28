extends Node
class_name Health

var value : float = 1.0
@export var max_health : float = 1.0

@export var natural_heal : bool = false
@export var natural_heal_rate : int = 24 # every x frames add natural_heal_value to value
@export var natural_heal_value : float = 1.0
@export var invincibility_time : float = 0.5

@export var movement : Movement

const NATURAL_HEAL_COOLDOWN : float = 20.0

var can_natural_heal : bool = false
var invincible : bool = false

@export var alive : bool = true

signal damaged(value : float, type : DamageType)
signal died
signal respawned

enum DamageType {
	GENERIC,
	SUFFOCATING,
	BURNING,
}

var _parent : Node3D

func _ready() -> void:
	
	value = max_health

func hurt(damage : float = 0.0, type : DamageType = DamageType.GENERIC, pos : Vector3 = Vector3.ZERO, knock_power : float = 1.0) -> void:
	if invincible or not alive: return
	value -= damage
	damaged.emit(damage, type)
	print(damage, " ", type, " ", get_parent())
	_knockback(pos, knock_power)
	if value < 0.01:
		die()
		return
	_manage_type(type)
	start_invincibility()
	reset_natural_heal()
	
func hurt_with_item(item : Item, type : DamageType = DamageType.GENERIC, fallback : float = 0.1, pos : Vector3 = Vector3.ZERO) -> void:
	hurt(item.attack_damage if item else fallback, type, pos, item.attack_knockback if item else 1.0)
	
func reset_natural_heal(time : float = -1.0) -> void:
	can_natural_heal = false
	var t : float = NATURAL_HEAL_COOLDOWN if time == -1.0 else time
	await get_tree().create_timer(t).timeout
	can_natural_heal = true

func start_invincibility(time : float = -1.0) -> void:
	invincible = true
	var t : float = invincibility_time if time == -1.0 else time
	await get_tree().create_timer(t).timeout
	invincible = false

func is_full() -> bool:
	return value >= max_health

func _update_natural_heal() -> void:
	if not alive:
		return
		
	if Engine.get_physics_frames() % natural_heal_rate == 0:
		
		if not can_natural_heal:
			return 
		if is_full():
			return
			
		value += natural_heal_value * 0.01

func die() -> void:
	if alive:
		alive = false
		value = 0.0
		died.emit()

func respawn() -> void:
	if not alive:
		alive = true
		value = max_health
		respawned.emit()

func get_ratio() -> float:
	return value / max_health

func _physics_process(_delta: float) -> void:
	if natural_heal: _update_natural_heal()

func _knockback(pos : Vector3 = Vector3.ZERO, power : float = 1.0) -> void:
	if not movement:
		return
	movement.knockback(pos, power)

func _manage_type(type : Health.DamageType) -> void:
	match type:
		Health.DamageType.BURNING:
			if _parent is CharacterEntity:
				_parent.set_on_fire(1.0)
