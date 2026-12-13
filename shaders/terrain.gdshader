shader_type spatial;
// Relieve: color por vértice con detalle de hierba en el campo y losas en el suelo de los barrios
// (alfa del color: 1 barrio, 0 campo).
render_mode cull_disabled;
#include "res://shaders/ground_common.gdshaderinc"

uniform float paving_size = 2.4;
uniform float grass_size = 2.5;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 p = world_pos.xz;
	float town = smoothstep(0.4, 0.6, COLOR.a);
	// dos escalas para que la hierba no se repita a la vista
	vec3 grass = texture(grass_color, p / grass_size).rgb * 2.0;
	grass = mix(vec3(1.0), grass, 0.75) * mix(0.62, 1.05, value_noise(p / 9.0) * 0.5 + value_noise(p / 37.0) * 0.5);
	vec3 slab = texture(paving_color, p / paving_size).rgb * 2.0 * mix(0.82, 1.12, value_noise(p / 5.0));
	vec3 detail = mix(texture(grass_detail, p / grass_size).rgb, texture(paving_detail, p / paving_size).rgb, town);
	ALBEDO = to_linear(COLOR.rgb) * mix(grass, slab, town);
	ROUGHNESS = mix(1.0, mix(0.65, 1.0, detail.b), town);
	SPECULAR = 0.15;
	NORMAL = normalize((VIEW_MATRIX * vec4(ground_normal(world_normal, detail.rg, 0.5), 0.0)).xyz);
}
