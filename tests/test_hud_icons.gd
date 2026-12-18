extends SceneTree

const TILE = preload("res://scripts/cooldown_tile.gd")

func _initialize() -> void:
    call_deferred("_run")

func _run() -> void:
    var scene := load("res://scenes/main.tscn") as PackedScene
    if scene == null:
        push_error("Main scene failed to load")
        quit(1)
        return
    var game = scene.instantiate()
    root.add_child(game)
    await process_frame
    game.hud.show_hud()
    var tiles: Array[Node] = []
    for node in game.hud.find_children("*", "Control", true, false):
        if node.get_script() == TILE:
            tiles.append(node)
    var failures: Array[String] = []
    if tiles.size() != 6:
        failures.append("Expected six HUD cooldown tiles, got %d" % tiles.size())
    for tile in tiles:
        if tile.icon_view == null or tile.icon_view.texture == null:
            failures.append("Missing icon for " + tile.key_label.text)
    if not tiles.is_empty():
        var tile = tiles[0]
        game.player.attack_cooldown = 0.24
        tile._process(0.0)
        if not tile.cooldown_cover.visible or tile.timer_label.text != "0.2s":
            failures.append("Cooldown cover/timer not displayed")
        if not is_equal_approx(tile.cooldown_cover.size.x, tile.size.x * 0.5):
            failures.append("Cooldown sweep differs from half the tile width")
        game.player.attack_cooldown = 0.0
        tile._process(0.0)
        if tile.cooldown_cover.visible or tile.timer_label.visible:
            failures.append("Cooldown overlay did not clear")
    game.queue_free()
    await process_frame
    if failures.is_empty():
        print("HUD_ICON_TESTS=PASS")
        quit(0)
    else:
        for failure in failures:
            push_error(failure)
        print("HUD_ICON_TESTS=FAIL count=%d" % failures.size())
        quit(1)
