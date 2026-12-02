shader_type spatial;
render_mode unshaded, cull_back;

uniform sampler2D pat_grass : filter_nearest_mipmap, repeat_enable;
uniform sampler2D pat_path : filter_nearest_mipmap, repeat_enable;
uniform sampler2D pat_rock : filter_nearest_mipmap, repeat_enable;
uniform sampler2D pat_ash : filter_nearest_mipmap, repeat_enable;
uniform sampler2D ash_noise : filter_nearest_mipmap, repeat_enable;
uniform vec3 ramp_grass[5];
uniform vec3 ramp_path[5];
uniform vec3 ramp_rock[5];
uniform vec3 ramp_ash[5];
uniform vec3 sun_dir = vec3(0.5, 0.4, 0.6);
uniform float ash_amount = 0.0;
uniform vec4 torches[8];
uniform int torch_count = 0;
uniform vec3 torch_color : source_color = vec3(1.0, 0.6, 0.25);

varying vec3 wpos;
varying vec3 wnorm;

float path_x(float z) { return 14.0 * sin(z * 0.025) + 6.0 * sin(z * 0.061); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 ramp(vec3 r[5], int i) { return r[clamp(i, 0, 4)]; }

void fragment() {
	// Todo se calcula sobre la cuadrícula de texels del mundo (16 px por metro): bordes pixelados.
	vec3 p = floor(wpos * 16.0) / 16.0 + 1.0 / 32.0;
	vec3 an = abs(wnorm);
	vec2 uv = p.xz;
	if (an.x > an.y && an.x > an.z) uv = p.zy; else if (an.z > an.y) uv = p.xy;
	uv /= 2.0; // 32 px = 2 m
	float slope = 1.0 - wnorm.y;
	int mat = 0; // 0 pasto, 1 camino, 2 roca, 3 ceniza
	float north = smoothstep(-60.0, -260.0, p.z);
	float an2 = texture(ash_noise, p.xz / 64.0).r;
	if (an2 < north * 0.7 + ash_amount * 0.9 - 0.15) mat = 3;
	if (slope > 0.42) mat = 2;
	if (p.z < 30.0 && abs(p.x - path_x(p.z)) < 2.3) mat = 1;
	float t;
	if (mat == 0) t = texture(pat_grass, uv).r;
	else if (mat == 1) t = texture(pat_path, uv).r;
	else if (mat == 2) t = texture(pat_rock, uv).r;
	else t = texture(pat_ash, uv).r;
	int ti = int(t * 3.0 + 0.5); // 0..3
	// Luz por bandas: 3 niveles, sin degradados.
	float ndl = dot(wnorm, normalize(sun_dir));
	int band = ndl > 0.55 ? 2 : (ndl > 0.15 ? 1 : 0);
	float glow = 0.0;
	for (int i = 0; i < torch_count; i++) {
		float d = distance(p, torches[i].xyz);
		glow = max(glow, 1.0 - d / torches[i].w);
	}
	int gl = glow > 0.55 ? 2 : (glow > 0.2 ? 1 : 0);
	int idx = ti + band - 1 + gl;
	vec3 c;
	if (mat == 0) c = ramp(ramp_grass, idx);
	else if (mat == 1) c = ramp(ramp_path, idx);
	else if (mat == 2) c = ramp(ramp_rock, idx);
	else c = ramp(ramp_ash, idx);
	if (gl > 0) c = mix(c, torch_color * (c + 0.25), 0.25 * float(gl));
	ALBEDO = c;
}
