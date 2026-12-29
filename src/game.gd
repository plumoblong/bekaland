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

var _entity_dim : int = 0 # which dimension the live entities belong to
var _entities_ready : bool = false # false until that dimension's saved ones are spawned
var _entity_load_id : int = 0 # cancels a load if the dimension changes again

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
	GLOW_FLOWER = 8,
	WOOD_CHEST = 9,
	GRAVE = 10,
	WOOD_FLOOR = 11,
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
	# save the old dimension's entities before removing them
	if _entities_ready:
		_save_state()
	
	for n : Node3D in spawner.entities_node.get_children(): n.queue_free()
	
	# during startup _load_state() does the loading
	if _player_restored:
		_load_dimension_entities()

func _save_state() -> void:
	# start from the file so keys we dont set here are kept
	var data : Dictionary = _F.load_world()
	var all_entities : Dictionary = _get_saved_entities(data) # read before "dim" changes
	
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
	
	if _entities_ready:
		all_entities[str(_entity_dim)] = spawner.get_entity_save_data()
		data["entities"] = all_entities
	
	_F.save_world(data)

func _load_state() -> void:
	var data : Dictionary = _F.load_world()
	
	world_time = clampf(float(data.get("world_time", world_time)), 0.0, 1.0)
	world_day = int(data.get("world_day", world_day))
	world_seed = int(data.get("seed", world_seed))
	
	var dim : int = int(data.get("dim", generation.current_dimension))
	
	var pos : Variant = _to_vector3(data.get("player_pos"))
	var rot : Variant = _to_vector3(data.get("player_rot"))
	
	# switch dimension first: it clears all entities and rebuilds the terrain
	if dim != generation.current_dimension:
		generation.set_dimension(dim)
	
	if pos != null:
		# give the terrain time to generate
		await get_tree().create_timer(1.0).timeout
		player.global_position = pos
		player.set("velocity", Vector3.ZERO)
		if rot != null:
			player.global_rotation = rot
	
	_player_restored = true
	_load_dimension_entities()
	save_data_applied.emit()

## { "dimension id" : [entities] }
func _get_saved_entities(data : Dictionary) -> Dictionary:
	var all : Variant = data.get("entities", {})
	if all is Array: # old saves had one list, for the saved dimension
		return { str(int(data.get("dim", 0))) : all }
	return all if all is Dictionary else {}

func _load_dimension_entities() -> void:
	_entities_ready = false
	_entity_dim = generation.current_dimension
	_entity_load_id += 1
	var load_id : int = _entity_load_id
	
	# give the terrain time to generate
	await get_tree().create_timer(1.0).timeout
	if load_id != _entity_load_id:
		return
	
	for e : Variant in _get_saved_entities(_F.load_world()).get(str(_entity_dim), []):
		if not e is Dictionary:
			continue
		var type : int = Spawner.NpcType.get(str(e.get("type")), Spawner.NpcType.NONE)
		var entity_pos : Variant = _to_vector3(e.get("pos"))
		if type != Spawner.NpcType.NONE and entity_pos != null:
			spawner.spawn_entity(type, entity_pos)
	
	_entities_ready = true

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
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_world(false)

func _get_free_inv_id() -> int:
	return _saved_inventories.size()

func register_inventory(inv : Inventory, id : int = -1) -> Inventory:
	var i : int = id if id > -1 else _get_free_inv_id()
	if _saved_inventories.has(i):
		_T.echo("Inventory " + str(inv) + " cant be registered, id " + str(id) + " is already in use", true)
		return inv
	var saved : Inventory = _F._load_inventory(i)
	_T.echo("Inventory " + str(inv) + " registered as id " + str(id), false)
	_saved_inventories[i] = saved if saved else inv
	_inventory_count += 1
	return _saved_inventories[i]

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
	_F.save_inventories(_saved_inventories)
	_save_state()

func _exit_tree() -> void:
	save_world(true)
