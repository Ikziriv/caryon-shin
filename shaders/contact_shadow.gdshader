// contact_shadow.gdshader
// Soft radial contact shadow decal/quad to ground characters and props on the
// earth. Zero texture samples, WebGL 2.0 (gl_compatibility) friendly.

shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;

uniform vec4 shadow_color : source_color = vec4(0.18, 0.14, 0.11, 0.42);
uniform float softness : hint_range(0.1, 1.0) = 0.65;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float alpha = (1.0 - smoothstep(1.0 - softness, 1.0, r)) * shadow_color.a;
	ALBEDO = shadow_color.rgb;
	ALPHA = alpha;
}
