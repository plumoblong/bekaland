extends CharacterEntity
class_name NPCEntity

const DESPAWN_RANGE : float = 800.0

var distance_to_player : float
var _is_wandering : bool = false

signal npc_died
signal npc_damaged(value : float, type : Health.DamageType)

@export_subgroup("scale randomizing")
@export var randomize_scale : bool = true
@export var scale_max : float = 1.3
@export var scale_min : float = 0.9

@export_subgroup("movement")
@export var wander_timer : Timer

@export_subgroup("timer randomizing")

@export var wandering_time_max : float = 5.0
@export var wandering_time_min : float = 3.0

@export var pondering_time_max : float = 2.0
@export var pondering_time_min : float = 1.0

var player : Player

func is_wandering() -> bool:
	return _is_wandering

func _npc_ent_setup() -> void:
	
	player = _G.game.player
	
	wander_timer.timeout.connect(_wander_timeout)
	wander_timer.start(1.0)
	
	add_to_group(_G.GROUP_ENTITY)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	#	
	#entity_ready()
		
	if not randomize_scale: 
		return
			
	scale = Vector3.ONE * randf_range(scale_min, scale_max)

func _npc_update(delta : float) -> void:
	
	distance_to_player = global_position.distance_to(player.global_position)
	
	if distance_to_player > DESPAWN_RANGE:
		_despawn()
		
	status_effects.update_effects(delta)
	if health.alive: movement.update(delta)

func _despawn() -> void:
	_T.echo(name + " despawned at " + str(global_position))
	queue_free.call_deferred()

func _wander_timeout() -> void:
	_is_wandering = false
	rotate_random()
	await get_tree().create_timer(randf_range(pondering_time_min, pondering_time_max)).timeout
	_is_wandering = true
	wander_timer.start(randf_range(wandering_time_min, wandering_time_max))
	rotate_random()

func _on_died() -> void:
	_G.game.player.ui.set_last_health(0.0)
	if loot_spawner:
		loot_spawner.create(velocity.normalized() * Vector3(-2.0, 1.0, -2.0))
		
	disable_hitbox()
	if sprite:
		if sprite is RotatingSprite: sprite.active_death_anim = true
	npc_died.emit()
	await get_tree().create_timer(1.0).timeout
	queue_free.call_deferred()

func _on_damaged(value : float, type : Health.DamageType) -> void:
	sprite.damage_anim(health.invincibility_time * 0.2)
	npc_damaged.emit(value, type)

func rotate_random() -> void:
	rotate_y(deg_to_rad(randf_range(-180.0, 180.0)))

func rotate_to(target : Vector3, speed : float = TAU) -> void:
	var dx : float = target.x - global_position.x
	var dz : float = target.z - global_position.z
	if dx * dx + dz * dz < 0.0001:
		return
	var yaw : float = atan2(-dx, -dz)
	global_rotation.y = rotate_toward(global_rotation.y, yaw, speed)
	
