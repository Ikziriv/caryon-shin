// stylized_foliage.gdshader
// Painterly sunlit trees & boxwood hedges with warm translucent leaf-glow,
// wrapped diffuse lighting, cool emerald shadows, and gentle breeze sway.
// WebGL 2.0 (gl_compatibility) safe.

shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 top_color : source_color = vec3(0.48, 0.76, 0.24);
uniform vec3 bottom_color : source_color = vec3(0.17, 0.42, 0.16);
uniform vec3 subsurface_tint : source_color = vec3(0.72, 0.90, 0.26);
uniform vec3 rim_color : source_color = vec3(0.90, 0.98, 0.68);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.24;
uniform float wind_strength : hint_range(0.0, 0.25) = 0.04;
uniform float wind_speed : hint_range(0.0, 5.0) = 1.5;
uniform float gradient_height = 1.4;

varying float v_height;
varying vec3 v_world_pos;
varying vec3 v_world_normal;

void vertex() {
	v_height = VERTEX.y;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_pos = wp;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);

	float sway_mask = clamp((VERTEX.y + 0.4) / max(gradient_height, 0.1), 0.0, 1.0);
	float phase = TIME * wind_speed + wp.x * 0.55 + wp.z * 0.48;
	VERTEX.x += sin(phase) * wind_strength * sway_mask;
	VERTEX.z += cos(phase * 0.85) * wind_strength * 0.6 * sway_mask;
}

void fragment() {
	float h = clamp((v_height + 0.5) / max(gradient_height, 0.1), 0.0, 1.0);
	float up = clamp(v_world_normal.y * 0.5 + 0.5, 0.0, 1.0);
	// Soft dappled sunlit leaf variation
	float dapple = 0.5 + 0.5 * sin(v_world_pos.x * 2.7 + v_world_pos.z * 2.1 + v_world_pos.y * 1.6);
	vec3 base = mix(bottom_color, top_color, clamp(h * 0.55 + up * 0.30 + dapple * 0.15, 0.0, 1.0));

	float n_dot_v = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float fresnel = pow(max(1.0 - n_dot_v, 1e-4), 3.0);

	ALBEDO = base;
	ROUGHNESS = 0.76;
	SPECULAR = 0.16;
	METALLIC = 0.0;
	EMISSION = base * 0.07 + rim_color * fresnel * rim_strength * up;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// Very soft wrap diffuse so foliage puffs read like lush painted leaf clouds
	float wrapped = clamp((ndl + 0.38) / 1.38, 0.0, 1.0);
	// Warm backlit leaf translucency
	float back_glow = pow(clamp(dot(VIEW, -LIGHT), 0.0, 1.0), 2.5) * 0.22;
	DIFFUSE_LIGHT += (vec3(wrapped) + subsurface_tint * back_glow) * ATTENUATION * LIGHT_COLOR / PI;
}
