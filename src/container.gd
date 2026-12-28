extends Placeable
class_name PlaceableContainer

@export var capacity : int = 20
@export var interactable : Interactable

var _inventory_id : int
var inventory : Inventory

@warning_ignore("unused_signal")
signal opened

@warning_ignore("unused_signal")
signal closed


func setup_container() -> void:
	setup()
	_inventory_id = str(get_meta("uid")).left(15).hex_to_int()
	
	inventory = _G.game.get_inventory(_inventory_id)
	if inventory:
		return
	var empty : Inventory = Inventory.new()
	empty.capacity = capacity
	empty.setup()
	# gives back the saved inventory if there is one
	inventory = _G.game.register_inventory(empty, _inventory_id)
	health.died.connect(destroy_inventory)
	
func _physics_process(_delta : float) -> void:
	can_destroy = inventory.is_empty()

func copy_inventory(new : Inventory) -> void:
	var copied : Array[InventorySlot] = []
	for slot : InventorySlot in new.slots:
		copied.append(slot.duplicate())

	inventory.slots = copied
	inventory.capacity = new.capacity
	capacity = inventory.capacity
	item_spawner_slot = null
	inventory.inventory_change.emit()

func destroy_inventory() -> void:
	_G.game.erase_inventory(_inventory_id)

func attempt_murder() -> void:
	if can_destroy:
		health.hurt(1000.0)
