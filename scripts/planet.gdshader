shader_type spatial;
// A lit, slowly turning globe drawn on one quad: relief at the terminator, limb haze, optional rings.
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D surface : source_color, filter_linear_mipmap, repeat_enable;
uniform float turn = 0.0;
uniform vec3 air : source_color = vec3(0.4, 0.6, 0.9);
uniform float haze = 0.6;
uniform float rings = 0.0;
uniform float molten = 0.0;
uniform float visibility = 1.0;
uniform vec3 sun = vec3(-0.62, 0.55, 0.56);
const float R = 0.46;            // globe radius inside the quad, leaves room for haze and rings
float ring_density(float q) {
	float bands = 0.55 + 0.25 * sin(q * 61.0) + 0.20 * sin(q * 137.0 + 1.7);
	return smoothstep(1.28, 1.34, q) * (1.0 - smoothstep(2.02, 2.12, q)) * bands * (1.0 - 0.9 * exp(-pow((q - 1.78) * 46.0, 2.0)));
}
void fragment() {
	vec2 p = (UV - 0.5) * 2.0 / R * vec2(1.0, -1.0);
	float tilt = 0.42; p = mat2(vec2(cos(tilt), sin(tilt)), vec2(-sin(tilt), cos(tilt))) * p;
	vec3 light = normalize(sun); light.xy = mat2(vec2(cos(tilt), sin(tilt)), vec2(-sin(tilt), cos(tilt))) * light.xy;
	float r = length(p);
	float aa = fwidth(r) * 1.2;
	vec3 color = vec3(0.0); float alpha = 0.0;
	if (r < 1.0 + aa) {
		vec3 n = vec3(p, sqrt(max(0.0, 1.0 - r * r)));
		vec2 uv = vec2(atan(n.x, n.z) / TAU + 0.5 + turn, acos(clamp(n.y, -1.0, 1.0)) / PI);
		vec4 tex = textureGrad(surface, uv, vec2(fwidth(p.x) * 0.2, 0.0), vec2(0.0, fwidth(p.y) * 0.32));
		float east = textureGrad(surface, uv + vec2(0.0022, 0.0), vec2(0.0), vec2(0.0)).a, south = textureGrad(surface, uv + vec2(0.0, 0.0044), vec2(0.0), vec2(0.0)).a;
		vec3 bumped = normalize(n - (vec3(1.0, 0.0, 0.0) * (east - tex.a) + vec3(0.0, -1.0, 0.0) * (south - tex.a)) * 2.6 * (1.0 - molten) * (1.0 - rings));
		float day = smoothstep(-0.10, 0.75, dot(bumped, light));
		float wrap_day = smoothstep(-0.28, 0.55, dot(n, light));
		color = tex.rgb * (day * 1.05 + 0.012);
		float limb = pow(1.0 - n.z, 3.2);
		color += air * limb * wrap_day * haze * 1.1;
		color *= 1.0 - 0.45 * pow(1.0 - n.z, 1.3) * (1.0 - haze * 0.4);
		color += mix(vec3(0.55, 0.09, 0.02), vec3(1.0, 0.46, 0.14), tex.a) * tex.a * molten * (0.72 - day * 0.40);
		if (rings > 0.5) {     // ring shadow across the cloud tops
			float t = -n.y / (light.y + 0.0001); vec3 hit = n + light * t;
			if (t > 0.0) color *= 1.0 - 0.6 * ring_density(length(hit.xz));
		}
		alpha = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, r);
	}
	float outside = max(r - 1.0, 0.0);
	float sunward = smoothstep(-0.45, 0.7, dot(p / max(r, 0.001), light.xy));
	float glow = exp(-outside * mix(26.0, 11.0, haze)) * haze * 0.50 * sunward * step(1.0, r);
	float total = alpha + glow * (1.0 - alpha);
	color = (color * alpha + air * glow * (1.0 - alpha)) / max(total, 0.001); alpha = total;
	if (rings > 0.5) {
		float open = 0.26; vec2 q = vec2(p.x, p.y / open); float d = length(q);
		float density = ring_density(d);
		bool front = p.y < 0.0;
		if (density > 0.0 && (front || r > 1.0)) {
			// The globe's shadow falls over the far side of the disc.
			vec3 at = vec3(p.x, 0.0, -q.y); float along = dot(at, light);
			float lit = (along < 0.0 && length(at - light * along) < 1.0) ? 0.10 : 1.0;
			vec3 dust = mix(vec3(0.62, 0.55, 0.52), vec3(0.86, 0.80, 0.74), 0.5 + 0.5 * sin(d * 23.0)) * lit * 0.62;
			float a = density * 0.80; color = mix(color, dust, a / max(a + alpha * (1.0 - a), 0.001)); alpha = a + alpha * (1.0 - a);
		}
	}
	ALBEDO = color * 0.62;
	ALPHA = alpha * visibility;
}
