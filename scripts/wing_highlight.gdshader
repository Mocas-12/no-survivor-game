shader_type spatial;
// Overlay for the retrofit bay: lights one pair of hardpoints on the hull, or renders a part as a hologram.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 inner_tint : source_color = vec4(0.4, 0.9, 1.0, 1.0);
uniform vec4 outer_tint : source_color = vec4(0.4, 0.9, 1.0, 1.0);
uniform float inner_glow = 0.0;
uniform float outer_glow = 0.0;
uniform float split = 30.0;   // centreline distance between the inner and outer station
uniform float whole = 0.0;    // 1 lights everything with inner_tint
uniform float clock = 0.0;
varying vec3 place;
void vertex() { place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float off = abs(place.x);
	float outer = smoothstep(split - 2.0, split + 2.0, off);
	float zone = smoothstep(11.0, 15.0, off);
	float amount = mix(zone * mix(inner_glow, outer_glow, outer), inner_glow, whole);
	vec3 tint = mix(inner_tint.rgb, outer_tint.rgb, outer * (1.0 - whole));
	float rim = pow(1.0 - clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0), 1.8);
	float sweep = pow(0.5 + 0.5 * sin(place.y * 0.11 - clock * 5.0), 10.0);
	float lines = 0.5 + 0.5 * sin(place.y * 2.4);
	ALBEDO = tint * amount * (0.34 + rim * 1.05 + sweep * 0.45 + lines * 0.07);
}
