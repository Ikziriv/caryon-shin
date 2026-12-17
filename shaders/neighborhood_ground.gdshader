// neighborhood_ground.gdshader
// Natural, sunlit Japanese suburban ground with procedural sandy-earth
// micro-relief normals, damp grass borders, park sand, concrete curbs,
// and asphalt cross-street with crosswalk. WebGL 2.0 (gl_compatibility) safe.

shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 dirt_light : source_color = vec3(0.87, 0.75, 0.54);
uniform vec3 dirt_mid : source_color = vec3(0.79, 0.65, 0.44);
uniform vec3 dirt_dark : source_color = vec3(0.68, 0.54, 0.36);
uniform vec3 grass_light : source_color = vec3(0.49, 0.72, 0.28);
uniform vec3 grass_dark : source_color = vec3(0.30, 0.53, 0.20);
uniform vec3 asphalt_color : source_color = vec3(0.46, 0.48, 0.52);
uniform vec3 crosswalk_color : source_color = vec3(0.94, 0.93, 0.89);
uniform vec3 park_sand_color : source_color = vec3(0.84, 0.76, 0.59);
uniform vec3 curb_color : source_color = vec3(0.79, 0.77, 0.73);
uniform float bump_strength : hint_range(0.0, 0.6) = 0.22;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float ground_height(vec2 xz) {
	float n1 = noise(xz * 1.4);
	float n2 = noise(xz * 6.5) * 0.45;
	float n3 = noise(xz * 18.0) * 0.2;
	return n1 + n2 + n3;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 xz = v_world_pos.xz;
	float macro_n = noise(xz * 0.16);
	float mid_n = noise(xz * 0.85);
	float grain_n = noise(xz * 5.8);
	float fine_n = noise(xz * 19.0);

	// Lush sunlit grass with dappled clover patches
	vec3 grass_col = mix(grass_dark, grass_light, clamp(macro_n * 0.65 + mid_n * 0.25 + grain_n * 0.1, 0.0, 1.0));

	// Warm sandy-earth main path (X roughly -5.2 .. 4.3), organic feathered border
	float edge_wobble = (macro_n - 0.5) * 1.25 + (mid_n - 0.5) * 0.42;
	float path_left = smoothstep(-5.3 + edge_wobble, -4.1 + edge_wobble, xz.x);
	float path_right = 1.0 - smoothstep(3.3 + edge_wobble, 4.7 + edge_wobble, xz.x);
	float path_mask = path_left * path_right * smoothstep(-24.5, -20.0, xz.y);

	// Subtle worn foot-track brighter in the center, slightly richer earth toward edges
	float center_wear = 1.0 - smoothstep(0.4, 3.6, abs(xz.x + 0.4 + (macro_n - 0.5) * 0.8));
	vec3 dirt_col = mix(dirt_dark, dirt_mid, clamp(mid_n * 0.6 + grain_n * 0.4, 0.0, 1.0));
	dirt_col = mix(dirt_col, dirt_light, clamp(center_wear * 0.65 + fine_n * 0.25, 0.0, 1.0));

	// Soft soil transition border where grass encroaches on the dirt lane
	float border_band = path_mask * (1.0 - path_mask) * 4.0;
	vec3 col = mix(grass_col, dirt_col, path_mask);
	col = mix(col, dirt_dark * 0.88, border_band * 0.35);

	// Concrete sidewalk strip along left garden wall (X: -5.85 .. -4.95)
	float curb_mask = smoothstep(-5.95, -5.85, xz.x) * (1.0 - smoothstep(-5.05, -4.95, xz.x))
		* smoothstep(-20.5, -19.5, xz.y);
	float curb_joint = 1.0 - smoothstep(0.02, 0.05, abs(fract(xz.y * 0.5) - 0.5));
	vec3 curb_col = curb_color * (0.94 + fine_n * 0.08 - curb_joint * 0.14);
	col = mix(col, curb_col, curb_mask);

	// Park sand courtyard on the right side (X: 6..26, Z: -18..6)
	float park_x = smoothstep(5.5 + edge_wobble, 7.2 + edge_wobble, xz.x)
		* (1.0 - smoothstep(25.0, 27.5, xz.x));
	float park_z = smoothstep(-19.5, -17.5, xz.y) * (1.0 - smoothstep(5.0, 7.5, xz.y));
	float park_mask = park_x * park_z;
	vec3 park_col = park_sand_color * (0.91 + mid_n * 0.12 + fine_n * 0.06);
	col = mix(col, park_col, park_mask * 0.92);

	// Clean suburban asphalt cross-street at Z in -28..-20
	float road_z = smoothstep(-28.4, -27.8, xz.y) * (1.0 - smoothstep(-20.2, -19.6, xz.y));
	vec3 road_col = asphalt_color * (0.92 + fine_n * 0.12);
	float center_line = (1.0 - smoothstep(0.08, 0.14, abs(xz.y + 24.0)))
		* step(0.35, fract(xz.x * 0.25));
	road_col = mix(road_col, crosswalk_color, center_line * 0.78);
	float cw_x = step(-2.2, xz.x) * step(xz.x, 2.2);
	float cw_stripes = step(0.45, fract(xz.y * 0.7)) * smoothstep(-27.2, -26.8, xz.y)
		* (1.0 - smoothstep(-21.2, -20.8, xz.y));
	road_col = mix(road_col, crosswalk_color, cw_x * cw_stripes * 0.85);
	col = mix(col, road_col, road_z);

	// Procedural sandy-earth micro-normal so sunlight grazes dirt ripples naturally
	float eps = 0.08;
	float h0 = ground_height(xz);
	float hx = ground_height(xz + vec2(eps, 0.0));
	float hz = ground_height(xz + vec2(0.0, eps));
	float local_bump = bump_strength * (1.0 - road_z * 0.65) * (1.0 - curb_mask * 0.75);
	vec3 world_bump_n = normalize(vec3((h0 - hx) * local_bump / eps, 1.0, (h0 - hz) * local_bump / eps));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_bump_n, 0.0)).xyz);

	ALBEDO = col;
	ROUGHNESS = mix(0.92, 0.82, road_z);
	SPECULAR = 0.16;
	METALLIC = 0.0;
}
