shader_type spatial;
render_mode cull_back;
// Windows with a room behind the glass. The atlas (window_atlas.png: 3 arched windows + a door) keeps the frame
// and doors; its flat blue panes become glass: the view ray is traced into a small fake room (interior mapping),
// some rooms are lit, some have curtains, and the pane reflects the sky at an angle. COLOR.rgb = per-window
// random numbers set by FoundryDressing._window_quad.

uniform sampler2D atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 sky_top : source_color = vec3(0.24, 0.48, 0.8);
uniform vec3 sky_low : source_color = vec3(0.78, 0.84, 0.9);
uniform float lit_share = 0.3;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 t = texture(atlas, UV);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = t.rgb;
	ROUGHNESS = 0.8;
	SPECULAR = 0.3;
	float cell = floor(UV.x * 4.0);
	vec2 q = vec2(fract(UV.x * 4.0), UV.y);
	// Panes are the only blue-ish texels between the shutters.
	float pane = smoothstep(0.12, 0.3, (t.b - t.r) / max(t.b, 0.004))
		* step(cell, 2.5) * step(0.13, q.x) * step(q.x, 0.87) * step(q.y, 0.89);
	if (COLOR.a < 0.5) {         // FoundryKit window: this quad is glass only, the frame is modelled
		pane = 1.0;
		ALPHA = 1.0;
	}
	if (pane > 0.01) {
		vec3 rnd = COLOR.rgb;
		vec3 v = normalize(wpos - CAMERA_POSITION_WORLD);
		vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), wnrm));
		// Ray in window space: x right, y up, z into the room. Metres.
		vec3 d = vec3(dot(v, side), v.y, max(-dot(v, wnrm), 0.05));
		float sgn = dot(dFdx(wpos), side) * dFdx(UV.x) + dot(dFdy(wpos), side) * dFdy(UV.x) >= 0.0 ? 1.0 : -1.0;
		vec3 o = vec3((q.x - 0.5) * 1.3 * sgn, (0.5 - q.y) * 1.9, 0.0);
		vec3 room = vec3(1.15, 1.35, 1.7 + rnd.y);
		vec3 tt = vec3((sign(d.x) * room.x - o.x) / (abs(d.x) < 1e-3 ? 1e-3 : d.x),
			(sign(d.y) * room.y - o.y) / (abs(d.y) < 1e-3 ? 1e-3 : d.y), room.z / d.z);
		tt = max(tt, vec3(0.0));
		float hit = min(tt.x, min(tt.y, tt.z));
		vec3 p = o + d * hit;
		vec3 paint = mix(vec3(0.55, 0.36, 0.22), vec3(0.3, 0.42, 0.4), step(0.5, rnd.z));
		vec3 col;
		if (hit == tt.z) {           // back wall with a picture and a dado rail
			col = paint;
			vec2 pic = abs(p.xy - vec2((rnd.x - 0.5) * 1.1, 0.25)) - vec2(0.3, 0.22);
			float inpic = step(max(pic.x, pic.y), 0.0);
			col = mix(col, mix(vec3(0.16, 0.1, 0.06), vec3(0.6, 0.5, 0.34), step(max(pic.x, pic.y), -0.05)), inpic);
			col *= mix(0.6, 1.0, step(-0.55, p.y));
		} else if (hit == tt.x) {
			col = paint * 0.7;
		} else {
			col = p.y > 0.0 ? vec3(0.62, 0.56, 0.48) : vec3(0.2, 0.12, 0.07);
		}
		float depth = p.z / room.z;
		float is_lit = step(1.0 - lit_share, rnd.x);
		vec3 lamp = vec3(1.0, 0.7, 0.38) * (1.5 - 0.7 * length(p - vec3(0.0, 0.9, room.z * 0.6)));
		vec3 daylight = vec3(0.34, 0.38, 0.44) * mix(0.62, 0.1, depth);
		col *= mix(daylight, max(lamp, vec3(0.2, 0.12, 0.06)), is_lit);
		// Curtains just behind the glass on about half the windows, drawn back to different widths.
		if (rnd.y > 0.45) {
			vec2 c = o.xy + d.xy * (0.1 / d.z);
			float open = mix(0.12, 0.42, fract(rnd.y * 7.3)) + 0.06 * c.y;
			float cur = smoothstep(open, open + 0.02, abs(c.x));
			float fold = 0.72 + 0.28 * sin(c.x * 46.0);
			vec3 cloth = mix(vec3(0.72, 0.66, 0.55), rnd.z > 0.6 ? vec3(0.5, 0.16, 0.13) : vec3(0.68, 0.52, 0.3), step(0.3, rnd.z));
			col = mix(col, cloth * fold * mix(0.32, 0.6, is_lit), cur);
		}
		float fres = 0.05 + 0.95 * pow(1.0 - clamp(d.z, 0.0, 1.0), 4.0);
		vec3 r = reflect(v, wnrm);
		vec3 sky = mix(sky_low, sky_top, smoothstep(0.0, 0.7, r.y));
		sky = mix(vec3(0.3, 0.22, 0.17), sky, smoothstep(-0.05, 0.12, r.y));      // the street below the horizon
		// Old glass is never quite flat: a soft diagonal sheen.
		float sheen = smoothstep(0.35, 0.5, fract((wpos.y + dot(wpos, side) * 0.6) * 0.42 + rnd.x)) * 0.1;
		vec3 glass = mix(col, sky, clamp(fres + sheen, 0.0, 0.9));
		ALBEDO = mix(t.rgb, vec3(0.02), pane);
		EMISSION = glass * pane;
		ROUGHNESS = mix(0.8, 0.12, pane);
		SPECULAR = mix(0.3, 0.12, pane);
	}
}
