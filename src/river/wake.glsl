#[compute]
#version 450
// Shallow ripples and foam around the player. r = height, g = previous height, b = foam.
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(rgba16f, set = 0, binding = 0) uniform restrict readonly image2D from;
layout(rgba16f, set = 0, binding = 1) uniform restrict writeonly image2D to;
struct Hull { vec4 place; vec4 size; vec4 move; }; // x z sin cos | half length, half beam, push, foam | flow
layout(set = 0, binding = 2, std430) restrict readonly buffer Hulls { Hull hull[]; };
layout(push_constant, std430) uniform Push { ivec2 shift; int count; float cell; vec2 centre; vec2 drift; } p;

vec4 at(ivec2 c) {
	ivec2 n = imageSize(from);
	return (c.x < 0 || c.y < 0 || c.x >= n.x || c.y >= n.y) ? vec4(0.0) : imageLoad(from, c);
}
void main() {
	ivec2 n = imageSize(from);
	ivec2 c = ivec2(gl_GlobalInvocationID.xy) + p.shift;
	vec4 o = at(c);
	float l = at(c + ivec2(1, 0)).r + at(c - ivec2(1, 0)).r + at(c + ivec2(0, 1)).r + at(c - ivec2(0, 1)).r;
	float h = (o.r * 2.0 - o.g) + (l - 4.0 * o.r) * 0.16;
	h = mix(h, l * 0.25, 0.018) * 0.9925;
	// Foam rides the current and fades
	vec2 b = vec2(c) - p.drift;
	ivec2 i = ivec2(floor(b));
	vec2 f = b - vec2(i);
	float foam = mix(mix(at(i).b, at(i + ivec2(1, 0)).b, f.x), mix(at(i + ivec2(0, 1)).b, at(i + ivec2(1, 1)).b, f.x), f.y) * 0.9945 - 0.0006;
	vec2 w = p.centre + (vec2(gl_GlobalInvocationID.xy) + 0.5 - vec2(n) * 0.5) * p.cell;
	for (int k = 0; k < p.count; k++) {
		vec2 d = w - hull[k].place.xy;
		float R = hull[k].size.x + 4.0;
		if (dot(d, d) > R * R) continue;
		float along = d.x * hull[k].place.z - d.y * hull[k].place.w;
		float across = d.x * hull[k].place.w + d.y * hull[k].place.z;
		float L = hull[k].size.x, B = hull[k].size.y;
		float bow = exp(-pow((along - L * 0.78) / (L * 0.16 + 0.35), 2.0) - pow(across / (B * 0.9 + 0.2), 2.0));
		float mid = exp(-pow((along + L * 0.55) / (L * 0.30 + 0.4), 2.0) - pow(across / (B * 0.95 + 0.2), 2.0));
		h += (bow - mid * 0.8) * hull[k].size.z;
		float edge = exp(-pow((abs(across) - B * (1.0 - pow(clamp(along / L, 0.0, 1.0), 2.5))) / 0.28, 2.0)) * smoothstep(-1.0, 0.2, along / L) * smoothstep(1.06, 0.9, along / L);
		float jet = exp(-pow((along + L + 0.7) / 0.9, 2.0) - pow(across / (B * 0.55 + 0.12), 2.0));
		foam = max(foam, clamp(jet * hull[k].size.w + edge * hull[k].size.w * 0.5, 0.0, 1.0));
	}
	imageStore(to, ivec2(gl_GlobalInvocationID.xy), vec4(clamp(h, -0.8, 0.8), o.r, clamp(foam, 0.0, 1.0), 1.0));
}
