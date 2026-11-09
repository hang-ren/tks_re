shader_type canvas_item;

// The original engine samples the L1 foreground-depth layer per sprite pixel and
// only draws where L1 < entity depth (d22, taken from the L2 terrain layer).

uniform sampler2D l1_tex : filter_nearest, repeat_disable;
uniform vec2 map_size = vec2(800.0, 600.0);
uniform vec2 sprite_world = vec2(0.0);
uniform vec2 sprite_size = vec2(1.0);
uniform float entity_depth = 1.0;

void fragment() {
	vec2 world = sprite_world + UV * sprite_size;
	vec2 l1_uv = world / map_size;
	float l1 = 255.0;
	if (l1_uv.x >= 0.0 && l1_uv.y >= 0.0 && l1_uv.x < 1.0 && l1_uv.y < 1.0) {
		l1 = texture(l1_tex, l1_uv).r * 255.0;
	}
	if (l1 > 0.5 && l1 >= entity_depth - 0.01) {
		discard;
	}
	COLOR = texture(TEXTURE, UV) * COLOR;
}