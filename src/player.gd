extends CharacterEntity
class_name Player

@onready var ui : UI = get_node("UI")

@onready var head : Node3D = get_node("Head")
@onready var camera : Camera3D = get_node("Head/Camera3D")

@onready var ray : RayCast3D = get_node("Head/Camera3D/Ray")
@onready var placeable_ghost : MeshInstance3D = get_node("Ghost")
@onready var pickup_spawner : ItemPickupSpawner = get_node("PickupSpawner")

@onready var body_sprite : Node3D = get_node("Body")
@onready var head_sprite : Sprite3D = get_node("Body/Head")
@onready var held_item_sprite : Sprite3D = get_node("Body/HeldItem")
@onready var held_item_light : OmniLight3D = get_node("Body/HeldItem/OmniLight3D")

@onready var timer_suffocation : Timer = get_node("SuffocationTimer")
@onready var timer_respawn : Timer = get_node("RespawnTimer")

@onready var crafting_manager : CraftingManager = get_node("CraftingManager")

const MOUSE_SENSITIVITY : float = 0.0025

const SUFFOCATION_THRES : float = 0.01
const SUFFOCATION_TIME : float = 1.0
const SUFFOCATION_DAMAGE : float = 0.1
 
const CAMERA_BOB_SPEED : float = 9.0
const CAMERA_BOB_HEIGHT : float = 0.1

const CAMERA_FOV_NORMAL : float = 80.0
const CAMERA_FOV_ZOOM : float = 30.0

var _camera_movement_mult : float = 0.0
var _camera_can_move_mult : float = 0.0

var last_entrance_position : Vector3
var last_cave_entrance_position : Vector3

const RESPAWN_TIME : float = 10.0

var oxygen : float = 1.0

var can_control : bool = false 

var selected_hotbar : int = 0

var last_health : float = 0.0

var _current_damage : float = 0.1

var held_item : InventorySlot

var _ray_point : Vector3 = Vector3.ZERO
var _ray_norm : Vector3 = Vector3.ZERO

var _spawn_position : Vector3 = Vector3.ZERO
var _checkpoint_set : bool = false
const _SPAWN_RADIUS : float = 200.0

var can_interact : bool = false
var _current_interact_id : String = ""

var _camera_distance : float = 0.0

func _ready() -> void:
	_C.set_captured(true)
	ui.pulse(Color(0.0, 0.0, 0.0, 1.0), 1.0)
	inv_manager.select_slot(selected_hotbar)
	
	_F.config_entry_changed.connect(_on_config_entry_changed)
	
	await get_tree().create_timer(0.1).timeout
	health.respawn()
	
func _input(event : InputEvent) -> void:
	if event is InputEventMouseMotion:
		if can_control:
			var s : float = MOUSE_SENSITIVITY * (camera.fov / CAMERA_FOV_NORMAL) * _F.get_config_entry("input_mouse_vel")
			rotate_y(-event.screen_relative.x * s)
			head.rotate_x(-event.screen_relative.y * s)
			head.rotation_degrees.x = clampf(head.rotation_degrees.x, -90.0, 90.0)

func _on_config_entry_changed(entry : StringName, value) -> void:
	match entry:
		"render_distance":
			_camera_distance = value as float
			

func _physics_process(delta: float) -> void:
	head_sprite.rotation_degrees.x = head.rotation_degrees.x
	movement.move_speed = 8.0 + health.get_ratio() * 12.0
	movement.update(delta)
	
	if can_control and health.alive and not _T.is_open():
		movement.wish_dir = Input.get_vector("left", "right", "forward", "back")
		if Input.is_action_pressed("jump"):
			movement.jump()
		
		_handle_drop()
		
		if ray.is_colliding():
			
			_ray_point = ray.get_collision_point()
			_ray_norm = ray.get_collision_normal()
			
			_update_ghost()
			
			if Input.is_action_just_pressed("place"):
				_handle_placing()
			elif Input.is_action_pressed("attack"):
				_handle_attack()
				
		else:
			placeable_ghost.hide()
	else:
		movement.wish_dir = Vector2.ZERO
		placeable_ghost.hide()
	
	update_entity(delta)
	_update_boundaries()

func _process(delta: float) -> void:
	
	can_control = _C.is_captured
	
	if health.alive and not _T.is_open():
		_update_camera(delta)
		_handle_inventory()
		_update_effects(delta)
		
		if Input.is_action_just_pressed("interact"):
			_handle_interacting()
			
		if Input.is_action_just_pressed("screenshot"):
			_F.screenshot()
	inv_manager.active = health.alive
	
		
func _handle_placing() -> void:
	if not _can_place_item(): 
		return
	held_item.place_item(_ray_point, placeable_ghost.rotation)

func _update_boundaries() -> void:
	if global_position.y < -30.0:
		global_position.y = 200.0

func _can_place_item() -> bool:
	var c : Node3D = ray.get_collider()
	if c:
		return c.is_in_group(_G.GROUP_CAN_PLACE)
	return false
	
func _update_ghost() -> void:
	if not _can_place_item():
		placeable_ghost.hide()
		return
		
	if held_item.is_empty(): 
		placeable_ghost.hide()
		return
		
	var i : Item = held_item.item
	if i.placeable_id == Game.Placeables.NONE:
		placeable_ghost.hide()
		return
	
	placeable_ghost.show()
	placeable_ghost.global_position = _ray_point + i.place_ghost_offset
	placeable_ghost.rotation = _ray_norm if i.place_snap_to_normal else rotation
	placeable_ghost.scale = i.place_ghost_size

func _handle_attack() -> void:
	var obj : Node3D = ray.get_collider()
	
	#print(obj)
	
	if obj == null or obj == self: 
		return
	
	#var pos : Vector3 = ray.get_collision_point()
	#var norm : Vector3 = ray.get_collision_normal()
	_check_damageable_object(obj)
			
func _check_damageable_object(obj : Node) -> void:
	
	if obj.is_in_group(_G.GROUP_DESTROYABLE):
		_set_ui_last_health(obj.health)
		obj.damage_with_item(held_item.item)
		
	elif obj.is_in_group(_G.GROUP_ENTITY):
		_set_ui_last_health(obj.health)
		obj.health.hurt_with_item(held_item.item)
		
func _set_ui_last_health(h : Health) -> void:
	if h == null:
		ui.set_last_health(0.0)
		return
	if h.invincible: return
	var r : float = max(0.0, (h.value - _current_damage) / h.max_health)
	ui.set_last_health(r)
	
func _update_camera(delta : float) -> void:
	var fov : float = CAMERA_FOV_ZOOM if Input.is_action_pressed("zoom") and can_control else CAMERA_FOV_NORMAL
	
	camera.fov = fov
	camera.far = _camera_distance if not movement.noclip_mode else 10000.0
	
	var b : float = (CAMERA_BOB_SPEED * (movement.move_speed / 20.0)) * movement.movement_mult
	
	_camera_can_move_mult = float(movement.is_moving() and is_on_floor()) * CAMERA_BOB_HEIGHT
	_camera_movement_mult = lerpf(_camera_movement_mult, _camera_can_move_mult, delta * 8.0)
	
	var form : float = abs(sin(_G.time * b))
	
	head.position.y = 1.706 + (form * _camera_movement_mult)

func _handle_drop() -> void:
	if held_item.is_empty():
		return
	
	if Input.is_action_just_pressed("drop_item"):
		var d : Vector3 = -head.global_transform.basis.z + Vector3(0.0, 0.30, 0.0)
		var v : float = (1.0 + velocity.length())
		pickup_spawner.create(held_item, (d * v).normalized() * 1.5)
		held_item.set_empty()

func _handle_inventory() -> void:
	if Input.is_action_just_pressed("inventory"):
		if inv_manager.inventory_opened:
			inv_manager.close_inventory_ui()
		else:
			inv_manager.open_inventory_ui()
	elif Input.is_action_just_pressed("crafting"):
		if inv_manager.crafting_opened:
			inv_manager.close_inventory_ui()
		else:
			inv_manager.open_crafting_ui()

	if not inv_manager.is_ui_open():
		if Input.is_action_just_pressed("scroll_down"):
			if selected_hotbar > 4:
				selected_hotbar = 0
			else:
				selected_hotbar += 1
			inv_manager.select_slot(selected_hotbar)
		
		elif Input.is_action_just_pressed("scroll_up"):
			if selected_hotbar < 1:
				selected_hotbar = 5
			else:
				selected_hotbar -= 1
			inv_manager.select_slot(selected_hotbar)
			held_item = inv_manager.inventory.get_hotbar_item(selected_hotbar)
		
		if Input.is_key_pressed(KEY_1):
			selected_hotbar = 0
			inv_manager.select_slot(selected_hotbar)
		elif Input.is_key_pressed(KEY_2):
			selected_hotbar = 1
			inv_manager.select_slot(selected_hotbar)
		elif Input.is_key_pressed(KEY_3):
			selected_hotbar = 2
			inv_manager.select_slot(selected_hotbar)
		elif Input.is_key_pressed(KEY_4):
			selected_hotbar = 3
			inv_manager.select_slot(selected_hotbar)
		elif Input.is_key_pressed(KEY_5):
			selected_hotbar = 4
			inv_manager.select_slot(selected_hotbar)
		elif Input.is_key_pressed(KEY_6):
			selected_hotbar = 5
			inv_manager.select_slot(selected_hotbar)
	
	if not held_item.is_empty():
		held_item_light.light_energy = float(not is_submerged() and held_item.item.emits_light)
			

func _update_effects(delta : float) -> void:
	#oxygen mechanic
	if is_submerged():
		if oxygen > 0.0:
			oxygen -= delta * 0.15
	else:
		if oxygen < 1.0:
			oxygen += delta * (1.0 - oxygen)
			
	if oxygen < SUFFOCATION_THRES:
		if timer_suffocation.is_stopped():
			timer_suffocation.start(SUFFOCATION_TIME)

func _suffocate() -> void:
	if oxygen < SUFFOCATION_THRES:
		health.hurt(SUFFOCATION_DAMAGE)
		timer_suffocation.start(SUFFOCATION_TIME)

func _reset_status() -> void:
	oxygen = 1.0
	timer_suffocation.stop()
	
func _on_health_damaged(value: float, _type: Health.DamageType) -> void:
	if not health.alive: return
	var time : float = clampf(value * 3.0, 0.3, 0.75)
	ui.pulse(Color.RED, time)

func _on_health_died() -> void:
	body_sprite.hide()
	timer_respawn.start(RESPAWN_TIME)
	_reset_status()
	ui.pulse(Color.RED, 2.0)
	inv_manager.close_inventory_ui()
	_C.set_captured(false)

func _on_health_respawned() -> void:
	body_sprite.show()
	global_position = get_spawn_position()
	inv_manager.hotbar_ui.show()
	_C.set_captured(true)

func _on_respawn_timer_timeout() -> void:
	health.respawn()

func _on_pickup_query_body_entered(body: Node3D) -> void:
	print(body.get_groups())
	if body.is_in_group(_G.GROUP_PICKUP):
		body.pickup(inv_manager.inventory)
		
	_on_inventory_manager_hotbar_slot_selected(selected_hotbar)
	
func _on_inventory_manager_hotbar_slot_selected(slot_id: int) -> void:
	held_item = inv_manager.inventory.get_hotbar_item(slot_id)
	if not held_item.is_empty():
		held_item_sprite.show()
		held_item_sprite.texture = held_item.item.icon
		held_item_sprite.pixel_size = 0.25 / held_item.item.icon.get_height()
		held_item_sprite.shaded = not held_item.item.emits_light
		held_item_light.visible = held_item.item.emits_light
		held_item_light.light_color = held_item.item.light_emit_color
	else:
		held_item_sprite.hide()

func get_spawn_position(override : Vector3 = Vector3.INF) -> Vector3:
	var f : Vector3
	if _checkpoint_set:
		f = _spawn_position
	else:
		var o : Vector3 = Vector3(randf_range(-_SPAWN_RADIUS, _SPAWN_RADIUS), 0.0,  randf_range(-_SPAWN_RADIUS, _SPAWN_RADIUS))
		f = _G.game.get_terrain_height(o) if override == Vector3.INF else override
	return f

func _on_station_query_body_entered(body: Node3D) -> void:
	if body.is_in_group(_G.GROUP_STATION):
		crafting_manager.add_station(body.station_type)

func _on_station_query_body_exited(body: Node3D) -> void:
	if body.is_in_group(_G.GROUP_STATION):
		crafting_manager.remove_station(body.station_type)

func _on_interact_query_area_entered(area: Area3D) -> void:
	if not area.is_in_group(_G.GROUP_INTERACT):
		return
	
	can_interact = true
	var a : Interactable = area as Interactable
	_current_interact_id = a.interact_id
	
	ui.set_interact_text(a.interact_string)
	
func _on_interact_query_area_exited(_area: Area3D) -> void:
	can_interact = false
	_current_interact_id = ""

func _handle_interacting() -> void:
	if not can_interact or not can_control:
		return
	
	var p1 : Vector3 = global_position + Vector3.UP
	
	match _current_interact_id:
		"enter_cave":
			last_entrance_position = global_position
			_G.loading_screen.activate("Entering the Mines...")
			_G.game.change_dimension(Game.WorldType.CAVE, p1)
		_:
			last_cave_entrance_position = global_position
			_G.loading_screen.activate("Entering the Island")
			_G.game.change_dimension(Game.WorldType.ISLAND, p1)
