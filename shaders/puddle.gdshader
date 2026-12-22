shader_type spatial;
render_mode cull_disabled, depth_draw_never;
// Rain puddles. The Mobile renderer has no screen-space reflections, and a plain glossy material only mirrored
// flat blue sky (it read as spilled paint). Each pixel walks its reflected ray over the map's floor plan
// (plan_tex: 1 = open street, 0.5 = roofed, 0 = wall) to find the wall it would hit, so facades and the gap of
// sky between them line up with the real street. Puddles cover few pixels, so the short march is cheap.

uniform sampler2D mask_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D plan_tex : filter_nearest, repeat_disable;
uniform vec4 plan_box = vec4(-50.0, -50.0, 100.0, 100.0);     // x0, z0, size x, size z
uniform float wall_top = 7.5;
uniform vec3 sky_top : source_color = vec3(0.2, 0.45, 0.78);
uniform vec3 sky_low : source_color = vec3(0.6, 0.76, 0.9);
uniform vec3 facade : source_color = vec3(0.5, 0.36, 0.28);
uniform vec3 damp : source_color = vec3(0.05, 0.035, 0.028);
uniform float ripple = 0.012;

varying vec3 wpos;

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	float m = texture(mask_tex, UV).a;
	float water = smoothstep(0.5, 0.85, m);
	vec2 q = wpos.xz;
	vec2 rp = vec2(sin(q.x * 5.1 + q.y * 2.3 + TIME * 0.9) + sin(q.y * 8.7 - TIME * 1.3),
		cos(q.y * 4.7 - q.x * 3.1 + TIME * 0.8) + sin(q.x * 9.3 + TIME * 1.1)) * 0.5;
	vec3 n = normalize(vec3(rp.x * ripple, 1.0, rp.y * ripple));
	vec3 v = normalize(wpos - CAMERA_POSITION_WORLD);
	vec3 r = reflect(v, n);
	r.y = max(abs(r.y), 0.02);
	float flat_len = max(length(r.xz), 0.05);
	vec2 dir = r.xz / flat_len;
	float slope = r.y / flat_len;
	float cloud = 0.5 + 0.5 * sin(r.x * 9.0 + r.z * 5.0 + sin(r.z * 11.0) * 1.3);
	vec3 refl = mix(sky_low, sky_top, smoothstep(0.1, 0.8, r.y)) + 0.14 * cloud;
	float t = 0.4;
	for (int i = 0; i < 28; i++) {
		if (t * slope > wall_top) { break; }        // over the roofs: sky
		vec2 p = q + dir * t;
		float plan = textureLod(plan_tex, (p - plan_box.xy) / plan_box.zw, 0.0).r;
		if (plan < 0.75) {
			float y = t * slope;
			float along = abs(dir.x) > abs(dir.y) ? p.y : p.x;
			vec2 wf = vec2(fract(along / 3.0), fract(y / 3.6));
			float win = smoothstep(0.3, 0.36, wf.x) * (1.0 - smoothstep(0.64, 0.7, wf.x))
				* smoothstep(0.3, 0.36, wf.y) * (1.0 - smoothstep(0.72, 0.78, wf.y));
			vec3 wall = facade * mix(0.55, 1.0, smoothstep(0.0, 3.5, y));
			refl = plan > 0.25 ? facade * 0.3 : mix(wall, vec3(0.05, 0.09, 0.2), win);
			break;
		}
		t += 0.5 + t * 0.06;
	}
	float fres = 0.1 + 0.9 * pow(1.0 - clamp(dot(-v, n), 0.0, 1.0), 2.5);
	ALBEDO = damp;
	ROUGHNESS = 0.12;
	SPECULAR = 0.15;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	EMISSION = refl * fres * water;
	// Water hides the paving more at grazing angles; the rim is only damp stone.
	ALPHA = mix(m * 0.4, mix(0.45, 0.9, fres), water);
}
