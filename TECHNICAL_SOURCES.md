# Technical sources

Godot’s official Windows download page is https://godotengine.org/download/windows/ (checked 2026-12-18). It listed Godot 4.8 stable on 10 Dec 2026. The local sandbox has the matching Godot 4.7.2 stable runtime.

The exact official 4.7.2 archive page is https://godotengine.org/download/archive/4.7.2-stable/. It points to the standard export-template package at https://downloads.godotengine.org/?version=4.7.2&flavor=stable&slug=export_templates.tpz&platform=templates, which redirects to https://godot-releases.nbg1.your-objectstorage.com/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz. The full archive advertises 1,281,349,702 bytes and supports HTTP byte ranges. Only its `templates/windows_release_x86_64.exe` member is being fetched for this task: 37,890,306 compressed bytes, 109,268,480 uncompressed bytes, ZIP CRC32 `1ee85628`. No other platform template is requested.

Godot’s official Windows export guide is https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_windows.html. It describes Windows x86_64 exports as an optimized executable with project data in a PCK, with optional PCK embedding.

Godot’s official general export guide is https://docs.godotengine.org/en/stable/tutorials/export/exporting_projects.html. It confirms that an export preset and matching templates are required and documents `--export-release`.
