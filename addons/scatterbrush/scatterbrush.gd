@tool
class_name ScatterBrush
extends EditorPlugin

enum StrokeMode {
    Inactive,
    Paint,
    Erase,
}

const RadiusMetaKey: String = "scatterbrush_radius"

var dock_scene = preload("res://addons/scatterbrush/dock/dock.tscn")
var dock: ScatterBrushDock
var file_dialog: EditorFileDialog

# state
var stroke_mode: StrokeMode = StrokeMode.Inactive
var preview_point: Vector2 = Vector2(0, 0)
var rng: RandomNumberGenerator
var poisson_disc: ScatterBrushPoissonDisc

# configuration
var parent_node_path: NodePath = NodePath()
var group_name: String
var brush_shape: ScatterBrushCommon.BrushShape = 0
var brush_size: float = 100
var resources: Dictionary[int, PaintResource] = { }
var max_items: int = 0
var max_ms: int = 200
var max_attempts: int = 30
var distance_mode: ScatterBrushCommon.DistanceMode = 0

var generated: Dictionary[int, int] = { }

####################
# EditorPlugin
#####################


func _enter_tree() -> void:
    # set up the editor UI element
    dock = dock_scene.instantiate()
    add_control_to_bottom_panel(dock, "Scene Painter")

    # set up the file dialog
    file_dialog = EditorFileDialog.new()
    file_dialog.access = EditorFileDialog.ACCESS_RESOURCES
    file_dialog.add_filter("*.tres ; Scatter Brush Preset")
    file_dialog.file_selected.connect(_on_file_selected)
    add_child(file_dialog)

    # connect signals
    dock.load_preset.connect(_on_load_preset)
    dock.save_preset.connect(_on_save_preset)
    dock.parent_node_changed.connect(_on_parent_node_changed)
    dock.group_name_changed.connect(_on_group_name_changed)
    dock.brush_shape_changed.connect(_on_brush_shape_changed)
    dock.brush_size_changed.connect(_on_brush_size_changed)
    dock.resource_changed.connect(_on_resource_changed)
    dock.resource_added.connect(_on_resource_added)
    dock.resource_removed.connect(_on_resource_removed)
    dock.max_items_changed.connect(_on_max_items_changed)
    dock.max_ms_changed.connect(_on_max_ms_changed)
    dock.max_attempts_changed.connect(_on_max_attempts_changed)
    dock.distance_mode_changed.connect(_on_distance_mode_changed)

    # set initial values
    rng = RandomNumberGenerator.new()
    rng.randomize()
    var id := randi()
    dock.add_resource_picker(id, null, true, 100, 32)
    resources[id] = PaintResource.new(null, true, 100, 32)


func _exit_tree() -> void:
    remove_control_from_bottom_panel(dock)
    dock.queue_free()


func _handles(object: Object) -> bool:
    if not _is_active():
        return false
    var root := get_editor_interface().get_edited_scene_root()
    return object == root


func _edit(object: Object) -> void:
    if not _is_active():
        return
    if stroke_mode == StrokeMode.Inactive:
        return

    var root = get_editor_interface().get_edited_scene_root()
    if object != root:
        get_editor_interface().edit_node(root)
    _ensure_focus()


func _forward_canvas_gui_input(event: InputEvent) -> bool:
    if not _is_active():
        return false

    # always update the brush position
    if _is_mouse_move(event):
        preview_point = _screen_to_world(event.position)
        update_overlays()

    if stroke_mode == StrokeMode.Paint:
        if _is_mouse_release(event):
            _end_stroke()
            return true
        elif _is_mouse_move(event):
            _stroke()
            return true
    elif stroke_mode == StrokeMode.Erase:
        if _is_mouse_release(event):
            _end_erase()
            return true
        elif _is_mouse_move(event):
            _erase()
            return true
    else:
        if _is_mouse_press(event):
            if event.ctrl_pressed:
                _start_erase()
            else:
                _start_stroke()
            return true
    return false


func _forward_canvas_draw_over_viewport(overlay: Control) -> void:
    if not _is_active():
        return

    var color: Color
    if Input.is_key_pressed(KEY_CTRL):
        color = Color(1, 0.3, 0.3, 0.4)
    else:
        color = Color(0.3, 0.3, 1, 0.4)

    var vp := get_editor_interface().get_editor_viewport_2d()
    var xform := vp.get_final_transform()
    var origin := xform * preview_point
    var radius := xform.get_scale().x * brush_size / 2

    match brush_shape:
        ScatterBrushCommon.BrushShape.Circle:
            overlay.draw_circle(origin, radius, color)
        ScatterBrushCommon.BrushShape.Square:
            var rect := Rect2(
                Vector2(origin.x - radius, origin.y - radius),
                Vector2(radius * 2, radius * 2),
            )
            overlay.draw_rect(rect, color, true)

    var err := _can_stroke()
    if err != "":
        var font := overlay.get_theme_default_font()
        var font_size := overlay.get_theme_default_font_size()
        overlay.draw_multiline_string(
            font,
            origin + Vector2(16, -16),
            "Cannot paint: " + err,
            HORIZONTAL_ALIGNMENT_LEFT,
            300,
            font_size * 0.7,
            -1,
            Color(1, 0.8, 0.8, 1),
        )

####################
# Signal handlers
#####################


func _on_load_preset() -> void:
    file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
    file_dialog.title = "Load Scatter Brush Preset"
    file_dialog.popup_centered_ratio()


func _on_save_preset() -> void:
    file_dialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
    file_dialog.title = "Save Scatter Brush Preset"
    file_dialog.popup_centered_ratio()


func _on_file_selected(path: String) -> void:
    match file_dialog.file_mode:
        EditorFileDialog.FILE_MODE_OPEN_FILE:
            load_preset(path)
        EditorFileDialog.FILE_MODE_SAVE_FILE:
            save_preset(path)


func _on_parent_node_changed(node_path: NodePath) -> void:
    parent_node_path = node_path
    var root: Node = get_editor_interface().get_edited_scene_root()
    var node: Node = root.get_node(node_path)
    var rel_name = root.name + "/" + str(root.get_path_to(node))
    dock.parent_node_input.text = rel_name


func _on_group_name_changed(v: String) -> void:
    group_name = v


func _on_brush_shape_changed(v: ScatterBrushCommon.BrushShape) -> void:
    brush_shape = v


func _on_brush_size_changed(v: float) -> void:
    brush_size = v


func _on_resource_changed(id: int, resource: PackedScene, enabled: bool, weight: float, radius: float) -> void:
    var r = resources[id]
    r.resource = resource
    r.enabled = enabled
    r.weight = roundi(weight)
    r.radius = radius


func _on_resource_added(id: int) -> void:
    resources[id] = PaintResource.new(null, true, 100, 32)


func _on_resource_removed(id: int) -> void:
    resources.erase(id)


func _on_max_items_changed(v: int) -> void:
    max_items = v


func _on_max_ms_changed(v: int) -> void:
    max_ms = v


func _on_max_attempts_changed(v: int) -> void:
    max_attempts = v


func _on_distance_mode_changed(v: ScatterBrushCommon.DistanceMode):
    distance_mode = v

####################
# Utils
#####################


func _is_active() -> bool:
    return dock and dock.is_visible_in_tree()


class PaintResource:
    var resource: PackedScene
    var enabled: bool
    var weight: float
    var radius: float


    func _init(resource: PackedScene, enabled: bool, weight: float, radius: float) -> void:
        self.resource = resource
        self.enabled = enabled
        self.weight = weight
        self.radius = radius


func _start_stroke() -> void:
    var err: String = _can_stroke()
    if err != "":
        printerr("can't begin stroke: ", err)
        return

    # enumerate all resources
    generated = { }
    var elements: Dictionary[int, ScatterBrushPoissonDisc.PDResource] = { }
    for id in resources:
        generated[id] = 0
        var resource := resources[id]
        if not resource.enabled:
            continue
        var e := ScatterBrushPoissonDisc.PDResource.new(
            resource.radius,
            resource.weight,
        )
        elements[id] = e

    # enumerate all existing points
    var points: Array[ScatterBrushPoissonDisc.Point] = []
    if group_name != "":
        var root := get_editor_interface().get_edited_scene_root()
        var nodes := root.get_tree().get_nodes_in_group(group_name)
        for node in nodes:
            if node is Node2D:
                var r: float = node.get_meta(RadiusMetaKey, 0.)
                if not is_zero_approx(r):
                    var point := ScatterBrushPoissonDisc.Point.new(
                        node.global_position,
                        r,
                    )
                    points.append(point)

    # generate a distance function
    var distance_fn: Callable
    match distance_mode:
        ScatterBrushCommon.DistanceMode.Minimum:
            distance_fn = func(d2: float, r: float, s: float) -> bool:
                return d2 < min(r * r, s * s)
        ScatterBrushCommon.DistanceMode.Maximum:
            distance_fn = func(d2: float, r: float, s: float) -> bool:
                return d2 < max(r * r, s * s)
        ScatterBrushCommon.DistanceMode.Mean:
            distance_fn = func(d2: float, r: float, s: float) -> bool:
                return d2 < (r + s) * (r + s) / 2

    # initialise the poisson disc generator
    poisson_disc = ScatterBrushPoissonDisc.new(
        elements,
        points,
        distance_fn,
        max_attempts,
        max_ms,
        max_items,
        rng,
    )

    stroke_mode = StrokeMode.Paint

    # make the action undoable by creating an undo action
    var ur := get_undo_redo()
    ur.create_action("Paint scene")

    # perform an initial stroke
    _stroke()


func _stroke() -> void:
    # create the brush
    var shape: ScatterBrushShape = _create_brush()
    if shape == null:
        printerr("invalid brush shape")
        return

    # get the root of the current scene and the parent node
    var root = get_editor_interface().get_edited_scene_root()
    var parent = root.get_node(parent_node_path)

    # create children nodes
    var ur := get_undo_redo()
    var points: = poisson_disc.generate(shape)
    for type in points:
        var resource := resources[type]
        generated[type] += len(points[type])
        for point in points[type]:
            # add node
            var node: Node = resource.resource.instantiate()
            node.global_position = point
            node.add_to_group(group_name, true)
            node.set_meta(RadiusMetaKey, resource.radius)
            parent.add_child(node, true)
            node.set_owner(root)
            # add to undo/redo
            ur.add_do_method(node, "add_to_group", group_name, true)
            ur.add_do_method(node, "set_meta", RadiusMetaKey, resource.radius)
            ur.add_do_method(parent, "add_child", node, true)
            ur.add_do_method(node, "set_owner", root)
            ur.add_undo_method(parent, "remove_child", node)


func _end_stroke() -> void:
    # end stroke
    stroke_mode = StrokeMode.Inactive
    var ur := get_undo_redo()
    ur.commit_action(false)

    # print summary
    var summaries: PackedStringArray = []
    var total: int = 0
    for v in generated.values():
        total += v
    for id in generated:
        var path := resources[id].resource.resource_path.get_file()
        var n := generated[id]
        var p := 0
        if total > 0:
            p = roundi((100 * n) / total)
        summaries.append("%d x %s (%d%%)" % [n, path, p])
    prints("generated", ", ".join(summaries))


func _create_brush() -> ScatterBrushShape:
    var r: float = brush_size / 2
    match brush_shape:
        ScatterBrushCommon.BrushShape.Circle:
            return ScatterBrushShape.Circle.new(preview_point, r)
        ScatterBrushCommon.BrushShape.Square:
            return ScatterBrushShape.Rectangle.new(
                Vector2(preview_point.x - r, preview_point.y - r),
                Vector2(preview_point.x + r, preview_point.y + r),
            )
    return null


func _start_erase() -> void:
    stroke_mode = StrokeMode.Erase

    # make the action undoable by creating an undo action
    var ur := get_undo_redo()
    ur.create_action("Erase scene objects")

    # perform an initial erase at the clicked position
    _erase()


func _erase() -> void:
    var shape := _create_brush()
    if shape == null:
        printerr("invalid brush shape")
        return

    var ur := get_undo_redo()
    var root := get_editor_interface().get_edited_scene_root()
    for node in root.get_tree().get_nodes_in_group(group_name):
        var node2d := node as Node2D
        if node2d == null:
            continue

        var pos := node2d.global_position
        if shape.contains(pos):
            # remove immediately
            var parent := node.get_parent()
            parent.remove_child(node)

            # undo support
            ur.add_do_method(parent, "remove_child", node)
            ur.add_undo_method(parent, "add_child", node)
            ur.add_undo_method(node, "set_owner", root)

    ur.commit_action()


func _end_erase() -> void:
    # end the eraser
    stroke_mode = StrokeMode.Inactive
    var ur := get_undo_redo()
    ur.commit_action(false)


func _ensure_focus_inner() -> void:
    if is_instance_valid(dock):
        make_bottom_panel_item_visible(dock)


func _ensure_focus() -> void:
    pass
    # call_deferred("_ensure_focus_inner")


func _is_mouse_press(event: InputEvent) -> bool:
    return event is InputEventMouseButton and event.is_pressed()


func _is_mouse_release(event: InputEvent) -> bool:
    return event is InputEventMouseButton and not event.is_pressed()


func _is_mouse_move(event: InputEvent) -> bool:
    return event is InputEventMouseMotion


func _screen_to_world(v: Vector2) -> Vector2:
    var vp = get_editor_interface().get_editor_viewport_2d()
    return vp.get_final_transform().affine_inverse() * v


func _can_stroke() -> String:
    if parent_node_path.is_empty():
        return "no parent node selected"
    if group_name == "":
        return "group name is empty"
    if brush_size < 1:
        return "brush size is too small"
    if max_attempts < 1:
        return "max attempts is too small"

    var total_weight: float = 0
    for id in resources:
        var resource := resources[id]
        if resource.enabled:
            if resource.resource == null:
                return "resource has no scene attached"
            if resource.radius < 1:
                return "resource radius is too small"
            total_weight += resource.weight
    if is_zero_approx(total_weight):
        return "total weight of all enabled resources is zero"

    return ""


func save_preset(path: String):
    var preset := ScatterBrushPreset.new()

    preset.parent_node_path = parent_node_path
    preset.group_name = group_name
    preset.brush_shape = brush_shape
    preset.brush_size = brush_size
    preset.max_items = max_items
    preset.max_ms = max_ms
    preset.max_attempts = max_attempts
    preset.distance_mode = distance_mode

    preset.resources = []

    for id in resources:
        var r := resources[id]
        var pr := ScatterBrushPresetResource.new()
        pr.id = id
        pr.scene = r.resource
        pr.enabled = r.enabled
        pr.weight = r.weight
        pr.radius = r.radius
        preset.resources.append(pr)

    ResourceSaver.save(preset, path)


func load_preset(path: String):
    var preset: ScatterBrushPreset = load(path)
    if preset == null:
        printerr("Failed to load preset")
        return

    _on_parent_node_changed(preset.parent_node_path)
    _on_group_name_changed(preset.group_name)
    _on_brush_shape_changed(preset.brush_shape)
    _on_brush_size_changed(preset.brush_size)
    _on_max_items_changed(preset.max_items)
    _on_max_ms_changed(preset.max_ms)
    _on_max_attempts_changed(preset.max_attempts)
    _on_distance_mode_changed(preset.distance_mode)

    resources.clear()
    dock.clear_resource_pickers()
    for pr in preset.resources:
        _on_resource_added(pr.id)
        _on_resource_changed(pr.id, pr.scene, pr.enabled, pr.weight, pr.radius)
        dock.add_resource_picker(pr.id, pr.scene, pr.enabled, pr.weight, pr.radius)

    # update dock UI
    dock.group_name_input.text = group_name
    dock.brush_shape_input.selected = brush_shape
    dock.brush_size_input.value = brush_size
    dock.max_items_input.value = max_items
    dock.max_ms_input.value = max_ms
    dock.max_attempts_input.value = max_attempts
    dock.distance_mode_input.selected = distance_mode


func _textwrap(s: String, max_len: int) -> String:
    var words := s.split(" ", false)
    var lines: PackedStringArray = [""]
    for word in words:
        if len(lines[-1]) + len(word) + 1 > max_len:
            lines.append("")
        lines[-1] = lines[-1] + " " + word

    print(lines)
    return "\n".join(lines)
