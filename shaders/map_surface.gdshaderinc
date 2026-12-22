// Map surface (graphics loop: baked lighting). The dressing's own PBR material (albedo x tint x vertex
// shade, normal map, ORM, the floor's baked contact-shadow layer on UV2) plus the map's baked light
// volume: how much open sky each point sees and how boxed-in it is. That darkens the ambient light in
// alleys, corners, doorways and covered rooms and keeps open plazas bright, which real-time lighting on
// phones can't do. Direct sunlight and its shadows are untouched.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, hint_default_white;
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float use_vertex_color = 0.0;
uniform vec3 uv1_scale = vec3(1.0);
uniform vec3 uv1_offset = vec3(0.0);
uniform sampler2D normal_tex : hint_roughness_normal, filter_linear_mipmap_anisotropic;
uniform float use_normal = 0.0;
uniform float normal_depth = 1.0;
uniform sampler2D orm_tex : filter_linear_mipmap_anisotropic, hint_default_white;
uniform float use_orm = 0.0;
uniform float roughness = 1.0;
uniform float metallic = 0.0;
uniform sampler2D detail_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform float use_detail = 0.0;

uniform sampler3D light_volume : filter_linear, repeat_disable;
uniform float use_volume = 0.0;
uniform vec4 volume_box = vec4(-50.0, -50.0, 100.0, 100.0);   // x0, z0, size x, size z
uniform float volume_height = 7.0;
uniform float sky_floor = 0.46;      // ambient left where no sky is seen at all
uniform float sky_curve = 0.5;
uniform float contact_floor = 0.55;  // ambient left in the tightest corner
uniform vec3 interior_color : source_color = vec3(1.0, 0.74, 0.48);
uniform float interior_fill = 0.0;   // warm lamp bounce in rooms that see no sky (the sky ambient alone is cold blue)

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	UV = UV * uv1_scale.xy + uv1_offset.xy;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 a = texture(albedo_tex, UV) * albedo_color;
	if (use_vertex_color > 0.5) {
		a.rgb *= COLOR.rgb;
	}
	if (use_detail > 0.5) {
		a.rgb *= texture(detail_tex, UV2).rgb;
	}
	ALBEDO = a.rgb;
	float ao = 1.0;
	if (use_orm > 0.5) {
		vec3 orm = texture(orm_tex, UV).rgb;
		ao = orm.r;
		ROUGHNESS = orm.g * roughness;
		METALLIC = orm.b * metallic;
	} else {
		ROUGHNESS = roughness;
		METALLIC = metallic;
	}
	if (use_normal > 0.5) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = normal_depth;
	}
	if (use_volume > 0.5) {
		vec3 p = wpos + wnrm * 0.35;
		vec3 uvw = vec3((p.x - volume_box.x) / volume_box.z, p.y / volume_height, (p.z - volume_box.y) / volume_box.w);
		vec2 lv = texture(light_volume, clamp(uvw, vec3(0.002), vec3(0.998))).rg;
		float sky = mix(sky_floor, 1.0, pow(lv.r, sky_curve));
		float contact = mix(contact_floor, 1.0, lv.g);
		// Above the baked layers (roofs, upper storeys) everything is open air.
		float above = smoothstep(volume_height - 0.5, volume_height, p.y);
		ao *= mix(sky * contact, 1.0, above);
		float shut = (1.0 - lv.r) * (1.0 - lv.r) * (1.0 - above);
		EMISSION = ALBEDO * interior_color * interior_fill * shut * mix(0.6, 1.0, lv.g);
	}
	AO = ao;
	AO_LIGHT_AFFECT = 0.0;
}
