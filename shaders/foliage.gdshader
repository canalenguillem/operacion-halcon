shader_type spatial;
// Copas de árbol (ver `Foliage`): ramilletes recortados alrededor de un núcleo oscuro. La textura
// solo aporta variación; el verde lo pone el color de la instancia.
render_mode cull_disabled;
uniform sampler2D leaves : filter_linear_mipmap_anisotropic, repeat_disable;
uniform float sway = 0.05;

varying vec3 soft_normal;
varying float core;

void vertex() {
	core = UV.x < 0.0 ? 1.0 : 0.0;
	vec3 at = MODEL_MATRIX[3].xyz;
	float wind = sin(TIME * 1.3 + at.x * 0.3 + at.z * 0.2) + 0.5 * sin(TIME * 3.1 + at.x + VERTEX.y * 5.0);
	VERTEX.xz += (1.0 - core) * wind * sway * 0.15 * (VERTEX.y + 0.5);
	soft_normal = normalize(MODELVIEW_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 green = mix(pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	NORMAL = soft_normal;
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	if (core > 0.5) {
		ALBEDO = green * 0.6;
	} else {
		vec4 t = texture(leaves, UV);
		ALBEDO = green * t.rgb * 1.3;
		BACKLIGHT = green * 0.2;
		// de lejos el alfa se promedia y las hojas desaparecerían: se compensa
		ALPHA = t.a * (1.0 + max(0.0, textureQueryLod(leaves, UV).x) * 0.25);
		ALPHA_SCISSOR_THRESHOLD = 0.45;
	}
}
