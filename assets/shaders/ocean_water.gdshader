shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 shallow_color : source_color = vec3(0.06, 0.42, 0.48);
uniform vec3 mid_color : source_color = vec3(0.03, 0.22, 0.34);
uniform vec3 deep_color : source_color = vec3(0.015, 0.08, 0.18);
uniform vec3 foam_color : source_color = vec3(0.88, 0.93, 0.96);
uniform vec3 sky_tint : source_color = vec3(0.85, 0.68, 0.52);
uniform float wave_speed = 0.42;

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float wave_height(vec2 xz, float t) {
	vec2 uv1 = xz * 0.12 + vec2(t * wave_speed * 0.52, t * wave_speed * 0.28);
	vec2 uv2 = xz * 0.26 + vec2(-t * wave_speed * 0.38, t * wave_speed * 0.46);
	vec2 uv3 = xz * 0.68 + vec2(t * wave_speed * 0.72, -t * wave_speed * 0.58);
	float w1 = vnoise(uv1) * 0.48;
	float w2 = vnoise(uv2) * 0.34;
	float w3 = vnoise(uv3) * 0.18;
	float swell = sin(xz.x * 0.16 + xz.y * 0.11 + t * 1.45) * 0.12;
	return w1 + w2 + w3 + swell;
}

float compute_shore_dist(vec2 xz) {
	// Mirrors TerrainOcean.get_terrain_height cove contour so foam hugs the cliffs accurately
	float cove_edge_x = 42.0 - 0.25 * xz.y + sin(xz.y * 0.065) * 6.5;
	float cove_edge_z = 34.0 - 0.18 * xz.x + cos(xz.x * 0.055) * 5.5;
	float dx = xz.x - cove_edge_x;
	float dz = xz.y - cove_edge_z;
	float od = max(dx, dz);
	if (dx > 0.0 && dz > 0.0) {
		od = length(vec2(dx, dz));
	}
	// Waterline (y=0) sits around ocean_dist ~= 21.8m
	return od - 21.8;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(world_pos.x * 0.17 + TIME * 1.35) * 0.13 + cos(world_pos.z * 0.21 - TIME * 1.12) * 0.11;
	VERTEX.y += w;
}

void fragment() {
	float t = TIME;
	float eps = 0.22;
	float h0 = wave_height(world_pos.xz, t);
	float hx = wave_height(world_pos.xz + vec2(eps, 0.0), t);
	float hz = wave_height(world_pos.xz + vec2(0.0, eps), t);

	// Crisp animated normal-map wave ripples
	vec3 n_world = normalize(vec3((h0 - hx) * 2.6, 1.0, (h0 - hz) * 2.6));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	// Analytical distance from cliff coastline
	float shore_d = compute_shore_dist(world_pos.xz);
	float shallow_t = smoothstep(0.0, 26.0, shore_d);
	float deep_t = smoothstep(22.0, 120.0, shore_d);

	// Rich deep coastal blue-teal gradient
	vec3 water_col = mix(shallow_color, mid_color, shallow_t);
	water_col = mix(water_col, deep_color, deep_t);

	// Physically grounded Fresnel sky reflection (balanced so coastal blue-teal stays rich at Golden Hour)
	float ndotv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - ndotv, 4.0);
	vec3 refl_tint = mix(vec3(0.10, 0.34, 0.48), sky_tint * 0.72, 0.58);
	water_col = mix(water_col, refl_tint, clamp(fresnel * 0.48, 0.0, 0.52));

	// Subtle animated white shoreline foam lapping along the coastal cliffs
	float foam_noise = vnoise(world_pos.xz * 0.55 + vec2(t * 0.28, -t * 0.22));
	float surge = sin(shore_d * 1.35 - t * 2.1 + foam_noise * 2.4) * 0.5 + 0.5;
	float close_foam = (1.0 - smoothstep(-1.5, 4.2, shore_d)) * smoothstep(0.28, 0.66, foam_noise + 0.22);
	float ripple_foam = (1.0 - smoothstep(1.2, 8.5, shore_d)) * smoothstep(0.68, 0.90, surge * foam_noise * 1.35) * 0.55;
	float foam_mask = clamp(close_foam + ripple_foam, 0.0, 0.88);
	// Modulate foam brightness slightly with sky_tint so it looks natural at Twilight/Night
	float sky_luma = clamp(dot(sky_tint, vec3(0.3, 0.59, 0.11)), 0.18, 1.0);
	water_col = mix(water_col, foam_color * mix(0.45, 1.0, sky_luma), foam_mask);

	ALBEDO = water_col;
	ROUGHNESS = mix(mix(0.06, 0.16, h0), 0.55, foam_mask);
	METALLIC = mix(0.14, 0.0, foam_mask);
	SPECULAR = mix(0.92, 0.35, foam_mask);
}
