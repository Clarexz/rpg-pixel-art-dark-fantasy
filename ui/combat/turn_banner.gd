extends Control
## Franja diagonal que cruza la pantalla al empezar un turno ("TU TURNO" o
## "TURNO DE LOBO"). Dibujada por código, sin _process: una sola tween avanza el
## tiempo `_t` y de ahí salen el desplazamiento y el desvanecido. Nunca captura
## toques (mouse_filter IGNORE). Si llega otra franja, reemplaza a la vieja.
## Es top_level y cruza el rect visible real, no el del SafeArea (screen_fit.gd).
## Sin class_name a propósito: DuelUI la carga con preload.

const _FIT: GDScript = preload("res://ui/combat/screen_fit.gd")
const BAND_H: float = 150.0
const EDGE: float = 6.0
const INNER: float = 10.0
const PARCHMENT: Color = Color8(240, 232, 214)
const RIVAL_COLOR: Color = Color8(120, 24, 30)
const TITLE_SIZE: int = 64
const SUB_SIZE: int = 24
## Fases en segundos: entra, se queda, sale.
const PLAYER_TIMES: Array[float] = [0.15, 0.4, 0.2]
const RIVAL_TIMES: Array[float] = [0.12, 0.25, 0.23]

## Duración total de la franja (entra + se queda + sale) según `kind`.
static func total_time(kind: StringName) -> float:
	var t: Array[float] = PLAYER_TIMES if kind == &"player" else RIVAL_TIMES
	return t[0] + t[1] + t[2]


var _kind: StringName = &""
var _text: String = ""
var _sub: String = ""
var _color: Color = Color.WHITE
var _angle: float = 0.0
var _center_y: float = 0.44
## +1: entra por la derecha y sale por la izquierda; -1: al revés.
var _dir: float = 1.0
var _times: Array[float] = PLAYER_TIMES
var _t: float = 0.0
var _tween: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_FIT.bind(self)
	set_process(false)
	hide()


## kind: &"player" o &"rival". `sub` vacío = sin segunda línea.
func play(kind: StringName, text: String, sub: String, left_handed: bool) -> void:
	_stop()
	_kind = kind
	_text = text
	_sub = sub
	if kind == &"player":
		_color = CombatStyle.MELEE
		_angle = deg_to_rad(-10.0)
		_center_y = 0.44
		_dir = -1.0 if left_handed else 1.0
		_times = PLAYER_TIMES
	else:
		_color = RIVAL_COLOR
		_angle = deg_to_rad(10.0)
		_center_y = 0.36
		_dir = 1.0 if left_handed else -1.0
		_times = RIVAL_TIMES
	_t = 0.0
	modulate.a = 1.0
	show()
	var total: float = _times[0] + _times[1] + _times[2]
	_tween = create_tween()
	_tween.tween_method(_set_t, 0.0, total, total)
	_tween.tween_callback(clear)


## Quita la franja (y detiene la animación).
func clear() -> void:
	_stop()
	_kind = &""
	hide()


func running() -> bool:
	return _tween != null and _tween.is_valid() and _tween.is_running()


## Segundos que le faltan a la franja en pantalla (0 si no hay).
func remaining() -> float:
	if not running():
		return 0.0
	return maxf(_times[0] + _times[1] + _times[2] - _t, 0.0)


func kind() -> StringName:
	return _kind


func text() -> String:
	return _text


func sub_text() -> String:
	return _sub


func _stop() -> void:
	if _tween:
		_tween.kill()
		_tween = null


func _set_t(value: float) -> void:
	_t = value
	var a: float = 1.0
	var t_in: float = _times[0]
	var t_out: float = _times[0] + _times[1]
	if _t > t_out:
		a = 1.0 - clampf((_t - t_out) / _times[2], 0.0, 1.0)
	modulate.a = a
	queue_redraw()


## Desplazamiento horizontal según la fase.
func _offset_x() -> float:
	var travel: float = size.x * 1.25
	var t_in: float = _times[0]
	var t_out: float = _times[0] + _times[1]
	if _t < t_in:
		var u: float = _t / t_in
		return _dir * travel * (1.0 - _ease_cubic_out(u))
	if _t <= t_out:
		return 0.0
	var v: float = clampf((_t - t_out) / _times[2], 0.0, 1.0)
	return -_dir * travel * 0.6 * v * v


static func _ease_cubic_out(u: float) -> float:
	var q: float = 1.0 - clampf(u, 0.0, 1.0)
	return 1.0 - q * q * q


func _draw() -> void:
	if _kind == &"":
		return
	var w: float = size.x * 1.7
	var hh: float = BAND_H * 0.5
	draw_set_transform(Vector2(size.x * 0.5 + _offset_x(), size.y * _center_y), _angle, Vector2.ONE)
	var out: Color = CombatStyle.OUTLINE
	draw_rect(Rect2(-w * 0.5, -hh - EDGE - 3.0, w, BAND_H + (EDGE + 3.0) * 2.0), out)
	draw_rect(Rect2(-w * 0.5, -hh - EDGE, w, BAND_H + EDGE * 2.0), PARCHMENT)
	draw_rect(Rect2(-w * 0.5, -hh, w, BAND_H), out)
	draw_rect(Rect2(-w * 0.5, -hh + INNER, w, BAND_H - INNER * 2.0), _color)
	var stripe: Color = Color(1, 1, 1, 0.1)
	var y0: float = -hh + INNER
	var y1: float = hh - INNER
	var k: float = -w * 0.5
	while k < w * 0.5:
		draw_colored_polygon(PackedVector2Array([Vector2(k, y0), Vector2(k + 18.0, y0),
				Vector2(k - 12.0, y1), Vector2(k - 30.0, y1)]), stripe)
		k += 46.0
	var font: Font = CombatStyle.title_font()
	var ty: float = -12.0 if not _sub.is_empty() else 0.0
	_centered(font, _text, ty, TITLE_SIZE, 6, Color.WHITE)
	if not _sub.is_empty():
		_centered(ThemeDB.fallback_font, _sub, 42.0, SUB_SIZE, 4, PARCHMENT)


func _centered(font: Font, s: String, cy: float, fsize: int, outline: int, col: Color) -> void:
	var base: float = cy + (font.get_ascent(fsize) - font.get_descent(fsize)) * 0.5
	var at: Vector2 = Vector2(-size.x * 0.5, base)
	draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, size.x, fsize, outline, CombatStyle.OUTLINE)
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, size.x, fsize, col)
