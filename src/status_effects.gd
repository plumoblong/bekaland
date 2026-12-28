extends Node
class_name StatusEffects

var _timer_suffocation : Timer = Timer.new()
var _timer_burning : Timer = Timer.new()

@export var health : Health
@export var entity : CharacterEntity

const _SUFFOCATION_THRES : float = 0.01
const _SUFFOCATION_TIME : float = 1.0
const _SUFFOCATION_DAMAGE : float = 0.1
const _OXYGEN_FALLOFF : float = 0.15

var oxygen : float = 1.0

const _BURNING_DAMAGE : float = 0.1
const _BURNING_TIME : float = 0.5
const _BURNING_FALLOFF : float = 0.7
const _BURNING_THRES : float = 0.1
const _BURNING_MAX : float = 20.0

var burning : float = 0.0 

func _ready() -> void:
	_timer_suffocation.one_shot = true
	_timer_burning.one_shot = true
	
	_timer_suffocation.timeout.connect(_suffocate)
	_timer_burning.timeout.connect(_burn)
	
	add_child(_timer_suffocation)
	add_child(_timer_burning)

func reset_effects() -> void:
	oxygen = 1.0
	burning = 0.0
	_timer_suffocation.stop()
	_timer_burning.stop()
	entity.reset_liquids()

func update_effects(delta : float) -> void:
	if health.alive:
		_update_suffocation(delta)
		_update_burning(delta)

func _update_suffocation(delta : float) -> void:
	if entity.is_submerged():
		if oxygen > 0.0:
			oxygen -= delta * _OXYGEN_FALLOFF
	else:
		if oxygen < 1.0:
			oxygen += delta * (1.0 - oxygen)
			
	if oxygen < _SUFFOCATION_THRES:
		if _timer_suffocation.is_stopped():
			_timer_suffocation.start(_SUFFOCATION_TIME)

func set_on_fire(amount : float = 1.0) -> void:
	health.hurt(_BURNING_DAMAGE, Health.DamageType.BURNING)
	burning += amount
	
func extinguish() -> void:
	burning = 0.0

func _update_burning(delta : float) -> void:
	
	if entity.in_lava():
		if burning < _BURNING_MAX:
			burning += delta * _BURNING_FALLOFF
	else:
		if burning > 0.0:
			burning -= delta
	
	if burning > _BURNING_THRES:
		if _timer_burning.is_stopped():
			_timer_burning.start(_SUFFOCATION_TIME)

func _suffocate() -> void:
	if not health.alive:
		return
	if oxygen < _SUFFOCATION_THRES:
		health.hurt(_SUFFOCATION_DAMAGE, Health.DamageType.SUFFOCATING, get_parent().global_position, 0.25)
		_timer_suffocation.start(_SUFFOCATION_TIME)

func _burn() -> void:
	if not health.alive:
		return
	if burning > _BURNING_THRES:
		health.hurt(_SUFFOCATION_DAMAGE, Health.DamageType.BURNING, get_parent().global_position, 0.1)
		_timer_burning.start(_BURNING_TIME)
		
