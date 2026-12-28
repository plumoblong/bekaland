extends Node
class_name Game

@onready var generation : Generation = get_node("Generation")
@onready var spawner : Spawner = get_node("Spawner")
@onready var environment : WorldEnvironment = get_node("Environment")
@onready var player : Player = get_node("Player")
@onready var skybox : Skybox = get_node("Skybox")
@onready var light : DirectionalLight3D = get_node("Light")
@onready var player_obj : Node = get_node("PlayerObjects")
@onready var pickups : Node = get_node("Pickups")

@export var ray : TerrainRay
@export var sky_gradient : Gradient

var world_time : float = 0.1
var world_day : int = 0
signal day_ended

const WORLD_TIME_SCALE : float = 1440.0

var _current_fog_depth : float = 300.0
const FOG_DEPTH_RATIO : float = 0.5
const FOG_DEPTH_WATER : float = 0.25

var sky_color : Color

var world_seed : int = 0
var _default_sky_gradient : Gradient

var _player_restored : bool = false # stops the spawn position overwriting the saved one
var _inventory_count : int = 0
#var _switching : bool = false

var _saved_inventories : Dictionary[int, Inventory] = {}

enum Placeables {
	NONE = 0,
	TORCH = 1,
	WOOD_WALL = 2,
	WORKBENCH = 3,
	DEBUG = 4,
	FURNACE = 5,
	ANVIL = 6,
	FLOWER = 7,
	GLOW_FLOWER = 8
}

enum EntityType {
	CUSTOM,
	ANIMAL,
	ENEMY,
	CONTAINER,
	PICKUP
}

@export var placeable_scenes : Array[PackedScene]

signal save_data_applied

func _ready() -> void:
	_G.game = self
	
	_F.config_entry_changed.connect(_on_config_entry_changed)
	
	_default_sky_gradient = sky_gradient
	
	generation.dimension_changed.connect(_on_dimension_change)
	
	_F.update_config_entries()
	
	player.tree_exiting.connect(_save_state) # children leave the tree before Game does
	_load_state()

func _on_config_entry_changed(entry : StringName, value) -> void:
	match entry:
		"render_distance":
			var v : float = value as float
			_current_fog_depth = v
			skybox.set_distance(v)
			light.directional_shadow_max_distance = v * 0.9
		"shadows":
			light.shadow_enabled = value as bool

func _on_dimension_change(_dim : Dimension) -> void:
	for n : Node3D in spawner.entities_node.get_children(): n.queue_free()

func _save_state() -> void:
	# start from the file so keys we dont set here are kept
	var data : Dictionary = _F.load_world()
	
	data["world_time"] = world_time
	data["world_day"] = world_day
	data["dim"] = generation.current_dimension
	
	if world_seed != 0:
		data["seed"] = world_seed
	elif data.has("seed"):
		data["seed"] = int(data["seed"])
	
	if _player_restored and player.is_inside_tree():
		var p : Vector3 = player.global_position
		var r : Vector3 = player.global_rotation
		data["player_pos"] = [p.x, p.y, p.z]
		data["player_rot"] = [r.x, r.y, r.z]
	
	_F.save_world(data)

func _load_state() -> void:
	var data : Dictionary = _F.load_world()
	
	world_time = clampf(float(data.get("world_time", world_time)), 0.0, 1.0)
	world_day = int(data.get("world_day", world_day))
	world_seed = int(data.get("seed", world_seed))
	
	var dim : int = int(data.get("dim", generation.current_dimension))
	
	var pos : Variant = _to_vector3(data.get("player_pos"))
	var rot : Variant = _to_vector3(data.get("player_rot"))
	
	# switch dimension first, and only if it's different
	#if dim != generation.current_dimension:
		
	
	if pos != null:
		# give the terrain time to generate
		await get_tree().create_timer(1.0).timeout
		player.global_position = pos
		player.set("velocity", Vector3.ZERO)
		if rot != null:
			player.global_rotation = rot
	
	_player_restored = true
	generation.set_dimension(dim)
	save_data_applied.emit()

## [x, y, z] from the save file, or null if missing or mistyped
func _to_vector3(value : Variant) -> Variant:
	if value is Array and value.size() == 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return null

func get_sea_level() -> float:
	return generation.get_dimension().sea_level

func get_placeable(id : Placeables) -> Placeable:
	if id == Placeables.NONE:
		return null
	var p : Placeable = placeable_scenes[id - 1].instantiate()
	p.set_meta("placeable_id", id) # lets save_world() know what this object is
	p.set_meta("uid", "%08x%08x" % [randi(), randi()]) # stable id, saved with the object
	return p

func get_hour() -> int:
	var t : float = fposmod(_G.game.world_time + 0.25, 1.0)
	var total_minutes : int = roundi(t * 1440)
	return total_minutes / 60

func hour_in_range(start_hour : int, end_hour : int) -> bool:
	var hour : int = get_hour() % 24
	
	if start_hour <= end_hour:
		return hour >= start_hour and hour < end_hour
	
	return hour >= start_hour or hour < end_hour

func _process(delta: float) -> void:
	if Input.is_action_just_pressed("save_world"):
		save_world()
	
	_update_time(delta)
	_update_environment()
	
func _update_time(delta : float) -> void:
	world_time += (delta / WORLD_TIME_SCALE) * _T.get_debug_value("world_timescale")
	if world_time > 1.0:
		world_time = 0.0
		world_day += 1
		day_ended.emit()
	
	sky_color = generation.get_dimension().sky_gradient.sample(snappedf(world_time, 0.001))

func _update_environment() -> void:
	var env : Environment = environment.environment
	var in_water_mult : float = clampf(float(not player.is_submerged()), 0.25, 1.0)
	
	env.fog_light_color = sky_color
	light.light_energy = maxf(generation.get_dimension().minimal_light, sky_color.v)
	
	#light.shadow_opacity = (sky_color.v * sky_color.v)
	skybox.stars.emitting = light.light_energy < 0.1
	
	var fog_level = clampf(sky_color.v, generation.get_dimension().fog_min, generation.get_dimension().fog_max) * in_water_mult
	env.fog_depth_end = _current_fog_depth * fog_level	
	env.fog_depth_begin = env.fog_depth_end * FOG_DEPTH_RATIO * in_water_mult
	env.ambient_light_color = Color.from_hsv(sky_color.h, sky_color.s * 0.5, sky_color.v)
	
	skybox.visible = generation.get_dimension().use_skybox

func _notification(what : int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		save_world(true)

func _get_free_inv_id() -> int:
	return _saved_inventories.size()

func register_inventory(inv : Inventory, id : int = -1) -> void:
	var i : int = id if id > -1 else _get_free_inv_id()
	if _saved_inventories.has(i):
		push_error(inv, " cant be registered, id ", id, " is already in use")
		return
	_saved_inventories[i] = inv
	_inventory_count += 1

func erase_inventory(id : int) -> void:
	if _saved_inventories.has(id):
		_saved_inventories.erase(id)
		_F.delete_inventory(id)
		_inventory_count -= 1

func get_inventory(id : int) -> Inventory:
	if _saved_inventories.has(id):
		return _saved_inventories[id]
	return null

func save_world(quiet : bool = false) -> void:
	if not quiet: _G.set_alert("Saving World...")
	generation.save_all_chunks()
	_save_state()

func _exit_tree() -> void:
	save_world(true)
