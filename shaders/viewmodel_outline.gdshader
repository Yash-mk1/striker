shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
// A thin drawn line around a gun (Tsunami Blue): the back faces, pushed out by the same screen width at any distance.
uniform vec3 color : source_color = vec3(1.0);
uniform float width = 0.0022;

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
	v.xyz += n * width * clamp(-v.z, 0.25, 4.0);
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	ALBEDO = color;
}
