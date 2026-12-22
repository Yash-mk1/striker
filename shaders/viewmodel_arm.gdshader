shader_type spatial;
render_mode ambient_light_disabled;
// First-person sleeves and gloves, lit by the same view-space studio as the gun (viewmodel_gun.gdshader).
// COLOR is data from tools/art/make_fp_arms.py: r = part (fabric, leather, armour, accent),
// g = ambient occlusion, b = how convex the surface is (worn edges). No textures: weave, stitching and
// grain are drawn from the mesh's own position, and fade out before they get finer than a pixel.

uniform vec3 fabric_color : source_color = vec3(0.3, 0.32, 0.36);
uniform vec3 leather_color : source_color = vec3(0.14, 0.145, 0.165);
uniform vec3 armour_color : source_color = vec3(0.3, 0.31, 0.34);
uniform vec3 accent_color : source_color = vec3(1.0, 0.7, 0.25);
uniform float accent_glow = 0.55;
uniform float limb = 1.0;            // 1 = sleeve (cloth runs round the arm), 0 = hand
uniform float detail = 1.0;          // 0 = Low quality: flat parts only
uniform float world_light = 0.7;
uniform float studio_diffuse = 0.75;
uniform vec3 rim_color : source_color = vec3(0.7, 0.82, 1.0);

varying vec3 pos;
varying vec3 obj_n;

void vertex() {
	pos = VERTEX;
	obj_n = NORMAL;
}

vec3 studio_lambert(vec3 n) {
	float key = clamp(dot(n, normalize(vec3(0.45, 0.75, 0.5))), 0.0, 1.0);
	float fill = clamp(dot(n, normalize(vec3(-0.8, 0.1, 0.55))), 0.0, 1.0);
	float under = clamp(-n.y, 0.0, 1.0);
	return vec3(1.0, 0.97, 0.92) * key * 1.05 + vec3(0.45, 0.55, 0.8) * fill * 0.45 + vec3(0.12) - vec3(0.08) * under;
}

vec3 studio(vec3 r) {
	vec3 c = mix(vec3(0.03, 0.032, 0.04), vec3(0.32, 0.35, 0.42), smoothstep(-0.3, 0.7, r.y));
	c += vec3(2.2, 2.15, 2.05) * smoothstep(0.55, 0.92, dot(r, normalize(vec3(0.15, 0.62, -0.77))));
	c += vec3(0.6, 0.8, 1.3) * smoothstep(0.82, 0.97, dot(r, normalize(vec3(0.9, 0.15, -0.4))));
	return c;
}

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1030));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	int part = int(COLOR.r * 3.0 + 0.5);
	float ao = COLOR.g;
	float wear = COLOR.b;
	vec3 col;
	float rough;
	float metal = 0.0;
	vec3 emi = vec3(0.0);

	// Surface coordinates in metres.
	vec2 uv;
	vec3 an = abs(normalize(obj_n));
	if (limb > 0.5) {
		uv = vec2(atan(pos.x, pos.y) * 0.05, pos.z);
	} else if (an.x > an.y && an.x > an.z) {
		uv = pos.zy;
	} else if (an.y > an.z) {
		uv = pos.xz;
	} else {
		uv = pos.xy;
	}
	float px = length(fwidth(pos));      // metres per pixel

	if (part == 0) {
		col = fabric_color;
		rough = 0.92;
		if (detail > 0.5) {
			float k = 1.0 - smoothstep(0.25, 0.6, px / 0.0024);
			vec2 w = uv / 0.0024;
			float twill = sin((w.x + w.y) * 6.2832) * 0.5 + 0.5;
			col *= 1.0 - 0.22 * k * twill;
			col *= 0.9 + 0.2 * noise(uv * 90.0);
			if (limb > 0.5) {           // a sewn seam along the outside of the sleeve, with its stitches
				float d = abs(uv.x - 0.062);
				float sk = 1.0 - smoothstep(0.4, 1.0, px / 0.0012);
				col *= 1.0 - 0.45 * (1.0 - smoothstep(0.0006, 0.0016, d));
				float st = (1.0 - smoothstep(0.0004, 0.0009, abs(d - 0.0034))) * step(0.4, fract(uv.y / 0.006));
				col = mix(col, fabric_color * 1.7 + 0.05, st * sk * 0.7);
			}
		}
	} else if (part == 1) {
		col = leather_color;
		rough = 0.58;
		if (detail > 0.5) {
			float g = noise(uv * 700.0);
			float k = 1.0 - smoothstep(0.3, 0.9, px * 700.0);
			col *= 1.0 + (g - 0.5) * 0.35 * k;
			rough += (g - 0.5) * 0.2 * k;
			col += leather_color * wear * 0.6;
		}
	} else if (part == 2) {
		col = armour_color;
		rough = 0.4;
		metal = 0.25;
		if (detail > 0.5) {
			float scuff = smoothstep(0.55, 0.8, noise(uv * vec2(260.0, 90.0)));
			col = mix(col, col * 1.7 + 0.06, clamp(wear * 0.75 + scuff * 0.12, 0.0, 1.0));
			rough += scuff * 0.15;
		}
	} else {
		col = accent_color;
		rough = 0.45;
		emi = accent_color * accent_glow;
	}

	ALBEDO = col * world_light * (1.0 - 0.6 * metal);
	ROUGHNESS = rough;
	METALLIC = metal;
	AO = ao;
	AO_LIGHT_AFFECT = 0.5;
	float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - nv, 4.0);
	float gloss = 1.0 - rough;
	vec3 f0 = mix(vec3(0.05), col, metal);
	vec3 spec = studio(reflect(-VIEW, NORMAL)) * (f0 + (1.0 - f0) * fres) * gloss * gloss;
	float fuzz = part == 0 ? pow(1.0 - nv, 2.5) * 0.35 : 0.0;     // cloth catches light at its edges
	EMISSION = (col * studio_lambert(NORMAL) * studio_diffuse + spec + col * fuzz
		+ rim_color * fres * 0.22 * (0.35 + 0.65 * gloss)) * ao + emi;
}
