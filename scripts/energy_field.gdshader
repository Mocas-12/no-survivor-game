shader_type spatial;
// Luminous fields on one quad: 0 deflector arc, 1 command corona, 2 tractor cone, 3 reel-in tether.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D turbulence : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.4, 0.85, 1.0, 1.0);
uniform int mode = 0;
uniform float clock = 0.0;
uniform float strength = 1.0;
uniform float open = 1.0;        // 0..1 deployment
uniform vec4 impact_a = vec4(0.0, 0.0, 9.0, 0.0);   // xy position, z age
uniform vec4 impact_b = vec4(0.0, 0.0, 9.0, 0.0);
float cell(vec2 p) {
	vec2 s = vec2(1.0, 1.7320508), a = mod(p, s) - s * 0.5, b = mod(p + s * 0.5, s) - s * 0.5;
	vec2 g = abs(dot(a, a) < dot(b, b) ? a : b);
	return smoothstep(0.38, 0.5, max(dot(g, normalize(s)), g.x));
}
float ripple(vec2 p, vec4 hit) {
	if (hit.z > 0.6) return 0.0;
	float d = length(p - hit.xy);
	return exp(-pow((d - hit.z * 1.5) * 9.0, 2.0)) * (1.0 - hit.z / 0.6) + exp(-d * d * 40.0) * max(0.0, 1.0 - hit.z * 5.0);
}
void fragment() {
	vec2 p = (UV - 0.5) * vec2(2.0, -2.0);
	float r = length(p); float angle = atan(p.x, p.y);
	vec3 light = vec3(0.0);
	float n = texture(turbulence, p * 0.35 + vec2(clock * 0.05, -clock * 0.09)).r;
	float fine = texture(turbulence, p * 1.1 - vec2(clock * 0.12, clock * 0.05)).g;
	if (mode == 0) {
		// Curved shell seen edge-on: density rises toward the rim like a real transparent dome.
		float half_angle = mix(0.35, 1.18, open);
		float mask = 1.0 - smoothstep(half_angle * 0.72, half_angle, abs(angle) + (n - 0.5) * 0.18);
		float shell = r / 0.86;
		float depth = shell < 1.0 ? 1.0 / sqrt(max(1.0 - shell * shell, 0.012)) : 0.0;
		float skin = clamp((depth - 1.0) * 0.16, 0.0, 1.0) * smoothstep(0.42, 0.80, shell);
		float edge = exp(-pow((shell - 0.985) * 42.0, 2.0));
		vec2 dome = vec2(angle * 7.0, asin(clamp(shell, 0.0, 1.0)) * 6.5);
		float lattice = cell(dome) * smoothstep(0.50, 0.95, shell) * (1.0 - smoothstep(0.985, 1.0, shell));
		float hits = ripple(p, impact_a) + ripple(p, impact_b);
		light += tint.rgb * (skin * (0.35 + 0.5 * fine) + lattice * (0.10 + 0.22 * n + hits * 1.6));
		light += mix(tint.rgb, vec3(1.0), 0.55) * edge * (0.45 + 0.5 * fine);
		light += mix(tint.rgb, vec3(1.0), 0.5) * hits * smoothstep(0.35, 0.8, shell) * (1.0 - smoothstep(1.0, 1.02, shell));
		light *= mask * open;
	} else if (mode == 1) {
		// Veteran's corona: uneven plasma tongues licking off the hull, no drawn circle.
		vec2 out_dir = p / max(r, 0.05);
		// Two overlapping outward cycles: the flow never stretches however long the craft lives.
		float t0 = fract(clock * 0.45), t1 = fract(clock * 0.45 + 0.5);
		float s0 = texture(turbulence, p * 0.42 - out_dir * t0 * 0.16 + vec2(floor(clock * 0.45) * 0.37, 0.0)).r;
		float s1 = texture(turbulence, p * 0.42 - out_dir * t1 * 0.16 + vec2(floor(clock * 0.45 + 0.5) * 0.37, 0.5)).r;
		float swirl = mix(s0, s1, abs(t0 * 2.0 - 1.0));
		float base = exp(-pow((r - 0.40) * 3.3, 2.0));
		float tongue = smoothstep(0.20, 0.95, swirl + (0.55 - r) * 0.5) * base;
		light += tint.rgb * (base * 0.16 + tongue * 0.42) + mix(tint.rgb, vec3(1.0), 0.4) * tongue * tongue * 0.16;
	} else if (mode == 2) {
		// Gravity well: faint shells converging on the emitter.
		// Dust drawn in along curved arms; no closed circles.
		float arm = angle * 2.0 + log(r + 0.06) * 5.5 + clock * 2.6;
		float streak = pow(0.5 + 0.5 * sin(arm * 1.0 + (n - 0.5) * 7.0), 5.0) * smoothstep(0.30, 0.75, fine);
		light += tint.rgb * streak * smoothstep(0.14, 0.32, r) * (1.0 - smoothstep(0.35, 0.95, r)) * 0.27;
	} else {
		float x = p.x + (n - 0.5) * 0.5 * (1.0 - abs(p.y));
		float flow = pow(0.5 + 0.5 * sin(UV.y * 30.0 - clock * 18.0), 3.0);
		light += tint.rgb * exp(-x * x * 9.0) * (0.20 + flow * 0.55) + vec3(1.0) * exp(-x * x * 120.0) * 0.25;
		light *= smoothstep(1.0, 0.8, abs(p.y));
	}
	light *= 1.0 - smoothstep(0.90, 1.0, max(abs(p.x), abs(p.y)));
	ALBEDO = light * strength;
}
