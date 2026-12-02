shader_type canvas_item;
// Paleta por zona. Lee el mundo 3D chiquito (TEXTURE), le suma un tramado
// (dither) Bayer 4x4 y cambia cada color por el más parecido de la paleta,
// usando una LUT: 32 rebanadas de 32x32 puestas en horizontal (1024x32).
// Rebanada = azul, x = rojo, y = verde. Ver tools/art/build_palette_lut.gd.

uniform sampler2D lut : filter_nearest, repeat_disable;
uniform float dither = 0.035;

const float BAYER[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);

void fragment() {
	vec4 src = texture(TEXTURE, UV);
	// Píxel del mundo bajo (no de la pantalla): el tramado se estira con la imagen.
	ivec2 px = ivec2(UV * vec2(textureSize(TEXTURE, 0)));
	int bi = (px.y % 4) * 4 + (px.x % 4);
	vec3 c = clamp(src.rgb + (BAYER[bi] / 16.0 - 0.5) * dither, 0.0, 1.0);
	vec3 s = floor(c * 31.0 + 0.5);
	vec2 uv = vec2((s.b * 32.0 + s.r + 0.5) / 1024.0, (s.g + 0.5) / 32.0);
	COLOR = vec4(texture(lut, uv).rgb, src.a);
}
