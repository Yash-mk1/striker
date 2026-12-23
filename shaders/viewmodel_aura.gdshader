shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, depth_draw_never;
// A flickering haze around a gun's outline (Nightmare Tangle's smoke, Magma Blast's heat): the gun's back faces pushed
// outwards, soft at the rim and broken up by noise that climbs.
uniform vec3 color : source_color = vec3(0.5, 0.15, 1.0);
uniform float width = 0.02;
uniform float strength = 0.8;
varying vec3 pos;

float hash(vec3 p) { p = fract(p * 0.3183 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float vnoise(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}

void vertex() {
	pos = VERTEX;
	VERTEX += NORMAL * width * (0.7 + 0.5 * sin(TIME * 2.1 + VERTEX.z * 19.0 + VERTEX.y * 11.0));
}

void fragment() {
	float n = vnoise(pos * vec3(26.0, 26.0, 20.0) - vec3(0.0, TIME * 1.7, TIME * 0.5)) * 0.65 + vnoise(pos * 58.0 - vec3(0.0, TIME * 3.1, 0.0)) * 0.35;
	float rim = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	ALBEDO = color * (0.8 + n);
	ALPHA = smoothstep(0.05, 0.75, rim) * smoothstep(0.30, 0.72, n) * strength;
}
