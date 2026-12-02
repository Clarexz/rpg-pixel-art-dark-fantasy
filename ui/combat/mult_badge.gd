class_name MultBadge
extends Control
## Insignia del multiplicador de daño ("x1.5"): una placa pequeña de fondo oscuro
## con borde dorado y el número en Cinzel, pegada a un sector del arco. Con
## menos de x1 el borde y el número van en rojo apagado. Se dibuja por código.

const SIZE: Vector2 = Vector2(86.0, 40.0)
const GOLD: Color = Color(1.0, 0.85, 0.3)
const MUTED_RED: Color = Color(0.78, 0.3, 0.28)
const PLATE: Color = Color(0.08, 0.055, 0.1, 0.94)
const FONT_SIZE: int = 26

var mult: float = 1.0:
	set(value):
		mult = value
		queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = SIZE
	size = SIZE
	hide()


## Texto del multiplicador: x1.5, x0.75, x2 (sin ceros de sobra).
static func mult_text(m: float) -> String:
	var s: String = "%.2f" % m
	while s.ends_with("0"):
		s = s.left(-1)
	if s.ends_with("."):
		s = s.left(-1)
	return "x" + s


func accent() -> Color:
	return MUTED_RED if mult < 1.0 else GOLD


## Centra la placa en `center` (coordenadas del padre) con la escala `k`.
func place(center: Vector2, k: float) -> void:
	scale = Vector2(k, k)
	pivot_offset = SIZE * 0.5
	position = center - SIZE * 0.5


func _draw() -> void:
	var r: Rect2 = Rect2(Vector2.ZERO, SIZE)
	var accent_col: Color = accent()
	draw_rect(Rect2(r.position + Vector2(3, 3), r.size), Color(0, 0, 0, 0.5))
	draw_rect(r, CombatStyle.OUTLINE)
	draw_rect(r.grow(-3.0), accent_col)
	draw_rect(r.grow(-6.0), PLATE)
	var font: Font = CombatStyle.title_font()
	var text: String = mult_text(mult)
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var at: Vector2 = Vector2((SIZE.x - w) * 0.5, SIZE.y * 0.5 + FONT_SIZE * 0.34)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 6, CombatStyle.OUTLINE)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, accent_col)
