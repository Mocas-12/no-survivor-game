shader_type spatial;
// Main-gun beam, muzzle and contact splash. The beam is laid out in world units, so its
// texture keeps one scale however far it reaches. x is measured in beam radii.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.25, 0.8, 1.0, 1.0);
uniform vec4 secondary : source_color = vec4(0.25, 0.8, 1.0, 1.0);
uniform float energy = 0.0;
uniform float clock = 0.0;
uniform float detail = 1.0;
uniform float span = 500.0;     // visible length
uniform float radius = 8.0;     // body half-width
uniform float reach = 40.0;     // quad half-width
uniform float open = 1.0;       // 0 closed line, 1 full bore, above 1 on ignition
uniform float landed = 0.0;     // 1 when the beam ends on a hull
uniform float charge = 0.0;
uniform int element = 0;        // 0 plain 1 fire 2 water 3 ice 4 lightning 5 wind
uniform int kind = 0;           // 0 beam 1 muzzle 2 contact
uniform sampler2D turbulence : filter_linear_mipmap, repeat_enable;

float lane(float x, float w) { return exp(-(x * x) / max(w * w, 0.0004)); }
float field(vec2 p) { return texture(turbulence, p).r; }

void fragment() {
	vec3 a = tint.rgb;
	vec3 b = secondary.rgb;
	vec3 light = vec3(0.0);
	// Deeper tone for the body so additive light keeps its hue.
	vec3 deep = a * a / max(max(a.r, max(a.g, a.b)), 0.01);
	if (kind == 0) {
		float d = (1.0 - UV.y) * span;
		float side = (UV.x - 0.5) * 2.0 * reach / radius;
		float mouth = smoothstep(-2.0, 26.0, d);
		float tip = mix(1.0, smoothstep(0.0, 14.0, span - d), landed);
		float bore = max(open, 0.05) * mix(0.35, 1.0, mouth);
		float slow = field(vec2(0.13, d * 0.0021 - clock * 1.9));
		float fast = field(vec2(side * 0.10 + 0.5, d * 0.0060 - clock * 4.6));
		float x = side;
		float ragged = 1.0;
		if (element == 1) { x += (fast - 0.5) * 0.9 * detail; ragged = 0.72 + fast * 0.75; }
		else if (element == 2) { x += sin(d * 0.045 - clock * 15.0) * 0.13 * detail; ragged = 0.92 + 0.16 * sin(d * 0.085 - clock * 24.0); }
		else if (element == 3) { ragged = 0.80 + 0.42 * abs(fract(d * 0.021 - clock * 1.6) - 0.5) * 2.0; }
		else if (element == 4) { x += (field(vec2(0.71, d * 0.011 + floor(clock * 26.0) * 0.173)) - 0.5) * 0.85 * detail; }
		else if (element == 5) { ragged = 0.95 + 0.12 * sin(d * 0.030 - clock * 17.0); }
		float body = bore * ragged * (0.90 + slow * 0.25);
		float ax = abs(x);
		// Energy packets race outward and swell the core as they pass.
		float packet = pow(0.5 + 0.5 * sin(d * 0.034 - clock * 34.0), 7.0) * detail;
		float core = lane(x, body * (0.17 + 0.09 * packet));
		float sheath = 1.0 - smoothstep(body * 0.42, body * 1.02, ax);
		float rim = lane(ax - body * 0.80, 0.13) * (0.35 + fast * 0.9);
		float haze = exp(-ax * ax / (bore * bore * 5.0 + 0.05)) * 0.24;
		light += deep * (sheath * (0.40 + 0.45 * fast) + rim * 0.60 + haze * 1.3);
		// Two strands wind around the bore; the second carries the catalyst colour.
		float turn = d * (element == 5 ? 0.060 : 0.038) - clock * (element == 5 ? 26.0 : 19.0);
		float swing = body * (element == 5 ? 1.45 : 1.02);
		float near_a = 0.45 + 0.55 * cos(turn);
		float near_b = 0.45 - 0.55 * cos(turn);
		light += mix(a, vec3(1.0), 0.15) * lane(x - sin(turn) * swing, 0.11) * near_a * 0.95 * detail;
		light += mix(b, vec3(1.0), 0.10) * lane(x + sin(turn) * swing, 0.13) * near_b * 1.15 * detail;
		light += b * lane(ax - body * 0.62, 0.30) * 0.30;
		if (element == 4 && detail > 0.0) {
			float seed = floor(clock * 20.0) * 0.37;
			float fork = (field(vec2(seed, d * 0.0085)) - 0.5) * 5.2;
			float gate = smoothstep(0.50, 0.66, field(vec2(seed + 0.4, d * 0.0030)));
			light += mix(a, vec3(1.0), 0.55) * lane(side - fork, 0.13) * gate * 1.1;
		} else if (element == 1 && detail > 0.0) {
			float ember = smoothstep(0.70, 0.86, field(vec2(side * 0.16, d * 0.013 - clock * 3.2)));
			light += vec3(1.0, 0.62, 0.22) * ember * exp(-ax * ax * 0.16) * 0.75;
		} else if (element == 3 && detail > 0.0) {
			float glint = pow(field(vec2(side * 0.33 + 0.2, d * 0.021 - clock * 0.9)), 7.0) * 9.0;
			light += vec3(0.85, 0.97, 1.0) * glint * exp(-ax * ax * 0.45);
		}
		light += mix(a, vec3(1.0), 0.90) * core * (1.25 + packet * 0.55);
		// Halo opens in a curve from the nose instead of starting on a flat edge.
		float curve = smoothstep(0.0, 1.0, (d + 4.0 - max(0.0, abs(side) - bore * 0.5) * radius * 0.9) / (radius * 2.2));
		light *= mouth * curve * tip * (1.0 - smoothstep(0.84, 1.0, abs(UV.x - 0.5) * 2.0));
	} else {
		vec2 p = (UV - 0.5) * 2.0;
		p.y = -p.y;
		float r = length(p);
		float angle = atan(p.x, p.y);
		float fade = 1.0 - smoothstep(0.72, 1.0, r);
		if (kind == 1) {
			// Charge: rings and motes fall inward. Fire: a flattened flare across the nose.
			float ring = fract(1.0 - clock * 5.0);
			light += a * lane(r - ring * 0.85, 0.055) * charge * (1.0 - ring) * 1.2;
			light += mix(b, vec3(1.0), 0.3) * pow(max(0.0, cos(angle * 5.0 + clock * 9.0)), 24.0) * lane(r - ring * 0.6, 0.16) * charge;
			light += mix(a, vec3(1.0), 0.7) * exp(-r * r * mix(60.0, 26.0, open)) * (0.5 * charge + open);
			light += a * exp(-r * r * 5.5) * 0.45 * (0.6 * charge + open);
			light += mix(a, vec3(1.0), 0.4) * lane(p.y, 0.030) * exp(-abs(p.x) * 3.0) * open * 0.75;
		} else {
			// Contact: molten centre, pressure ring and spray thrown back toward the shooter.
			float beat = fract(clock * 6.5);
			float grain = field(vec2(angle * 0.55, r * 0.35 - clock * 2.8));
			float back = 0.45 + 0.55 * smoothstep(0.35, -0.75, cos(angle));
			float rays = pow(max(0.0, cos(angle * 9.0 + floor(clock * 24.0) * 1.7)), 14.0);
			light += mix(a, vec3(1.0), 0.88) * exp(-r * r * 30.0) * 1.5;
			light += a * exp(-r * r * 7.0) * (0.45 + grain * 0.7);
			light += mix(b, vec3(1.0), 0.45) * rays * exp(-r * 3.1) * smoothstep(0.10, 0.24, r) * back * 1.5 * detail;
			light += b * lane(r - 0.16 - beat * 0.62, 0.045) * (1.0 - beat) * 0.95 * detail;
			light += a * smoothstep(0.58, 0.82, grain) * exp(-r * 2.6) * back * 0.9 * detail;
		}
		light *= fade;
	}
	ALBEDO = light * energy;
}
