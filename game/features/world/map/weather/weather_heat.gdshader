// 热浪层 / Heat haze for 烈阳.
//
// 全屏读屏后按水平正弦偏移采样，制造空气被烤得抖动的错觉。
// 只用 fragment 阶段的 SCREEN_TEXTURE：GL Compatibility 下
// hint_screen_texture 在 vertex 阶段不工作（godot#124537），这里不涉及顶点。
//
// 强度为 0 时整层透明（其它天候关闭），不额外采样。

shader_type canvas_item;
render_mode blend_mix;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
// 0 关闭、1 满强度；由 WeatherStage 按天候设置。
uniform float strength : hint_range(0.0, 1.0) = 0.0;
// 抖动幅度（逻辑像素）。
uniform float amplitude : hint_range(0.0, 8.0) = 1.6;
// 波形密度与速度。
uniform float wave_scale : hint_range(1.0, 400.0) = 80.0;
uniform float wave_speed : hint_range(0.0, 8.0) = 1.6;

void fragment() {
	if (strength <= 0.0) {
		COLOR = vec4(0.0);
	} else {
		// 两条不同频率的正弦叠加，避免出现规则的蛇形条纹。
		float wave = sin(UV.y * wave_scale + TIME * wave_speed)
			+ 0.5 * sin(UV.y * wave_scale * 2.3 - TIME * wave_speed * 1.7);
		vec2 offset = vec2(wave * amplitude * SCREEN_PIXEL_SIZE.x, 0.0) * strength;
		COLOR = texture(screen_texture, SCREEN_UV + offset);
	}
}
