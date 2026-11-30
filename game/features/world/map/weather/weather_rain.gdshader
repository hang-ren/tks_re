// 天气雨幕 / Rain veil for the weather stage.
//
// 做法来自 Brian Smith（Steampunkdemon）的 "Rain and Snow with Parallax Effect"
// （https://godotshaders.com/shader/rain-and-snow-with-parallax-scrolling-effect/，MIT），
// 由本项目按 640×480 像素画重写：那边用 near_/far_ 两组参数表达远近，
// 这里改成"一份着色器 + 每个 ParallaxLayer 一套 uniform"，
// 同一份代码就能拉出远景细慢、近景粗快两层，视差由 ParallaxLayer 的 motion_scale 提供。
//
// 与旧 WeatherOverlay（原版 sub_405744 逐线段绘制）的关系：
// 后者是原版剧情雨的还原，本着色器是新的常驻天气舞台，两者画的是不同东西。

shader_type canvas_item;
render_mode blend_mix;

// 一屏横向切成多少条雨丝；640 宽下 160 列 ≈ 每列 4px。
uniform float columns : hint_range(8.0, 640.0) = 160.0;
// 单根雨丝占一个下落周期的比例，即视觉长度。
uniform float streak_length : hint_range(0.005, 0.4) = 0.06;
// 雨丝宽度占一列的比例；越小越细。
uniform float streak_width : hint_range(0.02, 1.0) = 0.35;
// 下落速度（周期/秒）。
uniform float fall_speed : hint_range(0.0, 4.0) = 0.9;
// 雨丝倾斜，配合风向；0 为竖直。
uniform float slant : hint_range(-1.0, 1.0) = 0.12;
uniform vec4 rain_color : source_color = vec4(0.72, 0.82, 0.95, 1.0);
// 整体不透明度；Veil 层与 Streak 层分别调这个值做出层次。
uniform float opacity : hint_range(0.0, 1.0) = 0.5;
// 全局减速/加速，便于天气渐变时做过渡。
uniform float time_scale : hint_range(0.0, 4.0) = 1.0;

// 每列一个稳定的伪随机值：用作该列的速度、长度与相位的差异，
// 否则所有雨丝会整齐划一地落下，看起来像栅栏。
float column_seed(float column) {
	return fract(sin(column * 127.1) * 43758.5453);
}

void fragment() {
	float t = TIME * time_scale;
	// 倾斜：整张图沿 x 方向按 y 做剪切，雨丝自然成斜线。
	vec2 plane = vec2(UV.x - UV.y * slant, UV.y);

	float pitch = 1.0 / columns;
	float remainder = mod(plane.x, pitch);
	float column = plane.x - remainder;
	float seed = column_seed(column);

	float length_px = streak_length * (0.65 + 0.7 * seed);
	float speed_px = fall_speed * (0.65 + 0.7 * seed);
	// 每列的初相位错开，避免同一时刻整屏雨丝一起出现。
	float phase = fract(plane.y + seed);

	// 周期性下落：一条从 1.0 往 0 移动的亮带就是一根雨丝。
	float band = step(1.0 - length_px, fract(phase - t * speed_px));
	// 列内横向裁出雨丝宽度。
	float across = step(remainder * columns, streak_width);

	float mask = band * across;
	COLOR = vec4(rain_color.rgb, rain_color.a * opacity * mask);
}
