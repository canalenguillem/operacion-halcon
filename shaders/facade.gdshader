shader_type spatial;
// Fachada de edificio: plantas y ventanas enteras, medidas desde la base y centradas en cada cara.
// El muro se tiñe con el color de cada edificio; los cristales reflejan el cielo y de noche se
// encienden unos cuantos al azar (`night`). La cara de arriba es una azotea de hormigón.

uniform sampler2D color_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
// RG relieve (normal OpenGL), B rugosidad (los cristales son lo menos rugoso).
uniform sampler2D detail_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_color : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// Ventanas a lo ancho y plantas a lo alto que trae la textura.
uniform vec2 cells = vec2(8.0, 12.0);
// Metros que ocupa cada ventana y cada planta.
uniform vec2 cell_size = vec2(4.0, 3.0);
// Rugosidad que separa el cristal del muro.
uniform float glass_rough = 0.2;
// Cuánto manda el color del edificio sobre el de la textura, y la claridad media del muro en ella.
uniform float repaint : hint_range(0.0, 1.0) = 0.85;
uniform float wall_level = 0.05;
// Caja de 1×1×1 escalada (instancias) o malla con su tamaño real (singulares).
uniform bool unit_box = true;
// 0 de día, 1 de noche cerrada.
uniform float night = 0.0;
uniform float lit_energy = 2.2;
uniform float lit_share = 0.35;
// Color de las piezas sueltas (sin color por instancia).
uniform vec4 tint : source_color = vec4(1.0);

varying vec2 cell_uv;
varying vec3 w_right;
varying vec3 w_normal;
varying vec3 w_pos;
varying flat float seed;

float hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 right = abs(NORMAL.y) > 0.5 ? vec3(1.0, 0.0, 0.0) : normalize(cross(vec3(0.0, 1.0, 0.0), NORMAL));
	float u = dot(VERTEX, right);
	if (unit_box) {
		float width = dot(abs(right), size);
		vec2 n = max(vec2(1.0), round(vec2(width, size.y) / cell_size));
		cell_uv = vec2(u + 0.5, VERTEX.y + 0.5) * n;
	} else {
		cell_uv = vec2(u, VERTEX.y) / cell_size;
	}
	seed = floor(hash2(MODEL_MATRIX[3].xz) * 64.0);
	cell_uv.x += seed;  // cada edificio empieza en otra columna de la textura
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_normal = normalize((MODEL_MATRIX * vec4(NORMAL / size, 0.0)).xyz);
	w_right = normalize((MODEL_MATRIX * vec4(right, 0.0)).xyz);
}

void fragment() {
	vec3 paint = to_linear(COLOR.rgb) * tint.rgb;
	if (abs(w_normal.y) > 0.5) {
		ALBEDO = mix(vec3(0.3), paint, 0.35) * texture(roof_color, w_pos.xz / 8.0).rgb * 1.6;
		ROUGHNESS = 0.95;
		SPECULAR = 0.2;
	} else {
		vec2 uv = vec2(cell_uv.x, -cell_uv.y) / cells;
		vec3 tex = texture(color_tex, uv).rgb;
		vec3 detail = texture(detail_tex, uv).rgb;
		float glass = 1.0 - smoothstep(glass_rough * 0.6, glass_rough, detail.b);
		float level = dot(tex, vec3(0.3, 0.6, 0.1));
		vec3 wall = mix(tex / wall_level * 0.35, paint * clamp(level / wall_level, 0.25, 1.4), repaint);
		ALBEDO = mix(wall, tex * 0.9, glass);
		ROUGHNESS = mix(max(detail.b, 0.6), 0.06, glass);
		SPECULAR = mix(0.25, 0.75, glass);
		// ventanas encendidas: una de cada tantas; de muy lejos, la media de todas
		vec2 cell = floor(cell_uv);
		float roll = hash2(cell + vec2(seed * 7.0, seed * 3.0));
		float far = smoothstep(0.3, 0.8, max(fwidth(cell_uv.x), fwidth(cell_uv.y)));
		float lit = mix(step(roll, lit_share), lit_share, far);
		vec3 warm = mix(vec3(1.0, 0.62, 0.3), vec3(0.85, 0.9, 1.0), step(0.75, fract(roll * 37.0)));
		EMISSION = glass * lit * warm * night * lit_energy * (0.35 + 8.0 * level);
		vec2 d = detail.rg * 2.0 - 1.0;
		vec3 n = normalize(w_normal + w_right * d.x + vec3(0.0, d.y, 0.0));
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	}
}
