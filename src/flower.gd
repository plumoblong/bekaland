extends WorldDestroyable
class_name FoliageFlower

func _ready() -> void:
	setup()
	
	body.scale = Vector3.ONE * (0.9 + (randf() * 0.4))
