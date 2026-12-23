shader_type spatial;
render_mode cull_disabled;
// Agents in the third person. Paint (albedo) + drawn folds (normal) + tools/art/make_agent_maps.py's mask:
// r = ambient occlusion, g = roughness, b = team band round both upper arms, a = 1 - glow.
// Cloth gets a fine weave and soft edges, leather and metal a real highlight, skin a warm shadow line. The
// map's baked light (map_surface.gdshaderinc) colours the shade they stand in, but never lets them go dark:
// a player must always stand out. Hanging cloth (vertex colour r) moves with the wind and trails behind.

uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D folds : hint_roughness_normal, filter_linear_mipmap;
uniform sampler2D mask : filter_linear_mipmap, hint_default_white;
uniform vec3 team_color : source_color = vec3(0.25, 0.6, 1.0);
uniform float detail = 1.0;          // 0 = Low quality
uniform float glow_energy = 1.7;
uniform float brightness = 1.12;
uniform float weave_scale = 420.0;   // threads across the whole texture sheet

uniform sampler3D light_volume : filter_linear, repeat_disable;
uniform float use_volume = 0.0;
uniform vec4 volume_box = vec4(-50.0, -50.0, 100.0, 100.0);
uniform float volume_height = 10.0;
uniform float bounce = 1.5;
const float BOUNCE_SCALE = 1.2;
const float SHADE_FLOOR = 0.62;      // ambient light an agent always keeps, however covered the spot

instance uniform vec3 trail = vec3(0.0);   // opposite of where the body is moving, model space, metres of sway

varying vec3 wpos;
varying vec3 wnrm;
varying flat float seed;

void vertex() {
	float loose = COLOR.r;
	if (loose > 0.02 && detail > 0.5) {
		float t = TIME * 2.6 + MODEL_MATRIX[3].x * 1.7 + MODEL_MATRIX[3].z;
		float gust = 0.55 + length(trail) * 9.0;
		vec3 sway = vec3(sin(t + VERTEX.y * 7.0 + VERTEX.x * 3.0), 0.0, cos(t * 0.83 + VERTEX.y * 6.0)) * 0.016 * gust;
		VERTEX += (sway + trail) * loose * loose;
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 a = texture(paint, UV).rgb;
	vec4 m = texture(mask, UV);
	float glow = 1.0 - m.a;
	float rough = m.g;
	float cloth = smoothstep(0.68, 0.82, rough);
	float metal = smoothstep(0.52, 0.42, rough) * (1.0 - smoothstep(0.1, 0.3, max(a.r, max(a.g, a.b)) - min(a.r, min(a.g, a.b))));
	NORMAL_MAP = texture(folds, UV).rgb;
	NORMAL_MAP_DEPTH = 1.15;
	float ao = mix(1.0, m.r, 0.85);

	// Team band: a woven armband with stitched edges, part of the sleeve.
	float band = smoothstep(0.35, 0.65, m.b);
	float hem = band * (1.0 - smoothstep(0.75, 0.97, m.b));
	float px = length(fwidth(UV));
	if (detail > 0.5) {
		float k = (1.0 - smoothstep(0.2, 0.55, px * weave_scale)) * max(cloth, band);
		vec2 sheet = vec2(textureSize(paint, 0));
		vec2 w = UV * vec2(1.0, sheet.y / sheet.x) * weave_scale * 6.2832;
		a *= 1.0 + k * (0.075 * sin(w.x) * sin(w.y) - 0.02);
	}
	float lum = dot(a, vec3(0.3, 0.59, 0.11));
	vec3 bandcol = team_color * (0.42 + 1.0 * lum) * (1.0 - 0.5 * hem);
	a = mix(a * brightness * mix(1.06, 0.84, smoothstep(0.1, 0.55, lum)), bandcol, band);
	rough = mix(rough, 0.55, band);

	ALBEDO = a;
	ROUGHNESS = rough;
	METALLIC = metal * 0.6 * (1.0 - band);
	SPECULAR = 0.5;
	float shade = 1.0;
	vec3 fill = vec3(0.0);
	if (use_volume > 0.5) {
		vec3 p = wpos + wnrm * 0.3;
		vec3 uvw = vec3((p.x - volume_box.x) / volume_box.z, (p.z - volume_box.y) / volume_box.w, p.y / volume_height);
		vec4 lv = texture(light_volume, clamp(uvw, vec3(0.001), vec3(0.999)));
		shade = mix(SHADE_FLOOR, 1.0, lv.a);
		fill = lv.rgb * lv.rgb * (BOUNCE_SCALE * bounce);
	}
	AO = ao * shade;
	AO_LIGHT_AFFECT = 0.25;

	// Edge light: cloth fuzz, and a cool rim from the sky that separates dark outfits from dark walls.
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float edge = pow(1.0 - nv, 3.0);
	float up = 0.45 + 0.55 * wnrm.y;
	vec3 rim = mix(vec3(0.62, 0.74, 1.0), a / max(lum, 0.08) * 0.6, 0.35) * edge * up * 0.2 * ao;
	vec3 fuzz = a * cloth * pow(1.0 - nv, 2.0) * 0.4 * ao;
	EMISSION = a * fill * ao + rim + fuzz + team_color * band * 0.1
		+ a * glow * glow_energy * (0.9 + 0.1 * sin(TIME * 2.3));
}

void light() {
	// Wrapped sunlight: the shadow line is soft, and warm where the paint is warm (skin, wood tones).
	float nl = dot(NORMAL, LIGHT);
	float d = clamp(nl, 0.0, 1.0);
	float w = clamp((nl + 0.28) / 1.28, 0.0, 1.0);
	vec3 warm = mix(vec3(1.0), ALBEDO / max(max(ALBEDO.r, max(ALBEDO.g, ALBEDO.b)), 0.02), 0.6);
	DIFFUSE_LIGHT += (d + (w * w - d * d) * 0.55 * warm) * ATTENUATION * LIGHT_COLOR / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float r2 = max(ROUGHNESS * ROUGHNESS, 0.03);
	float q = nh * nh * (r2 * r2 - 1.0) + 1.0;
	float ggx = r2 * r2 / (PI * q * q);
	float vis = 0.25 / mix(1.0, max(dot(LIGHT, h), 0.05) * max(dot(LIGHT, h), 0.05), 0.7);
	vec3 f0 = mix(vec3(0.045), ALBEDO, METALLIC);
	SPECULAR_LIGHT += min(ggx, 24.0) * vis * f0 * d * ATTENUATION * LIGHT_COLOR / PI * SPECULAR_AMOUNT;
}
