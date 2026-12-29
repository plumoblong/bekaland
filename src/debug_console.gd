extends CanvasLayer
class_name TUX

# WELCOME TO TERRIBLE USER EXPERIENCE
# - Regards, plumoblong

# THIS IS USED FOR DEBUGGING

@export var output : RichTextLabel
@export var input : LineEdit
@export var console : Control

var _active : bool = false

var _history : Array[String] = []
var _history_index : int = -1

var _debug_values : Dictionary[String, Variant] = {
	"world_timescale" : 1.0,
	"info" : false,
	"noclip" : false,
	"noclip_speed" : 80.0
}

var _can_use : bool = true
var _last_captured : bool = false

var _give_item_inventory : Inventory

const _KEY_PREV_INPUT : int = KEY_UP
const _KEY_NEXT_INPUT : int = KEY_DOWN

func get_debug_value(id : String) -> Variant:
	if _debug_values.has(id):
		return _debug_values[id]
	
	return null

func set_command_inventory(inv : Inventory) -> void:
	_give_item_inventory = inv

func _ready() -> void:
	_active = false
	console.hide()
	
	output.text = ""
	echo("TUX Ready.")
	
	if _can_use:
		input.text_submitted.connect(_input_text_submitted)

func _parse_command(text: String) -> Dictionary:
	var result = {
		"command": "",
		"args": []
	}
	
	text = text.strip_edges()
	if text.is_empty():
		return result

	var parts : Array[String] = []
	var current_part : String = ""
	var in_quotes : bool = false
	
	for i in range(text.length()):
		var c = text[i]
		
		if c == '"':
			in_quotes = not in_quotes
		elif c == ' ' and not in_quotes:
			if not current_part.is_empty():
				parts.append(current_part)
				current_part = ""
		else:
			current_part += c
	
	if not current_part.is_empty():
		parts.append(current_part)
	
	if parts.size() > 0:
		result.command = parts[0].to_lower()
		result.args = parts.slice(1)
	
	return result

func _input(event: InputEvent) -> void:
	if not _can_use:
		return
	
	if event.is_action_pressed("tux_toggle"):
		
		_toggle_console()
		get_viewport().set_input_as_handled()
	
func _toggle_console() -> void:
	
	
	
	_active = not _active
	console.visible = _active
	
	if _active: 
		_last_captured = _C.is_captured
		_C.set_captured(false)
		input.edit(false)
	else:
		_C.set_captured(_last_captured)
	
func echo(text : String = "", error : bool = false) -> void:	
	var c : String = "\n[color=f00]" if error else "\n[color=fff]"
	output.text += c + text
	var p : String = "[ERR] " if error else "[TUX] "
	print(p, text)

func execute_command(cmd: String, args: Array) -> void:
	match cmd:
		"quit":
			get_tree().quit()
		"world_timescale":              # any float
			_debug_values["world_timescale"] = float(args[0])
		"render_mode":                  # int in range of 0 - 4
			get_viewport().debug_draw = clampi(int(args[0]), 0, 4)
		"give":                    # item name in files, count
			
			#if args.size() != 1 or args.size() != 2:
			#	_T.echo("give_item requires 1 or 2 parameter, " + str(args.size()) + " was submitted. returning", true)
			#	return
				
			if _give_item_inventory == null:
				_T.echo("no inventory is set. returning", true)
				return
			
			var item : String = "wood"
			if args.size() > 0:
				item = args[0]
			var count : int = 1
			if args.size() > 1:
				count = int(args[1])
			
			_handle_give_item(item, count)
			
		"echo":
			echo(args[0])
		"clear":
			output.text = ""
		"set_time":
			_G.game.world_time = float(args[0])
		"debug":
			_debug_values["info"] = not _debug_values["info"]
		"noclip":
			_debug_values["noclip"] = not _debug_values["noclip"]
		"noclip_speed":
			_debug_values["noclip_speed"] = float(args[0])
		"tp":
			_G.game.player.global_position = Vector3(float(args[0]), float(args[1]), float(args[2]))
		"kill":
			if _G.game:
				_G.game.player.health.hurt(1000.0)
				echo("player killed at " + str(_G.game.player.global_position))
		"set_dim":
			_G.generation.set_dimension(int(args[0]))
		_:
			echo("invalid command", true)
	
func _input_text_submitted(text: String) -> void:
	input.text = ""
	
	if text.strip_edges().is_empty():
		return
	
	_history.push_front(text)
	_history_index = -1
	
	echo(">> " + text)
	
	var parsed = _parse_command(text)
	execute_command(parsed.command, parsed.args)
	
	input.edit(true)

func is_open() -> bool:
	return _active

func _handle_give_item(item : String, count : int) -> void:
	var i : Item = _F.get_item_resource(item)
	var s : InventorySlot = InventorySlot.new()
	
	s.item = i
	s.quantity = count
	
	_give_item_inventory.add_item(s)
