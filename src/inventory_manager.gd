extends Node
class_name InventoryManager

@export var inventory : Inventory
@export var inventory_ui : InventoryUI
@export var hotbar_ui : HotbarUI
@export var crafting_ui : CraftingUI
@export var crafting_manager : CraftingManager
@export var ui : UI

@export var debug_inventory : bool = false

signal hotbar_slot_selected(slot_id : int)

var inventory_opened : bool = false
var container_opened : bool = false
var crafting_opened : bool = false

var _last_selected : int = 0 

var active : bool = true

var _last_container : PlaceableContainer

var _g : Game

func _ready() -> void:
	
	inventory.slots = []
	
	_g = get_parent().get_parent()
	
	inventory.setup()
	# swaps in the saved inventory, so everything below uses it
	inventory = _g.register_inventory(inventory, _F.PLAYER_INVENTORY_ID)
	
	if crafting_manager:
		crafting_manager.set_inventory(inventory)
	
	
	if hotbar_ui and inventory_ui:
		hotbar_ui.set_inventory(inventory)
		inventory_ui.set_inventory(inventory)
		
	if not ui:
		process_mode = Node.PROCESS_MODE_DISABLED
	
	if crafting_ui:
		crafting_ui.requested_crafting.connect(_on_crafting_requested)
		crafting_ui.request_close.connect(_close_crafting)
		
	if debug_inventory:
		_T.set_command_inventory(inventory)

func _close_crafting() -> void:
	await get_tree().create_timer(0.1).timeout
	close_inventory_ui()

func select_slot(new_slot : int = 0) -> void:
	hotbar_ui.set_selected(new_slot)
	hotbar_slot_selected.emit(new_slot)
	_last_selected = new_slot

func _process(_delta: float) -> void:
	inventory_ui.visible = inventory_opened or container_opened and ui.ui_visible and active
	hotbar_ui.visible = ui.ui_visible and active
	crafting_ui.visible = crafting_opened and ui.ui_visible and active
	
	if _last_container:
		if not _last_container.health.alive:
			close_inventory_ui()
	
func open_inventory_ui() -> void:
	if not inventory or not ui: return
	inventory_ui.set_inventory(inventory)
	
	inventory_opened = true
	container_opened = false
	crafting_opened = false
	
	inventory_ui.start_grid = 6
	hotbar_ui.set_hotbar_slot(false)
	ui.crosshair.hide()
	_C.set_captured(false)
	
func close_inventory_ui() -> void:
	if not inventory or not ui: return
	inventory_ui.set_inventory(inventory)
	
	inventory_opened = false
	container_opened = false
	crafting_opened = false
	
	hotbar_ui.set_hotbar_slot(true)
	ui.crosshair.show()
	
	if _last_container:
		_last_container.closed.emit()
		_last_container.attempt_murder()
		_last_container = null
		inventory_ui.start_grid = 6
	
	_C.set_captured(true)
	select_slot(_last_selected)
	
func open_crafting_ui() -> void:
	var r : Array[CraftingRecipe] = crafting_manager.get_aviable_recipes()
	if r.is_empty():
		_G.set_alert("No recipes available.")
		return
		
	inventory_opened = false
	container_opened = false
	crafting_opened = true
	
	crafting_manager.request_crafting_ui()
	hotbar_ui.set_hotbar_slot(false)
	ui.crosshair.hide()
	_C.set_captured(false)

func open_container_ui(container : PlaceableContainer) -> void:
	if not container or not ui: return
	_last_container = container
	
	inventory_opened = false
	container_opened = true
	crafting_opened = false
	
	_last_container.opened.emit()
	
	inventory_ui.start_grid = 0
	inventory_ui.set_inventory(_last_container.inventory)
	
	hotbar_ui.set_hotbar_slot(false)
	ui.crosshair.hide()
	_C.set_captured(false)

func is_ui_open() -> bool:
	return inventory_opened or container_opened or crafting_opened

func _on_crafting_requested(recipe : CraftingRecipe) -> void:
	
	var out : InventorySlot = recipe.output.duplicate()
	
	for i : InventorySlot in recipe.inputs:
		inventory.remove_item(i.item, i.quantity)
	
	inventory.add_item(out)
	
	crafting_manager.request_crafting_ui()
	crafting_ui.update_recipes()
