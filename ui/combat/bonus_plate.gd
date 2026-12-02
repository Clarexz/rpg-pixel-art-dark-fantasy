extends Control
## Placa de turno bonus ("TURNO 1 DE 2" y, si el multiplicador no es x1, "ataque
## x2.25"). Sale grande con rebote ~1.2 s y luego queda pequeña y fija arriba
## mientras dure ese turno. Va centrada en `center_y` (donde va la fila de casillas,
## que en tu turno no se ve). Nunca captura toques. Si `delay` > 0 espera ese
## tiempo antes de salir (para no chocar con la franja "TU TURNO").
## Sin class_name a propósito: DuelUI la carga con preload.

const GOLD: Color = Color8(245, 205, 100)
const PARCHMENT: Color = Color8(240, 232, 214)
const PANEL: Color = Color8(34, 26, 20, 235)
const SIZE: Vector2 = Vector2(360.0, 124.0)
const TITLE_SIZE: int = 40
const SUB_SIZE: int = 26
const BIG_HOLD: float = 1.2
const POP_TIME: float = 0.3
const SHRINK_TIME: float = 0.25
const SMALL_SCALE: float = 0.62

var center_y: float = 400.0:
	set(v):
		center_y = v
		queue_redraw()
var _index: int = 0
var _total: int = 0
var _mult: float = 1.0
var _scale: float = 1.0
var _active: bool = false
var _shown: bool = false
var _tween: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	hide()


func play(index: int, total: int, mult: float, delay: float = 0.0) -> void:
	_stop()
	_index = index
	_total = total
	_mult = mult
	_active = true
	_shown = delay <= 0.0
	_scale = 0.3
	visible = true
	queue_redraw()
	if not is_inside_tree():
		_scale = SMALL_SCALE
		return
	_tween = create_tween()
	if delay > 0.0:
		_tween.tween_callback(_reveal).set_delay(delay)
	_tween.tween_method(_set_scale, 0.3, 1.0, POP_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_interval(BIG_HOLD - POP_TIME)
	_tween.tween_method(_set_scale, 1.0, SMALL_SCALE, SHRINK_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)


func _reveal() -> void:
	_shown = true
	queue_redraw()


func set_mult(mult: float) -> void:
	_mult = mult
	queue_redraw()


func clear() -> void:
	_stop()
	_active = false
	_shown = false
	hide()


func is_active() -> bool:
	return _active


## ¿Se está viendo ya (no esperando su turno de salir)?
func is_shown() -> bool:
	return _active and _shown


func title_text() -> String:
	return "TURNO %d DE %d" % [_index, _total] if _active else ""


func mult_text() -> String:
	if not _active or absf(_mult - 1.0) <= 0.0001:
		return ""
	return "ataque %s" % MultBadge.mult_text(_mult)


func current_scale() -> float:
	return _scale


func _stop() -> void:
	if _tween:
		_tween.kill()
		_tween = null


func _set_scale(v: float) -> void:
	_scale = v
	queue_redraw()


func _draw() -> void:
	if not _active or not _shown:
		return
	var sub: String = mult_text()
	var h: float = SIZE.y if not sub.is_empty() else 84.0
	draw_set_transform(Vector2(size.x * 0.5, center_y), 0.0, Vector2(_scale, _scale))
	var r: Rect2 = Rect2(-SIZE.x * 0.5, -h * 0.5, SIZE.x, h)
	draw_rect(r.grow(5.0), CombatStyle.OUTLINE)
	draw_rect(r.grow(2.0), GOLD)
	draw_rect(r, PANEL)
	var font: Font = CombatStyle.title_font()
	var ty: float = -16.0 if not sub.is_empty() else 0.0
	_centered(font, title_text(), ty, TITLE_SIZE, 6, GOLD)
	if not sub.is_empty():
		_centered(ThemeDB.fallback_font, sub, 28.0, SUB_SIZE, 4, PARCHMENT)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _centered(font: Font, s: String, cy: float, fsize: int, outline: int, col: Color) -> void:
	var base: float = cy + (font.get_ascent(fsize) - font.get_descent(fsize)) * 0.5
	var at: Vector2 = Vector2(-SIZE.x * 0.5, base)
	draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, fsize, outline, CombatStyle.OUTLINE)
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, SIZE.x, fsize, col)
