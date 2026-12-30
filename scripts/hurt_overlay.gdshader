shader_type canvas_item;
uniform float amount = 0.0;
void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float edge = smoothstep(0.62, 1.12, length(pow(p, vec2(2.4))));
	COLOR = vec4(0.92, 0.16, 0.12, edge * amount * 0.5);
}
