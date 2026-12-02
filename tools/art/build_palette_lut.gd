extends SceneTree
## Genera la LUT de paleta de la prueba de paisaje: una tabla que dice, para
## cada color posible (32 niveles por canal = 32768 combinaciones), cuál es el
## color MÁS PARECIDO de la paleta de 38 colores.
##
## Se guarda como imagen de 1024x32: 32 rebanadas de 32x32 puestas en
## horizontal. La rebanada es el nivel de azul; dentro de ella, x = rojo e
## y = verde. El shader core/graphics/palette_lut.gdshader solo "lee" esa
## imagen (un color entra, el de la paleta sale) en vez de comparar con los 38
## colores en cada píxel de la pantalla.
## Analogía web: precalcular un mapa {color -> color} en vez de calcularlo en
## cada renderizado.
##
## Uso (desde la carpeta del proyecto):
##   godot --headless --path . -s tools/art/build_palette_lut.gd
## Para cambiar la paleta edita PALETTE y vuelve a correrlo.

const OUT: String = "res://world/zones/paisaje/paisaje_palette_lut.png"
const LEVELS: int = 32

const PALETTE: PackedStringArray = [
	"#0c0910", "#17121c", "#221e26", "#2a2030", "#3a2a4a", "#4e3456", "#6a3e5e", "#8a4a5e",
	"#b0585a", "#d06e4a", "#ec9040", "#f8b860", "#ffe0a0", "#fff6d8",
	"#1c1a22", "#2c2c26", "#45452c", "#6a6236", "#a08850",
	"#24181c", "#45302a", "#6a4c36", "#93683f", "#c99a5e",
	"#45363f", "#66504e", "#8f6e5e",
	"#3a3439", "#58504f", "#7c736c", "#a89c92", "#c8beb4",
	"#141812", "#222a1c", "#8a5028", "#1e2638", "#33405a", "#5a6a8a",
]


func _init() -> void:
	var pal: Array[Vector3] = []
	for hex: String in PALETTE:
		var c: Color = Color(hex)
		pal.append(Vector3(c.r, c.g, c.b))
	var img: Image = Image.create(LEVELS * LEVELS, LEVELS, false, Image.FORMAT_RGB8)
	var weights: Vector3 = Vector3(0.3, 0.59, 0.11)
	for b: int in LEVELS:
		for g: int in LEVELS:
			for r: int in LEVELS:
				var c: Vector3 = Vector3(r, g, b) / float(LEVELS - 1)
				var best: float = INF
				var best_c: Vector3 = c
				for p: Vector3 in pal:
					var d: Vector3 = c - p
					# Misma métrica que la maqueta: luminancia pesa más que el matiz.
					var e: float = (d * weights).dot(d) + 0.2 * d.dot(d)
					if e < best:
						best = e
						best_c = p
				img.set_pixel(b * LEVELS + r, g, Color(best_c.x, best_c.y, best_c.z))
	var err: Error = img.save_png(ProjectSettings.globalize_path(OUT))
	print("LUT guardada en %s (error=%s, %d colores de paleta)" % [OUT, error_string(err), pal.size()])
	quit(0 if err == OK else 1)
