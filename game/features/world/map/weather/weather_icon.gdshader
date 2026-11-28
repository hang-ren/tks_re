shader_type canvas_item;
render_mode blend_mix;

uniform int kind : hint_range(0, 5) = 0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float alpha : hint_range(0.0, 1.0) = 1.0;
uniform float dim : hint_range(0.0, 1.0) = 0.0;

float rounded_box(vec2 p, vec2 center, vec2 half_size, float radius) {
	vec2 q = abs(p - center) - half_size + radius;
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
}

float circle(vec2 p, vec2 center, float radius) {
	return length(p - center) - radius;
}

float segment(vec2 p, vec2 start, vec2 finish, float width) {
	vec2 delta = finish - start;
	float along = clamp(dot(p - start, delta) / dot(delta, delta), 0.0, 1.0);
	return length(p - start - delta * along) - width;
}

float stroke(float distance_value, float width, float softness) {
	return 1.0 - smoothstep(width, width + softness, abs(distance_value));
}

void fragment() {
	vec2 p = UV;
	float frame = 1.0 - smoothstep(0.025, 0.045,
		abs(rounded_box(p, vec2(0.5), vec2(0.455), 0.19)));
	float border = 1.0 - smoothstep(0.015, 0.035,
		abs(rounded_box(p, vec2(0.5), vec2(0.455), 0.19)));
	float inside = 1.0 - smoothstep(-0.005, 0.018,
		rounded_box(p, vec2(0.5), vec2(0.435), 0.17));
	vec3 base = vec3(0.09, 0.085, 0.065);
	vec3 badge = mix(base, tint.rgb * 0.13 + vec3(0.065, 0.055, 0.035), 0.65);
	vec3 ink = mix(vec3(0.94, 0.86, 0.66), tint.rgb, 0.20);
	float symbol = 0.0;
	float glow = 0.0;

	if (kind == 0) {
		float sun = circle(p, vec2(0.5, 0.48), 0.17);
		symbol = 1.0 - smoothstep(-0.012, 0.008, sun);
		for (int ray = 0; ray < 8; ray++) {
			float angle = 0.785398 * float(ray);
			vec2 direction = vec2(cos(angle), sin(angle));
			symbol = max(symbol, stroke(segment(p, vec2(0.5) + direction * 0.25,
				vec2(0.5) + direction * 0.34, 0.012), 0.009, 0.008));
		}
		glow = exp(-circle(p, vec2(0.5, 0.48), 0.32) * 8.0) * 0.22;
	} else if (kind == 1 || kind == 3 || kind == 5) {
		float cloud = min(
			min(circle(p, vec2(0.35, 0.48), 0.11),
				circle(p, vec2(0.50, 0.40), 0.14)),
			min(circle(p, vec2(0.66, 0.49), 0.105),
				rounded_box(p, vec2(0.5, 0.57), vec2(0.30, 0.09), 0.08)));
		symbol = 1.0 - smoothstep(-0.018, 0.012, cloud);
		if (kind == 1) {
			for (int drop = 0; drop < 3; drop++) {
				float x = 0.34 + float(drop) * 0.16;
				float y = 0.73 + 0.025 * sin(TIME * 3.0 + float(drop) * 2.0);
				symbol = max(symbol, stroke(segment(p, vec2(x + 0.025, y - 0.035),
					vec2(x - 0.015, y + 0.035), 0.008), 0.008, 0.006));
			}
		} else if (kind == 5) {
			vec2 a = vec2(0.54, 0.56);
			vec2 b = vec2(0.45, 0.70);
			vec2 c = vec2(0.53, 0.70);
			vec2 d = vec2(0.46, 0.83);
			symbol = max(symbol, stroke(segment(p, a, b, 0.006), 0.018, 0.008));
			symbol = max(symbol, stroke(segment(p, b, c, 0.006), 0.018, 0.008));
			symbol = max(symbol, stroke(segment(p, c, d, 0.006), 0.018, 0.008));
			glow = (0.5 + 0.5 * sin(TIME * 8.0)) * 0.18;
		}
	} else if (kind == 2) {
		for (int band = 0; band < 3; band++) {
			float y = 0.39 + float(band) * 0.12;
			float curve = y + 0.025 * sin(p.x * 12.0 + TIME * 1.5 + float(band));
			symbol = max(symbol, stroke(p.y - curve, 0.014, 0.008)
				* smoothstep(0.16, 0.30, p.x)
				* (1.0 - smoothstep(0.70, 0.84, p.x)));
		}
	} else if (kind == 4) {
		float moon = circle(p, vec2(0.47, 0.49), 0.23);
		float cutout = circle(p, vec2(0.60, 0.40), 0.21);
		symbol = 1.0 - smoothstep(-0.012, 0.012, max(moon, -cutout));
		for (int star = 0; star < 3; star++) {
			vec2 center = vec2(0.70 + float(star % 2) * 0.08,
				0.28 + float(star / 2) * 0.12);
			float pulse = 0.7 + 0.3 * sin(TIME * 2.5 + float(star));
			symbol = max(symbol, stroke(circle(p, center, 0.016), 0.008 * pulse, 0.006));
		}
		glow = exp(-circle(p, vec2(0.48, 0.49), 0.33) * 7.0) * 0.20;
	}

	vec3 color = mix(base, badge, inside);
	color = mix(color, tint.rgb * 0.30 + vec3(0.12), glow);
	color = mix(color, vec3(0.74, 0.68, 0.53), border * 0.76);
	color = mix(color, ink, symbol);
	color *= 1.0 - dim * 0.45;
	float visible = max(inside * 0.95, max(frame * 0.9, max(border, symbol)));
	COLOR = vec4(color, visible * alpha * tint.a);
}
