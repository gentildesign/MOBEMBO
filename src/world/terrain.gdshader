shader_type spatial;
// Banks of the river: silt at the water's edge, sand, red laterite, grass, asphalt.
global uniform sampler2D height_map : filter_linear, repeat_disable;
global uniform sampler2D height_far : filter_linear, repeat_disable;
global uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
global uniform float rain;
uniform sampler2D cover : filter_linear, repeat_disable;
uniform sampler2D roads : filter_linear_mipmap, repeat_disable;
uniform sampler2D mud_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D earth_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D road_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool horizon = false;
varying vec3 w;
varying float skirt;
const vec2 SIZE = vec2(8192.0, 6144.0);
const vec2 FAR = vec2(16384.0, 12288.0);

float ground(vec2 p) {
	return horizon ? texture(height_far, p / FAR + 0.5).r : texture(height_map, p / SIZE + 0.5).r;
}
void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	float h = ground(p.xz);
	if (horizon) {
		vec2 e = SIZE * 0.5 - abs(p.xz);
		// The far ring slips under the detailed zone
		h -= smoothstep(10.0, 90.0, min(e.x, e.y)) * 70.0;
	}
	skirt = VERTEX.y;
	VERTEX.y = h + VERTEX.y;
	w = vec3(p.x, h, p.z);
	float c = horizon ? 32.0 : 4.0;
	NORMAL = normalize(vec3(ground(p.xz - vec2(c, 0.0)) - ground(p.xz + vec2(c, 0.0)), 2.0 * c, ground(p.xz - vec2(0.0, c)) - ground(p.xz + vec2(0.0, c))));
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	vec2 g = w.xz / SIZE + 0.5;
	vec4 k = horizon ? vec4(0.0, 0.35, 0.0, 0.2) : texture(cover, g);
	float road = horizon ? 0.0 : texture(roads, g).r;
	float big = texture(macro_noise, w.xz / 310.0).r;
	float mid = texture(macro_noise, w.xz / 37.0).r;
	float fine = texture(macro_noise, w.xz / 5.3).r;
	float sand = clamp(k.b * 1.4 + smoothstep(0.62, 0.72, big) * (1.0 - k.r) * smoothstep(3.0, 1.0, w.y), 0.0, 1.0);
	float wet = smoothstep(0.75, 0.1, w.y + (mid - 0.5) * 0.5);
	float grass = clamp(mix(0.78, 1.1, k.a) + k.r - k.g * 0.34 + (mid - 0.5) * 1.6 + (big - 0.5) * 0.9, 0.0, 1.0);
	grass *= smoothstep(0.25, 1.1, w.y + fine * 0.6) * (1.0 - sand);
	grass = smoothstep(0.22, 0.52, grass + (fine - 0.5) * 0.35);
	vec3 earth = mix(texture(earth_col, w.xz / 3.1).rgb, texture(earth_col, w.xz / 11.0).rgb, 0.4) * mix(vec3(0.95, 0.80, 0.68), vec3(1.10, 0.98, 0.86), big);
	// Sandy, greyed laterite: the ground of the Pool, not the red of the plateaux
	earth = mix(vec3(dot(earth, vec3(0.3, 0.55, 0.15))), earth, 0.34) * vec3(1.10, 1.00, 0.86);
	vec3 gc = mix(texture(grass_col, w.xz / 2.6).rgb, texture(grass_col, w.xz / 13.0).rgb, 0.45) * mix(vec3(0.62, 0.78, 0.42), vec3(0.95, 0.98, 0.60), mid);
	vec3 c = mix(earth, texture(sand_col, w.xz / 3.7).rgb * vec3(1.0, 0.94, 0.82), sand);
	vec3 n = mix(texture(earth_nor, w.xz / 3.1).rgb, texture(sand_nor, w.xz / 3.7).rgb, sand);
	c = mix(c, gc, grass);
	n = mix(n, texture(grass_nor, w.xz / 2.6).rgb, grass);
	vec3 mud = texture(mud_col, w.xz / 2.9).rgb * vec3(0.92, 0.80, 0.66);
	c = mix(c, mix(mud, c, sand * 0.7), wet);
	n = mix(n, texture(mud_nor, w.xz / 2.9).rgb, wet * (1.0 - sand));
	float r = smoothstep(0.35, 0.65, road + (fine - 0.5) * 0.25);
	vec3 tar = texture(road_col, w.xz / 4.0).rgb;
	c = mix(c, mix(earth * 0.95, tar * mix(0.75, 1.05, mid), smoothstep(0.72, 0.9, road + (mid - 0.5) * 0.3)), r * (1.0 - wet));
	n = mix(n, vec3(0.5, 0.5, 1.0), r * 0.7);
	float soak = clamp(wet * 0.9 + rain * 0.6, 0.0, 1.0);
	ALBEDO = c * mix(1.0, 0.52, soak) * mix(0.86, 1.1, big);
	ROUGHNESS = mix(0.92, mix(0.32, 0.5, fine), soak);
	SPECULAR = mix(0.25, 0.5, soak);
	NORMAL_MAP = n;
	NORMAL_MAP_DEPTH = 0.9;
}
