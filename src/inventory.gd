extends Resource
class_name Inventory

@export var slots: Array[InventorySlot] = []
@export var capacity: int = 30

signal inventory_change 

func clear() -> void:
	if slots == null:
		slots = []
	else:
		for i : InventorySlot in slots:
			i.set_empty()
	inventory_change.emit()

func setup() -> void:
	for i : int in range(capacity - slots.size()):
		var s : InventorySlot = InventorySlot.new()
		slots.append(s)
		
func get_total_count(item: Item) -> int:
	var total = 0
	for slot in slots:
		if slot.item == item:
			total += slot.quantity
	return total

func get_hotbar_item(hotbar_slot : int = 0) -> InventorySlot:
	var h : int = clampi(hotbar_slot, 0, 5)
	return slots[h]

func add_item(slot : InventorySlot) -> void:
	if slot.is_empty():
		print(slot.get_string(), " is empty i cannot accept it")
		return

	# first pass: top up existing stacks of this item
	for s : InventorySlot in slots:
		if slot.is_empty():
			break
		if not s.is_empty() and s.item == slot.item:
			s.add(slot)

	# second pass: put whatever is left into empty slots
	for s : InventorySlot in slots:
		if slot.is_empty():
			break
		if s.is_empty():
			s.add(slot)

	inventory_change.emit()
	
func remove_item(item : Item, count : int = 1) -> void:
	if item == null or count <= 0:
		return 
	if get_total_count(item) < count:
		return 

	var remaining : int = count
	# Walk backwards so the hotbar slots (the first 6) are drained last
	for i : int in range(slots.size() - 1, -1, -1):
		if remaining <= 0:
			break
		var slot : InventorySlot = slots[i]
		if slot.item != item:
			continue
		var taken : int = mini(slot.quantity, remaining)
		slot.quantity -= taken
		remaining -= taken
		if slot.quantity <= 0:
			slot.set_empty()

	inventory_change.emit()
	
func is_full() -> bool:
	for slot : InventorySlot in slots:
		if slot.is_empty():
			return false
	return true

func is_empty() -> bool:
	for slot : InventorySlot in slots:
		if not slot.is_empty():
			return false
			
	return true
