shader_type spatial;
// Clothes whose colours turn around the wheel: one wax print gives seven.
render_mode cull_disabled;
uniform sampler2D cloth : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform sampler2D weave : hint_normal, filter_linear_mipmap;
uniform vec4 tint : source_color = vec4(1.0);
uniform float turn = 0.0;
void fragment() {
	vec3 c = texture(cloth, UV).rgb * tint.rgb;
	vec3 k = vec3(0.57735);
	vec3 r = c * cos(turn) + cross(k, c) * sin(turn) + k * dot(k, c) * (1.0 - cos(turn));
	ALBEDO = max(r, vec3(0.0)) * 0.95;
	NORMAL_MAP = texture(weave, UV).rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
}
