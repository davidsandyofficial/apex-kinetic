shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 grass_color_a : source_color = vec3(0.14, 0.28, 0.11);
uniform vec3 grass_color_b : source_color = vec3(0.24, 0.36, 0.14);
uniform vec3 grass_dry_color : source_color = vec3(0.35, 0.36, 0.19);
uniform vec3 grass_meadow_color : source_color = vec3(0.18, 0.33, 0.16);
uniform vec3 grass_shadow_color : source_color = vec3(0.09, 0.19, 0.08);
uniform vec3 cliff_dark_color : source_color = vec3(0.16, 0.17, 0.19);
uniform vec3 cliff_mid_color : source_color = vec3(0.29, 0.28, 0.27);
uniform vec3 cliff_strata_color : source_color = vec3(0.40, 0.37, 0.32);
uniform vec3 shore_sand_color : source_color = vec3(0.48, 0.43, 0.35);
uniform vec3 shore_pebble_color : source_color = vec3(0.30, 0.29, 0.27);

varying vec3 world_pos;
varying vec3 world_nrm;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.53);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm3(vec2 p) {
	float v = 0.0;
	v += vnoise(p) * 0.55;
	v += vnoise(p * 2.13 + vec2(17.3, 9.1)) * 0.30;
	v += vnoise(p * 4.41 + vec2(5.7, 23.4)) * 0.15;
	return v;
}

float rock_height(vec3 wp) {
	// Stratified horizontal sedimentary layers + vertical rock fissures
	float warp = vnoise(wp.xz * 0.09) * 2.2;
	float strata_band = sin(wp.y * 1.85 + warp) * 0.5 + 0.5;
	float strata_fine = vnoise(vec2(wp.y * 1.15 + warp * 0.6, (wp.x + wp.z) * 0.14));
	float cracks = fbm3(vec2((wp.x - wp.z) * 0.28, wp.y * 0.32));
	return strata_band * 0.38 + strata_fine * 0.37 + cracks * 0.25;
}

float grass_height(vec2 xz) {
	// Multi-scale turf clumping + crisp coastal grass blade micro-relief
	float g_patch = vnoise(xz * 0.28);
	float g_tuft = vnoise(xz * 1.15 + vec2(11.4, 7.2));
	float g_blade = vnoise(xz * 4.80 + vec2(3.1, 19.7));
	return g_patch * 0.42 + g_tuft * 0.36 + g_blade * 0.22;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n_base = normalize(world_nrm);
	float n_macro = fbm3(world_pos.xz * 0.045);
	float n_patch = fbm3(world_pos.xz * 0.16 + vec2(31.7, 14.2));
	float n_mid = vnoise(world_pos.xz * 0.26);
	float n_micro = vnoise(world_pos.xz * 1.45);
	float n_blade = vnoise(world_pos.xz * 5.60 + vec2(7.3, 19.1));

	// Slope-based grass to stratified dark coastal cliff blending
	float up_dot = clamp(n_base.y, 0.0, 1.0);
	float slope_rock = smoothstep(0.94, 0.76, up_dot + (n_mid - 0.5) * 0.10);
	// Reveal rugged coastal cliff strata along the drop-off below the 12m plateau rim
	float cliff_drop = (1.0 - smoothstep(9.2, 11.4, world_pos.y + (n_macro - 0.5) * 1.4)) * smoothstep(0.99, 0.88, up_dot);
	float rock_mask = clamp(max(slope_rock, cliff_drop), 0.0, 1.0);

	// Rocky/sandy coastline band near water (y <= 3.6m)
	float shore_mask = (1.0 - smoothstep(0.4, 3.6, world_pos.y + (n_mid - 0.5) * 0.8)) * smoothstep(0.30, 0.68, up_dot);
	float pebble_blend = smoothstep(0.35, 0.72, n_mid * 0.6 + n_micro * 0.4);

	// 1. Rich Multi-Patch Alpine-Coastal Grass Albedo
	vec3 grass_col = mix(grass_color_a, grass_color_b, clamp(n_macro * 0.68 + n_patch * 0.32, 0.0, 1.0));
	// Cool lush coastal meadow clover/moss pockets
	grass_col = mix(grass_col, grass_meadow_color, smoothstep(0.48, 0.78, n_patch) * 0.42);
	// Warm sun-cured coastal fescue patches
	float dry_patch = smoothstep(0.54, 0.86, n_macro * 0.65 + (1.0 - n_patch) * 0.35);
	grass_col = mix(grass_col, grass_dry_color, dry_patch * 0.52);
	// Subtle dappled micro-shadow pockets between grass clumps
	grass_col = mix(grass_shadow_color, grass_col, smoothstep(0.12, 0.62, n_micro * 0.55 + n_blade * 0.45));
	grass_col *= 0.90 + 0.18 * n_blade;

	// 2. Stratified Dark Coastal Rock Cliff Albedo (only evaluate when rock is visible)
	float rh = 0.5;
	vec3 cliff_col = cliff_mid_color;
	if (rock_mask > 0.01) {
		rh = rock_height(world_pos);
		cliff_col = mix(cliff_dark_color, cliff_mid_color, smoothstep(0.22, 0.68, rh));
		cliff_col = mix(cliff_col, cliff_strata_color, smoothstep(0.66, 0.90, rh) * 0.72);
		cliff_col *= mix(0.72, 1.08, smoothstep(0.18, 0.75, rh));
	}

	// 3. Coastal Sand & Shingle Shoreline
	vec3 shore_col = mix(shore_sand_color, shore_pebble_color, pebble_blend);
	shore_col *= 0.86 + 0.24 * n_micro;

	vec3 albedo = mix(grass_col, cliff_col, rock_mask);
	albedo = mix(albedo, shore_col, shore_mask);

	// Wet darkening right along the waterline
	float wet = 1.0 - smoothstep(0.0, 1.45, world_pos.y + (n_mid - 0.5) * 0.25);
	albedo *= mix(1.0, 0.58, wet);

	// Procedural PBR Normal Perturbation (branch-guarded for fast WebGL2 rendering)
	vec3 grass_bump = vec3(0.0);
	if (rock_mask < 0.98) {
		float eps = 0.16;
		float gh0 = grass_height(world_pos.xz);
		float ghx = grass_height(world_pos.xz + vec2(eps, 0.0));
		float ghz = grass_height(world_pos.xz + vec2(0.0, eps));
		grass_bump = vec3((gh0 - ghx) * 1.35, 0.0, (gh0 - ghz) * 1.35);
	}

	vec3 rock_bump = vec3(0.0);
	if (rock_mask > 0.02) {
		float r_eps = 0.26;
		float rhx = rock_height(world_pos + vec3(r_eps, 0.0, 0.0));
		float rhy = rock_height(world_pos + vec3(0.0, r_eps, 0.0));
		float rhz = rock_height(world_pos + vec3(0.0, 0.0, r_eps));
		rock_bump = vec3((rh - rhx) * 2.1, (rh - rhy) * 2.4, (rh - rhz) * 2.1);
	}

	vec3 bump_world = mix(grass_bump, rock_bump, rock_mask);
	vec3 perturbed_world_n = normalize(n_base + bump_world);
	NORMAL = normalize((VIEW_MATRIX * vec4(perturbed_world_n, 0.0)).xyz);

	// Physically varied roughness per biome & grass patch
	float grass_rough = mix(0.76, 0.95, clamp(n_micro * 0.5 + dry_patch * 0.35 + n_blade * 0.15, 0.0, 1.0));
	float cliff_rough = mix(0.70, 0.88, 1.0 - rh);
	float shore_rough = mix(0.62, 0.82, pebble_blend);
	float rough = mix(mix(grass_rough, cliff_rough, rock_mask), shore_rough, shore_mask);
	rough = mix(rough, 0.20, wet);

	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = mix(mix(0.22, 0.34, rock_mask), 0.68, wet);
}
