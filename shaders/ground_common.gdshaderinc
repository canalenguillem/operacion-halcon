// Detalle de los suelos (asfalto, losas, hierba, hormigón): las texturas solo aportan variación,
// relieve y rugosidad; el color lo ponen los vértices. Se proyectan desde arriba, en metros.
uniform sampler2D asphalt_color : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_color : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_color : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_detail : filter_linear_mipmap_anisotropic, repeat_enable;

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

float hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash2(i), hash2(i + vec2(1, 0)), f.x), mix(hash2(i + vec2(0, 1)), hash2(i + vec2(1, 1)), f.x), f.y);
}

// Relieve (RG, normal OpenGL) aplicado a una superficie casi horizontal. Devuelve la normal del mundo.
vec3 ground_normal(vec3 n, vec2 rg, float strength) {
	vec2 d = (rg * 2.0 - 1.0) * strength;
	return normalize(n + vec3(d.x, 0.0, -d.y));
}
