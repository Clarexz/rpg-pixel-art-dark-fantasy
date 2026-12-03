shader_type spatial;
render_mode unshaded, cull_back;
// Shader del suelo de la Hondonada (plano nuevo). Es primo del terrain.gdshader
// del paisaje, pero aquí el camino y las zonas (bosque, fundición, estanque)
// se pintan con datos que le pasa hondonada_builder.gd, no con una fórmula fija.

uniform sampler2D pat_grass : filter_nearest_mipmap, repeat_enable;
uniform sampler2D pat_path : filter_nearest_mipmap, repeat_enable;
uniform sampler2D pat_rock : filter_nearest_mipmap, repeat_enable;
uniform sampler2D pat_ash : filter_nearest_mipmap, repeat_enable;
uniform sampler2D pat_slag : filter_nearest_mipmap, repeat_enable;
uniform sampler2D pat_flag : filter_nearest_mipmap, repeat_enable;
uniform sampler2D ash_noise : filter_nearest_mipmap, repeat_enable;
uniform vec3 ramp_grass[5];
uniform vec3 ramp_path[5];
uniform vec3 ramp_rock[5];
uniform vec3 ramp_ash[5];
uniform vec3 ramp_slag[5];
uniform vec3 ramp_flag[5];
uniform vec3 sun_dir = vec3(0.5, 0.4, 0.6);

// Camino: segmentos (x1, z1, x2, z2) en metros y medio ancho del camino.
uniform vec4 segs[24];
uniform int seg_count = 0;
uniform float path_half_width = 2.0;
// Senderos de los atajos (más angostos y tenues) y la Plaza (x, z, radio, radio).
uniform vec4 sc_segs[16];
uniform int sc_count = 0;
uniform float sc_half_width = 1.0;
uniform vec4 plaza_area = vec4(0.0, 0.0, 1.0, 1.0);
// Zonas elípticas (centro x, centro z, radio x, radio z).
uniform vec4 forest_area = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 foundry_area = vec4(0.0, 0.0, 1.0, 1.0);
uniform vec4 pond_area = vec4(0.0, 0.0, 1.0, 1.0);

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 ramp(vec3 r[5], int i) { return r[clamp(i, 0, 4)]; }

// Distancia normalizada a una elipse: < 1 dentro, 1 en el borde.
float ell(vec2 p, vec4 e) {
	return length((p - e.xy) / e.zw);
}

float sc_dist(vec2 p) {
	float best = 1000.0;
	for (int i = 0; i < sc_count; i++) {
		vec2 a = sc_segs[i].xy;
		vec2 b = sc_segs[i].zw;
		vec2 ab = b - a;
		float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
		best = min(best, distance(p, a + ab * t));
	}
	return best;
}

float path_dist(vec2 p) {
	float best = 1000.0;
	for (int i = 0; i < seg_count; i++) {
		vec2 a = segs[i].xy;
		vec2 b = segs[i].zw;
		vec2 ab = b - a;
		float t = clamp(dot(p - a, ab) / dot(ab, ab), 0.0, 1.0);
		best = min(best, distance(p, a + ab * t));
	}
	return best;
}

void fragment() {
	// Todo se calcula sobre la cuadrícula de texels del mundo (16 px por metro).
	vec3 p = floor(wpos * 16.0) / 16.0 + 1.0 / 32.0;
	vec3 an = abs(wnorm);
	vec2 uv = p.xz;
	if (an.x > an.y && an.x > an.z) uv = p.zy; else if (an.z > an.y) uv = p.xy;
	uv /= 2.0; // 32 px = 2 m
	float slope = 1.0 - wnorm.y;
	float n = texture(ash_noise, p.xz / 64.0).r;
	float n2 = texture(ash_noise, p.xz / 9.0).r;
	int mat = 0; // 0 pasto seco, 1 camino, 2 roca, 3 ceniza, 4 escoria, 5 sendero, 6 losas
	// Más ceniza hacia el norte. (smoothstep con bordes al revés no está definido
	// en GLSL: algunos celulares lo calculan mal, así que se hace a mano.)
	float north = clamp((p.z + 60.0) / -200.0, 0.0, 1.0);
	north = north * north * (3.0 - 2.0 * north);
	if (n < north * 0.7 - 0.15) mat = 3;
	if (ell(p.xz, forest_area) + (n2 - 0.5) * 0.12 < 1.0 && n < 0.72) mat = 3;
	if (ell(p.xz, foundry_area) + (n2 - 0.5) * 0.08 < 1.0) mat = 4;
	if (ell(p.xz, pond_area) + (n2 - 0.5) * 0.1 < 1.12) mat = 4;
	if (slope > 0.42) mat = 2;
	else if (ell(p.xz, plaza_area) + (n2 - 0.5) * 0.12 < 1.0) mat = 6;
	else if (path_dist(p.xz) < path_half_width + (n2 - 0.5) * 0.7) mat = 1;
	else if (sc_dist(p.xz) < sc_half_width + (n2 - 0.5) * 0.5) mat = 5;
	// El Escorial (cresta de escoria): oscuro en lo alto y en sus laderas.
	if (p.x > 20.0 && p.x < 108.0 && p.z < -158.0 && p.z > -187.0 && p.y > 3.0) mat = 4;
	float t;
	if (mat == 0) t = texture(pat_grass, uv).r;
	else if (mat == 1 || mat == 5) t = texture(pat_path, uv).r;
	else if (mat == 6) t = texture(pat_flag, uv).r;
	else if (mat == 2) t = texture(pat_rock, uv).r;
	else if (mat == 3) t = texture(pat_ash, uv).r;
	else t = texture(pat_slag, uv).r;
	int ti = int(t * 3.0 + 0.5); // 0..3
	// Luz por bandas: 3 niveles, sin degradados.
	float ndl = dot(wnorm, normalize(sun_dir));
	int band = ndl > 0.55 ? 2 : (ndl > 0.15 ? 1 : 0);
	int idx = ti + band - 1;
	if (mat == 5) idx -= 1; // el sendero es más tenue que el camino
	vec3 c;
	if (mat == 0) c = ramp(ramp_grass, idx);
	else if (mat == 1 || mat == 5) c = ramp(ramp_path, idx);
	else if (mat == 6) c = ramp(ramp_flag, idx);
	else if (mat == 2) c = ramp(ramp_rock, idx);
	else if (mat == 3) c = ramp(ramp_ash, idx);
	else c = ramp(ramp_slag, idx);
	ALBEDO = c;
}
