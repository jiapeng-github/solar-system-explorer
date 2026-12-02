shader_type canvas_item;
render_mode unshaded;

uniform sampler2D surface_map : source_color, filter_linear_mipmap, repeat_enable;
uniform float phase_fraction : hint_range(0.0, 1.0) = 0.25;
uniform bool space_view = false;
uniform bool earth = false;
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;

void fragment() {
	vec2 xy = vec2(UV.x - 0.5, 0.5 - UV.y) * 2.0;
	float radius_sq = dot(xy, xy);
	if (radius_sq >= 1.0) {
		COLOR = vec4(0.0);
	} else {
		vec3 normal = vec3(xy, sqrt(1.0 - radius_sq));
		float angle = TAU * phase_fraction;
		// The orbit lies in the screen plane of the north-pole view. The same
		// Earth-facing lunar meridian stays centered in the observer's view.
		float latitude = space_view ? asin(normal.z) : asin(normal.y);
		float longitude = atan(normal.x, normal.z);
		if (space_view) {
			float bearing = radius_sq < 0.000001 ? 0.0 : atan(normal.y, normal.x);
			longitude = earth ? bearing : bearing - (angle + PI);
		}
		vec2 map_uv = vec2(0.5 + longitude / TAU, 0.5 - latitude / PI);
		vec3 albedo = texture(surface_map, map_uv).rgb;
		if (earth) {
			float cloud = smoothstep(0.14, 0.88, texture(clouds, map_uv).r);
			albedo = mix(albedo, vec3(0.90, 0.95, 1.0), cloud * 0.65);
		}
		vec3 sun_direction = space_view ? vec3(1.0, 0.0, 0.0) : vec3(sin(angle), 0.0, -cos(angle));
		float incidence = max(dot(normal, sun_direction), 0.0);
		float light = pow(incidence, 0.35);
		float ambient = earth ? 0.14 : 0.045;
		vec3 color = albedo * (ambient + 1.18 * light);
		if (earth) {
			color += vec3(0.04, 0.29, 0.58) * pow(1.0 - normal.z, 3.0) * (0.20 + 0.80 * light);
		}
		float edge = 1.0 - smoothstep(1.0 - max(fwidth(radius_sq), 0.0001), 1.0, radius_sq);
		COLOR = vec4(color, edge);
	}
}
