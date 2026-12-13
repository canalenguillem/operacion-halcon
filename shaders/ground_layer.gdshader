shader_type spatial;
// Capas pegadas al suelo (calzadas, aceras, marcas, cruces): color por vértice y, para que el
// relieve no asome entre dos puntos del troceado, cada vértice se dibuja un poco más cerca de la
// cámara a lo largo de su propio rayo (no se mueve en pantalla, solo gana en profundidad).
render_mode cull_disabled;

// Metros que se adelanta cada vértice, más una parte por metro de distancia (de lejos la
// profundidad es menos precisa).
uniform float pull_near = 0.15;
uniform float pull_per_meter = 0.0015;
// Y lo que se adelanta de más cada capa (alfa del color: acera < calzada < marcas).
uniform float pull_layer = 0.5;
uniform float roughness_value = 0.95;
// Poco brillo: si no, el cielo se refleja y todo parece lavado.
uniform float specular_value = 0.12;

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	float d = length(v.xyz);
	float pull = pull_near + COLOR.a * pull_layer + d * pull_per_meter;
	v.xyz *= max(0.05, 1.0 - pull / max(d, 0.001));
	POSITION = PROJECTION_MATRIX * v;
}

void fragment() {
	// los colores de los vértices van en sRGB
	vec3 c = COLOR.rgb;
	ALBEDO = mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
	ROUGHNESS = roughness_value;
	SPECULAR = specular_value;
}
