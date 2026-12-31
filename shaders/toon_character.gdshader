shader_type spatial;
render_mode diffuse_toon, specular_toon;

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform bool use_albedo_tex = false;
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.0;
uniform float brightness_boost = 1.10;
uniform float saturation_boost = 1.18;
uniform float rim_amount = 0.24;
uniform vec4 rim_color : source_color = vec4(1.0, 0.94, 0.84, 1.0);
uniform float ambient_lift = 0.14;
uniform float shadow_warmth = 0.06;

void fragment() {
	vec4 tex = use_albedo_tex ? texture(albedo_tex, UV) : vec4(1.0);
	if (alpha_scissor > 0.0 && tex.a < alpha_scissor) {
		discard;
	}
	vec3 col = tex.rgb * albedo_color.rgb;
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(luma), col, saturation_boost) * brightness_boost;
	ALBEDO = clamp(col, 0.0, 1.0);
	ROUGHNESS = 0.72;
	SPECULAR = 0.12;

	// Crisp comic-style rim glow + warm lift so stylized characters pop in dark rooms
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = smoothstep(0.56, 0.76, 1.0 - ndv) * rim_amount;
	vec3 warm_lift = ALBEDO * ambient_lift + vec3(shadow_warmth, shadow_warmth * 0.45, 0.0) * 0.25;
	EMISSION = warm_lift + rim_color.rgb * rim;
}
