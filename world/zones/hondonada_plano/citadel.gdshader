shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, blend_mix, depth_draw_always;
// Color de la Ciudadela lejana: casi negro azulado arriba y, hacia abajo, se
// funde con el cielo (se vuelve transparente, así no hay que adivinar el
// color exacto del horizonte). fog_disabled hace que la niebla del entorno
// NO la borre (la niebla sí borraría una cosa a 1000 m).

uniform vec3 top_color : source_color = vec3(0.025, 0.03, 0.06);
uniform vec3 haze_color : source_color = vec3(0.55, 0.36, 0.3);
uniform float haze_bottom = 60.0;  // a esta altura (mundo) ya es 100% bruma
uniform float haze_top = 260.0;    // por encima de esta, 100% oscura

varying float wy;

void vertex() {
	wy = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	float k = smoothstep(haze_bottom, haze_top, wy);
	ALBEDO = mix(haze_color, top_color, k);
	ALPHA = smoothstep(haze_bottom + 40.0, haze_bottom + (haze_top - haze_bottom) * 0.7, wy);
}
