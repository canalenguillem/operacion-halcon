shader_type spatial;
// Capas pegadas al suelo (calzadas, aceras, marcas, cruces): color por vértice y, para que el
// relieve no asome entre dos puntos del troceado, cada vértice se dibuja un poco más cerca de la
// cámara a lo largo de su propio rayo (no se mueve en pantalla, solo gana en profundidad).
render_mode cull_disabled;
#include "res://shaders/ground_common.gdshaderinc"

// Metros que se adelanta cada vértice, más una parte por metro de distancia (de lejos la
// profundidad es menos precisa).
uniform float pull_near = 0.15;
uniform float pull_per_meter = 0.0015;
// Y lo que se adelanta de más cada capa (alfa del color: acera < calzada < marcas).
uniform float pull_layer = 0.5;
// Poco brillo en seco: si no, el cielo se refleja y todo parece lavado.
uniform float specular_value = 0.15;
// Cuánto asfalto está húmedo (0 seco, 1 muchos charcos).
uniform float wetness : hint_range(0.0, 1.0) = 0.22;
uniform float asphalt_size = 3.0;
uniform float paving_size = 2.4;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float d = length(v.xyz);
	float pull = pull_near + COLOR.a * pull_layer + d * pull_per_meter;
	v.xyz *= max(0.05, 1.0 - pull / max(d, 0.001));
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec3 base = to_linear(COLOR.rgb);  // los colores de los vértices van en sRGB
	// capa según el alfa: acera 0,2 (o más si va en alto), calzada 0,32, marcas 0,4
	bool green = COLOR.g > COLOR.r * 1.2;
	bool mark = COLOR.a > 0.36 && min(COLOR.r, COLOR.b) > 0.8;
	bool road = COLOR.a > 0.28 && max(COLOR.r, COLOR.g) < 0.3;
	vec3 asphalt = texture(asphalt_color, p / asphalt_size).rgb * 2.0;
	vec3 detail;
	vec3 tint;
	float strength = 0.6;
	float spec = specular_value;
	if (green) {
		tint = texture(grass_color, p / 2.0).rgb * 2.0;
		detail = texture(grass_detail, p / 2.0).rgb;
	} else if (road || mark) {
		detail = texture(asphalt_detail, p / asphalt_size).rgb;
		// manchas grandes: parches, rodadas y zonas gastadas
		float worn = value_noise(p / 7.0) * 0.6 + value_noise(p / 1.7) * 0.4;
		tint = asphalt * mix(0.75, 1.35, worn);
		if (mark) {  // pintura gastada: asoma el asfalto
			float chip = smoothstep(0.62, 0.8, worn + (asphalt.g - 1.0) * 0.12);
			tint = mix(vec3(0.85), vec3(0.22), chip * 0.8);
		}
	} else {
		tint = texture(paving_color, p / paving_size).rgb * 2.0;
		tint *= mix(0.82, 1.12, value_noise(p / 5.0));
		detail = texture(paving_detail, p / paving_size).rgb;
	}
	float rough = mix(0.6, 1.0, detail.b);
	if (road || mark) {
		float n = value_noise(p / 11.0) * 0.65 + value_noise(p / 3.1) * 0.35;
		n += value_noise(p * 2.3) * 0.06 - (asphalt.g - 1.0) * 0.03;  // orilla irregular: el agua llena primero lo hondo
		float damp = smoothstep(0.88 - wetness * 0.75, 1.0 - wetness * 0.75, n);  // cerco húmedo
		float wet = smoothstep(1.0 - wetness * 0.75, 1.03 - wetness * 0.75, n);  // charco
		rough = mix(rough, 0.12, wet);
		strength *= 1.0 - wet * 0.9;
		tint *= mix(1.0, 0.65, damp);
		spec = mix(spec, 0.35, wet);
	}
	ALBEDO = base * tint;
	ROUGHNESS = rough;
	SPECULAR = spec;
	vec3 n = world_normal.y < 0.0 ? -world_normal : world_normal;
	NORMAL = normalize((VIEW_MATRIX * vec4(ground_normal(n, detail.rg, strength), 0.0)).xyz);
}
