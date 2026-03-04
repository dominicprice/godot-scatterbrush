@tool
class_name ScatterBrushDock
extends ScrollContainer

@onready var load_button: Button = %LoadButton
@onready var save_button: Button = %SaveButton

@onready var parent_node_input: NodeSelector = %ParentNodeInput
@onready var group_name_input: LineEdit = %GroupNameInput
@onready var brush_shape_input: OptionButton = %BrushShapeInput
@onready var brush_size_input: SpinBox = %BrushSizeInput
@onready var resources_container: GridContainer = %ResourcesContainer
@onready var add_resource_button: Button = %AddResourceButton
@onready var max_items_input: SpinBox = %MaxItemsInput
@onready var max_ms_input: SpinBox = %MaxMsInput
@onready var max_attempts_input: SpinBox = %MaxAttemptsInput
@onready var distance_mode_input: OptionButton = %DistanceModeInput

var resource_pickers: Dictionary[int, ResourcePicker] = { }

signal load_preset()
signal save_preset()
signal parent_node_changed(node_path: NodePath)
signal group_name_changed(v: String)
signal brush_shape_changed(v: ScatterBrushCommon.BrushShape)
signal brush_size_changed(v: float)
signal resource_changed(id: int, resource: PackedScene, enabled: bool, weight: float, radius: float)
signal resource_added(id: int)
signal resource_removed(id: int)
signal max_items_changed(v: int)
signal max_ms_changed(v: int)
signal max_attempts_changed(v: int)
signal distance_mode_changed(v: ScatterBrushCommon.DistanceMode)

####################
# ScrollContainer
#####################


func _ready() -> void:
    if not Engine.is_editor_hint():
        return

    load_button.pressed.connect(_on_load_preset)
    save_button.pressed.connect(_on_save_preset)
    parent_node_input.node_selected.connect(_on_parent_node_changed)
    group_name_input.text_changed.connect(_on_group_name_changed)
    brush_shape_input.item_selected.connect(_on_brush_shape_changed)
    brush_size_input.value_changed.connect(_on_brush_size_changed)
    add_resource_button.pressed.connect(_on_resource_added)
    max_items_input.value_changed.connect(_on_max_items_changed)
    max_ms_input.value_changed.connect(_on_max_ms_changed)
    max_attempts_input.value_changed.connect(_on_max_attempts_changed)
    distance_mode_input.item_selected.connect(_on_distance_mode_changed)

####################
# Signal handlers
#####################


func _on_load_preset() -> void:
    load_preset.emit()


func _on_save_preset() -> void:
    save_preset.emit()


func _on_parent_node_changed(node_path: NodePath) -> void:
    parent_node_changed.emit(node_path)


func _on_group_name_changed(name: String) -> void:
    group_name_changed.emit(name)


func _on_brush_shape_changed(index: int) -> void:
    brush_shape_changed.emit(index)


func _on_brush_size_changed(v: float) -> void:
    brush_size_changed.emit(v)


func _on_resource_added() -> void:
    var id = randi()
    add_resource_picker(id, null, true, 100, 32)
    resource_added.emit(id)


func _on_max_items_changed(v: float) -> void:
    max_items_changed.emit(floori(v))


func _on_max_ms_changed(v: float) -> void:
    max_ms_changed.emit(floori(v * 1000))


func _on_max_attempts_changed(v: float) -> void:
    max_attempts_changed.emit(roundi(v))


func _on_distance_mode_changed(index: int) -> void:
    distance_mode_changed.emit(index)


func _on_resource_changed(id: int) -> void:
    var rp: ResourcePicker = resource_pickers[id]
    resource_changed.emit(
        id,
        rp.get_resource(),
        rp.get_enabled(),
        rp.get_weight(),
        rp.get_radius(),
    )


func _on_resource_removed(id: int) -> void:
    var container = resource_pickers[id]
    container.queue_free()
    resource_pickers.erase(id)
    resource_removed.emit(id)

####################
# Public methods
#####################


func add_resource_picker(id: int, resource: PackedScene, enabled: bool, weight: float, radius: float) -> void:
    var rp: ResourcePicker = ResourcePicker.new(resources_container, id, resource, enabled, weight, radius, _on_resource_changed, _on_resource_removed)
    resource_pickers[id] = rp


func clear_resource_pickers() -> void:
    for id in resource_pickers:
        var rp = resource_pickers[id]
        rp.queue_free()
    resource_pickers.clear()

####################
# Utils
#####################


class ResourcePicker:
    var enabled_input: CheckBox
    var resource_input: EditorResourcePicker
    var weight_input: SpinBox
    var radius_input: SpinBox
    var remove_button: Button


    func queue_free() -> void:
        self.enabled_input.queue_free()
        self.resource_input.queue_free()
        self.weight_input.queue_free()
        self.radius_input.queue_free()
        self.remove_button.queue_free()


    func get_enabled() -> bool:
        return self.enabled_input.button_pressed


    func get_resource() -> PackedScene:
        var r := self.resource_input.edited_resource
        return r as PackedScene


    func get_weight() -> float:
        return self.weight_input.value


    func get_radius() -> float:
        return self.radius_input.value


    func _init(parent: Control, id: int, resource: PackedScene, enabled: bool, weight: float, radius: float, on_changed: Callable, on_removed: Callable):
        enabled_input = CheckBox.new()
        enabled_input.name = "ResourceEnabled"
        enabled_input.button_pressed = enabled
        enabled_input.pressed.connect(func(): on_changed.call(id))
        parent.add_child(enabled_input)

        resource_input = EditorResourcePicker.new()
        resource_input.name = "ResourceValue"
        resource_input.base_type = "PackedScene"
        resource_input.edited_resource = resource
        resource_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        resource_input.resource_changed.connect(func(_r): on_changed.call(id))
        parent.add_child(resource_input)

        weight_input = SpinBox.new()
        weight_input.name = "ResourceWeight"
        weight_input.value = weight
        weight_input.min_value = 0
        weight_input.max_value = 100
        weight_input.step = 1
        weight_input.rounded = true
        weight_input.value_changed.connect(func(_v): on_changed.call(id))
        parent.add_child(weight_input)

        radius_input = SpinBox.new()
        radius_input.name = "ResourceRadius"
        radius_input.value = radius
        radius_input.min_value = 0
        radius_input.max_value = 1000
        radius_input.step = 1
        radius_input.rounded = true
        radius_input.value_changed.connect(func(_v): on_changed.call(id))
        parent.add_child(radius_input)

        remove_button = Button.new()
        remove_button.text = "Remove"
        remove_button.pressed.connect(func(): on_removed.call(id))
        parent.add_child(remove_button)
