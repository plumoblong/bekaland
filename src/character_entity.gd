extends CharacterBody3D
class_name CharacterEntity

@export var entity_type : Game.EntityType = Game.EntityType.CUSTOM
@export var health : Health
@export var status_effects : StatusEffects
@export var attacking : Attacking
@export var sprite : Sprite3D
@export var movement : Movement
@export var inv_manager : InventoryManager
@export var loot_spawner : LootSpawner
@export var hitbox : CollisionShape3D

@export var submerge_offset : float = 1.0
#@export var in_water_offset : float = 1.0

var _is_in_water : bool = false
var _is_in_lava : bool = false

var life_time : float = 0.0

func check_entity_water() -> void:
	set_in_liquid(_is_under_water(), _G.generation.get_dimension().water_is_lava)

func set_in_liquid(inside : bool, is_lava : bool = false) -> void:
	_is_in_water = inside and not is_lava
	_is_in_lava = inside and is_lava
	
	if movement:
		movement.movement_mult = 0.2 if _is_in_lava else (0.5 if _is_in_water else 1.0)
	
	if _is_in_lava:
		set_on_fire(1.0)
	elif _is_in_water:
		extinguish()

func disable_hitbox() -> void:
	if not hitbox:
		return
	hitbox.disabled = true

func enable_hitbox() -> void:
	if not hitbox:
		return
	hitbox.disabled = false

func in_water() -> bool:
	return _is_in_water
	
func in_lava() -> bool:
	return _is_in_lava
	
func is_in_liquid() -> bool:
	return _is_in_lava or _is_in_water

func _is_under_water() -> bool:
	return global_position.y + submerge_offset < _G.game.get_sea_level()

func is_submerged() -> bool:
	return global_position.y + submerge_offset < _G.game.get_sea_level() and is_in_liquid()

func reset_liquids() -> void:
	set_in_liquid(false)

func update_entity(delta : float) -> void:
	life_time += delta

func set_on_fire(amount : float) -> void:
	if status_effects == null:
		return
	if in_water():
		return
	status_effects.set_on_fire(amount)

func extinguish() -> void:
	if status_effects == null:
		return
	status_effects.extinguish()
