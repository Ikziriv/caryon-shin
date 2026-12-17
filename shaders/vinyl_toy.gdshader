// vinyl_toy.gdshader
// Studio-grade soft matte vinyl-toy / clay finish for characters & props.
//
// Target: Godot 4.3+, gl_compatibility (WebGL 2.0), 60 FPS desktop & mobile.
// Lighting upgrade: lightweight custom light() with soft wrap diffuse, warm
// subsurface-like terminator scatter (for skin/fabric/painted wood), and cool
// sky-tinted shadow bounce—matching Pixar/Nintendo stylized afternoon lighting
// without expensive screen-space effects.

shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

group_uniforms Base;
uniform vec4 albedo_color : source_color = vec4(1.0, 0.82, 0.70, 1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool use_albedo_texture = false;

group_uniforms VertexColor;
uniform bool use_vertex_color = true;
uniform float vertex_color_strength : hint_range(0.0, 1.0) = 1.0;
uniform bool vertex_color_is_srgb = false;

group_uniforms Surface;
uniform float roughness : hint_range(0.0, 1.0) = 0.58;
uniform float specular : hint_range(0.0, 1.0) = 0.34;
uniform float shadow_lift : hint_range(0.0, 0.5) = 0.05;
// Subtle warm wrap/subsurface tint along the light terminator (great for skin, clothes, stucco).
uniform vec3 subsurface_color : source_color = vec3(1.0, 0.62, 0.45);
uniform float subsurface_strength : hint_range(0.0, 0.6) = 0.16;
uniform float light_wrap : hint_range(0.0, 0.6) = 0.22;

group_uniforms Rim;
uniform vec4 rim_color : source_color = vec4(1.0, 0.97, 0.90, 1.0);
uniform float rim_strength : hint_range(0.0, 2.0) = 0.26;
uniform float rim_power : hint_range(0.5, 8.0) = 3.0;
uniform float rim_albedo_tint : hint_range(0.0, 1.0) = 0.45;

group_uniforms GroundOcclusion;
uniform float ao_bottom = 0.0;
uniform float ao_top = 0.65;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.24;

varying float v_object_height;
varying vec3 v_world_normal;

vec3 srgb_to_linear_fast(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}

void vertex() {
	v_object_height = VERTEX.y;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 base = albedo_color.rgb;
	if (use_albedo_texture) {
		base *= texture(albedo_texture, UV).rgb;
	}
	if (use_vertex_color) {
		vec3 vc = COLOR.rgb;
		if (vertex_color_is_srgb) {
			vc = srgb_to_linear_fast(vc);
		}
		base *= mix(vec3(1.0), vc, vertex_color_strength);
	}

	// Ground contact occlusion (object-space vertical gradient)
	float ao_t = smoothstep(ao_bottom, ao_top, v_object_height);
	float ao = mix(1.0 - ao_strength, 1.0, ao_t);
	base *= ao;

	// Subtle upward sky-hemisphere lift + warm bounce from sandy ground below
	float up_factor = clamp(v_world_normal.y * 0.5 + 0.5, 0.0, 1.0);
	vec3 hemi_tint = mix(vec3(0.95, 0.85, 0.72), vec3(0.86, 0.94, 1.0), up_factor);

	// View-space Fresnel rim
	float n_dot_v = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float fresnel = pow(max(1.0 - n_dot_v, 1e-4), rim_power);
	// Stronger rim on top-facing silhouettes (sunlit sky highlight)
	float sky_rim_mask = mix(0.45, 1.0, up_factor);
	vec3 rim = mix(rim_color.rgb, rim_color.rgb * base, rim_albedo_tint)
		* fresnel * rim_strength * sky_rim_mask;

	ALBEDO = base;
	ROUGHNESS = roughness;
	SPECULAR = specular;
	METALLIC = 0.0;
	EMISSION = base * hemi_tint * shadow_lift + rim;
}

void light() {
	// Soft wrapped diffuse so curved toy forms & skin never look harsh/chalky
	float ndl = dot(NORMAL, LIGHT);
	float wrapped = clamp((ndl + light_wrap) / (1.0 + light_wrap), 0.0, 1.0);
	// Warm subsurface glow peaking right along the shadow terminator
	float sss_band = exp(-pow((ndl - 0.08) * 3.2, 2.0)) * subsurface_strength;
	vec3 diffuse_term = (vec3(wrapped) + subsurface_color * sss_band) * ATTENUATION * LIGHT_COLOR / PI;
	DIFFUSE_LIGHT += diffuse_term;

	// Soft broad satin specular highlight (vinyl/clay sheen)
	vec3 h = normalize(VIEW + LIGHT);
	float ndh = max(dot(NORMAL, h), 0.0);
	float shininess = mix(96.0, 10.0, ROUGHNESS);
	float spec = pow(ndh, shininess) * specular * (1.0 - ROUGHNESS * 0.65);
	SPECULAR_LIGHT += spec * max(ndl, 0.0) * ATTENUATION * LIGHT_COLOR;
}
