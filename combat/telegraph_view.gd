class_name TelegraphView
extends Control
## Aviso del ataque del enemigo: una fila de casillas de piedra, centrada y encima
## del rival, que dice POR QUÉ LADO viene cada golpe (flecha roja con contorno
## negro: izq ←, centro ↑, der →). No marca el tiempo: el tiempo se lee en el
## sector de bloqueo (ver ArcMenu).
##
## - Combo: `preview(sides)` muestra la fila completa (casillas numeradas) con
##   "COMBO xN" debajo. Con cada `start(side)` la casilla del golpe actual se
##   ilumina con borde dorado y las siguientes se atenúan.
## - Golpe suelto (sin preview): una sola casilla, sin texto de combo.
## - Finta: la flecha es morada y la casilla lleva un "?" morado hasta que
##   `retarget(side)` cambia de lado (la flecha gira con un pequeño rebote).
## - Al resolverse el golpe (`stop()` justo en el impacto) la casilla queda
##   atenuada y tachada; el dorado pasa a la siguiente cuando llega su `start`.
##
## Cuándo se oculta la fila (Duel llama a `stop()` en CADA impacto, no solo al
## final del turno, así que `stop()` decide según el estado):
##   - Hay un golpe en curso (casilla actual): se marca como resuelto. Si era el
##     último de la fila, la fila se queda HIDE_DELAY s y se funde; si quedan
##     golpes por venir, la fila sigue (con un seguro: si pasan IDLE_HIDE s sin
##     que llegue el siguiente aviso, se funde sola).
##   - No hay golpe en curso (inicio o fin del duelo): se funde ya.

const COLOR_STRIKE: Color = Color(0.92, 0.12, 0.1)
const COLOR_FEINT: Color = Color(0.72, 0.42, 1.0)
const COLOR_GOLD: Color = Color(1.0, 0.85, 0.3)
## Casilla cuadrada (px de diseño) y hueco entre casillas.
const TILE: float = 100.0
const TILE_GAP: float = 14.0
## Alto (fracción de la pantalla) del centro de la fila: bajo la narración.
const ROW_Y: float = 0.32
const ARROW_LEN: float = 62.0
const OUTLINE: float = 4.0
const SHOW_TIME: float = 0.18
const FADE_TIME: float = 0.25
const HIDE_DELAY: float = 0.6
const IDLE_HIDE: float = 2.0
const BOUNCE_TIME: float = 0.35
const POP_TIME: float = 0.25
const DIM_NEXT: float = 0.6
const DIM_DONE: float = 0.4

## Y (local) mínima de la fila: DuelUI la sube si el globo o la narración la tocan.
var top_limit: float = 0.0:
	set(value):
		top_limit = value
		queue_redraw()

var _cells: Array[int] = []
var _done: Array[bool] = []
var _result: Array[StringName] = []
var _cur: int = -1
var _last_done: int = -1
## La fila viene de `preview` (combo): los avisos siguientes son sus casillas.
var _from_preview: bool = false
var _feint: bool = false
var _alpha: float = 0.0
var _target: float = 0.0
var _hide_in: float = -1.0
var _idle: float = 0.0
var _bounce: float = 0.0
var _pop: float = 0.0
var _last_us: int = 0


func _init() -> void:
	set_process(false)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	resized.connect(queue_redraw)


## `windup` y `perfect_window` se ignoran (la fila no marca el tiempo); se
## conservan para que Duel siga llamando igual.
func start(side: int, _windup: float, _perfect_window: float, feint: bool = false) -> void:
	var idx: int = _next_pending() if (_from_preview and _target > 0.0) else -1
	if idx < 0:
		# Golpe suelto (o extra): fila nueva de una sola casilla.
		_cells = [side]
		_done = [false]
		_result = [&""]
		_from_preview = false
		if _target <= 0.0:
			_alpha = 0.0
		idx = 0
	_cells[idx] = side
	_cur = idx
	_feint = feint
	_pop = 1.0
	_show()


## La finta cambia de lado: la flecha de la casilla actual gira con un rebote.
func retarget(side: int) -> void:
	if _cur < 0:
		return
	_cells[_cur] = side
	_feint = false
	_bounce = 1.0
	_wake()
	queue_redraw()


## Antes de un combo: la fila completa, con los lados en orden.
func preview(sides: Array[int]) -> void:
	if sides.is_empty():
		return
	_cells = sides.duplicate()
	_done = []
	_done.resize(sides.size())
	_done.fill(false)
	_result = []
	_result.resize(sides.size())
	_result.fill(&"")
	_cur = -1
	_last_done = -1
	_feint = false
	_from_preview = true
	_pop = 1.0
	_alpha = 0.0
	_show()


## Fin de un golpe (ver la nota de arriba): resuelve la casilla actual o, si no
## hay golpe en curso, oculta la fila.
func stop() -> void:
	if _cur < 0:
		hide_row(false)
		return
	_done[_cur] = true
	_last_done = _cur
	_cur = -1
	_feint = false
	_idle = 0.0
	if _next_pending() < 0:
		_hide_in = HIDE_DELAY
	_wake()
	queue_redraw()


## Resultado del golpe que acaba de resolverse (&"perfect", &"normal", &"fail"):
## colorea la marca de la casilla.
func note_result(kind: StringName) -> void:
	if _last_done >= 0 and _last_done < _result.size():
		_result[_last_done] = kind
		queue_redraw()


## Oculta la fila con un fundido corto (o ya, con immediate).
func hide_row(immediate: bool = false) -> void:
	_target = 0.0
	_hide_in = -1.0
	if immediate or _alpha <= 0.0:
		_clear_row()
		return
	_wake()


# --- Para las pruebas ---------------------------------------------------------

## Lado de la flecha del golpe actual (-1 = no hay golpe en curso).
func arrow_side() -> int:
	return _cells[_cur] if _cur >= 0 else -1


func is_feint() -> bool:
	return _feint


## Lados de la fila cuando viene de un combo (vacío si no hubo preview).
func preview_sides() -> Array[int]:
	var out: Array[int] = []
	if _from_preview:
		out.append_array(_cells)
	return out


func cell_count() -> int:
	return _cells.size()


func cell_side(i: int) -> int:
	return _cells[i] if i >= 0 and i < _cells.size() else -1


## Casilla del golpe actual (-1 = ninguna).
func current_index() -> int:
	return _cur


func cell_resolved(i: int) -> bool:
	return i >= 0 and i < _done.size() and _done[i]


func cell_result(i: int) -> StringName:
	return _result[i] if i >= 0 and i < _result.size() else &""


## La fila está a la vista (o apareciendo); false = oculta o fundiéndose.
func row_visible() -> bool:
	return _target > 0.0 and not _cells.is_empty()


func row_alpha() -> float:
	return _alpha


func combo_text() -> String:
	return "COMBO x%d" % _cells.size() if _from_preview and _cells.size() > 1 else ""


## Rectángulo (local) de la casilla i.
func tile_rect(i: int) -> Rect2:
	var k: float = _k()
	var c: Vector2 = _origin() + _tile_center(i) * k
	return Rect2(c - Vector2(TILE, TILE) * 0.5 * k, Vector2(TILE, TILE) * k)


## Rectángulo (local) que envuelve toda la fila, con su texto de combo.
func row_rect() -> Rect2:
	if _cells.is_empty():
		return Rect2()
	var r: Rect2 = tile_rect(0).merge(tile_rect(_cells.size() - 1))
	if not combo_text().is_empty():
		r.size.y += (_label_dy() + 12.0) * _k()
	return r


# --- Estado -------------------------------------------------------------------

func _next_pending() -> int:
	for i: int in _done.size():
		if not _done[i]:
			return i
	return -1


func _show() -> void:
	_target = 1.0
	_hide_in = -1.0
	_idle = 0.0
	_wake()
	queue_redraw()


func _wake() -> void:
	if not is_processing():
		_last_us = Time.get_ticks_usec()
		set_process(true)


func _clear_row() -> void:
	_cells = []
	_done = []
	_result = []
	_cur = -1
	_last_done = -1
	_from_preview = false
	_feint = false
	_alpha = 0.0
	_target = 0.0
	_hide_in = -1.0
	set_process(false)
	queue_redraw()


## Reloj real: Duel congela el tiempo unos instantes al pegar (hitstop).
func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_usec()
	var dt: float = minf(float(now - _last_us) / 1_000_000.0, 0.1)
	_last_us = now
	_bounce = maxf(_bounce - dt / BOUNCE_TIME, 0.0)
	_pop = maxf(_pop - dt / POP_TIME, 0.0)
	if _hide_in >= 0.0:
		_hide_in -= dt
		if _hide_in < 0.0:
			_hide_in = -1.0
			_target = 0.0
	elif _target > 0.0 and _cur < 0:
		_idle += dt
		if _idle >= IDLE_HIDE:
			_target = 0.0
	if _target > 0.0:
		_alpha = minf(_alpha + dt / SHOW_TIME, 1.0)
	else:
		_alpha = maxf(_alpha - dt / FADE_TIME, 0.0)
		if _alpha <= 0.0:
			_clear_row()
			return
	queue_redraw()


# --- Dibujo -------------------------------------------------------------------

func _k() -> float:
	return ArcMenu.scale_for(size.x)


## Centro (local) de la fila, sin escala.
func _origin() -> Vector2:
	return Vector2(size.x * 0.5, maxf(size.y * ROW_Y, top_limit + TILE * _k() * 0.5))


func _tile_center(i: int) -> Vector2:
	return Vector2((i - (_cells.size() - 1) * 0.5) * (TILE + TILE_GAP), 0.0)


func _label_dy() -> float:
	return TILE * 0.5 + 36.0


func _draw() -> void:
	if _alpha <= 0.0 or _cells.is_empty():
		return
	var k: float = _k()
	var base: Transform2D = Transform2D(0.0, Vector2(k, k), 0.0, _origin())
	var font: Font = CombatStyle.title_font()
	var started: bool = _cur >= 0 or _last_done >= 0
	for i: int in _cells.size():
		var dim: float = 1.0
		if _done[i]:
			dim = DIM_DONE
		elif started and i != _cur:
			dim = DIM_NEXT
		_draw_tile(base, font, i, dim)
	var text: String = combo_text()
	if not text.is_empty():
		draw_set_transform_matrix(base)
		var fs: int = 34
		var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at: Vector2 = Vector2(-w * 0.5, _label_dy())
		var out: Color = CombatStyle.OUTLINE
		out.a = _alpha
		var gold: Color = COLOR_GOLD
		gold.a = _alpha
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10, out)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, gold)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _c(color: Color, dim: float = 1.0) -> Color:
	return Color(color.r * dim, color.g * dim, color.b * dim, color.a * _alpha)


func _draw_tile(base: Transform2D, font: Font, i: int, dim: float) -> void:
	var current: bool = i == _cur
	var s: float = 1.0 + 0.12 * _pop * (1.0 if (current or not _from_preview) else 0.5)
	draw_set_transform_matrix(base * Transform2D(0.0, Vector2(s, s), 0.0, _tile_center(i)))
	var r: Rect2 = Rect2(-Vector2(TILE, TILE) * 0.5, Vector2(TILE, TILE))
	var stone: Color = CombatStyle.RUNE_STONE
	if current:
		stone = stone.lightened(0.12)
	# Sombra, borde oscuro y piedra con un filo claro por dentro.
	draw_rect(Rect2(r.position + Vector2(4, 4), r.size), Color(0, 0, 0, 0.5 * _alpha))
	draw_rect(r, _c(CombatStyle.OUTLINE))
	draw_rect(r.grow(-OUTLINE), _c(stone, dim))
	draw_rect(r.grow(-OUTLINE - 3.0), _c(Color(1, 1, 1, 0.1)), false, 2.0)
	if current:
		var beat: float = 0.85 + 0.15 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 1.5)
		draw_rect(r.grow(-1.0), _c(COLOR_GOLD, beat), false, 7.0)
		draw_rect(r.grow(5.0), _c(CombatStyle.OUTLINE), false, 3.0)
	# Número arriba a la izquierda.
	var num_at: Vector2 = r.position + Vector2(11.0, 33.0)
	draw_string_outline(font, num_at, str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 8, _c(CombatStyle.OUTLINE))
	draw_string(font, num_at, str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, _c(Color.WHITE, dim))
	# Flecha del lado, al centro (con un rebote si es la que acaba de cambiar).
	var feint_now: bool = current and _feint
	var wob: float = 0.0
	var sc: float = 1.0
	if current and _bounce > 0.0:
		wob = sin(_bounce * TAU * 1.5) * 0.5 * _bounce
		sc = 1.0 + 0.3 * sin((1.0 - _bounce) * PI)
	draw_set_transform_matrix(base * Transform2D(wob, Vector2(s * sc, s * sc), 0.0, _tile_center(i)))
	_arrow(Vector2.ZERO, _cells[i], ARROW_LEN, COLOR_FEINT if feint_now else COLOR_STRIKE, dim)
	draw_set_transform_matrix(base * Transform2D(0.0, Vector2(s, s), 0.0, _tile_center(i)))
	if feint_now:
		var q_at: Vector2 = Vector2(r.end.x - 30.0, r.position.y + 38.0)
		draw_string_outline(font, q_at, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 38, 10, _c(CombatStyle.OUTLINE))
		draw_string(font, q_at, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 38, _c(COLOR_FEINT))
	if _done[i]:
		_draw_strike_mark(i)


## Tachado de un golpe ya resuelto; el color dice cómo salió.
func _draw_strike_mark(i: int) -> void:
	var col: Color = Color(0.78, 0.78, 0.82)
	match _result[i]:
		&"perfect":
			col = COLOR_GOLD
		&"normal":
			col = Color(0.72, 0.86, 1.0)
		&"fail":
			col = Color(0.95, 0.2, 0.18)
	var a: Vector2 = Vector2(-34.0, -34.0)
	var b: Vector2 = Vector2(34.0, 34.0)
	draw_line(a, b, _c(CombatStyle.OUTLINE), 14.0, true)
	draw_line(a, b, _c(col), 7.0, true)


## Flecha de largo `len` centrada en `c`. lado 0 = ←, 1 = ↑, 2 = →.
func _arrow(c: Vector2, side: int, len: float, color: Color, dim: float = 1.0) -> void:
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
	var grown: Array[PackedVector2Array] = Geometry2D.offset_polygon(pts, OUTLINE, Geometry2D.JOIN_ROUND)
	for g: PackedVector2Array in grown:
		draw_colored_polygon(g, _c(Color.BLACK))
	draw_colored_polygon(pts, _c(color, dim))
