extends CanvasLayer
class_name LoadingScreen

@export var textures : Array[Texture2D]

@onready var loading_texture : TextureRect = $Control/Control/Texture
@onready var header_text : Label = $Control/Control/Text
@onready var background_texture : ScreenshotImage = $Control/ScreenshotImage

func _ready() -> void:
	dectivate()

func activate(text : String = "Loading...") -> void:
	loading_texture.texture = textures.pick_random()
	header_text.text = text
	background_texture.refresh_screenshot()
	show()

func dectivate() -> void:
	hide()
