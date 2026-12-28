extends Node
class_name GameFiles

enum ConfigEntry {
	RENDER_DISTANCE_LOW = 200,
	RENDER_DISTANCE_NORMAL = 400,
	RENDER_DISTANCE_FAR = 800,
}	

var _config : Dictionary[StringName, Variant] = {
	"input_mouse_vel" = 1.0,
	"input_inv_scroll" = true,
	"max_fps" = 0,
	"fullscreen" = false,
	"shadows" = true,
	"render_distance" = ConfigEntry.RENDER_DISTANCE_NORMAL,
	"hide_ui_when_screenshot" = true,
	"enable_tux" = true,
	"stretch" = true,
}

const CONFIG_PATH : String = "user://settings.ini" 
const CONFIG_SECTION : String = "settings"
const SCREENSHOT_PATH : String = "user://screenshots/"

const INVENTORY_DIR : String = WORLD_DIR + "inventories/"
const PLAYER_INVENTORY_ID : int = 0

signal config_entry_changed(entry : StringName, value)

signal screenshot_start
signal screenshot_end

var starting_new_game : bool = false

var is_screenshoting : bool = false
var screenshot_textures : Array[ImageTexture]

# ---------- WORLD SAVE (single world) ----------
const SAVE_ROOT : String = "user://saves/"
const WORLD_DIR : String = SAVE_ROOT + "world/"
const WORLD_FILE : String = WORLD_DIR + "world.json"
const OLD_WORLD_FILE : String = WORLD_DIR + "world.dat" # binary saves made before JSON
const CHUNK_DIR : String = WORLD_DIR + "chunks/"

func get_world_dir() -> String:
	return WORLD_DIR

## True when a save exists (the "Continue" button uses this)
func has_save() -> bool:
	return FileAccess.file_exists(WORLD_FILE) or FileAccess.file_exists(OLD_WORLD_FILE)

func can_continue() -> bool:
	return not load_world().is_empty()

## "New Game": wipes the old world. Call it before loading the game scene.
func new_game() -> void:
	_delete_dir_recursive(WORLD_DIR)
	DirAccess.make_dir_recursive_absolute(WORLD_DIR)

## World-wide values (seed, time, day, player). JSON, so it can be edited by hand.
func save_world(data : Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(WORLD_DIR)
	var f : FileAccess = FileAccess.open(WORLD_FILE, FileAccess.WRITE)
	if f == null:
		push_error("Could not write " + WORLD_FILE)
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()

func load_world() -> Dictionary:
	if not FileAccess.file_exists(WORLD_FILE):
		return _load_old_world()
	var text : String = FileAccess.get_file_as_string(WORLD_FILE)
	var json : JSON = JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		push_error("%s is not valid (line %d: %s). Copied to world.json.bak" % [WORLD_FILE, json.get_error_line(), json.get_error_message()])
		DirAccess.copy_absolute(WORLD_FILE, WORLD_FILE + ".bak") # a typo shouldnt lose your edits
		return {}
	return json.data

func _load_old_world() -> Dictionary:
	if not FileAccess.file_exists(OLD_WORLD_FILE):
		return {}
	var f : FileAccess = FileAccess.open(OLD_WORLD_FILE, FileAccess.READ)
	if f == null:
		return {}
	var data : Variant = f.get_var()
	f.close()
	return data if data is Dictionary else {}

func _delete_dir_recursive(path : String) -> void:
	var dir_path : String = path.trim_suffix("/") + "/"
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for file : String in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path + file)
	for sub_dir : String in DirAccess.get_directories_at(dir_path):
		_delete_dir_recursive(dir_path + sub_dir)
	DirAccess.remove_absolute(dir_path.trim_suffix("/"))

# ---------- CHUNKS ----------
func get_chunk_path(dimension_key : String, pos : Vector2i) -> String:
	return "%s%s/%d_%d.res" % [CHUNK_DIR, dimension_key, pos.x, pos.y]

func save_chunk(dimension_key : String, pos : Vector2i, data : ChunkData) -> void:
	print("Saved chunk at ", pos, ". (", data, ")")
	DirAccess.make_dir_recursive_absolute(CHUNK_DIR + dimension_key + "/")
	var err : Error = ResourceSaver.save(data, get_chunk_path(dimension_key, pos), ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_error("Could not save chunk %s (error %d)" % [pos, err])

## Null when the chunk has never been saved
func load_chunk(dimension_key : String, pos : Vector2i) -> ChunkData:
	var path : String = get_chunk_path(dimension_key, pos)
	if not FileAccess.file_exists(path):
		return null
	var data : ChunkData = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE) as ChunkData
	if data == null:
		push_error("Chunk save %s is corrupt" % path)
	print("Loaded chunk at ", pos)
	return data

func setup() -> void:
	_load_screenshots()
	load_config()

func get_config_entry(entry : StringName) -> Variant:
	var e = _config[entry] if _config.has(entry) else null
	return e
	
func set_config_entry(entry : StringName, value) -> void:
	if not _config.has(entry):
		print("Config entry ", entry, " is null. Returning")
		return
	_config[entry] = value
	config_entry_changed.emit(entry, value)

func update_config_entries() -> void:
	for i : StringName in _config.keys():
		config_entry_changed.emit(i, _config[i])

func save_config() -> void:
	var cfg : ConfigFile = ConfigFile.new()
	for key : StringName in _config:
		cfg.set_value(CONFIG_SECTION, key, _config[key])

	var err : Error = cfg.save(CONFIG_PATH)
	if err != OK:
		push_error("Could not save config (error %d)" % err)

func load_config() -> void:
	var cfg : ConfigFile = ConfigFile.new()
	var err : Error = cfg.load(CONFIG_PATH)
	if err != OK:
		return # first launch or unreadable file: keep the defaults

	for key : StringName in _config:
		if not cfg.has_section_key(CONFIG_SECTION, key):
			continue # new option added since the file was saved: keep its default

		var value : Variant = cfg.get_value(CONFIG_SECTION, key)
		var fallback : Variant = _config[key]

		# Ignore values of the wrong type (hand-edited or corrupt file)
		if typeof(value) != typeof(fallback):
			if fallback is float and value is int:
				value = float(value)
			else:
				continue

		_config[key] = value
	
func _load_screenshots() -> void:
	
	var dir = DirAccess.open("user://")
	
	dir.make_dir("screenshots") 
	
	dir = DirAccess.open(SCREENSHOT_PATH)
	
	var s : PackedStringArray = dir.get_files()
	
	if s.is_empty():
		return
	
	for n : String in dir.get_files():
		var t : ImageTexture = _assemble_texture(SCREENSHOT_PATH + n)
		screenshot_textures.append(t)

func _assemble_texture(path : String) -> ImageTexture:
	var i : Image = Image.load_from_file(path)
	if not i:
		return null
	var t : ImageTexture = ImageTexture.create_from_image(i)
	return t

func screenshot() -> void:
	is_screenshoting = true
	await get_tree().create_timer(0.05).timeout
	screenshot_start.emit()
	
	await RenderingServer.frame_post_draw
	
	var image : Image = get_viewport().get_texture().get_image()
	image.resize(640, 512, Image.INTERPOLATE_NEAREST)
	
	var date : Dictionary = Time.get_datetime_dict_from_system(false)
	var date_string : String = str(date.year) + "-" + str(date.month) + "-" + str(date.day) + " " + str(date.hour) + "" + str(date.minute) + "" + str(date.second)
	
	var image_path : String = SCREENSHOT_PATH + date_string + ".png"
	image.save_png(image_path)
	
	_G.set_alert("Screenshot saved as " + date_string + ".png")
	
	screenshot_end.emit()
	await get_tree().create_timer(0.05).timeout
	is_screenshoting = false

func get_inventory_path(id : int) -> String:
	return INVENTORY_DIR + str(id) + ".tres"

func has_inventory(id : int) -> bool:
	return FileAccess.file_exists(get_inventory_path(id))

func _save_inventory(inventory : Inventory, id : int) -> void:
	if inventory == null:
		return
	print("Inventory ", id, " saved as ", inventory)
	DirAccess.make_dir_recursive_absolute(INVENTORY_DIR)
	var err : Error = ResourceSaver.save(inventory, get_inventory_path(id))
	if err != OK:
		push_error("Could not save inventory %d (error %d)" % [id, err])

func save_inventories(data : Dictionary[int, Inventory]) -> void:
	if data == null or data.is_empty():
		return
	
	for i : int in data:
		_save_inventory(data[i], i)

func load_inventories(amount : int = 1) -> Dictionary[int, Inventory]:
	
	var f : Dictionary[int, Inventory] = {}
	
	if amount > 0:
		for i : int in range(0, amount):
			f[i] = _load_inventory(i)
			print("Inventory ID ", i, "loaded")
	return f

func _load_inventory(id : int) -> Inventory:
	if not has_inventory(id):
		return null
	# CACHE_MODE_IGNORE: never hand back an older copy of this file kept in memory
	var inv : Inventory = ResourceLoader.load(get_inventory_path(id), "", ResourceLoader.CACHE_MODE_IGNORE) as Inventory
	if inv == null:
		push_error("Inventory %d is corrupt or doesnt exist" % id)
		return null
	inv.setup() # adds slots if `capacity` was increased since the save
	return inv

## For things that are gone for good (a broken chest)
func delete_inventory(id : int) -> void:
	if has_inventory(id):
		DirAccess.remove_absolute(get_inventory_path(id))

func get_item_resource(item_name : String = "wood") -> Item:
	var i : Item = load("res://data/item/" + item_name + ".tres")
	return i
