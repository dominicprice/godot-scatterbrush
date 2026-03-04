@tool
class_name ScatterBrushPreset
extends Resource

@export var parent_node_path: NodePath
@export var group_name: String
@export var brush_shape: int
@export var brush_size: float
@export var max_items: int
@export var max_ms: int
@export var max_attempts: int
@export var distance_mode: int

@export var resources: Array[ScatterBrushPresetResource]
