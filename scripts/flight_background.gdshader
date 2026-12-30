shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D scene_texture : source_color, filter_linear_mipmap;
uniform sampler2D next_texture : source_color, filter_linear_mipmap;
uniform float transition = 0.0;
uniform float flight_time = 0.0;
uniform float steer = 0.0;
// Two sparse star layers drift past the fixed plate; cells are hashed, so nothing visibly tiles.
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float stars(vec2 uv, float density, float size) {
	vec2 g = uv * density, id = floor(g), f = fract(g) - 0.5;
	float n = hash(id);
	vec2 offset = (vec2(hash(id + 3.1), hash(id + 7.7)) - 0.5) * 0.7;
	float d = length(f - offset);
	float twinkle = 0.75 + 0.25 * sin(flight_time * (1.0 + n * 2.0) + n * 40.0);
	return smoothstep(size, 0.0, d) * step(0.80, n) * twinkle * (0.35 + 0.65 * hash(id + 11.0));
}
void fragment() {
	// Stationary distant plates never tile or travel through the screen.
	vec2 uv = clamp(UV + vec2(steer * 0.006 + sin(flight_time * 0.025) * 0.0015, 0.0), vec2(0.0), vec2(1.0));
	ALBEDO = mix(texture(scene_texture, uv).rgb, texture(next_texture, uv).rgb, transition) * 0.95 + vec3(0.006,0.010,0.022);
	vec2 field = UV * vec2(1.733, 1.0) + vec2(steer * 0.004, -flight_time * 0.012);
	ALBEDO += vec3(0.72, 0.84, 1.0) * stars(field, 26.0, 0.050) * 0.55;
	ALBEDO += vec3(1.0, 0.93, 0.82) * stars(field * 1.0 + vec2(steer * 0.006, -flight_time * 0.016), 13.0, 0.034) * 0.95;
	// Break up 8-bit banding in the near-black gradients.
	ALBEDO += (hash(FRAGCOORD.xy * 0.173) - 0.5) / 170.0;
}
