extends SceneTree

const OUTPUT_PATH := "res://screenshots/art_showcase_1600x900_horus_blacksmith.png"

func _initialize() -> void:
    root.size = Vector2i(1600, 900)
    call_deferred("_capture")

func _capture() -> void:
    var packed := ResourceLoader.load("res://scenes/art_showcase.tscn") as PackedScene
    if packed == null:
        push_error("Could not load art showcase scene")
        quit(1)
        return
    var showcase := packed.instantiate()
    root.add_child(showcase)
    await process_frame
    await process_frame
    await create_timer(2.0).timeout
    var image := root.get_texture().get_image()
    image.convert(Image.FORMAT_RGBA8)
    var error := image.save_png(OUTPUT_PATH)
    if error != OK:
        push_error("Could not save screenshot: %s" % error_string(error))
        quit(1)
        return
    print("ART_SHOWCASE_SCREENSHOT=%s size=%s" % [OUTPUT_PATH, image.get_size()])
    quit(0)
