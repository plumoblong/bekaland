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

# overlap check when placing
const PLACE_MARGIN : float = 0.1 # how far something may clip in from the sides
const PLACE_GROUND_TOLERANCE : float = 0.25 # ignored height above the surface, for uneven ground
const PLACE_SNAP_CHECK_SCALE : float = 0.5 # snapped pieces only check their core, so corners can join

var can_control : bool = false 

var selected_hotbar : int = 0

var last_health : float = 0.0

var held_item : InventorySlot

var _ray_point : Vector3 = Vector3.ZERO
var _ray_norm : Vector3 = Vector3.ZERO

# where the held item will be placed (without the ghost's visual offset)
var _has_placement : bool = false
var _place_position : Vector3 = Vector3.ZERO
var _place_rotation : Vector3 = Vector3.ZERO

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
			
			_update_placement()
			
			if Input.is_action_just_pressed("place"):
				_handle_item_use()
			
			if ray.is_colliding():
				if Input.is_action_pressed("attack"):
					_handle_attack()
		else:
			movement.wish_dir = Vector2.ZERO
			_clear_placement()
	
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
	env_sfx.play_place_sfx(_place_position)
	held_item.place_item(_place_position, _place_rotation)
	_has_placement = false

func _update_boundaries() -> void:
	if global_position.y < -200.0:
		global_position.y = 200.0

func _clear_placement() -> void:
	_has_placement = false
	placeable_ghost.hide()

# casts the placement ray, passing through override areas that don't fit this item
func _cast_placement_ray(type : String) -> Object:
	var skipped : Array[CollisionObject3D] = []
	place_ray.force_raycast_update()
	
	while place_ray.is_colliding():
		var hit : Object = place_ray.get_collider()
		if not hit is PlacementOverride:
			break
		if hit.override_type == type and not hit.used:
			break
		place_ray.add_exception(hit)
		skipped.append(hit)
		place_ray.force_raycast_update()
	
	var result : Object = null
	if place_ray.is_colliding():
		result = place_ray.get_collider()
		_ray_point = place_ray.get_collision_point()
		_ray_norm = place_ray.get_collision_normal()
	
	for s : CollisionObject3D in skipped:
		place_ray.remove_exception(s)
	
	return result

func _update_placement() -> void:
	if held_item == null or held_item.is_empty() or held_item.item.placeable_id == Game.Placeables.NONE:
		_clear_placement()
		return
	
	var i : Item = held_item.item
	var hit : Node3D = _cast_placement_ray(i.placement_type) as Node3D
	
	if hit == null or not _has_base(hit, i.required_base):
		_clear_placement()
		return
	
	if hit is PlacementOverride:
		var snap : PackedVector3Array = hit.use()
		_place_position = snap[0]
		_place_rotation = snap[1]
	else:
		_place_position = _ray_point
		var b : Basis = Basis(Vector3.UP, global_rotation.y)
		if i.place_snap_to_normal and not _ray_norm.is_zero_approx():
			# tilt "up" onto the surface normal, keeping the player's facing
			b = Basis(Quaternion(Vector3.UP, _ray_norm.normalized())) * b
		_place_rotation = b.get_euler()
	
	placeable_ghost.scale = i.place_ghost_size
	placeable_ghost.global_rotation = _place_rotation
	placeable_ghost.global_position = _place_position + Basis.from_euler(_place_rotation) * i.place_ghost_offset
	
	if _is_blocked(i, hit):
		_clear_placement()
		return
	
	_has_placement = true
	placeable_ghost.visible = i.place_ghost_visible

# true if the node, or anything it is a child of, is in one of the base groups
func _has_base(node : Node, bases : Array[String]) -> bool:
	if bases.is_empty():
		return true
	while node != null:
		for base : String in bases:
			if node.is_in_group(base):
				return true
		node = node.get_parent()
	return false

func _is_part_of_placeable(node : Node) -> bool:
	while node != null:
		if node is Placeable:
			return true
		node = node.get_parent()
	return false

# true if the item's volume (the ghost's box) overlaps a physics body
func _is_blocked(i : Item, surface : Node3D) -> bool:
	# bounds relative to the placement point
	var mesh_box : AABB = placeable_ghost.get_aabb()
	var low : Vector3 = i.place_ghost_offset + mesh_box.position * i.place_ghost_size
	var high : Vector3 = i.place_ghost_offset + mesh_box.end * i.place_ghost_size
	var center : Vector3 = (low + high) * 0.5
	var size : Vector3 = high - low
	
	if surface is PlacementOverride:
		size *= PLACE_SNAP_CHECK_SCALE
	else:
		low += Vector3(PLACE_MARGIN, 0.0, PLACE_MARGIN)
		high -= Vector3(PLACE_MARGIN, PLACE_MARGIN, PLACE_MARGIN)
		low.y = maxf(low.y, PLACE_GROUND_TOLERANCE)
		center = (low + high) * 0.5
		size = high - low
	
	var box : BoxShape3D = BoxShape3D.new()
	box.size = size.maxf(0.05)
	
	var b : Basis = Basis.from_euler(_place_rotation)
	var query : PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = box
	query.transform = Transform3D(b, _place_position + b * center)
	query.collide_with_areas = false
	# the box may dip into the ground being placed on, but not into structures or entities
	if not surface is PlacementOverride and not surface is CharacterEntity and not _is_part_of_placeable(surface):
		query.exclude = [place_ray.get_collider_rid()]
	
	for result : Dictionary in get_world_3d().direct_space_state.intersect_shape(query, 16):
		if not result.collider.is_in_group(_G.GROUP_PICKUP):
			return true
	return false

func can_place_item() -> bool:
	return _has_placement

func _handle_item_use() -> void:
	if held_item == null or held_item.is_empty():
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
	if held_item == null or held_item.is_empty():
		return
	
	if Input.is_action_just_pressed("drop_item"):
		var d : Vector3 = -head.global_transform.basis.z + Vector3(0.0, 0.30, 0.0)
		var v : float = (1.0 + velocity.length())
		pickup_spawner.create(held_item, (d * v).normalized() * 1.5)
		held_item.set_empty()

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
	
	if held_item != null and not held_item.is_empty():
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
	if held_item != null and held_item.on_refresh.is_connected(_refresh_held_item):
		held_item.on_refresh.disconnect(_refresh_held_item)
	
	held_item = inv_manager.inventory.get_hotbar_item(slot_id)
	held_item.on_refresh.connect(_refresh_held_item)
	_refresh_held_item()

func _refresh_held_item() -> void:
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
	held_item_light.visible = false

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
	
func _on_interact_query_area_exited(area: Area3D) -> void:
	# ignore areas other than the current interactable
	var a : Interactable = area as Interactable
	if a == null or a.get_parent() != _current_interact_parent or a.interact_id != _current_interact_id:
		return
	
	can_interact = false
	_current_interact_id = ""
	_current_interact_parent = null
	ui.set_interact_text("")

func _handle_interacting() -> void:
	if not can_interact or not can_control or _traveling:
		return
	
	var _interacting_with_portal : bool = false
	
	match _current_interact_id:
		"container":
			if is_instance_valid(_current_interact_parent) and _current_interact_parent is PlaceableContainer:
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
