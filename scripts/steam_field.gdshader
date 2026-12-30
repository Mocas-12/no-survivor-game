shader_type spatial;
// Lingering reaction steam: layered, self-shadowed vapour with eroding edges.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D turbulence : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.72, 0.84, 0.90, 1.0);
uniform float clock = 0.0;
uniform float strength = 1.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	vec2 bend = texture(turbulence, p * 0.30 + vec2(0.0, clock * 0.05)).rg - 0.5;
	float a = texture(turbulence, p * 0.42 + bend * 0.30 + vec2(clock * 0.03, clock * 0.10)).r;
	float b = texture(turbulence, p * 0.70 + bend * 0.45 + vec2(-clock * 0.05, clock * 0.17)).r;
	float body = 1.0 - smoothstep(0.35, 1.0, length(p + bend * 0.5));
	float density = smoothstep(0.22, 1.0, a * 0.8 + b * 0.35) * body;
	float shade = clamp(0.62 + (a - b) * 0.6 - p.y * 0.18, 0.35, 1.1);
	ALBEDO = tint.rgb * shade;
	ALPHA = density * 0.46 * strength;
}
