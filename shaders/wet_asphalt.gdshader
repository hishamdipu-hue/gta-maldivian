shader_type spatial;
render_mode cull_back;

uniform float wetness : hint_range(0.0, 1.0) = 0.22;
uniform vec3 dry_asphalt : source_color = vec3(0.115, 0.125, 0.13);
uniform vec3 wet_asphalt : source_color = vec3(0.048, 0.061, 0.068);

varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	float grain = fract(sin(dot(floor(local_position.xz * 2.4), vec2(12.9898, 78.233))) * 43758.5453);
	float variation = mix(0.91, 1.08, grain);
	ALBEDO = mix(dry_asphalt, wet_asphalt, wetness) * variation;
	ROUGHNESS = mix(0.88, 0.2, wetness);
	METALLIC = 0.02 + wetness * 0.05;
}
