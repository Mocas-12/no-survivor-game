shader_type spatial;
// Exhaust seen from above: hot core, soft sheath and faint shock diamonds. glTF import flips V, so V=0 sits at the nozzle.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color = vec3(0.35, 0.85, 1.0);
void fragment() {
	float along = UV.y;
	float phase = NODE_POSITION_WORLD.x * 0.37 + NODE_POSITION_WORLD.y * 0.11;
	float flicker = 0.92 + 0.08 * sin(TIME * 47.0 + phase) * sin(TIME * 31.0 + phase * 2.0);
	float reach = along / flicker;
	float across = abs(UV.x - 0.5) * 2.0;
	float width = mix(0.62, 0.10, pow(clamp(reach, 0.0, 1.0), 0.75));
	float sheath = exp(-pow(across / max(width, 0.02), 2.0) * 2.2);
	float core = exp(-pow(across / max(width * 0.42, 0.015), 2.0) * 2.0);
	float fade = pow(clamp(1.0 - reach, 0.0, 1.0), 1.6) * smoothstep(0.0, 0.05, along);
	float diamonds = 0.80 + 0.35 * cos(reach * 26.0) * (1.0 - reach);
	ALBEDO = (tint * sheath * 0.95 + mix(tint, vec3(1.0), 0.75) * core * diamonds) * fade;
}
