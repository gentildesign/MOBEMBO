shader_type spatial;
render_mode cull_disabled;
// The Congo: brown, laden with silt, opaque below a metre. Opaque on purpose, so that it receives screen-space reflections.
global uniform sampler2D height_map : filter_linear, repeat_disable;
global uniform sampler2D height_far : filter_linear, repeat_disable;
global uniform sampler2D flow_map : filter_linear, repeat_disable;
global uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
global uniform float river_clock;
global uniform float river_chop;
global uniform float rain;
global uniform float night;
global uniform vec3 sun_dir;
uniform sampler2D ripples : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D foam : filter_linear_mipmap, repeat_enable;
uniform sampler2D wake : filter_linear, repeat_disable;
uniform vec3 wake_area = vec3(0.0, 0.0, 256.0); // centre x, centre z, width
uniform vec3 silt : source_color = vec3(0.235, 0.165, 0.082);
uniform vec3 deep : source_color = vec3(0.075, 0.060, 0.036);
uniform vec4 hulls[16]; // x, z, sin, cos of the heading
uniform vec4 hull_size[16]; // half length, half beam, stern width, sharpness
uniform int hull_count = 0;
varying vec3 w;
varying float far;
varying float sheltered;
const vec2 SIZE = vec2(8192.0, 6144.0);
const vec2 FAR = vec2(16384.0, 12288.0);
// direction (radians, from north, clockwise), length, height, phase: same table as river.gd
const vec4 WAVES[6] = { vec4(1.1868, 17.0, 0.30, 0.0), vec4(1.6057, 11.3, 0.24, 1.7), vec4(0.6458, 7.1, 0.17, 4.1), vec4(2.0071, 4.6, 0.10, 2.6), vec4(0.1745, 3.1, 0.06, 5.2), vec4(1.3963, 2.2, 0.04, 0.9) };

float bed(vec2 p) {
	vec2 e = SIZE * 0.5 - 8.0 - abs(p);
	return min(e.x, e.y) > 0.0 ? textureLod(height_map, p / SIZE + 0.5, 0.0).r : textureLod(height_far, p / FAR + 0.5, 0.0).r;
}
// Height in x, slope in yz. Waves too short for the distance are left out.
vec3 waves(vec2 p, float reach) {
	vec3 s = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		float k = TAU / WAVES[i].y;
		vec2 d = vec2(sin(WAVES[i].x), -cos(WAVES[i].x)) * k;
		float f = dot(d, p) - sqrt(9.81 * k) * river_clock + WAVES[i].w;
		float a = WAVES[i].z * smoothstep(WAVES[i].y * 60.0, WAVES[i].y * 22.0, reach);
		s += vec3(a * sin(f), d * a * cos(f));
	}
	return s * river_chop * 0.5;
}
void vertex() {
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	far = distance(p.xz, CAMERA_POSITION_WORLD.xz);
	sheltered = clamp(-bed(p.xz) / 2.5, 0.12, 1.0);
	float h = waves(p.xz, far).x * sheltered;
	vec2 q = (p.xz - wake_area.xy) / wake_area.z + 0.5;
	vec2 e = smoothstep(vec2(0.0), vec2(0.06), q) * smoothstep(vec2(1.0), vec2(0.94), q);
	h += textureLod(wake, q, 0.0).r * e.x * e.y * smoothstep(110.0, 60.0, far);
	VERTEX.y += h;
	w = p + vec3(0.0, h, 0.0);
	NORMAL = vec3(0.0, 1.0, 0.0);
	TANGENT = vec3(1.0, 0.0, 0.0);
	BINORMAL = vec3(0.0, 0.0, 1.0);
}
vec2 slope_of(vec3 n) { return -(n.xy * 2.0 - 1.0); }
// Ripples carried by the current, in two phases that cross-fade
vec2 detail(vec2 p, vec2 flow, float size, float speed) {
	float t = river_clock * speed;
	float a = fract(t), b = fract(t + 0.5);
	vec2 n1 = slope_of(texture(ripples, (p - flow * a / speed) / size).xyz);
	vec2 n2 = slope_of(texture(ripples, (p - flow * b / speed) / size + 0.37).xyz);
	return mix(n1, n2, abs(a * 2.0 - 1.0));
}
float carried(sampler2D tex, vec2 p, vec2 flow, float size, float speed) {
	float t = river_clock * speed;
	float a = fract(t), b = fract(t + 0.5);
	return mix(texture(tex, (p - flow * a / speed) / size).r, texture(tex, (p - flow * b / speed) / size + 0.37).r, abs(a * 2.0 - 1.0));
}
void fragment() {
	// No river inside a hull
	for (int i = 0; i < hull_count; i++) {
		vec2 d = w.xz - hulls[i].xy;
		if (dot(d, d) < 500.0) {
			float along = (d.x * hulls[i].z - d.y * hulls[i].w) / hull_size[i].x; // +1 at the bow
			float across = abs(d.x * hulls[i].w + d.y * hulls[i].z) / hull_size[i].y;
			float b = 1.0 - pow(abs(along), hull_size[i].w) * (along > 0.0 ? 1.0 : 1.0 - hull_size[i].z);
			if (abs(along) < 0.985 && across < b * 0.90) discard;
		}
	}
	float depth = max(-bed(w.xz), 0.0) + w.y;
	vec2 flow = texture(flow_map, w.xz / FAR + 0.5).rg;
	float speed = length(flow);
	vec3 big = waves(w.xz, far * 0.45) * sheltered;
	float gust = texture(macro_noise, w.xz / 640.0 + river_clock * 0.0023).r;
	float gust2 = texture(macro_noise, w.zx / 170.0 - river_clock * 0.006).r;
	// Slicks and gusts: the surface is never evenly rough
	float rough = mix(0.35, 1.25, smoothstep(0.32, 0.68, gust * 0.6 + gust2 * 0.4)) * mix(0.55, 1.35, river_chop);
	vec2 s = big.yz;
	float px = length(fwidth(w.xz));
	s += detail(w.xz, flow, 6.3, 0.25) * 0.72 * rough * smoothstep(0.5, 0.02, px);
	s += detail(w.zx * vec2(1.0, -1.0), flow.yx * vec2(1.0, -1.0), 27.0, 0.11).yx * vec2(-1.0, 1.0) * 0.46 * rough * smoothstep(2.6, 0.2, px);
	s += slope_of(texture(ripples, (w.xz - flow * river_clock * 0.6) / 173.0).xyz) * 0.13 * rough;
	// Boils and seams where the current runs hard
	float boil = carried(macro_noise, w.xz, flow * 0.9, 34.0, 0.05);
	s += vec2(dFdx(boil), dFdy(boil)) * 0.0;
	if (rain > 0.01 && far < 70.0) {
		vec2 c = w.xz * 3.2;
		vec2 id = floor(c);
		vec2 h2 = fract(sin(vec2(dot(id, vec2(127.1, 311.7)), dot(id, vec2(269.5, 183.3)))) * 43758.5);
		float t = fract(river_clock * 1.7 + h2.x * 7.0);
		vec2 v = fract(c) - 0.25 - h2 * 0.5;
		float r = length(v);
		s += normalize(v + 1e-4) * sin((r - t * 0.5) * 42.0) * smoothstep(0.09, 0.0, abs(r - t * 0.5)) * (1.0 - t) * rain * 0.5 * smoothstep(70.0, 20.0, far);
	}
	vec2 q = (w.xz - wake_area.xy) / wake_area.z + 0.5;
	float white = 0.0;
	if (q.x > 0.002 && q.y > 0.002 && q.x < 0.998 && q.y < 0.998) {
		vec2 e = smoothstep(vec2(0.0), vec2(0.06), q) * smoothstep(vec2(1.0), vec2(0.94), q);
		float t = 1.0 / float(textureSize(wake, 0).x);
		float m = wake_area.z * t * 2.0;
		s += vec2(texture(wake, q + vec2(t, 0.0)).r - texture(wake, q - vec2(t, 0.0)).r, texture(wake, q + vec2(0.0, t)).r - texture(wake, q - vec2(0.0, t)).r) / m * e.x * e.y * 1.2;
		white = texture(wake, q).b * e.x * e.y;
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-s.x, 1.0, -s.y)), 0.0)).xyz);
	float fo = carried(foam, w.xz, flow, 5.2, 0.16) * 0.62 + texture(foam, w.xz / 1.7 + s * 0.05).r * 0.38;
	float lap = 0.5 + 0.5 * sin(river_clock * 0.9 + (gust2 + gust) * 26.0);
	float shore = smoothstep(0.34, 0.02, depth + (lap - 0.5) * 0.09) * 0.55;
	float crest = smoothstep(0.62, 1.0, river_chop) * smoothstep(0.18, 0.42, w.y) * 0.7;
	float f = clamp(smoothstep(1.02 - white - shore - crest, 1.42 - white - shore - crest, fo + 0.42), 0.0, 1.0) * clamp((white + shore + crest) * 2.0, 0.0, 1.0);
	// Light spread by the silt; shallows show the bed
	float murk = 1.0 - exp(-depth * 1.35);
	vec3 bedc = mix(vec3(0.30, 0.225, 0.135), vec3(0.17, 0.12, 0.07), smoothstep(0.0, 0.5, depth)) * mix(0.8, 1.15, texture(macro_noise, w.xz / 3.1 + s * 0.12).r);
	vec3 body = mix(silt, deep, smoothstep(0.8, 7.0, depth) * 0.72) * mix(0.84, 1.14, boil) * (1.0 + clamp(w.y, -0.2, 0.5) * 0.7);
	vec3 col = mix(bedc, body, murk);
	ALBEDO = mix(col, vec3(0.62, 0.56, 0.46), f * 0.82);
	ROUGHNESS = clamp(mix(0.045 + smoothstep(30.0, 1500.0, far) * 0.17 * rough + rain * 0.10, 0.75, f), 0.03, 1.0);
	SPECULAR = mix(0.42, 0.2, f);
	METALLIC = 0.0;
}
