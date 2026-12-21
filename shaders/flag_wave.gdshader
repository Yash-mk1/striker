shader_type spatial;
render_mode cull_disabled;
// Hanging cloth banner: pinned along the top edge, rippling more towards the bottom.
uniform vec4 cloth : source_color = vec4(0.1, 0.6, 0.9, 1.0);
uniform vec4 trim : source_color = vec4(1.0, 0.85, 0.5, 1.0);
uniform float sway = 0.07;

void vertex() {
	float hang = UV.y;   // 0 at the top edge
	VERTEX.z += sin(TIME * 1.7 + UV.y * 5.0 + UV.x * 2.0) * sway * hang;
	VERTEX.x += sin(TIME * 1.1 + UV.y * 3.0) * sway * 0.35 * hang;
}

void fragment() {
	vec2 uv = UV;
	float edge = step(uv.x, 0.07) + step(0.93, uv.x) + step(0.95, uv.y);
	// A chevron emblem in the middle.
	float chev = abs(uv.x - 0.5) * 1.3 + abs(fract((uv.y - 0.5) * 2.4) - 0.5) * 0.0;
	float mark = 1.0 - smoothstep(0.0, 0.03, abs((uv.y - 0.42) - abs(uv.x - 0.5) * 0.9) - 0.035);
	mark *= step(abs(uv.x - 0.5), 0.3);
	vec3 col = mix(cloth.rgb, trim.rgb, clamp(edge + mark, 0.0, 1.0));
	// Bottom notch (swallow-tail).
	if (uv.y > 0.86 && abs(uv.x - 0.5) < (uv.y - 0.86) * 3.5) { discard; }
	ALBEDO = col;
	ROUGHNESS = 0.85;
	BACKLIGHT = cloth.rgb * 0.35;   // light shining through the cloth
	EMISSION = trim.rgb * mark * 0.6;
}
