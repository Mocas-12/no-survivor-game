shader_type spatial;
// Player ordnance drawn as energy: white-hot core, coloured sheath, tapering wake. UV.y runs nose to tail.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color = vec3(0.55, 0.92, 1.0);
uniform vec3 secondary : source_color = vec3(0.55, 0.92, 1.0);
uniform int style = 0;
uniform sampler2D turbulence : filter_linear_mipmap, repeat_enable;
float lane(float x, float w) { return exp(-pow(x / max(w, 0.004), 2.0)); }
void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, UV.y);
	float seed = fract(NODE_POSITION_WORLD.x * 0.013 + NODE_POSITION_WORLD.y * 0.007);
	float n = texture(turbulence, vec2(UV.x * 0.5 + seed, UV.y * 0.6 - TIME * 1.7)).r;
	float nose = smoothstep(0.0, 0.16, p.y);
	float tail = pow(1.0 - p.y, 1.5);
	float core = 0.0; float sheath = 0.0;
	if (style == 1) { // flame: ragged tongues that lick backwards
		float w = mix(0.44, 0.14, p.y) * (0.65 + n * 0.75);
		core = lane(p.x, w * 0.42) * pow(1.0 - p.y, 2.2) * nose;
		sheath = lane(p.x + (n - 0.5) * p.y * 0.9, w) * tail * smoothstep(0.12, 0.45, n + (1.0 - p.y) * 0.5) * nose;
	} else if (style == 2) { // water: heavy round head, thin spray
		float head = exp(-dot(vec2(p.x * 1.7, (p.y - 0.26) * 4.2), vec2(p.x * 1.7, (p.y - 0.26) * 4.2)) * 2.2);
		core = pow(head, 2.6); sheath = head * 0.8 + lane(p.x + sin(p.y * 22.0 + TIME * 14.0) * 0.12, 0.12) * tail * 0.55;
	} else if (style == 4) { // lightning: jagged filament
		float bend = (texture(turbulence, vec2(seed + floor(TIME * 22.0) * 0.137, p.y * 1.1)).r - 0.5) * 0.95 * smoothstep(0.02, 0.3, p.y);
		core = lane(p.x - bend, 0.07) * tail * nose; sheath = lane(p.x - bend, 0.28) * tail * 0.75 * nose;
	} else if (style == 5) { // wind: swept crescent
		float arc = abs(length(vec2(p.x * 0.95, p.y - 0.95)) - 0.82);
		core = lane(arc, 0.035) * smoothstep(1.0, 0.35, abs(p.x)); sheath = lane(arc, 0.13) * smoothstep(1.05, 0.3, abs(p.x)) * 0.7;
	} else if (style == 6) { // missile exhaust, starts mid-body
		float s = clamp((p.y - 0.46) / 0.54, 0.0, 1.0); float on = step(0.46, p.y);
		core = lane(p.x, 0.16 * (1.0 - s)) * (1.0 - s) * on; sheath = lane(p.x, 0.34 * (1.0 - s * 0.7)) * pow(1.0 - s, 1.4) * on * (0.7 + n * 0.5);
	} else if (style == 8) { // soft halo around solid ordnance
		float r = length(vec2(p.x, UV.y * 2.0 - 1.0)); sheath = exp(-r * r * 4.5) * 0.55 * (1.0 - smoothstep(0.8, 1.0, r));
	} else { // 0 bolt, 3 ice shard glow, 7 rail lance
		float w = style == 7 ? 0.20 : (style == 3 ? 0.42 : 0.34);
		core = lane(p.x, w * 0.40) * nose * pow(1.0 - p.y, 1.2);
		sheath = lane(p.x, w * mix(1.0, 0.55, p.y)) * nose * tail;
		if (style == 7) sheath += lane(p.x, 0.75) * exp(-pow((p.y - 0.14) * 9.0, 2.0)) * 0.5;
	}
	float edge = smoothstep(1.0, 0.82, abs(p.x)) * smoothstep(1.0, 0.9, p.y);
	vec3 body = mix(tint, secondary, smoothstep(0.30, 0.62, p.y));
	ALBEDO = (body * sheath * 0.95 + mix(body, vec3(1.0), 0.82) * core * 1.35) * edge;
}
