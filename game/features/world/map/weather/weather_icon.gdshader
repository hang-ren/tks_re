// 天候图标 / animated weather glyph.
//
// 六种天候共用一个着色器，靠 kind 切换画法：日轮旋转、雨丝下落、风带横流、
// 阴云缓移、月牙带星、雷光闪烁。全部按 UV 程序化绘制，不依赖任何美术资源，
// 所以图标天然是"动态"的，也不用为六种天候各存一套贴图。
shader_type canvas_item;
render_mode blend_mix;

uniform int kind : hint_range(0, 5) = 0;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float alpha : hint_range(0.0, 1.0) = 1.0;
// 未获得/已过去的槽位可以调暗，保持同一套图标。
uniform float dim : hint_range(0.0, 1.0) = 0.0;

float disc(vec2 p, vec2 c, float r) {
	return smoothstep(r, r - 0.02, length(p - c));
}

float ring(vec2 p, vec2 c, float lo, float hi, float soft) {
	float d = length(p - c);
	return smoothstep(lo - soft, lo, d) * (1.0 - smoothstep(hi, hi + soft, d));
}

float hash1(float n) {
	return fract(sin(n) * 43758.5453);
}

void fragment() {
	vec2 p = UV;
	float a = 0.0;
	if (kind == 0) {
		// 烈陽：日轮 + 旋转光芒
		a = disc(p, vec2(0.5), 0.21);
		float ang = atan(p.y - 0.5, p.x - 0.5);
		float ray = step(0.25, sin(ang * 12.0 + TIME * 1.5)) * ring(p, vec2(0.5), 0.29, 0.41, 0.02);
		a = max(a, ray);
	} else if (kind == 1 || kind == 5) {
		// 暴雨 / 雷霆：云团打底
		a = max(disc(p, vec2(0.37, 0.40), 0.15),
			max(disc(p, vec2(0.60, 0.39), 0.17), disc(p, vec2(0.48, 0.49), 0.14)));
		if (kind == 1) {
			// 雨丝：六列，各自相位下落
			float fx = fract((p.x - 0.22) * 6.0);
			float col = step(0.28, fx) * (1.0 - step(0.52, fx));
			float seed = hash1(floor(p.x * 6.0));
			float fall = fract(p.y * 3.2 - TIME * 1.6 + seed);
			float rain = col * step(0.62, p.y) * step(fall, 0.34);
			a = max(a, rain);
		} else {
			// 雷光：之字折线 + 周期闪烁
			float zz = abs(p.x - (0.5 + 0.12 * sin(p.y * 13.0)));
			float bolt = (1.0 - step(0.035, zz)) * step(0.58, p.y);
			a = max(a, bolt * (0.55 + 0.45 * sin(TIME * 9.0)));
		}
	} else if (kind == 2) {
		// 風雲：三条横向风带缓慢流动
		float y = p.y * 6.0 + sin(p.x * 5.0 + TIME * 2.0) * 0.8;
		float line = 1.0 - step(0.08, abs(fract(y) - 0.5) * 2.0);
		a = line * step(0.12, p.x) * step(p.x, 0.9);
	} else if (kind == 3) {
		// 天陰：厚云，几乎不动
		a = max(disc(p, vec2(0.35, 0.45), 0.16),
			max(disc(p, vec2(0.64, 0.44), 0.15), disc(p, vec2(0.50, 0.38), 0.18)));
		a *= 0.85;
	} else {
		// 皓月：月牙 + 星点
		float d = disc(p, vec2(0.47, 0.47), 0.24);
		float cut = disc(p, vec2(0.60, 0.40), 0.21);
		a = clamp(d - cut, 0.0, 1.0);
		float cell = hash1(floor(p.x * 11.0) * 31.0 + floor(p.y * 11.0));
		float star = step(0.93, cell) * (0.55 + 0.45 * sin(TIME * 3.0 + p.x * 24.0));
		a = max(a, star * 0.85);
	}
	a *= 1.0 - dim * 0.55;
	COLOR = vec4(tint.rgb, a * alpha * tint.a);
}
