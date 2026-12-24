extends PanelContainer

const FONT_REGULAR: Font = preload("res://assets/ui/NotoNaskhArabic-Regular.ttf")
const FONT_BOLD: Font = preload("res://assets/ui/NotoNaskhArabic-Bold.ttf")

var game_manager: Node
var arrow_label: Label
var destination_label: Label

func _ready() -> void:
    name = "ObjectiveCompass"
    custom_minimum_size = Vector2(360.0, 58.0)
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    _build_compass_ui()

func configure(manager: Node) -> void:
    game_manager = manager

func _build_compass_ui() -> void:
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.035, 0.05, 0.085, 0.9)
    style.border_color = Color(0.38, 0.72, 0.73, 0.76)
    style.set_border_width_all(1)
    style.set_corner_radius_all(10)
    style.content_margin_left = 12.0
    style.content_margin_right = 12.0
    style.content_margin_top = 5.0
    style.content_margin_bottom = 5.0
    add_theme_stylebox_override("panel", style)

    var row := HBoxContainer.new()
    row.alignment = BoxContainer.ALIGNMENT_CENTER
    row.add_theme_constant_override("separation", 10)
    add_child(row)

    arrow_label = Label.new()
    arrow_label.name = "ObjectiveDirectionArrow"
    arrow_label.text = "▲"
    arrow_label.custom_minimum_size = Vector2(40.0, 40.0)
    arrow_label.pivot_offset = Vector2(20.0, 20.0)
    arrow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    arrow_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    arrow_label.add_theme_font_override("font", FONT_BOLD)
    arrow_label.add_theme_font_size_override("font_size", 30)
    arrow_label.add_theme_color_override("font_color", Color("#73d2d4"))
    row.add_child(arrow_label)

    destination_label = Label.new()
    destination_label.name = "ObjectiveDestinationText"
    destination_label.text = "الهدف التالي"
    destination_label.custom_minimum_size = Vector2(276.0, 40.0)
    destination_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    destination_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    destination_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    destination_label.add_theme_font_override("font", FONT_BOLD)
    destination_label.add_theme_font_size_override("font_size", 18)
    destination_label.add_theme_color_override("font_color", Color("#f0e7d3"))
    row.add_child(destination_label)

func _process(_delta: float) -> void:
    if game_manager == null or not bool(game_manager.get("game_started")):
        visible = false
        return
    var waypoint := game_manager.call("get_next_objective_waypoint") as Node3D
    if waypoint == null or not is_instance_valid(waypoint) or waypoint.is_queued_for_deletion():
        visible = false
        return
    var player := game_manager.get("player") as Node3D
    if player == null or not is_instance_valid(player):
        visible = false
        return

    var offset := waypoint.global_position - player.global_position
    offset.y = 0.0
    var distance := offset.length()
    var objective_name := str(game_manager.call("get_next_objective_label"))
    destination_label.text = "%s  •  %d م" % [objective_name, roundi(distance)]

    var camera := game_manager.get("camera") as Camera3D
    if camera != null and distance > 0.001:
        var forward := -camera.global_transform.basis.z
        var right := camera.global_transform.basis.x
        forward.y = 0.0
        right.y = 0.0
        if forward.length_squared() > 0.001 and right.length_squared() > 0.001:
            forward = forward.normalized()
            right = right.normalized()
            arrow_label.rotation = -atan2(offset.dot(right), offset.dot(forward))
    elif distance <= 0.001:
        arrow_label.rotation = 0.0
    visible = true
