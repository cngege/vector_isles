shader_type spatial;
// 层叠剪纸海面：世界坐标 + TIME 驱动的硬边纸层色带（深→浅海色往复），
// 每条层界带扇贝剪口与缓慢蜿蜒；靠近镜头的一侧是「上层纸」，其剪口带纸白浪花边，
// 压在下面一层纸上的地方画深紫投影——读起来像一层层纸剪出来叠起来的海。
// 约束：不做高光/反射/透明；全部在 shader 内完成，不逐帧改网格。
// 海面是水平面，平行光下 N·L 恒定 → 着色后仍是平涂色块，同时能接收岛屿/树的纸片阴影。
render_mode specular_disabled, cull_back, depth_draw_opaque;

// ---- 色板（与 docs/DESIGN.md「剪纸视觉风格」一致）----
uniform vec4 sea_deep : source_color = vec4(0.0706, 0.2314, 0.2902, 1.0);    // #123B4A
uniform vec4 sea_mid_a : source_color = vec4(0.0863, 0.2824, 0.3294, 1.0);   // #164854（深↔中之间）
uniform vec4 sea_mid : source_color = vec4(0.1098, 0.3529, 0.4000, 1.0);     // #1C5A66
uniform vec4 sea_mid_b : source_color = vec4(0.1333, 0.4078, 0.4471, 1.0);   // #226872（中↔浅之间）
uniform vec4 sea_light : source_color = vec4(0.1647, 0.4706, 0.5020, 1.0);   // #2A7880
uniform vec4 foam_color : source_color = vec4(0.9294, 0.9529, 0.9137, 1.0);  // #EDF3E9 纸白浪花
uniform vec4 ink_color : source_color = vec4(0.1647, 0.1412, 0.2118, 1.0);   // #2A2436 纸片描边/投影

// ---- 纸层参数 ----
uniform float band_width = 9.0;    // 单层纸带宽度（世界单位）
uniform float scallop_amp = 0.16;  // 扇贝剪口幅度（占层宽比例）
uniform float scallop_freq = 0.09; // 扇贝沿 x 的密度（周期/世界单位，越小扇贝越大）
uniform float scallop_phase = 0.0; // 扇贝相位微调
uniform float meander_amp = 1.9;   // 层界整体蜿蜒幅度（世界单位）
uniform float foam_width = 0.55;   // 纸白浪花边宽度
uniform float ink_width = 0.3;     // 深色投影宽度
uniform float drift_speed = 0.02;  // 整体漂移速度（TIME 系数，缓慢）
uniform float far_desat = 0.35;    // 远处降饱和强度（纸雾感）

float hash1(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

// 剪纸浪的扇贝弧：重复半圆拱（顶部圆、两端尖），比 abs(sin) 的 V 形山谷更像剪刀剪出来的浪。
// u 为连续相位（每 +1 一个扇贝），返回 0..1 的拱高。
float scallop_arc(float u) {
	float f = fract(u) * 2.0 - 1.0;
	return sqrt(max(0.0, 1.0 - f * f));
}

// 第 k 条层界的世界 z（带不等宽抖动 + 蜿蜒 + 扇贝剪口）；k 为绝对层号，天然无接缝。
float layer_edge(float k, float x, float t) {
	float b = (k + 0.5) * band_width + band_width * 0.30 * sin(k * 2.3 + 0.7);
	float meander = meander_amp * sin(x * 0.043 + k * 1.7 + t * 0.5);
	float amp = band_width * (scallop_amp * (0.7 + 0.6 * hash1(k + 3.0)));
	float freq = scallop_freq * (0.90 + 0.35 * hash1(k + 7.0));
	return b + meander + amp * scallop_arc(x * freq + k * 0.37 + scallop_phase + t * 0.6);
}

// 8 步往复色序：深 → 浅 → 深，循环处与层界一一对应，不会出现无描边的色变。
vec3 band_color(float k) {
	int i = int(mod(k, 8.0));
	if (i == 0) { return sea_deep.rgb; }
	if (i == 1) { return sea_mid_a.rgb; }
	if (i == 2) { return sea_mid.rgb; }
	if (i == 3) { return sea_mid_b.rgb; }
	if (i == 4) { return sea_light.rgb; }
	if (i == 5) { return sea_mid_b.rgb; }
	if (i == 6) { return sea_mid.rgb; }
	return sea_mid_a.rgb;
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * drift_speed;
	// 纸层整体朝镜头缓慢漂移
	float zl = wp.z - t * 20.0;
	float n = floor(zl / band_width);

	// 找出所在纸层（最近一条已越过的层界）与上方最近层界
	float below = 1e5;
	float above = 1e5;
	float k_below = n;
	float k_above = n + 1.0;
	for (int j = -2; j <= 2; j++) {
		float k = n + float(j);
		float d = zl - layer_edge(k, wp.x, t);
		if (d >= 0.0) {
			if (d < below) {
				below = d;
				k_below = k;
			}
		} else if (-d < above) {
			above = -d;
			k_above = k;
		}
	}

	vec3 col = band_color(k_below);

	// 浪花剪边：只给一部分层界加白边（避免满屏条纹），白边宽度再做一次小扇贝起伏
	float has_foam = step(0.42, hash1(k_below + 11.0));
	float foam_w = foam_width * has_foam * (0.35 + 0.65 * scallop_arc(wp.x * scallop_freq * 3.0 + k_below * 0.7 + t * 1.2));
	float foam = step(below, foam_w) * step(0.001, foam_w);
	// 深色投影：上层纸片压在下一层纸上的剪影（画在远离镜头的一侧）
	float ink = step(above, ink_width);

	col = mix(col, ink_color.rgb, ink);
	col = mix(col, foam_color.rgb, foam);

	// 远处略微降饱和并偏纸雾色，拉开远近纸层（近处保持饱和，不发灰）
	float dist = length(VERTEX);
	float far_k = clamp((dist - 150.0) / 320.0, 0.0, 1.0) * far_desat;
	float gray = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(gray) * vec3(1.03, 1.0, 0.94), far_k);

	ALBEDO = col;
	ROUGHNESS = 1.0;
	METALLIC = 0.0;
}
