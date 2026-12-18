extends Control

const FONT_REGULAR = preload("res://assets/ui/NotoNaskhArabic-Regular.ttf")
const FONT_BOLD = preload("res://assets/ui/NotoNaskhArabic-Bold.ttf")

var cooldown_source: Object
var cooldown_property := ""
var cooldown_duration := 1.0
var accent := Color("#d4a05f")
var tile_background: Panel
var cooldown_cover: ColorRect
var key_label: Label
var action_label: Label
var timer_label: Label
var icon_texture: Texture2D
var icon_view: TextureRect

func configure(source: Object, property_name: String, duration: float, key_text: String, action_text: String, tint: Color, icon: Texture2D = null) -> void:
    cooldown_source = source
    cooldown_property = property_name
    cooldown_duration = maxf(duration, 0.01)
    accent = tint
    icon_texture = icon
    custom_minimum_size = Vector2(96.0, 60.0)
    size = custom_minimum_size
    _build_contents(key_text, action_text)

func _build_contents(key_text: String, action_text: String) -> void:
    tile_background = Panel.new()
    tile_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    tile_background.add_theme_stylebox_override("panel", _style(Color(0.075, 0.085, 0.11, 0.94), Color(accent.r, accent.g, accent.b, 0.62)))
    add_child(tile_background)

    if icon_texture != null:
        icon_view = TextureRect.new()
        icon_view.texture = icon_texture
        icon_view.position = Vector2(33.0, 3.0)
        icon_view.size = Vector2(30.0, 30.0)
        icon_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
        icon_view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
        icon_view.modulate = Color(1.12, 1.06, 0.94, 1.0)
        icon_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(icon_view)

    key_label = _label(key_text, 17, accent, true)
    key_label.position = Vector2(3.0, 2.0)
    key_label.size = Vector2(30.0, 24.0)
    key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
    add_child(key_label)

    action_label = _label(action_text, 14, Color("#f0ece5"), false)
    action_label.position = Vector2(3.0, 37.0)
    action_label.size = Vector2(90.0, 19.0)
    action_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    add_child(action_label)

    cooldown_cover = ColorRect.new()
    cooldown_cover.color = Color(0.01, 0.014, 0.022, 0.78)
    cooldown_cover.position = Vector2.ZERO
    cooldown_cover.size = size
    cooldown_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
    cooldown_cover.visible = false
    add_child(cooldown_cover)

    timer_label = _label("", 17, Color("#fff4dc"), true)
    timer_label.position = Vector2(4.0, 20.0)
    timer_label.size = Vector2(88.0, 22.0)
    timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    timer_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    timer_label.visible = false
    add_child(timer_label)

func _process(_delta: float) -> void:
    if cooldown_source == null or not is_instance_valid(cooldown_source) or cooldown_property.is_empty():
        cooldown_cover.visible = false
        timer_label.visible = false
        action_label.visible = true
        return
    var remaining := maxf(0.0, float(cooldown_source.get(cooldown_property)))
    var active := remaining > 0.025
    cooldown_cover.visible = active
    timer_label.visible = active
    action_label.visible = not active
    if active:
        cooldown_cover.size = Vector2(size.x * clampf(remaining / cooldown_duration, 0.0, 1.0), size.y)
        timer_label.text = "%.1fs" % remaining

func _label(text_value: String, font_size: int, color: Color, bold: bool) -> Label:
    var label := Label.new()
    label.text = text_value
    label.add_theme_font_override("font", FONT_BOLD if bold else FONT_REGULAR)
    label.add_theme_font_size_override("font_size", font_size)
    label.add_theme_color_override("font_color", color)
    label.add_theme_color_override("font_shadow_color", Color(0.01, 0.015, 0.025, 0.8))
    label.add_theme_constant_override("shadow_offset_x", 1)
    label.add_theme_constant_override("shadow_offset_y", 1)
    label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    return label

func _style(background: Color, border: Color) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = background
    style.border_color = border
    style.set_border_width_all(1)
    style.set_corner_radius_all(7)
    return style
