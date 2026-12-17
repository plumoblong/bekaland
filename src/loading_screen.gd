extends CanvasLayer
class_name LoadingScreen

@export var textures : Array[Texture2D]

@onready var loading_texture : TextureRect = $Control/Control/Texture
@onready var header_text : Label = $Control/Control/Text
@onready var background_texture : TextureRect = $Control/Background

func _ready() -> void:
	dectivate()

func _set_background() -> void:
	var t : Texture2D = null if _F.screenshot_textures.is_empty() else _F.screenshot_textures.pick_random()
	if t == null:
		background_texture.hide()
		return
	background_texture.texture = t

func activate(text : String = "Loading...") -> void:
	loading_texture.texture = textures.pick_random()
	header_text.text = text
	_set_background()
	show()

func dectivate() -> void:
	hide()
