class_name TelegraphView
extends Control
## Aviso del ataque del enemigo: solo una flecha roja con contorno negro, sobre
## el rival, que dice POR QUÉ LADO viene el golpe (izq ←, centro ↑, der →). No
## marca el tiempo: el tiempo se lee en el sector de bloqueo (ver ArcMenu).
##
## - Finta: la flecha es morada y lleva un "?" chico hasta que cambia de lado.
## - Combo: antes de empezar se ven los lados en orden, con flechas chicas
##   numeradas (1, 2, 3).

const COLOR_STRIKE: Color = Color(0.92, 0.12, 0.1)
const COLOR_FEINT: Color = Color(0.72, 0.42, 1.0)
const XS: Array[float] = [0.2, 0.5, 0.8]
## Alto (fracción de la pantalla) del centro de la flecha: encima del rival.
const ARROW_Y: float = 0.42
const ARROW_LEN: float = 150.0
const OUTLINE: float = 7.0
const PREVIEW_TIME: float = 0.9

var _side: int = -1
var _feint: bool = false
var _preview: Array[int] = []
var _preview_left: float = 0.0


func _init() -> void:
	set_process(false)


## `windup` y `perfect_window` se ignoran (la flecha no marca el tiempo); se
## conservan para que Duel siga llamando igual.
func start(side: int, _windup: float, _perfect_window: float, feint: bool = false) -> void:
	_side = side
	_feint = feint
	_preview = []
	queue_redraw()


func retarget(side: int) -> void:
	_side = side
	_feint = false
	queue_redraw()


func preview(sides: Array[int]) -> void:
	_preview = sides.duplicate()
	_preview_left = PREVIEW_TIME
	set_process(true)
	queue_redraw()


func stop() -> void:
	_side = -1
	_feint = false
	queue_redraw()


## Para las pruebas: lado de la flecha (-1 = no hay) y si es de finta.
func arrow_side() -> int:
	return _side


func is_feint() -> bool:
	return _feint


func preview_sides() -> Array[int]:
	return _preview


func _process(delta: float) -> void:
	_preview_left -= delta
	if _preview_left <= 0.0:
		_preview = []
		set_process(false)
	queue_redraw()


func _draw() -> void:
	var font: Font = get_theme_default_font()
	# Vista previa del combo: flechas chicas numeradas, en orden.
	for i: int in _preview.size():
		var p: Vector2 = Vector2(size.x * XS[_preview[i]], size.y * 0.3 + i * 64.0)
		_arrow(p, _preview[i], ARROW_LEN * 0.4, COLOR_STRIKE)
		_label(font, p + Vector2(-9, 58), str(i + 1), 34)
	if _side == -1:
		return
	var color: Color = COLOR_FEINT if _feint else COLOR_STRIKE
	var c: Vector2 = Vector2(size.x * 0.5, size.y * ARROW_Y)
	_arrow(c, _side, ARROW_LEN, color)
	if _feint:
		_label(font, c + Vector2(ARROW_LEN * 0.5 + 10.0, -ARROW_LEN * 0.35), "?", 44)


## Flecha de largo `len` centrada en `c`. lado 0 = ←, 1 = ↑, 2 = →.
func _arrow(c: Vector2, side: int, len: float, color: Color) -> void:
	var half: float = len * 0.5
	var shaft: float = len * 0.12
	var head: float = len * 0.3
	var neck: float = half - len * 0.4
	# Flecha apuntando a +x; después se gira.
	var base: Array[Vector2] = [
		Vector2(-half, -shaft), Vector2(neck, -shaft), Vector2(neck, -head), Vector2(half, 0.0),
		Vector2(neck, head), Vector2(neck, shaft), Vector2(-half, shaft),
	]
	var ang: float = [PI, -PI * 0.5, 0.0][clampi(side, 0, 2)]
	var pts: PackedVector2Array = PackedVector2Array()
	for q: Vector2 in base:
		pts.append(c + q.rotated(ang))
	var w: float = OUTLINE * len / ARROW_LEN
	var grown: Array[PackedVector2Array] = Geometry2D.offset_polygon(pts, w, Geometry2D.JOIN_ROUND)
	for g: PackedVector2Array in grown:
		draw_colored_polygon(g, Color.BLACK)
	draw_colored_polygon(pts, color)


func _label(font: Font, pos: Vector2, text: String, font_size: int) -> void:
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 10, Color.BLACK)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)
