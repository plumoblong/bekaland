extends TextureRect
class_name ScreenshotImage

@export var fallback : Texture2D = preload("res://images/test.png")

signal screenshot_refreshed 

func refresh_screenshot() -> void:
	var t : Texture2D = fallback if _F.screenshot_textures.is_empty() else _F.screenshot_textures.pick_random()
	if t == null:
		hide()
		screenshot_refreshed.emit()
		return
	texture = t
	show()
	screenshot_refreshed.emit()
