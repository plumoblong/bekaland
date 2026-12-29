extends AudioStreamPlayer3D
class_name EnvSFX

@export var destroy_sfx : Array[AudioStream]
@export var punch_sfx : Array[AudioStream]
@export var place_sfx : Array[AudioStream]

@export var destroy_pich_range : Vector2 = Vector2(0.8, 1.2)
@export var punch_pich_range : Vector2 = Vector2(0.9, 1.1)
@export var place_pich_range : Vector2 = Vector2(0.5, 0.7)

func play_destroy_sfx(pos : Vector3) -> void:
	stream = destroy_sfx.pick_random()
	pitch_scale = randf_range(destroy_pich_range.x, destroy_pich_range.y)
	global_position = pos
	play()

func play_punch_sfx(pos : Vector3) -> void:
	stream = punch_sfx.pick_random()
	pitch_scale = randf_range(punch_pich_range.x, punch_pich_range.y)
	global_position = pos
	play()

func play_place_sfx(pos : Vector3) -> void:
	stream = place_sfx.pick_random()
	pitch_scale = randf_range(place_pich_range.x, place_pich_range.y)
	global_position = pos
	play()
