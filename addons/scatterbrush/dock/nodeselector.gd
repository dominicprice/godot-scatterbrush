@tool
class_name NodeSelector
extends LineEdit

var node_path: NodePath = NodePath()
signal node_selected(node_path: NodePath)


func _can_drop_data(_pos: Vector2, data) -> bool:
    if typeof(data) != TYPE_DICTIONARY:
        return false
    if not data.has("nodes"):
        return false
    if len(data["nodes"]) != 1:
        return false
    return true


func _drop_data(_pos: Vector2, data) -> void:
    var nodes: Array = data["nodes"]
    if nodes.is_empty():
        return
    node_path = nodes[0]
    node_selected.emit(nodes[0])
