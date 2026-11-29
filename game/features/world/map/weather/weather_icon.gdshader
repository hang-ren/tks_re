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

float segment_distance(vec2 p, vec2 start, vec2 finish) {
	vec2 delta = finish - start;
	float along = clamp(dot(p - start, delta) / dot(delta, delta), 0.0, 1.0);
	return length(p - start - delta * along);
}

float stroke(float distance_value, float width, float softness) {
	return 1.0 - smoothstep(width, width + softness, abs(distance_value));
}

float fill_shape(float distance_value) {
	return 1.0 - smoothstep(-0.006, 0.006, distance_value);
}

float cloud_shape(vec2 p) {
	return min(
		min(circle(p, vec2(0.37, 0.48), 0.105),
			circle(p, vec2(0.50, 0.42), 0.145)),
		min(circle(p, vec2(0.64, 0.48), 0.105),
			rounded_box(p, vec2(0.505, 0.55), vec2(0.275, 0.095), 0.08)));
}

void fragment() {
	vec2 p = UV;
	float shell = fill_shape(rounded_box(p, vec2(0.5), vec2(0.46), 0.19));
	float inset = fill_shape(rounded_box(p, vec2(0.5), vec2(0.418), 0.16));
	float rim = clamp(shell - inset, 0.0, 1.0);
	float sky_light = 1.0 - smoothstep(0.05, 0.95, p.y);
	vec3 sky = tint.rgb * 0.16 + vec3(0.035, 0.052, 0.075);
	vec3 background = mix(sky * 1.22, sky * 0.62, sky_light);
	vec3 frame_color = mix(vec3(0.73, 0.62, 0.41), tint.rgb * 0.72 + vec3(0.15), 0.30);
	vec3 glyph_color = vec3(0.96, 0.93, 0.82);
	float symbol = 0.0;
	float glow = 0.0;

	if (kind == 0) {
		float sun = circle(p, vec2(0.5, 0.47), 0.135);
		symbol = fill_shape(sun);
		for (int ray = 0; ray < 8; ray++) {
			float angle = 0.785398 * float(ray);
			vec2 direction = vec2(cos(angle), sin(angle));
			float ray_distance = segment_distance(p,
				vec2(0.5, 0.47) + direction * 0.205,
				vec2(0.5, 0.47) + direction * 0.295);
			symbol = max(symbol, stroke(ray_distance, 0.012, 0.005));
		}
		glyph_color = vec3(1.0, 0.84, 0.48);
		glow = fill_shape(circle(p, vec2(0.5, 0.47), 0.31)) * 0.18;
	} else if (kind == 1 || kind == 3 || kind == 5) {
		float cloud = cloud_shape(p);
		symbol = fill_shape(cloud);
		if (kind == 1) {
			for (int drop = 0; drop < 3; drop++) {
				float x = 0.36 + float(drop) * 0.14;
				float wave = 0.012 * sin(TIME * 3.0 + float(drop) * 1.7);
				float distance_value = segment_distance(p, vec2(x + 0.018, 0.68 + wave),
					vec2(x - 0.015, 0.77 + wave));
				symbol = max(symbol, stroke(distance_value, 0.009, 0.004));
			}
			glyph_color = vec3(0.78, 0.88, 0.98);
		} else if (kind == 5) {
			vec2 a = vec2(0.53, 0.59);
			vec2 b = vec2(0.46, 0.70);
			vec2 c = vec2(0.53, 0.70);
			vec2 d = vec2(0.47, 0.82);
			symbol = max(symbol, stroke(segment_distance(p, a, b), 0.015, 0.005));
			symbol = max(symbol, stroke(segment_distance(p, b, c), 0.015, 0.005));
			symbol = max(symbol, stroke(segment_distance(p, c, d), 0.015, 0.005));
			glyph_color = vec3(1.0, 0.87, 0.49);
			glow = (0.5 + 0.5 * sin(TIME * 6.0)) * 0.16;
		} else {
			for (int veil = 0; veil < 2; veil++) {
				float y = 0.69 + float(veil) * 0.055;
				float distance_value = segment_distance(p,
					vec2(0.34, y), vec2(0.66, y + 0.015));
				symbol = max(symbol, stroke(distance_value, 0.006, 0.004) * 0.62);
			}
			glyph_color = vec3(0.80, 0.85, 0.88);
		}
	} else if (kind == 2) {
		for (int band = 0; band < 3; band++) {
			float base_y = 0.38 + float(band) * 0.12;
			float curve = base_y + 0.025 * sin(p.x * 12.0 + TIME * 1.25 + float(band));
			float line = stroke(p.y - curve, 0.012, 0.006);
			line *= smoothstep(0.15, 0.28, p.x) * (1.0 - smoothstep(0.70, 0.84, p.x));
			symbol = max(symbol, line);
		}
		glyph_color = vec3(0.72, 0.91, 0.79);
	} else if (kind == 4) {
		float moon = circle(p, vec2(0.47, 0.49), 0.235);
		float shadow = circle(p, vec2(0.59, 0.405), 0.215);
		symbol = fill_shape(max(moon, -shadow));
		for (int star = 0; star < 3; star++) {
			vec2 center = vec2(0.69 + float(star % 2) * 0.075,
				0.29 + float(star / 2) * 0.12);
			float pulse = 0.8 + 0.2 * sin(TIME * 2.0 + float(star));
			symbol = max(symbol, fill_shape(circle(p, center, 0.018 * pulse)));
		}
		glyph_color = vec3(0.83, 0.88, 1.0);
		glow = fill_shape(circle(p, vec2(0.48, 0.49), 0.33)) * 0.12;
	}

	float glyph_glow = symbol * glow;
	vec3 color = mix(background, frame_color, rim * 0.94);
	color = mix(color, glyph_color * 0.78, glyph_glow);
	color = mix(color, glyph_color, symbol);
	color *= 1.0 - dim * 0.45;
	COLOR = vec4(color, shell * alpha * tint.a);
}
