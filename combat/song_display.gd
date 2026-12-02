class_name SongDisplay
extends Control
## Muestra la "canción" de un hechizo como una fila de runas sobre fichas de
## piedra (las mismas runas de las celdas del arco). Las notas ya tocadas se
## ponen verdes, la siguiente va en dorado y las pendientes en blanco tenue.
## Sin pistas (hints = false) las pendientes son fichas vacías: tienes que
## recordarla; las ya tocadas sí muestran su runa.

var song: Array = []
var done: int = 0
var hints: bool = true

const TILE: float = 60.0
const TILE_GAP: float = 10.0
const RUNE_SIZE: float = 34.0
const GOLD: Color = Color(1.0, 0.85, 0.3)
const GREEN: Color = Color(0.4, 1.0, 0.5)


## Ancho de la fila para una canción de `n` notas.
static func row_width(n: int) -> float:
	return n * TILE + maxi(n - 1, 0) * TILE_GAP


func _draw() -> void:
	if song.is_empty():
		return
	var x0: float = (size.x - row_width(song.size())) * 0.5
	var y0: float = (size.y - TILE) * 0.5
	for i: int in song.size():
		var rect: Rect2 = Rect2(x0 + i * (TILE + TILE_GAP), y0, TILE, TILE)
		var next: bool = i == done and hints
		draw_rect(rect, CombatStyle.RUNE_STONE)
		draw_rect(rect, GOLD if next else CombatStyle.OUTLINE, false, 4.0 if next else 3.0)
		var color: Color
		if i < done:
			color = GREEN
		elif not hints:
			continue
		elif i == done:
			color = GOLD
		else:
			color = Color(1, 1, 1, 0.5)
		CombatStyle.draw_rune(self, int(song[i]), rect.get_center(), RUNE_SIZE, color)
