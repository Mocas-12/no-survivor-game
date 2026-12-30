shader_type spatial;
// Small additive falloff behind luminous pickups; cheaper and calmer than full-screen bloom.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color = vec3(1.0);
uniform float strength = 0.42;
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = tint * strength * exp(-r * r * 5.5) * (1.0 - smoothstep(0.75, 1.0, r));
}
