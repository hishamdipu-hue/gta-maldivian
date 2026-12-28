shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;

uniform vec4 shallow_color : source_color = vec4(0.08, 0.48, 0.52, 1.0);
uniform vec4 deep_color : source_color = vec4(0.018, 0.19, 0.29, 1.0);
uniform float wave_scale = 0.035;
uniform float wave_speed = 0.11;

void fragment() {
	float wave_a = sin(UV.x * 95.0 + TIME * wave_speed) * cos(UV.y * 74.0 - TIME * wave_speed * 0.7);
	float wave_b = sin(UV.y * 131.0 + UV.x * 27.0 + TIME * wave_speed * 1.2);
	float lagoon_depth = clamp(UV.y * 0.35 + 0.54 + wave_a * wave_scale, 0.0, 1.0);
	ALBEDO = mix(shallow_color.rgb, deep_color.rgb, lagoon_depth);
	ROUGHNESS = 0.24 + abs(wave_b) * 0.08;
	METALLIC = 0.06;
}
