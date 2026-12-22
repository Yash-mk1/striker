shader_type spatial;
// Training-range surfaces: real PBR texture sets projected in world space on the
// dominant axis (one sample per map, cheap on phones), tinted to the range's colour
// scheme, with bevelled panel seams, a darker skirting band near the floor and an
// optional glowing seam (the cyan "tech" lines of the facility).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 base_color : source_color = vec4(0.62, 0.64, 0.67, 1.0);
uniform float tex_scale = 0.33;        // texture repeats per metre
uniform float tex_keep = 0.55;         // 0 = flat tint, 1 = full texture colour
uniform float panel_size = 2.0;        // metres between panel seams
uniform float seam_width = 0.025;
uniform float seam_dark = 0.45;
uniform float bevel = 0.6;
uniform float normal_depth = 0.8;
uniform float rough_scale = 1.0;
uniform float metallic_value = 0.0;
uniform float skirt = 0.25;            // darkening of the lowest 0.9 m of walls
uniform vec4 glow_color : source_color = vec4(0.2, 0.85, 1.0, 1.0);
uniform float glow_energy = 0.0;       // > 0: every 2nd panel seam glows
uniform float variation = 0.07;
// Painted floor zones (x0, z0, x1, z1), drawn into the ground itself. They used to be 8 mm slabs lying on it,
// whose shadow and depth flickered with every camera move.
uniform vec4 zone_a = vec4(0.0);
uniform vec4 zone_b = vec4(0.0);
uniform vec4 zone_color : source_color = vec4(0.2, 0.225, 0.27, 1.0);

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 an = abs(wnrm);
	vec2 uv;
	vec3 t_axis;
	vec3 b_axis;
	if (an.y > an.x && an.y > an.z) {
		uv = wpos.xz;
		t_axis = vec3(1.0, 0.0, 0.0);
		b_axis = vec3(0.0, 0.0, 1.0);
	} else if (an.x > an.z) {
		uv = vec2(wpos.z, -wpos.y);
		t_axis = vec3(0.0, 0.0, 1.0);
		b_axis = vec3(0.0, -1.0, 0.0);
	} else {
		uv = vec2(wpos.x, -wpos.y);
		t_axis = vec3(1.0, 0.0, 0.0);
		b_axis = vec3(0.0, -1.0, 0.0);
	}
	vec2 tuv = uv * tex_scale;
	vec3 tex = texture(albedo_tex, tuv).rgb;
	vec3 arm = texture(arm_tex, tuv).rgb;
	vec3 nt = texture(normal_tex, tuv).rgb * 2.0 - 1.0;

	// Panel seams with a bevel: distance to the nearest seam inside each panel.
	vec2 cell = uv / panel_size;
	vec2 f = fract(cell);
	vec2 d = min(f, 1.0 - f) * panel_size;          // metres to the panel edge
	float edge = min(d.x, d.y);
	float seam = 1.0 - smoothstep(seam_width * 0.5, seam_width, edge);
	float bev = 1.0 - smoothstep(seam_width, seam_width + 0.06, edge);
	vec2 bdir = vec2(f.x < 0.5 ? -1.0 : 1.0, f.y < 0.5 ? -1.0 : 1.0) * step(d.yx, d.xy);
	float pv = (hash(floor(cell)) - 0.5) * variation;

	float lum = dot(tex, vec3(0.299, 0.587, 0.114));
	vec3 base = base_color.rgb;
	if (an.y > 0.5) {
		vec2 ia = step(zone_a.xy, wpos.xz) * step(wpos.xz, zone_a.zw);
		vec2 ib = step(zone_b.xy, wpos.xz) * step(wpos.xz, zone_b.zw);
		base = mix(base, zone_color.rgb, max(ia.x * ia.y, ib.x * ib.y));
	}
	vec3 tinted = mix(base * (0.55 + lum * 0.9), tex * base * 1.6, tex_keep * 0.5);
	vec3 col = tinted * (1.0 + pv);
	col *= 1.0 - seam * seam_dark;
	if (an.y < 0.5) {
		col *= mix(1.0 - skirt, 1.0, smoothstep(0.05, 0.9, wpos.y));
	}

	// Normal: texture detail plus the bevel tilting towards the seam.
	vec3 n_ws = normalize(wnrm + (t_axis * nt.x + b_axis * nt.y) * normal_depth * 0.5
		+ (t_axis * bdir.x + b_axis * bdir.y) * bev * bevel * 0.5);
	NORMAL = normalize((VIEW_MATRIX * vec4(n_ws, 0.0)).xyz);

	ALBEDO = col;
	AO = arm.r;
	AO_LIGHT_AFFECT = 0.0;
	ROUGHNESS = clamp(arm.g * rough_scale, 0.05, 1.0);
	METALLIC = metallic_value * arm.b + metallic_value * 0.4;
	if (glow_energy > 0.0) {
		float vseam = 1.0 - smoothstep(seam_width * 0.5, seam_width, d.x);
		float glow_line = vseam * step(0.5, fract(floor(cell.x + 0.5) * 0.5)) * step(an.y, 0.5);
		EMISSION = glow_color.rgb * glow_energy * glow_line;
	}
}
