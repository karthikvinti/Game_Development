shader_type spatial;
render_mode diffuse_toon, specular_toon;

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float brightness_boost = 1.12;
uniform float saturation_boost = 1.18;
uniform float rim_amount = 0.22;
uniform vec4 rim_color : source_color = vec4(1.0, 0.95, 0.85, 1.0);
uniform float ambient_lift = 0.14;

void fragment() {
	vec3 col = albedo_color.rgb;
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(luma), col, saturation_boost) * brightness_boost;
	ALBEDO = clamp(col, 0.0, 1.0);
	ROUGHNESS = 0.72;
	SPECULAR = 0.18;

	// Subtle stylized cartoon rim + soft lift so characters stay vibrant on mobile
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = smoothstep(0.55, 0.78, 1.0 - ndv) * rim_amount;
	EMISSION = ALBEDO * ambient_lift + rim_color.rgb * rim;
}
