shader_type spatial;
// Overlay for the retrofit bay: lights one wing of the hull, or renders a part as a hologram.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 left_tint : source_color = vec4(0.4, 0.9, 1.0, 1.0);
uniform vec4 right_tint : source_color = vec4(0.4, 0.9, 1.0, 1.0);
uniform float left_glow = 0.0;
uniform float right_glow = 0.0;
uniform float whole = 0.0;    // 1 lights everything with left_tint
uniform float clock = 0.0;
varying vec3 place;
void vertex() { place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float wing = smoothstep(13.0, 19.0, abs(place.x));
	float amount = mix(wing * (place.x < 0.0 ? left_glow : right_glow), left_glow, whole);
	vec3 tint = (place.x < 0.0 || whole > 0.5) ? left_tint.rgb : right_tint.rgb;
	float rim = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.8);
	float sweep = pow(0.5 + 0.5 * sin(place.y * 0.11 - clock * 5.0), 10.0);
	float lines = 0.5 + 0.5 * sin(place.y * 2.4);
	ALBEDO = tint * amount * (0.34 + rim * 1.05 + sweep * 0.45 + lines * 0.07);
}
