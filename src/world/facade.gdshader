shader_type spatial;
// Walls and roofs of the two capitals. COLOR: r kind, g seed, b floors, a 1 = wall, 0 = roof, 0.5 = slab or edge.
// Kinds: 0 house, 1 modernist block, 2 tower, 3 warehouse, 4 Tour Nabemba. UV: metres. UV2: wall length, height.
global uniform float night;
global uniform float rain;
global uniform sampler2D macro_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D plaster_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tin_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D tin_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rust_col : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 w;
float h1(float n) { return fract(sin(n * 91.345) * 47453.5453); }
float h2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float inside(vec2 p, vec2 a, vec2 b, float soft) {
	vec2 q = smoothstep(a - soft, a + soft, p) * smoothstep(b + soft, b - soft, p);
	return q.x * q.y;
}
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	int kind = int(COLOR.r * 8.0 + 0.5);
	float seed = COLOR.g * 255.0;
	float dist = -VERTEX.z;
	float stain = texture(macro_noise, vec2(UV.x / 9.0 + seed * 0.13, UV.y / 26.0)).r;
	float blot = texture(macro_noise, w.xz / 7.0 + w.y / 11.0).r;
	vec3 pal[8] = { vec3(0.86, 0.82, 0.72), vec3(0.88, 0.74, 0.50), vec3(0.72, 0.78, 0.78), vec3(0.84, 0.62, 0.48), vec3(0.78, 0.84, 0.74), vec3(0.90, 0.88, 0.84), vec3(0.62, 0.72, 0.80), vec3(0.80, 0.70, 0.62) };
	vec3 paint = pal[int(h1(seed) * 7.99)];
	float px = max(fwidth(UV.x), fwidth(UV.y));
	if (COLOR.a < 0.25) {
		// Roofs
		if (kind == 0 || kind == 3) {
			float pick = h1(seed + 3.0);
			vec3 tin = mix(texture(tin_col, UV / 2.4).rgb * 1.15, texture(rust_col, UV / 2.4).rgb, smoothstep(0.35, 0.65, blot * 0.75 + pick * 0.55 - 0.12));
			tin *= pick < 0.16 ? vec3(0.55, 0.72, 0.92) : pick < 0.30 ? vec3(0.95, 0.50, 0.42) : pick < 0.38 ? vec3(0.55, 0.80, 0.58) : vec3(1.0);
			ALBEDO = tin * 0.86;
			NORMAL_MAP = texture(tin_nor, UV / 2.4).rgb;
			ROUGHNESS = mix(0.62, 0.25, rain * 0.7);
			METALLIC = 0.12;
		} else {
			ALBEDO = texture(concrete_col, UV / 5.0).rgb * mix(0.62, 1.0, blot) * mix(1.0, 0.6, rain * 0.7);
			ROUGHNESS = mix(0.9, 0.3, rain * 0.7);
		}
		SPECULAR = 0.35;
	} else {
		vec3 tex = texture(plaster_col, UV / 3.3).rgb;
		tex /= 0.62;
		vec3 wall = paint * mix(vec3(1.0), tex, 0.8);
		float r = 0.88;
		float glass = 0.0;
		float lamp = 0.0;
		vec3 n = texture(plaster_nor, UV / 3.3).rgb;
		float H = 3.2;
		float bay = kind == 0 ? 2.9 : kind == 2 ? 1.6 : 3.4;
		float bays = max(1.0, floor(UV2.x / bay));
		bay = UV2.x / bays;
		vec2 cell = vec2(floor(UV.x / bay), floor(UV.y / H));
		vec2 q = vec2(fract(UV.x / bay) * bay, fract(UV.y / H) * H);
		float dice = h2(cell + seed);
		float soft = clamp(px * 0.7, 0.012, 0.6);
		bool wide = UV2.x > 1.7;
		float style = h1(seed + 9.0);
		if (kind == 0 && wide && COLOR.a > 0.75) {
			bool door = cell.y < 0.5 && mod(cell.x + seed, 4.0) < 0.5;
			vec2 a = door ? vec2(bay * 0.5 - 0.48, 0.0) : vec2(bay * 0.5 - 0.62, 1.05);
			vec2 b = door ? vec2(bay * 0.5 + 0.48, 2.15) : vec2(bay * 0.5 + 0.62, 2.25);
			if (dice > 0.24 || door) {
				float frame = inside(q, a - 0.10, b + 0.10, soft);
				float hole = inside(q, a, b, soft);
				wall = mix(wall, vec3(0.80, 0.77, 0.70), (frame - hole) * 0.8);
				if (door) wall = mix(wall, mix(vec3(0.24, 0.13, 0.07), vec3(0.15, 0.28, 0.34), step(0.5, style)), hole);
				else {
					glass = hole;
					float bars = smoothstep(0.022 + px, 0.012, abs(fract(q.x * 7.0) - 0.5) / 7.0) * hole * smoothstep(0.08, 0.02, px);
					glass *= 1.0 - bars * 0.8;
				}
				wall *= 1.0 - 0.45 * inside(q, vec2(a.x, b.y - 0.02), vec2(b.x, b.y + 0.12), 0.05);
			}
			wall *= mix(0.62, 1.0, smoothstep(0.0, 0.75, UV.y + stain * 0.5 - 0.2));
		} else if (kind == 1 && wide && COLOR.a > 0.75) {
			// Slabs, loggias, sun-breakers: Kinshasa's modernism of the fifties and sixties
			float slab = smoothstep(0.34 + soft, 0.34 - soft, q.y);
			bool shop = cell.y < 0.5;
			if (shop) {
				float hole = inside(q, vec2(0.22, 0.12), vec2(bay - 0.22, 2.6), soft);
				vec3 shut = mix(vec3(0.16, 0.30, 0.44), vec3(0.44, 0.42, 0.38), step(0.5, dice)) * (0.75 + 0.25 * sin(q.y * 60.0) * smoothstep(0.05, 0.01, px));
				wall = mix(wall, shut, hole);
				glass = hole * step(0.72, dice);
			} else if (style < 0.38) {
				float hole = inside(q, vec2(0.14, 1.25), vec2(bay - 0.14, 2.95), soft);
				float rail = inside(q, vec2(0.0, 0.34), vec2(bay, 1.22), soft);
				wall = mix(wall, paint * vec3(0.80, 0.86, 0.92) * 0.92, rail * 0.6);
				wall = mix(wall, wall * 0.16, hole);
				glass = hole * step(0.35, h2(cell * 1.7 + seed)) * inside(q, vec2(0.6, 1.2), vec2(bay - 0.6, 2.6), soft);
			} else if (style < 0.68) {
				float hole = inside(q, vec2(0.10, 0.95), vec2(bay - 0.10, 2.55), soft);
				glass = hole;
				float fin = smoothstep(0.07 + soft, 0.07 - soft, abs(fract(q.x / bay * 4.0) - 0.5) / 4.0 * bay) * step(0.34, q.y);
				glass *= 1.0 - fin;
				wall = mix(wall, paint * 1.08, fin * 0.6);
				wall *= 1.0 - 0.5 * inside(q, vec2(0.1, 2.35), vec2(bay - 0.1, 2.6), 0.1);
			} else {
				float hole = inside(q, vec2(bay * 0.5 - 0.85, 0.95), vec2(bay * 0.5 + 0.85, 2.45), soft);
				glass = hole * (1.0 - smoothstep(0.05 + soft, 0.03, abs(q.x - bay * 0.5)));
				float ac = inside(q, vec2(bay * 0.5 + 0.95, 1.0), vec2(bay * 0.5 + 1.6, 1.5), soft) * step(0.55, dice);
				wall = mix(wall, vec3(0.72) * (0.7 + 0.3 * step(0.5, fract(q.y * 16.0))), ac);
			}
			wall = mix(wall, mix(paint, vec3(0.88, 0.86, 0.82), 0.6) * 0.95, slab * 0.85);
			wall *= mix(1.0, 0.64, smoothstep(0.42, 0.75, stain) * 0.8);
		} else if (kind == 2 && COLOR.a > 0.75) {
			if (style < 0.55) {
				glass = 1.0 - max(smoothstep(0.05 + soft, 0.05 - soft, min(q.x, bay - q.x)), smoothstep(0.42 + soft, 0.42 - soft, q.y) * 0.65);
				wall = mix(vec3(0.10, 0.16, 0.20), vec3(0.42, 0.44, 0.45), style);
			} else {
				glass = inside(q, vec2(-1.0, 1.0), vec2(bay + 1.0, 2.6), soft);
				wall = mix(vec3(0.86, 0.85, 0.82), paint, 0.25) * mix(1.0, 0.8, smoothstep(0.5, 0.8, stain));
			}
		} else if (kind == 3) {
			float sheet = step(1.4, UV.y);
			wall = mix(texture(concrete_col, UV / 4.0).rgb, mix(texture(tin_col, UV.yx / 2.4).rgb * mix(vec3(0.75, 0.88, 1.0), vec3(1.0, 0.95, 0.82), style), texture(rust_col, UV.yx / 2.4).rgb, smoothstep(0.42, 0.72, stain + (style - 0.5) * 0.3)), sheet);
			n = mix(n, texture(tin_nor, UV.yx / 2.4).grb, sheet);
			float gate = inside(vec2(mod(UV.x, 14.0), UV.y), vec2(4.6, 0.0), vec2(9.4, 4.2), soft);
			wall = mix(wall, vec3(0.13, 0.24, 0.36) * (0.8 + 0.2 * sin(UV.x * 22.0) * smoothstep(0.1, 0.02, px)), gate * 0.9);
			r = 0.7;
		} else if (kind == 4) {
			float rib = smoothstep(0.28 + soft, 0.28 - soft, min(q.x, bay - q.x));
			glass = (1.0 - rib) * smoothstep(0.7 - soft, 0.7 + soft, q.y);
			wall = vec3(0.70, 0.74, 0.78);
		}
		wall *= mix(1.0, 0.72, smoothstep(0.45, 0.85, stain) * step(0.5, COLOR.a));
		// Behind the panes: dark by day, a few lamps by night
		vec3 pane = mix(vec3(0.030, 0.040, 0.046), vec3(0.05, 0.10, 0.13), kind == 2 ? 0.8 : 0.0);
		float curtain = step(0.6, h2(cell * 3.1 + seed)) * (kind == 2 ? 0.2 : 0.55);
		pane = mix(pane, vec3(0.30, 0.27, 0.22), curtain * 0.5);
		float on = step(kind == 0 ? 0.52 : 0.62, h2(cell * 2.3 + seed * 1.9)) * night;
		vec3 warm = mix(vec3(1.0, 0.66, 0.34), vec3(0.82, 0.92, 1.0), step(0.66, h2(cell + 5.0 + seed)));
		EMISSION = warm * glass * on * (0.55 + dice) * 1.3;
		ALBEDO = mix(wall * 0.80, pane, glass);
		ROUGHNESS = mix(r, kind == 2 || kind == 4 ? 0.06 : 0.14, glass);
		SPECULAR = mix(0.3, 0.75, glass);
		NORMAL_MAP = mix(n, vec3(0.5, 0.5, 1.0), glass);
		NORMAL_MAP_DEPTH = 0.8 * smoothstep(260.0, 60.0, dist);
	}
}
