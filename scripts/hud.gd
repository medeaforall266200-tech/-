extends CanvasLayer

const FONT_REGULAR = preload("res://assets/ui/NotoNaskhArabic-Regular.ttf")
const FONT_BOLD = preload("res://assets/ui/NotoNaskhArabic-Bold.ttf")
const PLAYER_SCRIPT = preload("res://scripts/player.gd")
const ALLY_GUARDIAN_SCRIPT = preload("res://scripts/ally_guardian.gd")
const COOLDOWN_TILE_SCRIPT = preload("res://scripts/cooldown_tile.gd")
const OBJECTIVE_COMPASS_SCRIPT = preload("res://scripts/objective_compass.gd")
const ICON_ATTACK = preload("res://assets/egypt_art/icons/basic_attack.png")
const ICON_Q = preload("res://assets/egypt_art/icons/q_blade.png")
const ICON_W = preload("res://assets/egypt_art/icons/w_shield.png")
const ICON_E = preload("res://assets/egypt_art/icons/e_dash.png")
const ICON_R = preload("res://assets/egypt_art/icons/r_storm.png")
const ICON_T = preload("res://assets/egypt_art/icons/t_squad.png")
const PLAYER_DAMAGE_VIGNETTE_SHADER = preload("res://assets/shaders/player_damage_vignette.gdshader")
const GOLD := Color("#e6bf7b")
const TEXT_MAIN := Color("#f3eee3")
const TEXT_MUTED := Color("#b7bbc6")
const PANEL_COLOR := Color(0.045, 0.065, 0.105, 0.91)
const PANEL_BORDER := Color(0.73, 0.49, 0.27, 0.72)
const DAMAGE_VIGNETTE_DURATION := 0.52

var game_manager: Node
var root: Control
var title_overlay: Control
var continue_button: Button
var hud_overlay: Control
var damage_vignette: ColorRect
var damage_vignette_strength := 0.0
var damage_vignette_remaining := 0.0
var pause_overlay: Control
var victory_overlay: Control
var health_bar: ProgressBar
var health_text: Label
var target_panel: PanelContainer
var target_name_label: Label
var target_health_bar: ProgressBar
var target_health_text: Label
var target_range_label: Label
var target_status_label: Label
var squad_status_label: Label
var guardian_health_bars: Array[ProgressBar] = []
var guardian_health_values: Array[Label] = []
var objective_label: Label
var objective_progress: Label
var shrine_hint_label: Label
var boss_panel: PanelContainer
var boss_bar: ProgressBar
var boss_armor_bar: ProgressBar
var boss_armor_label: Label
var objective_compass: Control
var keybind_panel: PanelContainer
var keybind_toggle: Button
var keybind_content: Label
var toast_panel: PanelContainer
var toast_label: Label
var toast_time := 0.0

func _ready() -> void:
    process_mode = Node.PROCESS_MODE_ALWAYS
    set_process(true)

func setup(manager: Node) -> void:
    game_manager = manager
    root = Control.new()
    root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(root)
    _build_title_screen()
    _build_hud()
    _build_pause_screen()
    _build_victory_screen()
    show_title()

func _process(delta: float) -> void:
    _update_damage_vignette(delta)
    if toast_time > 0.0:
        toast_time -= delta
        if toast_time <= 0.0 and toast_panel != null:
            toast_panel.visible = false
    if game_manager == null or health_bar == null:
        return
    if game_manager.player != null:
        health_bar.value = game_manager.player.health
        health_text.text = "%d / %d" % [int(game_manager.player.health), int(game_manager.player.max_health)]
        set_target_enemy(game_manager.player.selected_enemy)
    if squad_status_label != null:
        squad_status_label.text = "حرس سِخت: %d حي • %d ساقط • الأمر: %s" % [game_manager.companions.size(), game_manager.get_fallen_companion_count(), game_manager.get_squad_order_label()]
    _update_guardian_health_display()
    if objective_label != null:
        if game_manager.quest_complete:
            objective_label.text = "اكتمل فصل المقدمة"
            objective_progress.text = "انفتح الطريق إلى السهوب القرمزية.\nشظايا الرماد: %d" % game_manager.ash_shard_count
        elif game_manager.kill_count < 3:
            objective_label.text = "اكشف خيانة قائد البوابة"
            objective_progress.text = "حراس الرماد المهزومون: %d من 3\nشظايا الرماد: %d" % [game_manager.kill_count, game_manager.ash_shard_count]
        elif not game_manager.boss_defeated:
            objective_label.text = "واجه كاسر الختم عند البوابة"
            objective_progress.text = "اكسر درعه ثم استغل نافذة stagger.\nشظايا الرماد: %d" % game_manager.ash_shard_count
        else:
            objective_label.text = "المس شظية الختم"
            objective_progress.text = "اقترب من قلب البوابة لإكمال المقدمة.\nشظايا الرماد: %d" % game_manager.ash_shard_count
    if shrine_hint_label != null:
        shrine_hint_label.text = game_manager.get_ash_shrine_hint()
        shrine_hint_label.visible = not shrine_hint_label.text.is_empty()
    if boss_panel != null and game_manager.boss_defeated:
        boss_panel.visible = false
    elif boss_panel != null and game_manager.kill_count >= 3:
        boss_panel.visible = true
        for enemy in game_manager.enemies:
            if is_instance_valid(enemy) and enemy.is_boss:
                boss_bar.value = enemy.health
                if enemy.stagger_time > 0.0:
                    boss_armor_bar.max_value = 2.2
                    boss_armor_bar.value = enemy.stagger_time
                    boss_armor_bar.modulate = Color("#f2a16b")
                    boss_armor_label.text = "الدرع مكسور  •  نافذة التعثر %.1fs" % enemy.stagger_time
                else:
                    boss_armor_bar.max_value = 100.0
                    boss_armor_bar.value = enemy.armor_gauge
                    boss_armor_bar.modulate = Color.WHITE
                    boss_armor_label.text = "درع كاسر الختم  •  %d%%" % int(enemy.armor_gauge)
                break

func set_target_enemy(target: Node3D) -> void:
    if target_panel == null:
        return
    if target == null or not is_instance_valid(target) or target.is_queued_for_deletion():
        target_panel.visible = false
        return
    var is_boss := bool(target.get("is_boss"))
    target_name_label.text = "كاسر الختم" if is_boss else "حارس الرماد"
    var maximum_health := maxf(float(target.get("max_health")), 1.0)
    var current_health := clampf(float(target.get("health")), 0.0, maximum_health)
    target_health_bar.max_value = maximum_health
    target_health_bar.value = current_health
    target_health_text.text = "%d / %d" % [int(current_health), int(maximum_health)]
    var target_player := game_manager.get("player") as Node3D if game_manager != null else null
    if target_range_label != null and target_player != null:
        var range_to_target: float = target_player.global_position.distance_to(target.global_position)
        var in_basic_attack_range: bool = range_to_target <= float(PLAYER_SCRIPT.BASIC_ATTACK_RANGE + PLAYER_SCRIPT.BASIC_ATTACK_RANGE_FLOAT_EPSILON)
        target_range_label.text = "المسافة %.1fم • الضربة الأساسية متاحة" % range_to_target if in_basic_attack_range else "المسافة %.1fم • خارج مدى الضربة" % range_to_target
        target_range_label.add_theme_color_override("font_color", Color("#a8d9a3") if in_basic_attack_range else Color("#ef988e"))
    var bleed_stacks: Variant = target.get("bleed_stacks")
    var bleed_time: Variant = target.get("bleed_time")
    if target_status_label != null:
        var has_active_bleed := bleed_stacks != null and bleed_time != null and int(bleed_stacks) > 0 and float(bleed_time) > 0.0
        target_status_label.visible = has_active_bleed
        target_status_label.text = "نزف ×%d  •  %.1fث" % [int(bleed_stacks), float(bleed_time)] if has_active_bleed else ""
    target_panel.visible = true

func _build_title_screen() -> void:
    title_overlay = Control.new()
    title_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root.add_child(title_overlay)
    var tint := ColorRect.new()
    tint.color = Color(0.025, 0.035, 0.07, 0.72)
    tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    tint.mouse_filter = Control.MOUSE_FILTER_STOP
    title_overlay.add_child(tint)

    var panel := PanelContainer.new()
    panel.position = Vector2(430.0, 45.0)
    panel.size = Vector2(740.0, 790.0)
    panel.add_theme_stylebox_override("panel", _panel_style(Color(0.035, 0.055, 0.095, 0.95), Color(0.75, 0.55, 0.32, 0.85), 18))
    title_overlay.add_child(panel)
    var margin := MarginContainer.new()
    margin.add_theme_constant_override("margin_left", 54)
    margin.add_theme_constant_override("margin_right", 54)
    margin.add_theme_constant_override("margin_top", 34)
    margin.add_theme_constant_override("margin_bottom", 34)
    panel.add_child(margin)
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 14)
    column.alignment = BoxContainer.ALIGNMENT_CENTER
    margin.add_child(column)

    var eyebrow := _make_label("حكاية أصلية من عالم الدواتي", 20, GOLD, false)
    eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    column.add_child(eyebrow)
    var title := _make_label("SHATTERED DUAT", 48, TEXT_MAIN, true)
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    column.add_child(title)
    var subtitle := _make_label("شمس الرماد", 34, GOLD, true)
    subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    column.add_child(subtitle)
    var rule := ColorRect.new()
    rule.color = Color(0.73, 0.49, 0.27, 0.75)
    rule.custom_minimum_size = Vector2(320, 2)
    rule.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    column.add_child(rule)

    var story := _make_label("خان سن-آمون ثغرة سِخت ليحصد شظايا الشمس. ابتلع كاين شظيةً في نصليه؛ فازدادت قوته، وبدأ ضغط الظل يلتهمه. اعبر أطلال البوابة واكشف سرّ الخيانة.", 22, TEXT_MAIN, false)
    story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    story.custom_minimum_size = Vector2(0, 128)
    story.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    column.add_child(story)

    var controls := _make_label("الأسهم / زر الفأرة الأيمن: حركة  •  الأيسر: هجوم\nTab الهدف التالي  •  Shift+Tab الهدف السابق\nSpace  قفزة  •  Q  الهلال  •  W  صدّ  •  E  اندفاع\nR  العاصفة  •  T  الحرس: اتبع/اثبت/اهجم؛ الهجوم يركز هدف كاين\nV  وضع القتال بالمخيم • F  تفاعل • G  إحياء • H  حفظ عند المزار", 15, TEXT_MUTED, false)
    controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    column.add_child(controls)

    var has_checkpoint := game_manager != null and bool(game_manager.call("has_checkpoint"))
    if has_checkpoint:
        continue_button = _make_button("استكمال من مزار الرماد", 23, true)
        continue_button.custom_minimum_size = Vector2(390, 60)
        continue_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
        continue_button.pressed.connect(_on_continue_pressed)
        column.add_child(continue_button)
    var start_button := _make_button("بدء رحلة جديدة" if has_checkpoint else "ابدأ الرحلة", 22 if has_checkpoint else 25, not has_checkpoint)
    start_button.custom_minimum_size = Vector2(390, 62 if has_checkpoint else 68)
    start_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    start_button.pressed.connect(_on_start_pressed)
    column.add_child(start_button)
    var note := _make_label("فصل تطويري أوفلاين — لا يحتاج اتصالاً بالإنترنت", 16, TEXT_MUTED, false)
    note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    column.add_child(note)

func _build_hud() -> void:
    hud_overlay = Control.new()
    hud_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    hud_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    root.add_child(hud_overlay)

    damage_vignette = ColorRect.new()
    damage_vignette.name = "PlayerDamageVignette"
    damage_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    damage_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var vignette_material := ShaderMaterial.new()
    vignette_material.shader = PLAYER_DAMAGE_VIGNETTE_SHADER
    vignette_material.set_shader_parameter("strength", 0.0)
    damage_vignette.material = vignette_material
    hud_overlay.add_child(damage_vignette)

    var health_panel := PanelContainer.new()
    health_panel.position = Vector2(26.0, 24.0)
    health_panel.size = Vector2(340.0, 184.0)
    health_panel.add_theme_stylebox_override("panel", _panel_style(PANEL_COLOR, PANEL_BORDER, 12))
    hud_overlay.add_child(health_panel)
    var health_column := VBoxContainer.new()
    health_column.add_theme_constant_override("separation", 4)
    health_panel.add_child(health_column)
    var hero_label := _make_label("Kain  •  نصل البوابتين", 21, GOLD, true)
    health_column.add_child(hero_label)
    health_bar = ProgressBar.new()
    health_bar.custom_minimum_size = Vector2(290, 23)
    health_bar.max_value = 100.0
    health_bar.value = 100.0
    health_bar.show_percentage = false
    health_bar.add_theme_stylebox_override("background", _panel_style(Color(0.13, 0.1, 0.12, 1.0), Color(0.25, 0.2, 0.18, 1.0), 5))
    health_bar.add_theme_stylebox_override("fill", _panel_style(Color("#a34849"), Color("#d56f61"), 5))
    health_column.add_child(health_bar)
    health_text = _make_label("100 / 100", 17, TEXT_MAIN, false)
    health_column.add_child(health_text)
    squad_status_label = _make_label("حرس سِخت: 2  •  الأمر: اتبعني", 16, TEXT_MUTED, false)
    health_column.add_child(squad_status_label)

    var guardian_health_row := HBoxContainer.new()
    guardian_health_row.name = "GuardianHealthStatus"
    guardian_health_row.add_theme_constant_override("separation", 10)
    health_column.add_child(guardian_health_row)
    for slot in range(2):
        var guardian_card := VBoxContainer.new()
        guardian_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        guardian_card.add_theme_constant_override("separation", 2)
        guardian_health_row.add_child(guardian_card)
        var guardian_heading := HBoxContainer.new()
        guardian_heading.add_theme_constant_override("separation", 4)
        guardian_card.add_child(guardian_heading)
        var guardian_name := _make_label("حارس %d" % (slot + 1), 13, TEXT_MUTED, true)
        guardian_heading.add_child(guardian_name)
        var guardian_value := _make_label("155 / 155", 12, TEXT_MAIN, false)
        guardian_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
        guardian_value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        guardian_heading.add_child(guardian_value)
        guardian_health_values.append(guardian_value)
        var guardian_bar := ProgressBar.new()
        guardian_bar.custom_minimum_size = Vector2(126.0, 8.0)
        guardian_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        guardian_bar.max_value = float(ALLY_GUARDIAN_SCRIPT.MAX_HEALTH)
        guardian_bar.value = guardian_bar.max_value
        guardian_bar.show_percentage = false
        guardian_bar.add_theme_stylebox_override("background", _panel_style(Color(0.12, 0.1, 0.12, 1.0), Color(0.24, 0.2, 0.2, 1.0), 4))
        guardian_bar.add_theme_stylebox_override("fill", _panel_style(Color("#438d9c"), Color("#67c7cf"), 4))
        guardian_card.add_child(guardian_bar)
        guardian_health_bars.append(guardian_bar)

    target_panel = PanelContainer.new()
    target_panel.name = "SelectedTargetPanel"
    target_panel.position = Vector2(26.0, 216.0)
    target_panel.size = Vector2(340.0, 132.0)
    target_panel.visible = false
    target_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.075, 0.045, 0.075, 0.93), Color("#a64d61"), 10))
    hud_overlay.add_child(target_panel)
    var target_column := VBoxContainer.new()
    target_column.add_theme_constant_override("separation", 2)
    target_panel.add_child(target_column)
    target_name_label = _make_label("حارس الرماد", 18, Color("#f0b6a8"), true)
    target_column.add_child(target_name_label)
    target_health_bar = ProgressBar.new()
    target_health_bar.custom_minimum_size = Vector2(290, 17)
    target_health_bar.max_value = 118.0
    target_health_bar.value = 118.0
    target_health_bar.show_percentage = false
    target_health_bar.add_theme_stylebox_override("background", _panel_style(Color(0.14, 0.09, 0.1, 1.0), Color(0.28, 0.15, 0.18, 1.0), 4))
    target_health_bar.add_theme_stylebox_override("fill", _panel_style(Color("#9d3554"), Color("#da6876"), 4))
    target_column.add_child(target_health_bar)
    target_health_text = _make_label("118 / 118", 14, TEXT_MAIN, false)
    target_column.add_child(target_health_text)
    target_range_label = _make_label("المسافة 0.0م • خارج مدى الضربة", 14, Color("#ef988e"), false)
    target_column.add_child(target_range_label)
    target_status_label = _make_label("", 14, Color("#e88c87"), false)
    target_status_label.visible = false
    target_column.add_child(target_status_label)

    var quest := PanelContainer.new()
    quest.position = Vector2(1174.0, 24.0)
    quest.size = Vector2(400.0, 220.0)
    quest.add_theme_stylebox_override("panel", _panel_style(PANEL_COLOR, PANEL_BORDER, 12))
    hud_overlay.add_child(quest)
    var quest_column := VBoxContainer.new()
    quest_column.add_theme_constant_override("separation", 7)
    quest.add_child(quest_column)
    var quest_heading := _make_label("الفصل الأول  •  أطلال سِخت", 21, GOLD, true)
    quest_column.add_child(quest_heading)
    objective_label = _make_label("اكشف خيانة قائد البوابة", 20, TEXT_MAIN, true)
    quest_column.add_child(objective_label)
    objective_progress = _make_label("حراس الرماد المهزومون: 0 / 3", 17, TEXT_MUTED, false)
    objective_progress.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    quest_column.add_child(objective_progress)
    shrine_hint_label = _make_label("", 15, GOLD, true)
    shrine_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    shrine_hint_label.visible = false
    quest_column.add_child(shrine_hint_label)

    boss_panel = PanelContainer.new()
    boss_panel.position = Vector2(580.0, 22.0)
    boss_panel.size = Vector2(440.0, 112.0)
    boss_panel.visible = false
    boss_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.09, 0.045, 0.075, 0.94), Color("#a64d61"), 10))
    hud_overlay.add_child(boss_panel)
    var boss_column := VBoxContainer.new()
    boss_column.add_theme_constant_override("separation", 3)
    boss_panel.add_child(boss_column)
    boss_column.add_child(_make_label("حارس أطلال سِخت  •  كاسر الختم", 18, Color("#f0b6a8"), true))
    boss_bar = ProgressBar.new()
    boss_bar.custom_minimum_size = Vector2(400, 17)
    boss_bar.max_value = 520.0
    boss_bar.value = 520.0
    boss_bar.show_percentage = false
    boss_bar.add_theme_stylebox_override("background", _panel_style(Color(0.14, 0.09, 0.1, 1.0), Color(0.28, 0.15, 0.18, 1.0), 4))
    boss_bar.add_theme_stylebox_override("fill", _panel_style(Color("#9d3554"), Color("#da6876"), 4))
    boss_column.add_child(boss_bar)
    boss_armor_label = _make_label("درع كاسر الختم  •  100%", 14, Color("#d9c4a3"), false)
    boss_column.add_child(boss_armor_label)
    boss_armor_bar = ProgressBar.new()
    boss_armor_bar.custom_minimum_size = Vector2(400, 13)
    boss_armor_bar.max_value = 100.0
    boss_armor_bar.value = 100.0
    boss_armor_bar.show_percentage = false
    boss_armor_bar.add_theme_stylebox_override("background", _panel_style(Color(0.12, 0.1, 0.1, 1.0), Color(0.28, 0.2, 0.17, 1.0), 4))
    boss_armor_bar.add_theme_stylebox_override("fill", _panel_style(Color("#a56b48"), Color("#e1a16a"), 4))
    boss_column.add_child(boss_armor_bar)

    objective_compass = OBJECTIVE_COMPASS_SCRIPT.new() as Control
    objective_compass.position = Vector2(620.0, 142.0)
    objective_compass.size = Vector2(360.0, 58.0)
    objective_compass.call("configure", game_manager)
    hud_overlay.add_child(objective_compass)

    toast_panel = PanelContainer.new()
    toast_panel.position = Vector2(445.0, 704.0)
    toast_panel.size = Vector2(710.0, 64.0)
    toast_panel.visible = false
    toast_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.035, 0.055, 0.09, 0.9), Color(0.72, 0.55, 0.35, 0.72), 9))
    hud_overlay.add_child(toast_panel)
    toast_label = _make_label("", 20, TEXT_MAIN, true)
    toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    toast_panel.add_child(toast_label)

    var skill_panel := PanelContainer.new()
    skill_panel.position = Vector2(470.0, 782.0)
    skill_panel.size = Vector2(660.0, 78.0)
    skill_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.035, 0.05, 0.085, 0.88), Color(0.54, 0.49, 0.43, 0.55), 9))
    hud_overlay.add_child(skill_panel)
    var skills := HBoxContainer.new()
    skills.alignment = BoxContainer.ALIGNMENT_CENTER
    skills.add_theme_constant_override("separation", 8)
    skill_panel.add_child(skills)
    skills.add_child(_skill_tile("زر الفأرة", "ضربة", Color("#bd8048"), game_manager.player, "attack_cooldown", 0.48, ICON_ATTACK))
    skills.add_child(_skill_tile("Q", "هلال", Color("#bf5360"), game_manager.player, "q_cooldown", 5.0, ICON_Q))
    skills.add_child(_skill_tile("W", "صدّ", Color("#d09b52"), game_manager.player, "w_cooldown", 3.6, ICON_W))
    skills.add_child(_skill_tile("E", "اندفاع", Color("#9d5d83"), game_manager.player, "e_cooldown", 5.0, ICON_E))
    skills.add_child(_skill_tile("R", "العاصفة", Color("#e17a51"), game_manager.player, "r_cooldown", 18.0, ICON_R))
    skills.add_child(_skill_tile("T", "أمر الحرس", Color("#55b9cd"), game_manager, "squad_order_cooldown", 0.45, ICON_T))

    keybind_panel = PanelContainer.new()
    keybind_panel.position = Vector2(26.0, 786.0)
    keybind_panel.size = Vector2(420.0, 42.0)
    keybind_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.035, 0.05, 0.08, 0.76), Color(0.64, 0.57, 0.49, 0.48), 9))
    hud_overlay.add_child(keybind_panel)
    keybind_toggle = Button.new()
    keybind_toggle.text = "اختصارات التحكم  +"
    keybind_toggle.position = Vector2(12.0, 6.0)
    keybind_toggle.size = Vector2(392.0, 28.0)
    keybind_toggle.add_theme_font_override("font", FONT_BOLD)
    keybind_toggle.add_theme_font_size_override("font_size", 15)
    keybind_toggle.add_theme_color_override("font_color", TEXT_MUTED)
    keybind_toggle.add_theme_stylebox_override("normal", _panel_style(Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 0.0), 6))
    keybind_toggle.add_theme_stylebox_override("hover", _panel_style(Color(0.14, 0.15, 0.17, 0.55), Color(0.0, 0.0, 0.0, 0.0), 6))
    keybind_toggle.pressed.connect(_toggle_keybind_strip)
    keybind_panel.add_child(keybind_toggle)
    keybind_content = _make_label("الأسهم / الأيمن: حركة • الأيسر: هجوم\nTab: الهدف التالي • Shift+Tab: السابق\nSpace: قفزة • Q: الهلال • W: صدّ • E: اندفاع\nR: العاصفة • T: الحرس (اتبع/اثبت/اهجم)\nV: الوضع • F: تفاعل • G: إحياء • H: حفظ عند المزار\nEsc: إيقاف مؤقت", 12, TEXT_MUTED, false)
    keybind_content.position = Vector2(16.0, 43.0)
    keybind_content.size = Vector2(388.0, 72.0)
    keybind_content.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    keybind_content.visible = false
    keybind_panel.add_child(keybind_content)

func _update_guardian_health_display() -> void:
    if game_manager == null or guardian_health_bars.is_empty() or guardian_health_values.is_empty():
        return
    var living_by_slot: Dictionary = {}
    var companions_value: Variant = game_manager.get("companions")
    if typeof(companions_value) == TYPE_ARRAY:
        for companion_value in companions_value as Array:
            var companion := companion_value as CharacterBody3D
            if companion == null or not is_instance_valid(companion) or companion.is_queued_for_deletion():
                continue
            if float(companion.get("health")) > 0.0:
                living_by_slot[int(companion.get("formation_slot"))] = companion
    var fallen_slots: Array = []
    var fallen_value: Variant = game_manager.get("fallen_companion_slots")
    if typeof(fallen_value) == TYPE_ARRAY:
        fallen_slots = fallen_value as Array
    var maximum_health := float(ALLY_GUARDIAN_SCRIPT.MAX_HEALTH)
    var slot_count := mini(guardian_health_bars.size(), guardian_health_values.size())
    for slot in range(slot_count):
        var health_bar := guardian_health_bars[slot]
        var health_value_label := guardian_health_values[slot]
        var companion := living_by_slot.get(slot) as CharacterBody3D
        health_bar.max_value = maximum_health
        if companion != null:
            var health_value := clampf(float(companion.get("health")), 0.0, maximum_health)
            health_bar.value = health_value
            health_bar.modulate = Color.WHITE
            health_value_label.text = "%d / %d" % [int(health_value), int(maximum_health)]
            health_value_label.add_theme_color_override("font_color", Color("#efb47a") if health_value <= maximum_health * 0.3 else TEXT_MAIN)
        elif fallen_slots.has(slot):
            health_bar.value = 0.0
            health_bar.modulate = Color("#98636b")
            health_value_label.text = "ساقط"
            health_value_label.add_theme_color_override("font_color", Color("#e58f8b"))
        else:
            health_bar.value = 0.0
            health_bar.modulate = Color("#777983")
            health_value_label.text = "—"
            health_value_label.add_theme_color_override("font_color", TEXT_MUTED)

func _skill_tile(key_text: String, action_text: String, tint: Color, source: Object, cooldown_property: String, cooldown_duration: float, icon: Texture2D) -> Control:
    var tile = COOLDOWN_TILE_SCRIPT.new()
    tile.configure(source, cooldown_property, cooldown_duration, key_text, action_text, tint, icon)
    return tile

func _toggle_keybind_strip() -> void:
    var expanded := not keybind_content.visible
    keybind_content.visible = expanded
    keybind_panel.position.y = 758.0 if expanded else 786.0
    keybind_panel.size.y = 122.0 if expanded else 42.0
    keybind_toggle.text = "اختصارات التحكم  −" if expanded else "اختصارات التحكم  +"

func _build_pause_screen() -> void:
    pause_overlay = Control.new()
    pause_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root.add_child(pause_overlay)
    var tint := ColorRect.new()
    tint.color = Color(0.01, 0.02, 0.04, 0.78)
    tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    tint.mouse_filter = Control.MOUSE_FILTER_STOP
    pause_overlay.add_child(tint)
    var panel := PanelContainer.new()
    panel.position = Vector2(530.0, 285.0)
    panel.size = Vector2(540.0, 330.0)
    panel.add_theme_stylebox_override("panel", _panel_style(Color(0.045, 0.065, 0.105, 0.97), PANEL_BORDER, 16))
    pause_overlay.add_child(panel)
    var column := VBoxContainer.new()
    column.alignment = BoxContainer.ALIGNMENT_CENTER
    column.add_theme_constant_override("separation", 18)
    panel.add_child(column)
    var title := _make_label("توقف مؤقت", 36, GOLD, true)
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    column.add_child(title)
    var resume := _make_button("استكمال الرحلة", 23, true)
    resume.custom_minimum_size = Vector2(340, 60)
    resume.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    resume.pressed.connect(_on_resume_pressed)
    column.add_child(resume)
    var quit := _make_button("خروج من اللعبة", 20, false)
    quit.custom_minimum_size = Vector2(340, 54)
    quit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    quit.pressed.connect(func(): get_tree().quit())
    column.add_child(quit)
    pause_overlay.visible = false

func _build_victory_screen() -> void:
    victory_overlay = Control.new()
    victory_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    root.add_child(victory_overlay)
    var tint := ColorRect.new()
    tint.color = Color(0.01, 0.025, 0.06, 0.8)
    tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    tint.mouse_filter = Control.MOUSE_FILTER_STOP
    victory_overlay.add_child(tint)
    var panel := PanelContainer.new()
    panel.position = Vector2(430.0, 235.0)
    panel.size = Vector2(740.0, 430.0)
    panel.add_theme_stylebox_override("panel", _panel_style(Color(0.035, 0.055, 0.095, 0.97), Color("#54b9b5"), 18))
    victory_overlay.add_child(panel)
    var column := VBoxContainer.new()
    column.alignment = BoxContainer.ALIGNMENT_CENTER
    column.add_theme_constant_override("separation", 18)
    panel.add_child(column)
    var title := _make_label("انفتح الطريق إلى العالمين", 38, GOLD, true)
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    column.add_child(title)
    var story := _make_label("سقط كاسر الختم، والطريق يقود إلى السهوب القرمزية. شظية الشمس في نصلي كاين تزداد نبضاً…\n\nنهاية فصل المقدمة — بقية العالم قيد التطوير", 23, TEXT_MAIN, false)
    story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
    story.custom_minimum_size = Vector2(0, 140)
    story.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    column.add_child(story)
    var exit_button := _make_button("إغلاق اللعبة", 22, true)
    exit_button.custom_minimum_size = Vector2(320, 60)
    exit_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
    exit_button.pressed.connect(func(): get_tree().quit())
    column.add_child(exit_button)
    victory_overlay.visible = false

func _make_label(value: String, font_size: int, color: Color, bold: bool) -> Label:
    var label := Label.new()
    label.text = value
    label.add_theme_font_override("font", FONT_BOLD if bold else FONT_REGULAR)
    label.add_theme_font_size_override("font_size", font_size)
    label.add_theme_color_override("font_color", color)
    label.add_theme_color_override("font_shadow_color", Color(0.01, 0.02, 0.04, 0.65))
    label.add_theme_constant_override("shadow_offset_x", 1)
    label.add_theme_constant_override("shadow_offset_y", 2)
    return label

func _make_button(value: String, font_size: int, primary: bool) -> Button:
    var button := Button.new()
    button.text = value
    button.add_theme_font_override("font", FONT_BOLD)
    button.add_theme_font_size_override("font_size", font_size)
    button.add_theme_color_override("font_color", Color("#fff6e7"))
    button.add_theme_color_override("font_hover_color", Color("#ffffff"))
    var base := Color("#735033") if primary else Color(0.1, 0.13, 0.19, 0.95)
    button.add_theme_stylebox_override("normal", _panel_style(base, Color("#d1a66e"), 9))
    button.add_theme_stylebox_override("hover", _panel_style(base.lightened(0.18), Color("#f1d09a"), 9))
    button.add_theme_stylebox_override("pressed", _panel_style(base.darkened(0.15), Color("#d1a66e"), 9))
    button.add_theme_stylebox_override("focus", _panel_style(Color(0, 0, 0, 0), Color("#f2d49f"), 9))
    button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
    return button

func _panel_style(background: Color, border: Color, radius: int) -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = background
    style.border_color = border
    style.set_border_width_all(1)
    style.set_corner_radius_all(radius)
    style.content_margin_left = 16.0
    style.content_margin_right = 16.0
    style.content_margin_top = 12.0
    style.content_margin_bottom = 12.0
    return style

func show_title() -> void:
    title_overlay.visible = true
    hud_overlay.visible = false
    pause_overlay.visible = false
    victory_overlay.visible = false

func show_hud() -> void:
    title_overlay.visible = false
    hud_overlay.visible = true
    pause_overlay.visible = false
    victory_overlay.visible = false

func show_pause(paused: bool) -> void:
    pause_overlay.visible = paused
    if paused:
        hud_overlay.visible = false
    else:
        hud_overlay.visible = true

func show_player_damage_feedback(actual_damage: float, max_health: float) -> void:
    if actual_damage <= 0.0 or damage_vignette == null:
        return
    var severity := clampf(actual_damage / maxf(max_health, 1.0), 0.0, 1.0)
    var next_strength := clampf(0.42 + severity * 0.45, 0.42, 0.87)
    damage_vignette_strength = maxf(damage_vignette_strength, next_strength)
    damage_vignette_remaining = DAMAGE_VIGNETTE_DURATION
    _set_damage_vignette_strength(damage_vignette_strength)

func _update_damage_vignette(delta: float) -> void:
    if damage_vignette_remaining <= 0.0:
        return
    damage_vignette_remaining = maxf(0.0, damage_vignette_remaining - delta)
    var fade_ratio := damage_vignette_remaining / DAMAGE_VIGNETTE_DURATION
    _set_damage_vignette_strength(damage_vignette_strength * fade_ratio)
    if damage_vignette_remaining <= 0.0:
        damage_vignette_strength = 0.0

func _set_damage_vignette_strength(strength: float) -> void:
    if damage_vignette == null:
        return
    var shader_material := damage_vignette.material as ShaderMaterial
    if shader_material != null:
        shader_material.set_shader_parameter("strength", clampf(strength, 0.0, 1.0))

func show_message(message: String, duration: float = 2.5) -> void:
    if toast_label == null:
        return
    toast_label.text = message
    toast_panel.visible = true
    toast_time = duration

func show_victory() -> void:
    get_tree().paused = false
    hud_overlay.visible = false
    victory_overlay.visible = true

func _on_start_pressed() -> void:
    if game_manager != null:
        game_manager.start_game()

func _on_continue_pressed() -> void:
    if game_manager != null:
        game_manager.continue_from_checkpoint()

func _on_resume_pressed() -> void:
    if game_manager != null:
        game_manager.toggle_pause()
