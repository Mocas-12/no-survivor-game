shader_type spatial;
// Shield as a pressure front: a crisp luminous skin at the nose, energy streaming aft along
// the flanks and thinning into nothing. Structure only shows where something strikes it.
// Distances are in world units.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D turbulence : filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(0.35, 0.82, 1.0, 1.0);
uniform vec4 flank : source_color = vec4(0.30, 0.36, 1.0, 1.0);   // hue the film cools to
uniform int shape = 0;          // 0 open bow front, 1 closed teardrop
uniform vec2 extent = vec2(78.0, 84.0);   // half-width and height of the front
uniform float half_size = 120.0;
uniform float clock = 0.0;
uniform float open = 1.0;       // unfolds from the nose
uniform float strength = 1.0;
uniform float facing = 1.0;     // -1 when the craft flies down the screen
uniform float detail = 1.0;
uniform vec4 hit_a = vec4(0.0, 0.0, 9.0, 0.0);   // xy offset, z age
uniform vec4 hit_b = vec4(0.0, 0.0, 9.0, 0.0);
uniform vec4 hit_c = vec4(0.0, 0.0, 9.0, 0.0);

vec3 hexes(vec2 p) {            // x: seam, y: cell id, z: distance to the seam
	vec2 s = vec2(1.0, 1.7320508);
	vec4 c = floor(vec4(p, p - vec2(0.5, 1.0)) / s.xyxy) + 0.5;
	vec4 h = vec4(p - c.xy * s, p - (c.zw + 0.5) * s);
	bool first = dot(h.xy, h.xy) < dot(h.zw, h.zw);
	vec2 g = abs(first ? h.xy : h.zw); vec2 id = first ? c.xy : c.zw + 7.3;
	float edge = 0.5 - max(dot(g, normalize(s)), g.x);
	return vec3(1.0 - smoothstep(0.02, 0.07, edge), fract(sin(dot(id, vec2(12.99, 78.23))) * 43758.5), edge);
}
void strike(vec2 p, float inside, vec4 hit, vec3 cell, inout vec3 light, vec3 hot) {
	if (hit.z > 0.75) return;
	float d = length(p - hit.xy);
	float age = hit.z / 0.75;
	float skin = smoothstep(-2.0, 1.0, inside) * exp(-max(inside, 0.0) / 17.0);
	// Cells light one by one as the shock passes, then cool.
	float reach = 10.0 + 52.0 * sqrt(age);
	float lit = smoothstep(reach, reach - 22.0, d + cell.y * 18.0) * pow(1.0 - age, 1.8);
	// Glowing plates with a soft inner edge; the seams stay dark instead of drawing a mesh.
	float plate = smoothstep(0.03, 0.16, cell.z) * (0.55 + 0.45 * exp(-cell.z * 7.0)) * (0.25 + 0.95 * cell.y * cell.y);
	light += hot * plate * lit * skin * exp(-d * d / 1300.0) * 3.4;
	light += hot * exp(-pow((d - reach) / 6.0, 2.0)) * exp(-max(inside, 0.0) / 5.0) * smoothstep(-2.0, 1.0, inside) * (1.0 - age) * 1.3;
	light += vec3(1.0) * exp(-d * d / 95.0) * pow(max(0.0, 1.0 - age * 2.4), 2.0) * 1.7;
}
void fragment() {
	vec2 p = (UV - 0.5) * vec2(2.0, -2.0) * half_size;
	p.y *= facing;
	float inside; float run;    // depth below the skin, distance travelled along it from the nose
	if (shape == 0) {
		float k = extent.y / (extent.x * extent.x);
		inside = (extent.y - k * p.x * p.x - p.y) / sqrt(1.0 + 4.0 * k * k * p.x * p.x);
		run = abs(p.x) * sqrt(1.0 + pow(1.25 * k * p.x, 2.0)) / extent.x;
	} else {
		// Teardrop: blunt ahead, drawn out behind.
		float tail = smoothstep(0.0, -1.0, p.y / extent.y);
		vec2 e = vec2(extent.x * (1.0 - 0.22 * tail), extent.y * (p.y < 0.0 ? 1.16 : 1.0));
		float q = length(p / e);
		float slope = length(p / (e * e)) / max(q, 0.001);
		inside = (1.0 - q) / max(slope, 0.0001);
		run = acos(clamp(p.y / e.y / max(q, 0.001), -1.0, 1.0)) / 1.75;
	}
	float side = p.x < 0.0 ? 0.0 : 0.41;
	// Long threads: stretched along the flow, fine across it, always moving aft.
	float slow = texture(turbulence, vec2(run * 0.30 - clock * 0.16 + side, inside * 0.0045 + side)).r;
	float thread = texture(turbulence, vec2(run * 0.22 - clock * 0.34 + side * 2.0, inside * 0.030 + slow * 0.12)).r;
	float seam = smoothstep(0.0, 0.16, run);           // hides the mirror line at the nose
	thread = mix(0.55, thread, seam); slow = mix(0.55, slow, seam);
	float depth = inside + (slow - 0.5) * 5.0 * detail * run;   // the skin breathes, more so aft
	float width = mix(1.5, 3.4, clamp(run, 0.0, 1.0));
	float skin = depth < 0.0 ? exp(-pow(depth / (width * 0.75), 2.0)) : exp(-depth / width);
	float sheath = depth < 0.0 ? 0.0 : exp(-depth / 13.0);
	float veil = depth < 0.0 ? 0.0 : exp(-depth / 34.0);
	float bloom = exp(-abs(depth) / 7.0);
	float reach = shape == 0 ? 0.62 : 0.95;
	float fade = exp(-pow(run / reach, 2.6)) + (shape == 1 ? 0.10 : 0.0);
	float tip = open * 2.3 - 0.25 + (slow - 0.5) * 0.25;
	float unfold = (1.0 - smoothstep(tip - 0.45, tip + 0.25, run)) * smoothstep(0.0, 0.25, open);
	float front = exp(-pow((run - tip) * 4.0, 2.0)) * (1.0 - open);
	vec3 body = mix(tint.rgb, flank.rgb, smoothstep(0.10, 1.05, run + (slow - 0.5) * 0.5));
	vec3 hot = mix(tint.rgb, vec3(1.0), 0.55);
	float streams = smoothstep(0.42, 0.80, thread);
	vec3 light = vec3(0.0);
	light += mix(body, vec3(1.0), 0.50 * fade) * skin * (0.45 + 0.75 * slow) * 0.95;
	light += body * sheath * (0.10 + 0.55 * streams * detail);
	light += body * veil * (0.035 + 0.13 * streams * slow * detail);
	light += body * bloom * 0.10;
	light *= fade * unfold;
	light += hot * front * skin * 0.9;
	if (min(hit_a.z, min(hit_b.z, hit_c.z)) < 0.75) {
		vec2 grid = vec2(run * sign(p.x) * extent.x, inside * 1.35) / 9.0;    // cells follow the curve
		vec3 cell = hexes(grid);
		vec3 struck = vec3(0.0);
		strike(p, inside, hit_a, cell, struck, hot); strike(p, inside, hit_b, cell, struck, hot); strike(p, inside, hit_c, cell, struck, hot);
		light += struck * unfold * min(1.0, fade * 1.7);
	}
	light *= 1.0 - smoothstep(0.86, 1.0, max(abs(p.x), abs(p.y)) / half_size);
	ALBEDO = light * strength * (shape == 0 ? 1.30 : 1.0);
}
