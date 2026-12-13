shader_type spatial;
// Local de los bajos de un edificio: caja de 1×1×1 escalada cuya cara -Z da a la calle. Zócalo,
// pilastras, escaparate con puerta, rótulo y cornisa, medidos en metros desde arriba (la caja se
// hunde en la acera si hay cuesta). Tras el cristal, una habitación simulada: se calcula dónde
// choca la mirada con sus paredes, sin geometría. El color de la instancia es el de la piedra.

uniform sampler2D signs : hint_default_black, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D stone_color : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
// 0 de día, 1 de noche cerrada.
uniform float night = 0.0;
// Altura del local desde la acera, hasta lo alto de la cornisa (m).
uniform float shop_height = 4.1;
uniform float room_depth = 4.5;

varying vec2 front;  // metros: x desde el centro (hacia la derecha de quien mira), y desde la acera
varying flat float width;
varying flat vec3 w_right;
varying flat vec3 w_out;
varying flat vec4 rnd;
varying flat float is_front;
varying vec3 w_pos;

float hash2(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

vec3 hue(float h) {
	return clamp(abs(fract(h + vec3(0.0, 0.667, 0.333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}

void vertex() {
	width = length(MODEL_MATRIX[0].xyz);
	float height = length(MODEL_MATRIX[1].xyz);
	front = vec2(-VERTEX.x * width, (VERTEX.y - 0.5) * height + shop_height);
	w_right = -normalize(MODEL_MATRIX[0].xyz);
	w_out = -normalize(MODEL_MATRIX[2].xyz);
	is_front = NORMAL.z < -0.5 ? 1.0 : 0.0;
	vec2 seed = floor(MODEL_MATRIX[3].xz * 4.0);
	rnd = vec4(hash2(seed), hash2(seed + 17.0), hash2(seed + 41.0), hash2(seed + 83.0));
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Color de la habitación donde choca la mirada. `p` punto del cristal, `d` dirección (x derecha,
// y arriba, z hacia dentro).
vec3 room(vec2 p, vec3 d, float ceiling) {
	float half_w = width * 0.5;
	vec3 inv = 1.0 / (d + vec3(1e-5));
	float tx = ((d.x > 0.0 ? half_w : -half_w) - p.x) * inv.x;
	float ty = ((d.y > 0.0 ? ceiling : 0.05) - p.y) * inv.y;
	float tz = room_depth * inv.z;
	float t = min(tx, min(ty, tz));
	vec3 hit = vec3(p, 0.0) + d * t;
	vec3 wall = mix(vec3(0.75, 0.68, 0.58), hue(rnd.y) * 0.5 + 0.2, 0.3);
	vec3 col;
	if (t == ty) {
		if (d.y > 0.0) {  // techo con tiras de luz
			float strip = step(0.8, fract(hit.x / 1.6 + 0.4)) * step(0.15, fract(hit.z / 2.2));
			col = vec3(0.55) + vec3(2.6, 2.4, 2.0) * strip;
		} else {  // suelo de baldosas y un mostrador
			float tile = mod(floor(hit.x / 0.5) + floor(hit.z / 0.5), 2.0);
			col = mix(vec3(0.28, 0.24, 0.2), vec3(0.4, 0.36, 0.31), tile);
		}
	} else {  // paredes con estanterías: baldas y género de colores
		float u = t == tz ? hit.x : hit.z;
		vec2 cell = vec2(u / 0.34, hit.y / 0.46);
		vec2 id = floor(cell);
		vec2 f = fract(cell);
		float r = hash2(id + floor(rnd.xy * 50.0));
		float item = step(0.12, f.x) * step(f.x, 0.5 + 0.45 * r) * step(0.1, f.y) * step(f.y, 0.45 + 0.45 * fract(r * 7.0));
		vec3 goods = mix(hue(fract(rnd.z + 0.45 + r * 0.2)), vec3(fract(r * 5.0)), 0.6) * 0.45;  // cada tienda, su gama
		col = mix(wall * 0.3, goods, item * step(0.15, r));
		col = mix(col, wall, step(2.35, hit.y));
		col *= step(0.07, f.y) * 0.5 + 0.5;
	}
	return col * (1.0 - 0.45 * hit.z / room_depth);
}

void fragment() {
	vec3 stone = to_linear(COLOR.rgb) * texture(stone_color, vec2(dot(w_pos, w_right) + dot(w_pos, w_out), w_pos.y) / 4.0).rgb * 2.0;
	float half_w = width * 0.5;
	float x = front.x;
	float y = front.y;
	float ceiling = shop_height - 1.15;  // lo alto del escaparate
	ALBEDO = stone;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
	bool pillar = abs(x) > half_w - 0.28;
	if (is_front > 0.5 && y < shop_height - 0.35 && !pillar) {
		float kind = rnd.x;
		vec3 brand = mix(hue(rnd.z), vec3(0.12), 0.55) * mix(0.25, 0.8, rnd.w);
		float door_x = (rnd.y - 0.5) * (width - 2.6);
		bool door = abs(x - door_x) < 0.6;
		if (y > ceiling) {  // rótulo
			float band = (y - ceiling - 0.02) / (shop_height - 0.35 - ceiling - 0.04);
			ALBEDO = brand;
			ROUGHNESS = 0.45;
			if (kind < 0.86) {
				float index = floor(rnd.w * 31.99);
				float letter_h = 0.62;
				vec2 uv = vec2(x / (letter_h * 8.0) + 0.5, 0.5 - (band - 0.5) * (shop_height - 0.39 - ceiling) / letter_h);
				// si el local es estrecho, el rótulo se encoge para caber
				uv.x = (uv.x - 0.5) * max(1.0, letter_h * 8.0 / (width - 0.7)) + 0.5;
				vec2 inside = step(vec2(0.0), uv) * step(uv, vec2(1.0));
				vec2 cell = (vec2(mod(index, 2.0), floor(index / 2.0)) + clamp(uv, 0.01, 0.99)) / vec2(2.0, 16.0);
				float ink = textureGrad(signs, cell, dFdx(front) * vec2(0.1, -0.1), dFdy(front) * vec2(0.1, -0.1)).r * inside.x * inside.y;
				vec3 paint = rnd.y > 0.5 ? vec3(0.95, 0.92, 0.84) : vec3(1.0, 0.78, 0.36);
				ALBEDO = mix(brand, paint, ink);
				EMISSION = paint * ink * mix(0.12, 1.7, night) + brand * night * 0.12;
			}
		} else if (kind > 0.86) {  // persiana echada
			float slat = fract(y / 0.11);
			ALBEDO = mix(vec3(0.3), brand + 0.12, 0.35) * mix(0.6, 1.0, slat);
			ROUGHNESS = 0.5;
			METALLIC = 0.3;
		} else {
			bool frame = y > ceiling - 0.08 || abs(abs(x - door_x) - 0.6) < 0.05 || (!door && y < 0.5)
				|| (!door && abs(fract((x - door_x) / 1.5) - 0.5) < 0.02) || (door && (y < 0.1 || abs(y - 2.3) < 0.04));
			if (frame) {
				ALBEDO = y < 0.5 && !door ? stone * 0.6 : brand * 0.5 + 0.02;
				ROUGHNESS = 0.5;
			} else {
				vec3 look = normalize((INV_VIEW_MATRIX * vec4(VERTEX, 0.0)).xyz);
				vec3 d = vec3(dot(look, w_right), look.y, -dot(look, w_out));
				vec3 inside = room(vec2(x, y), normalize(vec3(d.xy, max(d.z, 0.02))), ceiling);
				ALBEDO = vec3(0.015);
				ROUGHNESS = 0.05;
				SPECULAR = 0.6;
				EMISSION = inside * mix(0.28, 0.8, night);
			}
		}
	}
}
