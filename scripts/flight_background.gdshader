shader_type spatial;
// Painted nebula plate, two drifting gas veils for depth, and one sparse near star layer.
render_mode unshaded, cull_disabled, fog_disabled;
uniform sampler2D scene_texture : source_color, filter_linear_mipmap;
uniform sampler2D next_texture : source_color, filter_linear_mipmap;
uniform sampler2D cloud_texture : filter_linear_mipmap, repeat_enable;
uniform vec3 gas_from : source_color = vec3(0.1, 0.2, 0.3);
uniform vec3 gas_to : source_color = vec3(0.1, 0.2, 0.3);
uniform float transition = 0.0;
uniform float flight_time = 0.0;
uniform float steer = 0.0;
uniform float brightness = 0.47;
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float stars(vec2 uv, float density, float size) {
	vec2 g = uv * density, id = floor(g), f = fract(g) - 0.5;
	float n = hash(id);
	vec2 offset = (vec2(hash(id + 3.1), hash(id + 7.7)) - 0.5) * 0.7;
	float d = length(f - offset) / size;
	float twinkle = 0.80 + 0.20 * sin(flight_time * (1.0 + n * 2.0) + n * 40.0);
	return (exp(-d * d * 3.0) + exp(-d * 1.6) * 0.18) * step(0.86, n) * twinkle * (0.3 + 0.7 * hash(id + 11.0));
}
void fragment() {
	vec2 uv = clamp(UV + vec2(steer * 0.005, 0.0), vec2(0.0), vec2(1.0));
	vec3 sky = mix(texture(scene_texture, uv).rgb, texture(next_texture, uv).rgb, transition) * brightness;
	vec3 gas = mix(gas_from, gas_to, transition);
	vec2 p = UV * vec2(1.733, 1.0);
	float far = texture(cloud_texture, p * 0.62 + vec2(steer * 0.008, -flight_time * 0.0045)).r;
	float near = texture(cloud_texture, p * 1.15 + vec2(0.37 + steer * 0.016, -flight_time * 0.0110)).r;
	sky += gas * (far * 0.16 + near * far * 0.22);
	sky *= 1.0 - near * (1.0 - far) * 0.22;
	sky += vec3(1.0, 0.95, 0.88) * stars(p + vec2(steer * 0.010, -flight_time * 0.017), 14.0, 0.030) * 0.8;
	ALBEDO = sky + (hash(FRAGCOORD.xy * 0.173) - 0.5) / 170.0;
}
