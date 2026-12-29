extends CharacterEntity
class_name Player

@onready var ui : UI = get_node("UI")
@onready var pause : PauseMenu = get_node("Pause")

@onready var head : Node3D = get_node("Head")
@onready var camera : Camera3D = get_node("Head/Camera3D")

@onready var ray : RayCast3D = get_node("Head/Camera3D/Ray")
@onready var place_ray : RayCast3D = get_node("Head/Camera3D/PlacementRay")
@onready var placeable_ghost : MeshInstance3D = get_node("Ghost")
@onready var pickup_spawner : ItemPickupSpawner = get_node("PickupSpawner")

@onready var body_sprite : Node3D = get_node("Body")
@onready var held_item_sprite : Sprite3D = $HeldItem
@onready var held_item_light : OmniLight3D = $OmniLight3D

@onready var timer_respawn : Timer = get_node("RespawnTimer")

@onready var crafting_manager : CraftingManager = get_node("CraftingManager")

@onready var eat_sfx : AudioStreamPlayer3D = get_node("FoodSFX")
@onready var env_sfx : EnvSFX = get_node("EnvironmentSFX")

const HELD_ITEM_DEFAULT_POSITION : Vector3 = Vector3(0.5, -0.5, -0.8)

const MOUSE_SENSITIVITY : float = 0.0025
 
const CAMERA_BOB_SPEED : float = 9.0
const CAMERA_BOB_HEIGHT : float = 0.2

const CAMERA_FOV_NORMAL : float = 110.0
const CAMERA_FOV_ZOOM : float = 30.0

var _camera_movement_mult : float = 0.0
var _camera_can_move_mult : float = 0.0

var last_entrance_position : Vector3
var last_cave_entrance_position : Vector3

const RESPAWN_TIME : float = 10.0

var can_control : bool = false 

var selected_hotbar : int = 0

var last_health : float = 0.0

var held_item : InventorySlot

var _ray_point : Vector3 = Vector3.ZERO
var _ray_norm : Vector3 = Vector3.ZERO

var _spawn_position : Vector3 = Vector3.ZERO
var queued_spawn_position : Vector3

var _checkpoint_set : bool = false
const _SPAWN_RADIUS : float = 4096.0

var can_interact : bool = false
var _current_interact_id : String = ""
var _current_interact_parent : Node3D

var _camera_distance : float = 0.0

var _traveling : bool = false

func _ready() -> void:
	pause.close()
	set_multiplayer_authority(0)
	ui.pulse(Color(0.0, 0.0, 0.0, 1.0), 1.0)
	inv_manager.select_slot(selected_hotbar)
	
	_F.config_entry_changed.connect(_on_config_entry_changed)
	
	await get_tree().create_timer(0.25).timeout
	
	_get_spawn_position()
	health.respawn()
	
	await get_tree().create_timer(0.75).timeout
	
	_G.loading_screen.dectivate()
	_G.override_max_fps(false)
	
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
	movement.move_speed = 12.0 + health.get_ratio() * 12.0
	movement.update(delta)
	health.update(delta)
	
	if not _T.is_open():
		if can_control and health.alive:
			movement.wish_dir = Input.get_vector("left", "right", "forward", "back") if not _traveling else Vector2.ZERO
			if Input.is_action_just_pressed("jump"):
				movement.jump()
			
			_handle_drop()
			status_effects.update_effects(delta)
			
			if Input.is_action_just_pressed("place"):
				_handle_item_use()
			
			if place_ray.is_colliding():
				_ray_point = place_ray.get_collision_point()
				_ray_norm = place_ray.get_collision_normal()
				
				_update_ghost()
			else:
				placeable_ghost.hide()
			
			if ray.is_colliding():
				if Input.is_action_pressed("attack"):
					_handle_attack()
		else:
			movement.wish_dir = Vector2.ZERO
			placeable_ghost.hide()
	
	update_entity(delta)
	_update_boundaries()

func _process(delta: float) -> void:
	
	can_control = _C.is_captured
	
	if not _T.is_open():
		if Input.is_action_just_pressed("escape"):
			if pause.is_open():
				pause.close()
			else:
				pause.open()
		if health.alive:
			_update_camera(delta)
			_handle_inventory()
			
			if Input.is_action_just_pressed("interact"):
				_handle_interacting()
				
			if Input.is_action_just_pressed("screenshot"):
				_F.screenshot()
	
	inv_manager.active = health.alive
	movement.noclip_mode = _T.get_debug_value("noclip")
		
func _handle_placing() -> void:
	env_sfx.play_place_sfx(_ray_point)
	held_item.place_item(placeable_ghost.global_position, placeable_ghost.rotation)
	
	if held_item.is_empty(): 
		_reset_held_item_things()

func _update_boundaries() -> void:
	if global_position.y < -200.0:
		global_position.y = 200.0

func _can_place() -> bool:
	var c : Node3D = ray.get_collider()
	#print(c.name)
	if c:
		#if c is PlacementOverride:
		#	if not held_item.is_empty():
		#		return c.override_type == held_item.item.placement_type
		return c.is_in_group(_G.GROUP_CAN_PLACE)
	return false

func _update_ghost() -> void:

	if not can_place_item():
		placeable_ghost.hide()
		return
		
	var i : Item = held_item.item
	
	if  i.place_ghost_visible:
		placeable_ghost.show()
	
	#var overrides : PackedVector3Array = _get_placement_overrides(i.placement_type)
	
	placeable_ghost.scale = i.place_ghost_size
	
	#if not overrides.is_empty():
	#	if place_ray.get_collider().override_type == i.placement_type:
	#		placeable_ghost.global_position = overrides[0]
	#		placeable_ghost.rotation = overrides[1]
	#		return
		
	placeable_ghost.global_position = _ray_point + i.place_ghost_offset
	placeable_ghost.rotation = _ray_norm if i.place_snap_to_normal else rotation
	

#func _get_placement_overrides(type : String = "") -> PackedVector3Array:
#	if not place_ray.is_colliding():
#		return []
#	
#	var c : Node3D = place_ray.get_collider()
#	
#	if c is PlacementOverride:
#		if type == c.override_type:
#			return c.use()
#	return []

func can_place_item() -> bool:
	if not place_ray.is_colliding():
		return false
		
	if not _can_place():
		return false
		
	if held_item.is_empty(): 
		return false
		
	if held_item.item.placeable_id == Game.Placeables.NONE:
		return false
	
	return true

func _handle_item_use() -> void:
	if held_item.is_empty():
		return
	
	if held_item.item.consumable:
		_handle_consume()
		return
		
	if can_place_item():
		_handle_placing()

func _handle_consume() -> void:
	var a : bool = health.heal(held_item.item.consumable_heal_value, held_item.item.consumable_heal_speed)
	if not a: return
	if randf() < held_item.item.consumable_poison_chance:
		health.hurt(health.value * 0.5)
	else:
		eat_sfx.pitch_scale = randf_range(0.9, 1.1)
		eat_sfx.play()
			
	held_item.subtract(1)
		
func _handle_attack() -> void:
	var obj : Node3D = ray.get_collider()
	
	if obj == null or obj == self: 
		return
	
	attacking.attack(obj, held_item.item)
	
func _on_attack_successful(object: Node3D) -> void:
	
	ui.set_last_health(object.health.get_ratio())
	
	if object.is_in_group(_G.GROUP_ENTITY):
		env_sfx.play_punch_sfx(_ray_point)
	else:
		env_sfx.play_destroy_sfx(_ray_point)
	
func _update_camera(delta : float) -> void:
	var fov : float = CAMERA_FOV_ZOOM if Input.is_action_pressed("zoom") and can_control else CAMERA_FOV_NORMAL
	
	camera.fov = fov
	camera.far = _camera_distance if not movement.noclip_mode else 10000.0
	
	var b : float = (CAMERA_BOB_SPEED * health.get_heal_ratio()) * movement.movement_mult
	
	_camera_can_move_mult = float(movement.is_moving() and is_on_floor()) * CAMERA_BOB_HEIGHT
	_camera_movement_mult = lerpf(_camera_movement_mult, _camera_can_move_mult, delta * 8.0)
	
	var form : float = abs(sin(_G.time * b))
	
	head.position.y = 2.0 + (form * _camera_movement_mult)

func _handle_drop() -> void:
	if held_item.is_empty():
		return
	
	if Input.is_action_just_pressed("drop_item"):
		var d : Vector3 = -head.global_transform.basis.z + Vector3(0.0, 0.30, 0.0)
		var v : float = (1.0 + velocity.length())
		pickup_spawner.create(held_item, (d * v).normalized() * 1.5)
		held_item.set_empty()
		_reset_held_item_things()

func _handle_inventory() -> void:

	if Input.is_action_just_pressed("inventory"):
		if inv_manager.is_ui_open():
			inv_manager.close_inventory_ui()
		else:
			inv_manager.open_inventory_ui()
	elif Input.is_action_just_pressed("crafting"):
		if inv_manager.crafting_opened:
			inv_manager.close_inventory_ui()
		else:
			inv_manager.open_crafting_ui()

	if can_control:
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
			

func _on_health_damaged(value: float, _type: Health.DamageType) -> void:
	if not health.alive: return
	var time : float = clampf(value * 3.0, 0.3, 0.75)
	var alpha : float = min(value * 5.0, 1.0)
	ui.pulse(Color(1.0, 0.0, 0.0, alpha), time)

func _on_health_died() -> void:
	
	#body_sprite.hide()
	timer_respawn.start(RESPAWN_TIME)
	status_effects.reset_effects()
	ui.pulse(Color(1.0, 0.0, 0.0, 1.0), 2.0)
	inv_manager.close_inventory_ui()
	_C.set_captured(false)
	_create_grave()
	
func _create_grave() -> void:
	if inv_manager.inventory.is_empty():
		_T.echo("Didnt create grave because player inventory was empty")
		return

	var g : PlaceableContainer = _G.game.get_placeable(Game.Placeables.GRAVE)
	
	var y : float = _G.generation.get_height_xz(global_position.x, global_position.z)
	var pos : Vector3 = Vector3(global_position.x, y, global_position.z)
	
	_G.generation.add_placeable(g, pos, rotation + Vector3(0.0, PI, 0.0))
	g.copy_inventory(inv_manager.inventory)
	inv_manager.inventory.clear()
	
func _on_health_respawned() -> void:
	
	#_G.generation.set_dimension(0)
	movement.movement_mult = 1.0
	_get_spawn_position()
	global_position = queued_spawn_position + Vector3.UP
	inv_manager.hotbar_ui.show()
	_C.set_captured(true)
	print(global_position, " player pos")
	check_entity_water()

func _on_respawn_timer_timeout() -> void:
	health.respawn()

func _on_pickup_query_body_entered(body: Node3D) -> void:
	if body.is_in_group(_G.GROUP_PICKUP):
		body.pickup(inv_manager.inventory)
		#
		#if held_item.is_empty():
		#	return
		#
		#ui.set_item_label(held_item.item.name + " x" + str(held_item.quantity) if held_item.quantity > 1 else held_item.item.name)
		
func _on_inventory_manager_hotbar_slot_selected(slot_id: int) -> void:
	held_item = inv_manager.inventory.get_hotbar_item(slot_id)
	if not held_item.is_empty():
		held_item_sprite.show()
		held_item_sprite.texture = held_item.item.icon
		held_item_sprite.pixel_size = 0.8 / held_item.item.icon.get_height()
		held_item_sprite.shaded = not held_item.item.emits_light
		held_item_light.visible = held_item.item.emits_light
		held_item_light.light_color = held_item.item.light_emit_color
		ui.set_item_label(held_item.item.name + " x" + str(held_item.quantity) if held_item.quantity > 1 else held_item.item.name)
	else:
		_reset_held_item_things()
		
func _reset_held_item_things() -> void:
	ui.set_item_label("")
	held_item_sprite.hide()

func _get_spawn_position() -> void:
	if _checkpoint_set:
		queued_spawn_position = _spawn_position
		return
	
	var o : Vector3 = (Vector3(0.5 - randf(), 0.0, 0.5 - randf()).normalized() * randf()) * _SPAWN_RADIUS
	queued_spawn_position = _G.game.generation.find_position_in_height_range(o, 0.05, 0.15, 1024.0)
	print(queued_spawn_position, " queued spawn position")
	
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
	_current_interact_parent = a.get_parent()
	
	ui.set_interact_text(a.interact_string)
	
func _on_interact_query_area_exited(_area: Area3D) -> void:
	can_interact = false
	_current_interact_id = ""

func _handle_interacting() -> void:
	if not can_interact or not can_control:
		return
	
	var _interacting_with_portal : bool = false
	
	match _current_interact_id:
		"container":
			if _current_interact_parent is PlaceableContainer:
				inv_manager.open_container_ui(_current_interact_parent)
		"enter_cave":
			_traveling = true
			_G.loading_screen.activate("Entering the Caves...")
			_G.generation.set_dimension(Generation.WorldType.CAVE)
			_interacting_with_portal = true
		_:
			_traveling = true
			_G.loading_screen.activate("Entering the Island...")
			_G.generation.set_dimension(Generation.WorldType.ISLAND)
			_interacting_with_portal = true
			
	
	if _interacting_with_portal:
		await get_tree().create_timer(1.0).timeout
		
		global_position.y = _G.generation.get_height_xz(global_position.x, global_position.z) + 1.0
		_G.loading_screen.dectivate()
		check_entity_water()
		_traveling = false
