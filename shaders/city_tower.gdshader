shader_type spatial;
// Skyline towers beyond the Training range: a window grid (some lit, the rest reflecting sky), floor slabs,
// blank corners and aerial haze, all from world position. No textures. COLOR = the building's own tint,
// COLOR.a = haze.
uniform vec3 haze_color : source_color = vec3(0.5, 0.54, 0.68);
uniform vec3 glass : source_color = vec3(0.2, 0.3, 0.44);
uniform vec3 lit : source_color = vec3(1.0, 0.78, 0.48);
varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 an = abs(wnrm);
	float side = step(an.y, 0.5);
	vec2 uv = vec2(an.x > an.z ? wpos.z : wpos.x, wpos.y) / vec2(1.7, 2.7);
	vec2 f = fract(uv);
	vec2 aa = fwidth(uv) + vec2(1e-4);
	vec2 e = smoothstep(vec2(0.16, 0.24) - aa, vec2(0.16, 0.24) + aa, f)
		* (1.0 - smoothstep(vec2(0.84, 0.88) - aa, vec2(0.84, 0.88) + aa, f));
	// Far away the grid is finer than a pixel: settle on its average instead of shimmering.
	float w = mix(e.x * e.y, 0.44, clamp(max(aa.x, aa.y) * 1.4 - 0.4, 0.0, 1.0)) * side;
	float on = step(0.8, hash(floor(uv) + floor(COLOR.r * 97.0)));
	vec3 wall = COLOR.rgb * 0.62 * (0.92 + 0.08 * step(0.5, fract(uv.y * 0.25)));
	vec3 pane = glass * (0.7 + 0.6 * hash(floor(uv) + 3.7)) + vec3(0.12, 0.1, 0.09) * smoothstep(6.0, 34.0, wpos.y);
	float haze = clamp(COLOR.a + (1.0 - smoothstep(2.0, 24.0, wpos.y)) * 0.15, 0.0, 0.92);
	ALBEDO = mix(wall, pane, w) * (1.0 - haze);
	ROUGHNESS = mix(0.95, 0.35, w);
	EMISSION = haze_color * haze * 0.55 + lit * w * on * 0.8 * (1.0 - haze);
}
