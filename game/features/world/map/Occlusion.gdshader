shader_type canvas_item;

// The original engine samples the L1 foreground-depth layer per sprite pixel and
// only draws where L1 < entity depth (d22, taken from the L2 terrain layer).

uniform sampler2D l1_tex : filter_nearest, repeat_disable;
uniform vec2 map_size = vec2(800.0, 600.0);
uniform vec2 map_inverse_x = vec2(1.0, 0.0);
uniform vec2 map_inverse_y = vec2(0.0, 1.0);
uniform vec2 map_inverse_origin = vec2(0.0);
uniform float entity_depth = 1.0;
varying vec2 map_pixel;

void vertex() {
	vec2 world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	map_pixel = map_inverse_x * world.x + map_inverse_y * world.y + map_inverse_origin;
}

void fragment() {
	vec2 l1_uv = map_pixel / map_size;
	float l1 = 255.0;
	if (l1_uv.x >= 0.0 && l1_uv.y >= 0.0 && l1_uv.x < 1.0 && l1_uv.y < 1.0) {
		l1 = texture(l1_tex, l1_uv).r * 255.0;
	}
	// 459F78 receives d22 as signed char (MOVSX before the comparison).
	float signed_depth = entity_depth >= 128.0 ? entity_depth - 256.0 : entity_depth;
	if (l1 >= signed_depth - 0.01) {
		discard;
	}
	// CanvasItem fragment COLOR already includes the texture and modulation.
}
