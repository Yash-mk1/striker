shader_type spatial;
// World-space surface shader for level geometry: clean tile grid, subtle
// panel variation and edge darkening. Cheap enough for mobile GPUs.

uniform vec4 base_color : source_color = vec4(0.62, 0.64, 0.67, 1.0);
uniform vec4 line_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float tile_size = 1.0;
uniform float line_strength = 0.18;
uniform float major_every = 4.0;
uniform float variation = 0.06;
uniform float roughness_value = 0.8;
uniform float metallic_value = 0.0;

varying vec3 world_pos;
varying vec3 world_nrm;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float grid(vec2 uv, float size, float width) {
	vec2 g = abs(fract(uv / size - 0.5) - 0.5) * size;
	float d = min(g.x, g.y);
	return 1.0 - smoothstep(0.0, width, d);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = abs(world_nrm);
	vec2 uv;
	if (n.y > n.x && n.y > n.z) {
		uv = world_pos.xz;
	} else if (n.x > n.z) {
		uv = world_pos.zy;
	} else {
		uv = world_pos.xy;
	}
	float minor = grid(uv, tile_size, 0.012);
	float major = grid(uv, tile_size * major_every, 0.025);
	float tile_var = (hash(floor(uv / tile_size)) - 0.5) * variation;
	vec3 col = base_color.rgb * (1.0 + tile_var);
	col = mix(col, line_color.rgb, minor * line_strength * 0.6 + major * line_strength);
	// Slight darkening near the floor on vertical surfaces gives grounding.
	if (n.y < 0.5) {
		col *= mix(0.82, 1.0, smoothstep(0.0, 0.9, world_pos.y));
	}
	ALBEDO = col;
	ROUGHNESS = roughness_value;
	METALLIC = metallic_value;
}
