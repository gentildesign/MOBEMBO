shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// COLOR: r occlusion, g sway, b dice
global uniform float wind;
global uniform float river_clock;
global uniform float rain;
uniform sampler2D leaves : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float cutoff = 0.42;
varying flat vec3 tint;
void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	float d = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
	tint = mix(vec3(0.72, 0.86, 0.66), vec3(1.10, 1.02, 0.80), d);
	float t = river_clock * (0.9 + 0.5 * wind);
	vec3 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float gust = sin(t * 0.7 + dot(p.xz, vec2(0.021, 0.034))) * 0.5 + 0.5;
	vec3 s = vec3(sin(t * 1.3 + p.x * 0.35 + COLOR.b * 6.0), 0.35 * sin(t * 2.1 + p.z * 0.5 + COLOR.b * 9.0), cos(t * 1.1 + p.z * 0.31));
	VERTEX += (inverse(MODEL_MATRIX) * vec4(s * COLOR.g * wind * (0.10 + 0.22 * gust), 0.0)).xyz;
}
void fragment() {
	vec4 t = texture(leaves, UV);
	// Mipmaps thin the leaves out: give some of the cover back
	vec2 q = UV * vec2(textureSize(leaves, 0));
	float lod = max(0.0, 0.5 * log2(max(dot(dFdx(q), dFdx(q)), dot(dFdy(q), dFdy(q)))));
	ALPHA = t.a * (1.0 + lod * 0.28);
	ALPHA_SCISSOR_THRESHOLD = cutoff;
	ALBEDO = t.rgb * tint * 1.02;
	AO = COLOR.r;
	AO_LIGHT_AFFECT = 0.65;
	ROUGHNESS = mix(0.62, 0.35, rain);
	SPECULAR = 0.3;
	BACKLIGHT = t.rgb * vec3(0.32, 0.38, 0.12) * COLOR.r;
	// Same light on both faces: the normals follow the crown, not the card
	NORMAL = FRONT_FACING ? NORMAL : -NORMAL;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
