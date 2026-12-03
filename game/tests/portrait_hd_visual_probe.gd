extends Control
## 生成带对白头像的实机尺寸截图；用于人工复核 4× 头像在真实 UI 中的效果。

const DIALOGUE := preload("res://features/ui/DialogueBox.tscn")

func _ready() -> void:
	var dialogue := DIALOGUE.instantiate()
	add_child(dialogue)
	var entity_id := int(GameData.warpc(1).get("entity_link", -1))
	dialogue.show_line("曹操", "天下大势，分久必合，合久必分。", entity_id)
	dialogue._text_label.visible_characters = -1
	dialogue._typing = false
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var path := OS.get_environment("SANGUO_PORTRAIT_HD_SHOT")
	if not path.is_empty():
		var image := get_viewport().get_texture().get_image()
		if image != null and image.save_png(path) == OK:
			print("PORTRAIT_HD_SHOT ", path, " ", image.get_size())
		else:
			push_error("PORTRAIT_HD_SHOT failed " + path)
	get_tree().quit()
