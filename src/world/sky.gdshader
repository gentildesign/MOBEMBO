shader_type sky;
// Equatorial sky: haze, tall clouds, stars.
uniform float cloud_cover = 0.45;
uniform float haze = 0.4;
uniform float storm = 0.0;
uniform float flash = 0.0;
uniform float clock = 0.0;
uniform vec3 sun = vec3(0.0, 1.0, 0.0);
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;

vec3 air(vec3 d, vec3 s) {
	float up = max(d.y, 0.0);
	float path = 1.0 / (up + 0.12 * exp(-up * 6.0) + 0.02);
	float sh = clamp(s.y, -0.2, 1.0);
	float spath = 1.0 / (max(sh, 0.0) + 0.10);
	vec3 br = vec3(0.058, 0.135, 0.331);
	vec3 through = exp(-br * spath * 0.42 - vec3(0.03, 0.045, 0.07) * haze * spath);
	float mu = dot(d, s);
	float ray = 0.75 * (1.0 + mu * mu);
	float g = 0.78;
	float mie = 0.12 * (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * mu, 1.5);
	vec3 sc = br * ray + vec3(0.11, 0.105, 0.095) * haze * (mie * 3.2 + 0.35);
	vec3 ext = br + vec3(0.12) * haze;
	vec3 c = sc / ext * (1.0 - exp(-ext * path * 0.33)) * through * 1.55;
	float day = smoothstep(-0.16, 0.10, s.y);
	return c * day + vec3(0.0035, 0.006, 0.013) * (1.0 - day);
}
float fbm(vec2 p) {
	return texture(noise, p).r * 0.55 + texture(noise, p * 2.13 + 0.31).r * 0.27 + texture(noise, p * 5.1 + 0.77).r * 0.13 + texture(noise, p * 11.7).r * 0.06;
}
// Thickness of the cloud over a point of the sky, 0 = none
float cloud(vec2 p) {
	float n = fbm(p) + (texture(noise, p * 0.23 + 0.5).r - 0.5) * 0.5;
	return max(0.0, n - mix(0.78, 0.30, cloud_cover) + storm * 0.34) * 3.4;
}
void sky() {
	vec3 d = EYEDIR;
	vec3 s = normalize(sun);
	vec3 e = normalize(vec3(d.x, max(d.y, 0.0), d.z));
	vec3 c = air(e, s);
	float day = smoothstep(-0.12, 0.12, s.y);
	c = mix(c, vec3(dot(c, vec3(0.33))) * vec3(0.72, 0.78, 0.86) * 0.55, storm * 0.8);
	vec3 tint = mix(vec3(1.0, 0.36, 0.12), vec3(1.0, 0.95, 0.88), smoothstep(-0.05, 0.34, s.y));
	if (d.y > -0.02) {
		float up = max(e.y, 0.012);
		vec2 p = e.xz / (up + 0.13) * 0.16 + vec2(clock * 0.00016, clock * 0.00007);
		float thick = cloud(p);
		float k = smoothstep(0.0, 0.34, thick);
		if (k > 0.001) {
			vec2 toward = (s.xz + 1e-4) / (abs(s.y) + 0.35) * 0.011;
			// Sunlight has crossed what lies between the point and the sun; the bellies are grey
			// (the reflected sky, redrawn every frame, does without the march)
			float path = AT_CUBEMAP_PASS ? thick * 0.9 : cloud(p + toward) * 0.6 + cloud(p + toward * 2.6) * 0.5;
			float shade = exp(-path * 1.25) * 0.78 + 0.22 * exp(-thick * 1.1);
			float rim = pow(max(dot(e, s), 0.0), 9.0) * (1.0 - k) * 1.4;
			vec3 lit = (tint * (1.32 * shade + rim) + vec3(0.30, 0.35, 0.42) * mix(0.95, 0.5, min(thick, 1.0))) * mix(0.012, 1.0, day);
			lit = mix(lit, c * 0.9 + 0.02 * day, 0.15);
			lit = mix(lit, vec3(0.20, 0.23, 0.27) * (0.45 + shade) * mix(0.03, 1.0, day), storm * 0.85);
			// Once the sun is well down only a little moonlight is left on them
			lit = mix(lit, vec3(0.010, 0.014, 0.022) * (0.4 + shade), smoothstep(-0.04, -0.16, sun.y));
			lit += flash * vec3(0.8, 0.85, 1.0) * k;
			c = mix(c, lit, k * smoothstep(0.0, 0.14, e.y) * 0.96);
		}
		if (day < 0.9) {
			vec3 g = floor(e * 210.0);
			float h = fract(sin(dot(g, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
			c += vec3(0.9, 0.95, 1.0) * step(0.9975, h) * smoothstep(0.45, 0.1, length(fract(e * 210.0) - 0.5)) * (1.0 - day) * (1.0 - k) * smoothstep(0.03, 0.3, e.y) * 0.5;
		}
		if (!AT_CUBEMAP_PASS) {
			float disc = smoothstep(0.99990, 0.99996, dot(d, s));
			c += tint * disc * 26.0 * (1.0 - k) * (1.0 - storm) * step(0.0, d.y);
		}
	}
	COLOR = c;
}
