class_name CombatStyle
extends RefCounted
## Estilo visual del combate: colores sólidos, esquinas rectas, borde oscuro de
## 4 px, sombra y tipografía de título. Solo helpers estáticos, sin nodos, para
## reutilizarlos en las pantallas de combate.

## Inclinación reservada para el aviso de ataque del enemigo (texto). Los
## botones y cajas son rectos: `skew` vale 0 salvo que alguien pida otra cosa.
const SKEW: float = 0.3

const ATTACK: Color = Color(0.77, 0.16, 0.17)
## Brasa: cuerpo a cuerpo y puntos de acción (no cambia ATTACK, que usan las celdas).
const MELEE: Color = Color8(214, 104, 40)
const SPELL: Color = Color(0.42, 0.35, 0.8)
const ITEMS: Color = Color(0.59, 0.43, 0.24)
const FLEE: Color = Color(0.27, 0.27, 0.31)
const NEUTRAL: Color = Color(0.27, 0.27, 0.31)
## Bloquear en el arco.
const BLOCK: Color = Color8(70, 110, 200)
const GUARD: Color = Color(0.27, 0.38, 0.59)
## Canciones: ficha de piedra y runa clara.
const RUNE_STONE: Color = Color8(58, 52, 66)
const RUNE_INK: Color = Color8(230, 220, 190)
const PANEL: Color = Color(0.08, 0.055, 0.1, 0.92)
const OUTLINE: Color = Color(0.04, 0.024, 0.047)

const FONT_PATH: String = "res://assets/ui/fonts/Cinzel-Bold.ttf"

static var _title_font: Font


## Tipografía de título (Cinzel Bold), se carga una sola vez.
static func title_font() -> Font:
	if _title_font == null:
		_title_font = load(FONT_PATH) as Font
	return _title_font


## Caja sin esquinas redondeadas, borde de 4 px y sombra suave (recta por defecto).
static func skewed_box(color: Color, skew: float = 0.0) -> StyleBoxFlat:
	var s: StyleBoxFlat = StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(0)
	s.set_border_width_all(4)
	s.border_color = OUTLINE
	s.skew = Vector2(skew, 0.0)
	s.set_content_margin_all(10)
	s.shadow_color = Color(0, 0, 0, 0.5)
	s.shadow_size = 4
	s.shadow_offset = Vector2(4, 4)
	return s


## Aplica el estilo de combate a un botón: normal / hover / pressed / disabled.
static func style_button(b: Button, color: Color, font_size: int, title: bool, skew: float = 0.0) -> void:
	b.add_theme_stylebox_override("normal", skewed_box(color, skew))
	b.add_theme_stylebox_override("hover", skewed_box(color, skew))
	b.add_theme_stylebox_override("pressed", skewed_box(color.lightened(0.35), skew))
	var dim: Color = color.darkened(0.65)
	dim.s *= 0.4
	b.add_theme_stylebox_override("disabled", skewed_box(dim, skew))
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
	b.add_theme_color_override("font_outline_color", OUTLINE)
	b.add_theme_constant_override("outline_size", 4)
	if title:
		b.add_theme_font_override("font", title_font())


## Etiqueta con la tipografía de título y contorno oscuro.
static func style_title_label(l: Label, font_size: int, outline: int = 6) -> void:
	l.add_theme_font_override("font", title_font())
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", OUTLINE)
	l.add_theme_constant_override("outline_size", outline)


## Runas de las 6 celdas de canción (estilo futhark: ᚠ ᚢ ᚦ ᚱ ᚲ ᛉ), cada una con
## 2 a 4 trazos rectos en un cuadro de -1..1.
const RUNES: Array = [
	[[Vector2(-0.3, -1.0), Vector2(-0.3, 1.0)], [Vector2(-0.3, -0.9), Vector2(0.7, -0.4)],
			[Vector2(-0.3, -0.1), Vector2(0.7, 0.4)]],
	[[Vector2(-0.6, 1.0), Vector2(-0.6, -1.0), Vector2(0.6, -0.3), Vector2(0.6, 1.0)]],
	[[Vector2(-0.4, -1.0), Vector2(-0.4, 1.0)], [Vector2(-0.4, -0.5), Vector2(0.6, 0.0), Vector2(-0.4, 0.5)]],
	[[Vector2(-0.5, -1.0), Vector2(-0.5, 1.0)], [Vector2(-0.5, -1.0), Vector2(0.5, -0.5), Vector2(-0.5, 0.1)],
			[Vector2(-0.1, 0.0), Vector2(0.6, 1.0)]],
	[[Vector2(0.5, -0.9), Vector2(-0.4, 0.0), Vector2(0.5, 0.9)]],
	[[Vector2(0.0, 1.0), Vector2(0.0, -1.0)], [Vector2(-0.7, -0.7), Vector2(0.0, 0.0), Vector2(0.7, -0.7)]],
]


## Dibuja la runa `index` (0-5) centrada en `center`, ocupando un cuadro de
## `size` px, con contorno oscuro. Se usa dentro del _draw() de `canvas`.
static func draw_rune(canvas: CanvasItem, index: int, center: Vector2, size: float, color: Color) -> void:
	var strokes: Array = RUNES[posmod(index, RUNES.size())]
	var half: float = size * 0.5
	var w: float = maxf(3.0, size * 0.13)
	var out: Color = OUTLINE
	out.a = color.a
	for pass_i: int in 2:
		var ww: float = w + 5.0 if pass_i == 0 else w
		var cc: Color = out if pass_i == 0 else color
		for stroke: Array in strokes:
			var pts: PackedVector2Array = PackedVector2Array()
			for q: Vector2 in stroke:
				pts.append(center + q * half)
			draw_stroke(canvas, pts, cc, ww)


static func draw_stroke(canvas: CanvasItem, pts: PackedVector2Array, color: Color, width: float) -> void:
	canvas.draw_polyline(pts, color, width, true)
	# Puntas redondas: sin esto las esquinas de la polilínea dejan huecos.
	for q: Vector2 in pts:
		canvas.draw_circle(q, width * 0.5, color)
