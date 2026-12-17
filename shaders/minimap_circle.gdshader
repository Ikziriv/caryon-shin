// minimap_circle.gdshader
// Circular minimap: samples a static top-down map texture around the player,
// optionally rotated with the camera, inside an anti-aliased circular mask with
// a cartoon border ring. Single quad, single texture sample -> 1 draw call.
//
// Target: Godot 4.3+ canvas_item, gl_compatibility (WebGL 2.0). No SubViewport,
// no SCREEN_TEXTURE, no loops. fwidth() is core in GLSL ES 3.0 / WebGL 2.

shader_type canvas_item;
render_mode blend_mix;

uniform sampler2D map_texture : source_color, filter_linear_mipmap, repeat_disable;
// Player position in map UV space (0..1). Set from Minimap.gd every frame.
uniform vec2 center_uv = vec2(0.5);
// Fraction of the map texture visible across the minimap's diameter (zoom).
uniform float view_fraction : hint_range(0.02, 1.0) = 0.3;
// Radians. Rotates the map so camera-forward is "up" on screen.
uniform float map_rotation = 0.0;

uniform vec4 outside_color : source_color = vec4(0.55, 0.78, 0.42, 1.0);
uniform vec4 border_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 border_inner_color : source_color = vec4(0.84, 0.87, 0.90, 1.0);
// In normalized radius units (1.0 = full radius).
uniform float border_width : hint_range(0.0, 0.3) = 0.045;
uniform float inner_ring_width : hint_range(0.0, 0.2) = 0.015;
// Soft inner shadow under the ring for a crisp recessed lens look.
uniform float inner_shadow : hint_range(0.0, 1.0) = 0.18;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;          // -1..1, (0,0) = minimap center
	float r = length(p);
	float aa = max(fwidth(r), 1e-4);  // ~1px anti-aliasing at any size

	// Rotate screen offset into map space, then scale to UV.
	float c = cos(map_rotation);
	float s = sin(map_rotation);
	vec2 map_offset = mat2(vec2(c, s), vec2(-s, c)) * p;
	vec2 uv = center_uv + map_offset * (0.5 * view_fraction);

	vec4 map_col = texture(map_texture, uv);
	// Outside the map bounds -> flat grass color instead of clamped edge streaks.
	vec2 in_bounds = step(vec2(0.0), uv) * step(uv, vec2(1.0));
	map_col = mix(outside_color, map_col, in_bounds.x * in_bounds.y);

	// Inner shadow just inside the rings.
	float ring_start = 1.0 - border_width - inner_ring_width;
	float shade = smoothstep(ring_start - 0.18, ring_start, r) * inner_shadow;
	map_col.rgb *= 1.0 - shade;

	// Layers from inside out: map -> cream inner ring -> dark outer border.
	float to_inner_ring = smoothstep(ring_start - aa, ring_start, r);
	float to_border = smoothstep(1.0 - border_width - aa, 1.0 - border_width, r);
	vec4 col = mix(map_col, border_inner_color, to_inner_ring);
	col = mix(col, border_color, to_border);

	float alpha = 1.0 - smoothstep(1.0 - aa, 1.0, r);
	COLOR = vec4(col.rgb, col.a * alpha) * COLOR;
}
