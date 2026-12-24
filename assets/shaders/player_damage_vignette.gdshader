shader_type canvas_item;

uniform float strength : hint_range(0.0, 1.0) = 0.0;

void fragment() {
    vec2 from_center = abs(UV * 2.0 - vec2(1.0));
    float edge_distance = max(from_center.x, from_center.y);
    float edge_fade = smoothstep(0.58, 0.99, edge_distance);
    float corner_weight = smoothstep(0.78, 1.30, length(vec2(from_center.x * 0.72, from_center.y)));
    float vignette = clamp(edge_fade * 0.38 + corner_weight * 0.10, 0.0, 0.48);
    COLOR = vec4(0.72, 0.018, 0.045, vignette * strength);
}
