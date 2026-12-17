// cozy_sky.gdshader
// Bright Japanese summer afternoon sky with soft stylized cumulus clouds.
// WebGL 2.0 (gl_compatibility) friendly: pure math, low octave noise, no textures.

shader_type sky;

uniform vec3 sky_top_color : source_color = vec3(0.24, 0.58, 0.92);
uniform vec3 sky_horizon_color : source_color = vec3(0.76, 0.90, 0.99);
uniform vec3 ground_horizon_color : source_color = vec3(0.84, 0.88, 0.80);
uniform vec3 ground_bottom_color : source_color = vec3(0.55, 0.72, 0.44);

uniform vec3 cloud_lit_color : source_color = vec3(1.0, 0.99, 0.96);
uniform vec3 cloud_shadow_color : source_color = vec3(0.76, 0.86, 0.96);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.46;
uniform float cloud_softness : hint_range(0.02, 0.4) = 0.14;
uniform float cloud_speed : hint_range(0.0, 0.05) = 0.004;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 3; i++) {
		v += amp * value_noise(p);
		p = p * 2.03 + vec2(17.1, 31.7);
		amp *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float y = dir.y;

	// Sky & ground gradient
	vec3 sky_col = mix(sky_horizon_color, sky_top_color, pow(clamp(y, 0.0, 1.0), 0.55));
	vec3 ground_col = mix(ground_horizon_color, ground_bottom_color, pow(clamp(-y, 0.0, 1.0), 0.5));
	vec3 col = mix(ground_col, sky_col, smoothstep(-0.04, 0.04, y));

	// Stylized cumulus cloud band above horizon
	if (y > 0.01) {
		vec2 plane_uv = dir.xz / (y + 0.22);
		vec2 uv = plane_uv * 0.55 + vec2(TIME * cloud_speed, TIME * cloud_speed * 0.35);
		float n = fbm(uv);
		float threshold = 1.0 - cloud_coverage;
		float mask = smoothstep(threshold - cloud_softness, threshold + cloud_softness, n);
		// Fade clouds gently near horizon so they sit cleanly behind houses
		float horizon_fade = smoothstep(0.02, 0.16, y) * smoothstep(0.95, 0.45, y);
		mask *= horizon_fade;

		// Soft top-lit / bottom-shaded puffy look
		float shade = smoothstep(threshold, threshold + 0.28, n);
		vec3 cloud_col = mix(cloud_shadow_color, cloud_lit_color, clamp(shade * 0.75 + 0.25, 0.0, 1.0));
		col = mix(col, cloud_col, mask * 0.92);
	}

	// Warm sun glow
	if (LIGHT0_ENABLED) {
		float sun_dot = max(dot(dir, normalize(LIGHT0_DIRECTION)), 0.0);
		col += vec3(1.0, 0.96, 0.85) * pow(sun_dot, 24.0) * 0.25;
		col += vec3(1.0, 0.98, 0.92) * smoothstep(0.9985, 0.9996, sun_dot) * 0.9;
	}

	COLOR = col;
}
