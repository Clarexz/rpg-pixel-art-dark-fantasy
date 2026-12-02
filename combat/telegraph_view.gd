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
##
## Modo ronda (el turno del rival con golpes y aperturas): `round_start(kinds)`
## pone TODAS las casillas desde el inicio, en orden, OSCURAS y sin flecha (solo
## se ve el tipo, atenuado) con "MEMORIZA" debajo. Golpe = fondo azul con un
## escudo; apertura = fondo naranja con una espada; &"charge" = marcador de
## carga del rival (rayo y "!!", no es un beat: nunca se toca ni se tacha);
## &"charged" = golpe cargado (escudo con borde rojo grueso y "!!").
##
## Fase de muestra: `round_show(índice, tipo, lado, finta, ...)` marca esa casilla
## (borde dorado grueso, color pleno, flechita roja del lado abajo a la derecha;
## en una finta la flecha va del lado falso con un "?" morado). Al llegar la
## siguiente, la anterior se oscurece pero conserva su flecha. `round_go(pausa)`
## cambia el texto a "¡AHORA!" (dorado, con rebote) durante la pausa.
##
## Ejecución: la casilla actual la marca `begin_beat(índice, ...)` (por el
## beat_index de Duel, no contando llamadas): borde dorado que late, color pleno y
## flechita roja. Se llena de abajo hacia arriba con `set_fill` (el mismo progreso
## que la carga del sector, lo manda DuelUI) con la franja dorada de la ventana
## arriba. Al resolverse cada casilla se tacha con color (dorado perfecto, azul
## bloqueo, verde apertura acertada, rojo fallo). La fila no se esconde sola:
## queda hasta `finish_round` (round_result) o hasta `hide_row`.
##
## Compatibilidad: si Duel no manda round_show/round_go, el primer `begin_beat`
## cierra la fase de muestra y todo sigue como en la .18 (casillas con su tipo,
## la actual con flecha).

const COLOR_STRIKE: Color = Color(0.92, 0.12, 0.1)
const COLOR_FEINT: Color = Color(0.72, 0.42, 1.0)
const COLOR_GOLD: Color = Color(1.0, 0.85, 0.3)
const COLOR_HIT: Color = Color(0.45, 0.9, 0.45)
const COLOR_MISS: Color = Color(0.95, 0.2, 0.18)
const KIND_STRIKE: StringName = &"strike"
const KIND_OPENING: StringName = &"opening"
const KIND_CHARGE: StringName = &"charge"
const KIND_CHARGED: StringName = &"charged"
## Brillo de una casilla oscura (muestra y pausa) y de su ícono.
const DIM_DARK: float = 0.3
const INK_DARK: float = 0.5
const TEXT_CREAM: Color = Color(0.93, 0.87, 0.72)
## Rebote del texto "¡AHORA!".
const GO_BOUNCE: float = 0.3
## Casillas de la ronda sin su turno: color apagado; las resueltas, más.
const DIM_PENDING: float = 0.55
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
## Modo ronda: tipo de cada casilla (vacío = fila de combo / golpe suelto) y si
## la ronda sigue en curso. `_pend_*` = el aviso del golpe que espera su beat_index.
var _kinds: Array[StringName] = []
var _live: bool = false
var _pend_side: int = -1
var _pend_feint: bool = false
var _has_pend: bool = false
## Fase de muestra: casillas oscuras (`_dark`, hasta el primer beat), "MEMORIZA"
## (`_memo`, hasta round_go o el primer beat), la casilla mostrada ahora, la
## flecha conocida de cada casilla y si era finta, y el "¡AHORA!" (`_go` s que quedan).
var _dark: bool = false
var _memo: bool = false
var _memo_cur: int = -1
var _known: Array[bool] = []
var _cell_feint: Array[bool] = []
var _go: float = -1.0
var _text_t: float = 0.0
## Segundos desde que apareció "MEMORIZA" (-1 = aún no: sale con el primer round_show).
var _memo_t: float = -1.0
const MEMO_FADE: float = 0.2
## Llenado de la casilla actual (lo manda DuelUI con el mismo valor que la carga del sector).
var _fill_on: bool = false
var _fill: float = 0.0
var _fill_win: float = 0.0
var _fill_opening: bool = false
var _lock: bool = false
var _flash_a: float = 0.0
var _flash_col: Color = Color.WHITE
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
	if _live:
		# En una ronda la casilla la elige el beat_index de block_telegraph.
		_pend_side = side
		_pend_feint = feint
		_has_pend = true
		return
	_kinds = []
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
	if _live:
		# En una ronda la fila no se esconde: solo se resuelve la casilla actual.
		if _cur >= 0:
			_done[_cur] = true
			_last_done = _cur
			_cur = -1
			_feint = false
			_wake()
			queue_redraw()
		return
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
		if not _kinds.is_empty() and _result[_last_done] != &"":
			return  # golpe extra: no pisa la marca de otra casilla
		_result[_last_done] = kind
		queue_redraw()


## Empieza la ronda: todas las casillas, en orden, con su tipo (&"strike" o &"opening").
func round_start(kinds: Array) -> void:
	if kinds.is_empty():
		return
	_kinds = []
	for k: Variant in kinds:
		_kinds.append(StringName(k))
	var n: int = _kinds.size()
	_cells = []
	_cells.resize(n)
	_cells.fill(-1)
	_known = []
	_known.resize(n)
	_known.fill(false)
	_cell_feint = []
	_cell_feint.resize(n)
	_cell_feint.fill(false)
	_dark = true
	_memo = true
	_memo_cur = -1
	_memo_t = -1.0
	_go = -1.0
	_text_t = 0.0
	_clear_fill()
	_done = []
	_done.resize(n)
	_done.fill(false)
	_result = []
	_result.resize(n)
	_result.fill(&"")
	_cur = -1
	_last_done = -1
	_feint = false
	_from_preview = false
	_live = true
	_has_pend = false
	_pop = 0.0
	_alpha = 0.0
	_show()


## Fase de muestra: marca la casilla `index` (borde dorado, color pleno) y le pone
## su flecha del `side` (con finta: morada y con "?"). La mostrada antes se oscurece
## pero conserva su flecha. El marcador de carga se marca igual, sin flecha.
func round_show(index: int, kind: StringName, side: int, feint: bool) -> void:
	if not _live or not _memo or index < 0 or index >= _cells.size():
		return
	_kinds[index] = kind
	var has_arrow: bool = kind != KIND_CHARGE and side >= 0
	_cells[index] = side if has_arrow else -1
	_known[index] = has_arrow
	_cell_feint[index] = feint and has_arrow
	_memo_cur = index
	if _memo_t < 0.0:
		_memo_t = 0.0
	_pop = 1.0
	_wake()
	queue_redraw()


## Fin de la muestra: "¡AHORA!" durante `pause` s; las casillas siguen oscuras con su flecha.
func round_go(pause: float) -> void:
	if not _live or not _memo:
		return
	_memo = false
	_memo_cur = -1
	_go = pause if pause > 0.0 else -1.0
	_text_t = 0.0
	_wake()
	queue_redraw()


## Llenado de la casilla actual: `frac` (0..1) desde abajo, `win_frac` = franja
## dorada de arriba. Es el mismo valor que DuelUI le da a la carga del sector.
func set_fill(frac: float, win_frac: float, opening: bool) -> void:
	if _cur < 0:
		return
	_fill_on = true
	_fill = clampf(frac, 0.0, 1.0)
	_fill_win = clampf(win_frac, 0.0, 1.0)
	_fill_opening = opening
	queue_redraw()


func clear_fill() -> void:
	_clear_fill()
	queue_redraw()


func _clear_fill() -> void:
	_fill_on = false
	_fill = 0.0
	_fill_win = 0.0
	_lock = false
	_flash_a = 0.0


## X de candado (toque rechazado) sobre la casilla actual.
func set_lock(on: bool) -> void:
	if _lock != on:
		_lock = on
		queue_redraw()


## Destello del sector reflejado en la casilla (la actual, o la que acaba de resolverse).
func set_flash(alpha: float, color: Color) -> void:
	_flash_a = alpha
	_flash_col = color
	queue_redraw()


## Empieza el beat `index` de la ronda (-1 = golpe extra, fuera de la ronda: no
## toca la fila). Un golpe toma el lado y la finta del aviso que llegó antes
## (`start`); una apertura trae su `side`.
func begin_beat(index: int, kind: StringName, side: int = -1) -> void:
	var feint: bool = false
	if kind == KIND_STRIKE and _has_pend:
		if side < 0:
			side = _pend_side
		feint = _pend_feint
	_has_pend = false
	if not _live or index < 0 or index >= _cells.size():
		return
	# Primer beat: se acabó la muestra (también si Duel no mandó round_show/round_go).
	_dark = false
	_memo = false
	_memo_cur = -1
	if _kinds[index] == KIND_CHARGE:
		return  # el marcador no es un beat jugable
	if side >= 0 or not _known[index]:
		_cells[index] = side
	_known[index] = _cells[index] >= 0
	_cell_feint[index] = feint
	_cur = index
	_clear_fill()
	_feint = feint
	_pop = 1.0
	_idle = 0.0
	_show()


## Resultado de la apertura actual: acertada (verde) o fallada (rojo).
func resolve_opening(hit: bool) -> void:
	if not _live or _cur < 0:
		return
	_done[_cur] = true
	_result[_cur] = &"hit" if hit else &"miss"
	_cur = -1
	_feint = false
	_wake()
	queue_redraw()


## Fin de la ronda (round_result): la fila se queda `hold` s con sus tachas y se funde.
func finish_round(hold: float) -> void:
	if _kinds.is_empty():
		return
	_live = false
	_cur = -1
	_dark = false
	_memo = false
	_memo_cur = -1
	_go = -1.0
	_clear_fill()
	_has_pend = false
	_hide_in = maxf(hold, 0.0)
	_wake()
	queue_redraw()


## Oculta la fila con un fundido corto (o ya, con immediate).
func hide_row(immediate: bool = false) -> void:
	_live = false
	_memo = false
	_go = -1.0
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


## Modo ronda: la ronda sigue en curso / la fila es de ronda (aunque ya terminó).
func round_live() -> bool:
	return _live


func is_round_row() -> bool:
	return not _kinds.is_empty()


func cell_kind(i: int) -> StringName:
	return _kinds[i] if i >= 0 and i < _kinds.size() else &""


## Casillas ya resueltas de la ronda.
func round_done_count() -> int:
	var n: int = 0
	for d: bool in _done:
		if d:
			n += 1
	return n


## Texto bajo la fila: "MEMORIZA" en la muestra, "¡AHORA!" en la pausa, "COMBO xN"
## en un combo; vacío el resto del tiempo.
func label_text() -> String:
	if not _kinds.is_empty():
		if _memo and _live:
			return "MEMORIZA" if _memo_t >= 0.0 else ""
		return "¡AHORA!" if _go > 0.0 else ""
	return combo_text()


## Fase de muestra en curso (de round_start a round_go o al primer beat).
func is_memorizing() -> bool:
	return _memo and _live


## Casillas oscuras (de round_start al primer beat): la mostrada y la actual salen de ahí.
func is_dark() -> bool:
	return _dark


## Casilla que se está mostrando (-1 = ninguna).
func show_index() -> int:
	return _memo_cur if _memo else -1


func go_active() -> bool:
	return _go > 0.0


## La casilla muestra su flecha del lado (en la muestra, o la ya conocida).
func cell_has_arrow(i: int) -> bool:
	return i >= 0 and i < _known.size() and _known[i] and _kinds[i] != KIND_CHARGE


func cell_feint(i: int) -> bool:
	if i == _cur:
		return _feint
	return i >= 0 and i < _cell_feint.size() and _cell_feint[i]


## Casilla a pleno color: la mostrada o la actual.
func cell_lit(i: int) -> bool:
	return i == _cur or (_memo and i == _memo_cur)


## Llenado de la casilla actual (0 si no hay) y su franja dorada.
func fill_progress() -> float:
	return _fill if _fill_on and _cur >= 0 else 0.0


func fill_window() -> float:
	return _fill_win if _fill_on and _cur >= 0 else 0.0


func fill_locked() -> bool:
	return _lock and _cur >= 0


func combo_text() -> String:
	return "COMBO x%d" % _cells.size() if _from_preview and _kinds.is_empty() and _cells.size() > 1 else ""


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
	if not label_text().is_empty():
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
	_kinds = []
	_known = []
	_cell_feint = []
	_dark = false
	_memo = false
	_memo_cur = -1
	_go = -1.0
	_clear_fill()
	_live = false
	_has_pend = false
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
	_text_t += dt
	if _memo_t >= 0.0:
		_memo_t += dt
	if _go >= 0.0:
		_go -= dt
		if _go < 0.0:
			_go = -1.0
	if _hide_in >= 0.0:
		_hide_in -= dt
		if _hide_in < 0.0:
			_hide_in = -1.0
			_target = 0.0
	elif _target > 0.0 and _cur < 0 and not _live:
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
	var k: float = ArcMenu.scale_for(size.x)
	if not _kinds.is_empty() and _cells.size() > 1:
		# Una ronda larga se encoge para caber a lo ancho.
		var w: float = _cells.size() * (TILE + TILE_GAP) - TILE_GAP
		k = minf(k, size.x * 0.94 / w)
	return k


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
		if _kinds.is_empty():
			_draw_tile(base, font, i, dim)
		else:
			_draw_round_tile(base, font, i)
	var text: String = label_text()
	if not text.is_empty():
		var go: bool = _kinds.size() > 0 and _go > 0.0 and not _memo
		var fs: int = 56 if go else 34
		var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at: Vector2 = Vector2(-w * 0.5, _label_dy() + (14.0 if go else 0.0))
		var sc: float = 1.0
		if go:
			var u: float = clampf(_text_t / GO_BOUNCE, 0.0, 1.0) - 1.0
			sc = lerpf(0.4, 1.0, 1.0 + 3.0 * u * u * u + 2.0 * u * u)
		# El rebote escala desde el centro del texto.
		draw_set_transform_matrix(base * Transform2D(0.0, Vector2(sc, sc), 0.0, Vector2(0.0, at.y - fs * 0.35 * (1.0 - sc))))
		at = Vector2(-w * 0.5, 0.0)
		var out: Color = CombatStyle.OUTLINE
		out.a = _alpha
		var col: Color = TEXT_CREAM if (not _kinds.is_empty() and not go) else COLOR_GOLD
		col.a = _alpha
		if _memo and not go:
			var fade: float = clampf(_memo_t / MEMO_FADE, 0.0, 1.0)
			out.a *= fade
			col.a *= fade
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 10 if not go else 14, out)
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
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


## Casilla de la ronda: fondo por tipo (azul golpe, naranja apertura, rojo marcador
## de carga), ícono blanco, número. Oscura en la muestra y la pausa; a pleno color
## la mostrada y la actual (borde dorado). La actual se llena como su botón.
## La flecha del lado va abajo a la derecha de toda casilla que ya la conoce.
func _draw_round_tile(base: Transform2D, font: Font, i: int) -> void:
	var kind: StringName = _kinds[i]
	var current: bool = i == _cur
	var lit: bool = cell_lit(i)
	var opening: bool = kind == KIND_OPENING
	var marker: bool = kind == KIND_CHARGE
	var charged: bool = kind == KIND_CHARGED
	var s: float = 1.0 + 0.12 * _pop * (1.0 if lit else 0.0)
	draw_set_transform_matrix(base * Transform2D(0.0, Vector2(s, s), 0.0, _tile_center(i)))
	var r: Rect2 = Rect2(-Vector2(TILE, TILE) * 0.5, Vector2(TILE, TILE))
	var inner: Rect2 = r.grow(-OUTLINE)
	var tint: Color = CombatStyle.MELEE if opening else (CombatStyle.ATTACK if marker else CombatStyle.BLOCK)
	var dim: float = 1.0
	if not lit:
		dim = DIM_DARK if _dark else (DIM_DONE if _done[i] else DIM_PENDING)
	var ink: float = 1.0 if lit else (INK_DARK if _dark else (0.7 if _done[i] else 0.85))
	draw_rect(Rect2(r.position + Vector2(4, 4), r.size), Color(0, 0, 0, 0.5 * _alpha))
	draw_rect(r, _c(CombatStyle.OUTLINE))
	var filling: bool = current and _fill_on
	if filling:
		_draw_fill(inner, opening)
	else:
		draw_rect(inner, _c(tint, dim))
	draw_rect(r.grow(-OUTLINE - 3.0), _c(Color(1, 1, 1, 0.12)), false, 2.0)
	if charged:
		# Golpe cargado: borde rojo grueso.
		draw_rect(r.grow(-1.0), _c(COLOR_STRIKE, 1.0 if lit else maxf(dim, 0.55)), false, 9.0)
	if lit:
		var beat: float = 0.85 + 0.15 * sin(Time.get_ticks_msec() / 1000.0 * TAU * 1.5)
		if charged:
			draw_rect(r.grow(3.0), _c(COLOR_GOLD, beat), false, 5.0)
		else:
			draw_rect(r.grow(-1.0), _c(COLOR_GOLD, beat), false, 7.0)
		draw_rect(r.grow(5.0 if not charged else 6.0), _c(CombatStyle.OUTLINE), false, 3.0)
	if marker:
		_icon_charge(Vector2(2.0, 4.0), 1.7, _c(Color.WHITE, ink))
	elif opening:
		_icon_sword(Vector2(2.0, 8.0), 1.7, _c(Color.WHITE, ink))
	else:
		_icon_shield(Vector2(2.0, 8.0), 1.7, _c(Color.WHITE, ink))
	var num_at: Vector2 = r.position + Vector2(11.0, 33.0)
	draw_string_outline(font, num_at, str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 8, _c(CombatStyle.OUTLINE))
	draw_string(font, num_at, str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 26, _c(Color.WHITE, ink))
	if charged or marker:
		var bang_at: Vector2 = r.position + Vector2(14.0, r.size.y - 14.0)
		draw_string_outline(font, bang_at, "!!", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, 9, _c(CombatStyle.OUTLINE))
		draw_string(font, bang_at, "!!", HORIZONTAL_ALIGNMENT_LEFT, -1, 32, _c(Color(1.0, 0.42, 0.36), ink))
	var feint_now: bool = cell_feint(i)
	if cell_has_arrow(i):
		var wob: float = 0.0
		var sc: float = 1.0
		if current and _bounce > 0.0:
			wob = sin(_bounce * TAU * 1.5) * 0.5 * _bounce
			sc = 1.0 + 0.3 * sin((1.0 - _bounce) * PI)
		var at: Vector2 = r.end - Vector2(24.0, 24.0)
		draw_set_transform_matrix(base * Transform2D(wob, Vector2(s * sc, s * sc), 0.0, _tile_center(i) + at * s))
		_arrow(Vector2.ZERO, _cells[i], 34.0, COLOR_FEINT if feint_now else COLOR_STRIKE, 1.0 if lit else 0.7)
		draw_set_transform_matrix(base * Transform2D(0.0, Vector2(s, s), 0.0, _tile_center(i)))
	if feint_now and cell_has_arrow(i):
		var q_at: Vector2 = Vector2(r.end.x - 30.0, r.position.y + 38.0)
		draw_string_outline(font, q_at, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 38, 10, _c(CombatStyle.OUTLINE))
		draw_string(font, q_at, "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 38, _c(COLOR_FEINT, 1.0 if lit else 0.7))
	# Candado y destello del sector, reflejados en la casilla.
	if current and _lock:
		draw_rect(inner, Color(0, 0, 0, 0.6 * _alpha))
		var grey: Color = Color(0.7, 0.7, 0.74, 0.65 * _alpha)
		for dir: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
			draw_line(-dir * 22.0, dir * 22.0, grey, 6.0, true)
	if _flash_a > 0.0 and i == (_cur if _cur >= 0 else _last_done):
		var fc: Color = _flash_col
		fc.a = _flash_a * _alpha
		draw_rect(inner, fc)
	if _done[i]:
		_draw_strike_mark(i)


## Fondo de la casilla que se llena: oscuro, relleno de abajo hacia arriba con el
## MISMO color y progreso que el sector del arco, y la franja dorada de arriba.
func _draw_fill(inner: Rect2, opening: bool) -> void:
	var base_col: Color = CombatStyle.MELEE if opening else CombatStyle.BLOCK
	var dark: Color = base_col.darkened(0.6)
	dark.a = 0.85
	draw_rect(inner, _c(dark))
	var fh: float = inner.size.y * _fill
	if fh > 3.0:
		var fill: Color = ArcMenu.charge_fill_color(base_col, _fill)
		draw_rect(Rect2(inner.position.x, inner.end.y - fh, inner.size.x, fh), _c(fill))
		var edge: Color = Color(1.0, 0.9, 0.7, 0.85) if opening else Color(0.85, 0.93, 1.0, 0.8)
		draw_line(Vector2(inner.position.x, inner.end.y - fh), Vector2(inner.end.x, inner.end.y - fh), _c(edge), 3.0)
	if _fill_win > 0.0:
		var wh: float = inner.size.y * _fill_win
		var in_win: bool = _fill >= 1.0 - _fill_win
		draw_rect(Rect2(inner.position.x, inner.position.y, inner.size.x, wh), _c(Color(1.0, 0.85, 0.3, 0.38 if in_win else 0.22)))
		var gold: Color = _c(COLOR_GOLD)
		draw_line(Vector2(inner.position.x, inner.position.y + wh), Vector2(inner.end.x, inner.position.y + wh), gold, 3.0)
		draw_line(Vector2(inner.position.x, inner.position.y + 2.0), Vector2(inner.end.x, inner.position.y + 2.0), gold, 2.0)


## Rayo del marcador de carga del rival.
func _icon_charge(c: Vector2, k: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for q: Vector2 in [Vector2(4, -17), Vector2(-11, 3), Vector2(-1, 3), Vector2(-5, 17), Vector2(11, -4), Vector2(1, -4), Vector2(9, -17)]:
		pts.append(c + q * k)
	draw_colored_polygon(pts, col)
	var closed: PackedVector2Array = pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, _c(CombatStyle.OUTLINE), 4.0, true)


## Escudo y espada de la casilla: mismas formas que los sectores del arco.
func _icon_shield(c: Vector2, k: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for q: Vector2 in [Vector2(-14, -14), Vector2(14, -14), Vector2(14, 2), Vector2(0, 16), Vector2(-14, 2)]:
		pts.append(c + q * k)
	draw_colored_polygon(pts, col)
	var closed: PackedVector2Array = pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, _c(CombatStyle.OUTLINE), 4.0, true)


func _icon_sword(c: Vector2, k: float, col: Color) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for q: Vector2 in [Vector2(-14, 14), Vector2(10, -10), Vector2(16, -16), Vector2(14, -8), Vector2(-10, 16)]:
		pts.append(c + q * k)
	draw_colored_polygon(pts, col)
	var closed: PackedVector2Array = pts.duplicate()
	closed.append(pts[0])
	draw_polyline(closed, _c(CombatStyle.OUTLINE), 4.0, true)
	draw_line(c + Vector2(-13, 3) * k, c + Vector2(-3, 13) * k, _c(CombatStyle.OUTLINE), 9.0)
	draw_line(c + Vector2(-12, 4) * k, c + Vector2(-4, 12) * k, col, 5.0)


## Tachado de un golpe ya resuelto; el color dice cómo salió.
func _draw_strike_mark(i: int) -> void:
	var col: Color = Color(0.78, 0.78, 0.82)
	match _result[i]:
		&"perfect":
			col = COLOR_GOLD
		&"normal":
			col = Color(0.72, 0.86, 1.0)
		&"fail", &"miss":
			col = COLOR_MISS
		&"hit":
			col = COLOR_HIT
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
