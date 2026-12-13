shader_type spatial;
// Toldo a rayas: caja de 1×1×1 escalada, teñida por el color de la instancia.
render_mode cull_disabled;
varying float along;

void vertex() {
	along = VERTEX.x * length(MODEL_MATRIX[0].xyz);
}

void fragment() {
	vec3 c = mix(pow((COLOR.rgb + vec3(0.055)) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	ALBEDO = mix(c, vec3(0.75, 0.72, 0.66), step(0.5, fract(along / 0.6)));
	BACKLIGHT = ALBEDO * 0.4;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
