shader_type spatial;
// Cartel luminoso: caja de 1×1×1 escalada con un anuncio del atlas (4×2) en sus caras ±Z.
uniform sampler2D ads : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
// 0 de día, 1 de noche cerrada.
uniform float night = 0.0;

varying vec2 uv;
varying flat vec2 cell;
varying flat float face;

void vertex() {
	face = abs(NORMAL.z);
	uv = vec2(VERTEX.x * sign(NORMAL.z) + 0.5, 0.5 - VERTEX.y);
	float n = floor(fract(sin(dot(floor(MODEL_MATRIX[3].xz), vec2(12.9898, 78.233))) * 43758.5453) * 7.999);
	cell = vec2(mod(n, 4.0), floor(n / 4.0));
}

void fragment() {
	vec2 edge = step(vec2(0.03, 0.015), uv) * step(uv, vec2(0.97, 0.985));
	float shown = edge.x * edge.y * step(0.5, face);
	vec3 c = texture(ads, (cell + clamp(uv, 0.004, 0.996)) / vec2(4.0, 2.0)).rgb;
	ALBEDO = mix(vec3(0.03), c * 0.6, shown);
	EMISSION = c * shown * mix(0.35, 1.3, night);
	ROUGHNESS = 0.3;
}
