extends SceneTree


func _initialize() -> void:
	print("USERDIR ", ProjectSettings.globalize_path("user://"))
	print("APPDATA ", OS.get_environment("APPDATA"))
	print("LOCALAPPDATA ", OS.get_environment("LOCALAPPDATA"))
	print("TEMP ", OS.get_environment("TEMP"))
	quit(0)
