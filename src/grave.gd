extends PlaceableContainer
class_name Grave

func _ready() -> void:
	setup_container()
	closed.connect(_closed)

func _closed() -> void:
	attempt_murder()
