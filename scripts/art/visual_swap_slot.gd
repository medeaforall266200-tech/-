extends Node3D

## Visual-only replacement socket. It never owns combat state or collision.
var installed_visual: Node3D

func install_scene(scene: PackedScene, uniform_scale: float = 1.0) -> bool:
    if scene == null:
        return false
    var candidate := scene.instantiate()
    if not candidate is Node3D:
        candidate.queue_free()
        return false
    var placeholder := get_node_or_null("ProceduralRigPlaceholder")
    if placeholder is Node3D:
        for socket_node in placeholder.find_children("Socket_*", "Node3D", true, false):
            var socket := socket_node as Node3D
            var relative_transform := socket.transform
            socket.reparent(self)
            socket.transform = relative_transform
            if candidate.find_child(socket.name, true, false) != null:
                socket.queue_free()
            else:
                socket.position = socket.position * uniform_scale
        placeholder.queue_free()
    if installed_visual != null and is_instance_valid(installed_visual):
        installed_visual.queue_free()
    installed_visual = candidate as Node3D
    installed_visual.name = "GLBVisualRoot"
    installed_visual.scale = Vector3.ONE * uniform_scale
    add_child(installed_visual)
    return true

func clear_visual() -> void:
    for child in get_children():
        child.queue_free()
    installed_visual = null
