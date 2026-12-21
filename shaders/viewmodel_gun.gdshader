shader_type spatial;
render_mode ambient_light_disabled;   // the studio below replaces sky ambient/reflections on the gun
// First-person gun look (Valorant-style "showroom" finish): the gun's own PBR textures plus a fixed
// studio reflection in view space (soft key box above, warm strip on the left, dark floor) and a cool
// fresnel rim. The studio light moves with the camera, so a gun looks crisp and glossy anywhere on the
// map instead of mirroring the sky and washing out. A few extra maths per pixel, no extra textures.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform sampler2D rough_tex : filter_linear_mipmap, hint_default_white;
uniform vec4 rough_channel = vec4(0.0, 1.0, 0.0, 0.0);
uniform float roughness = 1.0;
uniform sampler2D metal_tex : filter_linear_mipmap, hint_default_white;
uniform vec4 metal_channel = vec4(0.0, 0.0, 1.0, 0.0);
uniform float metallic = 0.0;
uniform sampler2D ao_tex : filter_linear_mipmap, hint_default_white;
uniform vec4 ao_channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform float use_ao = 0.0;
uniform sampler2D normal_tex : hint_roughness_normal, filter_linear_mipmap_anisotropic;
uniform float use_normal = 0.0;
uniform float normal_depth = 1.0;
uniform sampler2D emission_tex : source_color, hint_default_black, filter_linear_mipmap;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;

uniform float metal_scale = 1.0;
uniform float studio_strength = 1.0;
uniform float rim_strength = 0.4;
uniform vec3 rim_color : source_color = vec3(0.7, 0.82, 1.0);
uniform float glow_boost = 2.2;      // emissive accents bloom (High quality has glow)
// Skin: recolours the gun's neutral (grey/white/black) paint into a two-tone finish, leaving coloured
// decals and lights alone. skin_mix 0 = the model's own paint.
uniform float skin_mix = 0.0;
uniform vec3 skin_dark : source_color = vec3(0.06, 0.06, 0.07);
uniform vec3 skin_light : source_color = vec3(0.55, 0.57, 0.6);
uniform float skin_metal = -1.0;     // >= 0: metalness of the repainted parts (gold, chrome)
uniform float skin_rough = -1.0;
uniform vec3 accent : source_color = vec3(1.0, 0.45, 0.15);
uniform float accent_glow = 0.0;     // glow on the model's light parts (emission map), in the accent colour
uniform float accent_map = 0.0;      // 1 = emission_tex is a real light map (accent glow follows it)
uniform float accent_recolor = 0.0;  // coloured trim/decals take the accent colour (0 = keep their own)
uniform float accent_recolor_glow = 0.0;  // ...and glow
uniform float pattern = 0.0;         // 0 none, > 0: strength of a fine brushed/etched line pattern on the paint
uniform float pattern_scale = 60.0;
uniform float pattern_glow = 0.0;    // > 0: thin glowing lines in the accent colour (circuit / lava veins)
uniform float world_light = 0.7;     // how much of the sun reaches the gun (sky ambient is replaced by the studio)
uniform float studio_diffuse = 0.75; // the gun's own key/fill light, so its shape reads anywhere

vec3 studio_lambert(vec3 n) {
	// Soft key from above-right-front, cool fill from the left, dark underside.
	float key = clamp(dot(n, normalize(vec3(0.45, 0.75, 0.5))), 0.0, 1.0);
	float fill = clamp(dot(n, normalize(vec3(-0.8, 0.1, 0.55))), 0.0, 1.0);
	float under = clamp(-n.y, 0.0, 1.0);
	return vec3(1.0, 0.97, 0.92) * key * 1.05 + vec3(0.45, 0.55, 0.8) * fill * 0.45 + vec3(0.12) - vec3(0.08) * under;
}

vec3 studio(vec3 r) {
	// r: reflection direction in view space (x right, y up, -z forward). The gun sits low in front of the
	// eye, so its top faces reflect forward-up: the big soft key box is up ahead, a warm strip off to
	// the left, a cool strip right, and the floor below is dark.
	vec3 c = mix(vec3(0.03, 0.032, 0.04), vec3(0.32, 0.35, 0.42), smoothstep(-0.3, 0.7, r.y));
	c += vec3(2.2, 2.15, 2.05) * smoothstep(0.55, 0.92, dot(r, normalize(vec3(0.15, 0.62, -0.77))));
	c += vec3(1.6, 1.15, 0.8) * smoothstep(0.8, 0.97, dot(r, normalize(vec3(-0.85, 0.3, -0.42))));
	c += vec3(0.6, 0.8, 1.3) * smoothstep(0.82, 0.97, dot(r, normalize(vec3(0.9, 0.15, -0.4))));
	return c;
}

void fragment() {
	vec4 a = texture(albedo_tex, UV) * albedo_color;
	float r = clamp(roughness * dot(texture(rough_tex, UV), rough_channel), 0.08, 1.0);
	float m = clamp(metallic * dot(texture(metal_tex, UV), metal_channel), 0.0, 1.0);
	float ks = 0.0;
	float pglow = 0.0;
	if (skin_mix > 0.0) {
		float lum = dot(a.rgb, vec3(0.299, 0.587, 0.114));
		float sat = max(a.r, max(a.g, a.b)) - min(a.r, min(a.g, a.b));
		float colored = smoothstep(0.12, 0.35, sat);
		float k = skin_mix * (1.0 - colored);
		vec3 paint = mix(skin_dark, skin_light, smoothstep(0.08, 0.75, lum));
		if (pattern > 0.0 || pattern_glow > 0.0) {
			// Diagonal etched lines across the paint (UV space): engraved, or glowing veins.
			float ln = abs(fract((UV.x + UV.y * 0.6) * pattern_scale) - 0.5) * 2.0;
			paint *= 1.0 - pattern * (1.0 - smoothstep(0.0, 0.18, ln));
			pglow = (1.0 - smoothstep(0.0, 0.07, ln)) * k;
		}
		a.rgb = mix(a.rgb, paint, k);
		if (skin_metal >= 0.0) { m = mix(m, skin_metal * smoothstep(0.3, 0.6, lum), k); }
		if (skin_rough >= 0.0) { r = mix(r, skin_rough, k); }
		ks = colored * accent_recolor;
		a.rgb = mix(a.rgb, accent * (0.45 + lum * 0.8), ks);
	}
	ALBEDO = a.rgb * world_light * (1.0 - 0.6 * m);
	float ao = mix(1.0, dot(texture(ao_tex, UV), ao_channel), use_ao);
	ROUGHNESS = r;
	METALLIC = m * metal_scale;
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
	if (use_normal > 0.5) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_depth;
	}
	vec3 refl = reflect(-VIEW, NORMAL);
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - nv, 4.0);
	float gloss = 1.0 - r;
	vec3 f0 = mix(vec3(0.05), a.rgb, m);
	vec3 spec = studio(refl) * (f0 + (1.0 - f0) * fres) * gloss * gloss;
	vec3 emi_map = texture(emission_tex, UV).rgb;
	vec3 emi = emi_map * emission_color.rgb * emission_energy * glow_boost;
	emi += accent * accent_glow * dot(emi_map, vec3(0.333)) * 3.0 * accent_map;
	emi += accent * accent_recolor_glow * ks;
	emi += accent * pattern_glow * pglow;
	vec3 diff = a.rgb * studio_lambert(NORMAL) * studio_diffuse * (1.0 - m * 0.6);
	EMISSION = diff * ao + spec * studio_strength * ao + rim_color * fres * rim_strength * ao * (0.35 + 0.65 * gloss) + emi;
}
