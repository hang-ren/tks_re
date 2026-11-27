// 天气天色层 / Sky & cloud wash for the weather stage.
//
// 云层做法参考 Jams 的 "TopDown Game 2D Cloud shader"
// （https://godotshaders.com/shader/topdown-game-2d-cloud-shader/，CC0）：
// 噪声贴图沿时间缓慢平移，再按密度阈值转成云/雾的覆盖度。
// 那边直接改 COLOR.a，这里改成"色调 + 云覆盖"两段，
// 因为天气舞台还要表达烈阳的暖调、暴雨的压暗，不只是雾。
//
// 视差：这个 ColorRect 挂在 ParallaxLayer 下，motion_scale 决定它跟相机的滚动比，
// 远景天色层用 0.1 左右，相机走动时几乎不动，和贴着地图的雨幕拉开距离。

shader_type canvas_item;
render_mode blend_mix;

uniform sampler2D noise_texture : repeat_enable, filter_linear;
// 云的疏密；0 表示完全无云（烈阳），1 表示满屏厚云（暴雨）。
uniform float cloud_density : hint_range(0.0, 1.0) = 0.0;
// 天色基调；压暗用低亮度，暖调用偏红黄的色相。
uniform vec4 sky_tint : source_color = vec4(1.0, 0.86, 0.62, 1.0);
// 云的颜色，和天色混合。
uniform vec4 cloud_color : source_color = vec4(0.62, 0.66, 0.75, 1.0);
// 整层的最大不透明度；这是"把地图压暗多少"的旋钮。
uniform float opacity : hint_range(0.0, 1.0) = 0.0;
// 无云处的洗色强度：1.0 表示整层均匀铺色（烈阳的暖调），
// 0.3 左右表示只在有云处才厚（暴雨的阴云层次）。
uniform float wash_base : hint_range(0.0, 1.0) = 0.55;
// 云飘动速度（UV/秒）。
uniform vec2 cloud_speed = vec2(0.004, 0.001);
// 噪声缩放：越大云块越碎。
uniform float noise_scale : hint_range(0.1, 8.0) = 2.0;
// 相机视差偏移（UV）。由 WeatherStage 按 0.1 滚动比写入；
// 地图 host 有相机，战场 host 不设相机时保持 0。
uniform vec2 camera_offset = vec2(0.0, 0.0);

void fragment() {
	vec2 uv = UV * noise_scale + camera_offset + cloud_speed * TIME;
	float n = texture(noise_texture, uv).r;
	// 归一噪声到 0..1 的覆盖度，再乘 cloud_density；
	// 这样 density=0 时整层退化成纯洗色，density=1 时满屏厚云。
	float noise_cover = clamp((n - 0.5) * 3.0 + 0.5, 0.0, 1.0);
	float cover = noise_cover * cloud_density;
	// 无云时整层退化成一层纯色洗色（烈阳的暖调就靠这个）。
	vec3 color = mix(sky_tint.rgb, cloud_color.rgb, cover);
	// 云越厚越不透明；wash_base 决定无云处的最低强度。
	float alpha = opacity * mix(wash_base, 1.0, cover);
	COLOR = vec4(color, alpha);
}
