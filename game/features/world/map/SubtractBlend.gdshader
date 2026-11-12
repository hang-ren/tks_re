shader_type canvas_item;

// 原版 sub_45871C（d24=3「减法压暗」）：dst = max(dst - src, 0)，逐通道。
// canvas_item 无法直接读帧缓冲，用「反色源 + 加法混合」等效实现：
//   dst + (1-src)*a  ≈ 压暗；alpha 越低压暗越少。
// 只对不透明像素生效，全透明像素不参与混合。

void fragment() {
	vec4 src = texture(TEXTURE, UV) * COLOR;
	// 反相并保留 alpha：暗色源 → 大幅压暗；亮色源 → 轻微压暗
	COLOR = vec4(vec3(1.0) - src.rgb, src.a);
}
