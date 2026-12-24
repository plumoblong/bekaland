extends Node
class_name Movement

var _parent : CharacterEntity

@export var move_speed : float = 20.0
@export var jump_speed : float = 7.0
@export var water_margin : float = 0.5
@export var friction : float = 150.0       # how fast you slow down when no input
@export var accel : float = 0.8       # how fast you slow down when no input
@export var air_control_mult : float = 50.0 # optional: less control in air
@export var slope_snap : float = 0.25      # minimum distance the ground can drop away and still pull you back down
@export var noclip_mode : bool = false

const GRAVITY : float = 25.0
const FALLING_MULT : float = 1.7

var movement_mult : float = 1.0
var _speed_bonus : float = 1.0

var wish_dir : Vector2

var _snap_suppress : float = 0.0   # while > 0, snapping is off (jumps, knockback)

func _ready() -> void:
	assert(get_parent() is CharacterEntity)
	_parent = get_parent()
	_parent.floor_snap_length = slope_snap
	_parent.floor_constant_speed = false

func jump(strength: float = -1.0) -> void:
	if noclip_mode:
		return
	_handle_standard_jump(strength)

func _handle_standard_jump(strength : float = -1.0) -> void:
	if not _parent.is_on_floor(): return
	var water_mult : float = 1.3 if _parent.is_in_liquid() else 1.0
	var spd: float = jump_speed if strength == -1.0 else strength
	_parent.velocity += get_surface_normal() * spd * water_mult
	_speed_bonus *= 1.3
	suppress_snap()

func _handle_noclip_jump(strength : float = -1.0) -> void:
	var spd: float = jump_speed if strength == -1.0 else strength
	_parent.velocity.y = spd

# Call this for anything that launches the player (knockback, jump pads, explosions)
func suppress_snap(time : float = 0.2) -> void:
	_snap_suppress = maxf(_snap_suppress, time)

func get_surface_normal() -> Vector3:
	#if _G.game.generation.terrain:
	#	return _G.game.generation.terrain.data.get_normal(_parent.global_position)
	return Vector3.UP

func update(delta : float) -> void:
	if not _G.game: return

	if noclip_mode:
		_parent.floor_snap_length = 0.0
		_update_noclip_movement(delta)
		_parent.move_and_slide()
		return

	_snap_suppress = maxf(_snap_suppress - delta, 0.0)
	var was_on_floor : bool = _parent.is_on_floor()

	_update_standard_movement(delta)
	_parent.floor_snap_length = _get_snap_length(delta)
	_parent.move_and_slide()

	# Lost the ground without jumping (slope crest, steep downhill): pull back onto it
	if was_on_floor and not _parent.is_on_floor() and _snap_suppress <= 0.0:
		_parent.apply_floor_snap()
		if _parent.is_on_floor():
			_parent.velocity.y = minf(_parent.velocity.y, 0.0)  # drop leftover uphill velocity

func _get_snap_length(delta : float) -> float:
	if _snap_suppress > 0.0:
		return 0.0

	# Faster movement covers more ground per frame, so the floor can drop further
	# between two frames. Scale the snap distance with horizontal speed.
	var horizontal_speed : float = Vector2(_parent.velocity.x, _parent.velocity.z).length()
	return slope_snap + horizontal_speed * delta * tan(_parent.floor_max_angle)

func _update_standard_movement(delta : float) -> void:
	
	var current_accel : float = friction * accel
	
	if not _parent.is_on_floor():
		var mult : float = FALLING_MULT if _parent.velocity.y < 0.0 else 1.0
		_parent.velocity.y -= (GRAVITY * mult * delta) * movement_mult
		current_accel = air_control_mult
	
	_speed_bonus = lerpf(_speed_bonus, 1.0, delta * 3.0)
		
	var direction : Vector3 = (_parent.transform.basis * Vector3(wish_dir.x, 0.0, wish_dir.y)).normalized()
	var target_speed : float = move_speed * movement_mult* _speed_bonus
	
	# isolate horizontal velocity
	var horizontal_vel : Vector3 = Vector3(_parent.velocity.x, 0.0, _parent.velocity.z)
	
	if direction:
		var target_vel : Vector3 = direction * target_speed
		horizontal_vel = horizontal_vel.move_toward(target_vel, current_accel * target_speed * delta)
	else:
		horizontal_vel = horizontal_vel.move_toward(Vector3.ZERO, friction * delta)
	
	_parent.velocity.x = horizontal_vel.x
	_parent.velocity.z = horizontal_vel.z
	
func _update_noclip_movement(_delta : float) -> void:
	var direction : Vector3 = (_parent.transform.basis * Vector3(wish_dir.x, 0.0, wish_dir.y)).normalized()
	var _spd : float = _T.get_debug_value("noclip_speed") * _delta * 32.0
	_parent.velocity.x = direction.x * _spd
	_parent.velocity.z = direction.z * _spd
	_parent.velocity.y = (float(Input.is_action_pressed("jump")) - float(Input.is_key_pressed(KEY_SHIFT))) * 80.0

func is_moving() -> bool:
	return wish_dir != Vector2.ZERO

func can_footstep_sfx_play() -> bool:
	return is_moving() and _parent.is_on_floor()

func get_footstep_sfx_pitch() -> float:
	return move_speed * movement_mult / 24.0
