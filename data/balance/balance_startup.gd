extends Control

const Balance = preload("res://data/balance/balance_data_service.gd")

func _ready() -> void:
	if Balance.prepare_runtime():
		Balance.lock_runtime()
		get_tree().change_scene_to_file.call_deferred("res://scenes/survival_campaign.tscn")
		return
	var message := Label.new()
	message.text = "数值配置加载失败\n" + Balance.error_message + "\n请修正配置并重新启动。存档保持原样。"
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	message.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	message.offset_left = 32
	message.offset_top = 32
	message.offset_right = -32
	add_child(message)
