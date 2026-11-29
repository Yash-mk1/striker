shader_type spatial;
// Thin bright rim around an enemy, the same width on screen at any distance, so a small
// far-off target still stands out. Drawn as the mesh's back faces, pushed outwards in screen
// space. It is depth-tested like the body itself: walls and cover hide it.
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform vec4 colour : source_color = vec4(1.0, 0.9, 0.1, 1.0);
uniform float width = 0.0019;        // fraction of the screen height (about 2 px at 1080p)
uniform float min_pixels = 1.25;     // never thinner than this in the (scaled-down) 3D picture
uniform float depth_push = 0.12;     // metres behind the surface: hides lines inside the silhouette

void vertex() {
	vec3 view_pos = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 view_normal = normalize(mat3(MODELVIEW_MATRIX) * NORMAL);
	// Moving along the ray from the eye changes depth without moving the point on screen.
	vec3 pushed = view_pos * (1.0 + depth_push / max(length(view_pos), 0.5));
	vec4 clip = PROJECTION_MATRIX * vec4(pushed, 1.0);
	vec2 dir = (mat3(PROJECTION_MATRIX) * view_normal).xy * VIEWPORT_SIZE;
	if (length(dir) > 0.0001) {
		float pixels = max(width * VIEWPORT_SIZE.y, min_pixels);
		clip.xy += normalize(dir) * pixels * 2.0 / VIEWPORT_SIZE * clip.w;
	}
	POSITION = clip;
}

void fragment() {
	ALBEDO = colour.rgb;
	// Writing ALPHA puts the rim in the see-through pass, which is left out of the shadow maps:
	// without this every outlined enemy was drawn a second time for its shadow.
	ALPHA = 1.0;
}
