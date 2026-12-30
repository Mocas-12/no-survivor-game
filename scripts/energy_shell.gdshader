shader_type spatial;
// Shield skin: bright grazing rim, faint hexagonal lattice, nearly clear centre.
render_mode unshaded, blend_add, cull_back, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.5, 0.8, 1.0, 0.2);
float hex_edge(vec2 p) {
	vec2 s = vec2(1.0, 1.7320508);
	vec2 a = mod(p, s) - s * 0.5;
	vec2 b = mod(p + s * 0.5, s) - s * 0.5;
	vec2 g = dot(a, a) < dot(b, b) ? a : b;
	g = abs(g);
	return smoothstep(0.42, 0.5, max(dot(g, normalize(s)), g.x));
}
void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = pow(1.0 - facing, 2.6);
	float sweep = 0.5 + 0.5 * sin(UV.y * 18.0 - TIME * 3.0);
	float lattice = hex_edge(UV * vec2(26.0, 15.0)) * (0.10 + 0.22 * sweep) * (0.25 + rim);
	ALBEDO = tint.rgb * (rim * 1.5 + lattice) * tint.a * 4.0;
}
