extends Control
## Franja diagonal "¡GUARDIA ROTA!" a pantalla completa (como turn_banner): sale
## cuando la barra de postura del rival se rompe. Fondo oscuro con tinte cálido
## (nada de rojo: la vida ya lo es), título en Cinzel dorado. Dura TOTAL s.
## Es top_level y cruza el rect visible real (screen_fit.gd). Nunca captura toques.
## Sin class_name a propósito: DuelUI la carga con preload.

const _FIT: GDScript = preload("res://ui/combat/screen_fit.gd")
const BAND_H: float = 150.0
const EDGE: float = 6.0
const INNER: float = 10.0
const GOLD: Color = Color8(245, 205, 100)
const PARCHMENT: Color = Color8(240, 232, 214)
const WARM_DARK: Color = Color8(46, 32, 22)
const TITLE_SIZE: int = 60
const SUB_SIZE: int = 24
const TITLE: String = "¡GUARDIA ROTA!"
const SUB: String = "pierde su ronda · 2 turnos para ti"
## Fases en segundos: entra, se queda, sale. Suman ~1.0 s.
const TIMES: Array[float] = [0.15, 0.65, 0.2]

static func total_time() -> float:
	return TIMES[0] + TIMES[1] + TIMES[2]


var _text: String = ""
var _sub: String = ""
var _angle: float = deg_to_rad(-8.0)
var _dir: float = 1.0
var _t: float = 0.0
var _tween: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_FIT.bind(self)
	hide()


func play(left_handed: bool) -> void:
	_stop()
	_text = TITLE
	_sub = SUB
	_dir = -1.0 if left_handed else 1.0
	_t = 0.0
	modulate.a = 1.0
	show()
	_tween = create_tween()
	_tween.tween_method(_set_t, 0.0, total_time(), total_time())
	_tween.tween_callback(clear)


func clear() -> void:
	_stop()
	_text = ""
	hide()


func running() -> bool:
	return _tween != null and _tween.is_valid() and _tween.is_running()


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
	var t_out: float = TIMES[0] + TIMES[1]
	modulate.a = 1.0 - clampf((_t - t_out) / TIMES[2], 0.0, 1.0) if _t > t_out else 1.0
	queue_redraw()


func _offset_x() -> float:
	var travel: float = size.x * 1.25
	var t_out: float = TIMES[0] + TIMES[1]
	if _t < TIMES[0]:
		var q: float = 1.0 - clampf(_t / TIMES[0], 0.0, 1.0)
		return _dir * travel * q * q * q
	if _t <= t_out:
		return 0.0
	var v: float = clampf((_t - t_out) / TIMES[2], 0.0, 1.0)
	return -_dir * travel * 0.6 * v * v


func _draw() -> void:
	if _text.is_empty():
		return
	var w: float = size.x * 1.7
	var hh: float = BAND_H * 0.5
	draw_set_transform(Vector2(size.x * 0.5 + _offset_x(), size.y * 0.42), _angle, Vector2.ONE)
	var out: Color = CombatStyle.OUTLINE
	draw_rect(Rect2(-w * 0.5, -hh - EDGE - 3.0, w, BAND_H + (EDGE + 3.0) * 2.0), out)
	draw_rect(Rect2(-w * 0.5, -hh - EDGE, w, BAND_H + EDGE * 2.0), GOLD.darkened(0.25))
	draw_rect(Rect2(-w * 0.5, -hh, w, BAND_H), out)
	draw_rect(Rect2(-w * 0.5, -hh + INNER, w, BAND_H - INNER * 2.0), WARM_DARK)
	var stripe: Color = Color(1.0, 0.85, 0.5, 0.07)
	var y0: float = -hh + INNER
	var y1: float = hh - INNER
	var k: float = -w * 0.5
	while k < w * 0.5:
		draw_colored_polygon(PackedVector2Array([Vector2(k, y0), Vector2(k + 18.0, y0),
				Vector2(k - 12.0, y1), Vector2(k - 30.0, y1)]), stripe)
		k += 46.0
	_centered(CombatStyle.title_font(), _text, -12.0, TITLE_SIZE, 6, GOLD)
	_centered(ThemeDB.fallback_font, _sub, 42.0, SUB_SIZE, 4, PARCHMENT)


func _centered(font: Font, s: String, cy: float, fsize: int, outline: int, col: Color) -> void:
	var base: float = cy + (font.get_ascent(fsize) - font.get_descent(fsize)) * 0.5
	var at: Vector2 = Vector2(-size.x * 0.5, base)
	draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, size.x, fsize, outline, CombatStyle.OUTLINE)
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_CENTER, size.x, fsize, col)
