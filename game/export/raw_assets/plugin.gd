@tool
extends EditorPlugin

const RAW_EXPORTER := preload("res://export/raw_assets/raw_exporter.gd")

var _exporter: EditorExportPlugin

func _enter_tree() -> void:
	_exporter = RAW_EXPORTER.new()
	add_export_plugin(_exporter)

func _exit_tree() -> void:
	remove_export_plugin(_exporter)
	_exporter = null
