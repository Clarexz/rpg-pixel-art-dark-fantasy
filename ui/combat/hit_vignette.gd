extends Control
## Viñeta roja en los bordes de la pantalla que late una vez cuando te pegan:
## alfa 0 → PEAK → 0 en TIME segundos. Degradado desde los bordes, dibujado por
## código (4 trapecios, de opaco en la orilla a transparente hacia adentro).
## Es top_level y cubre el rect visible real, no el del SafeArea (screen_fit.gd).
## Sin class_name a propósito: DuelUI la carga con preload.

const _FIT: GDScript = preload("res://ui/combat/screen_fit.gd")
const TIME: float = 0.5
const PEAK: float = 0.45
const DEPTH: float = 150.0
const COLOR: Color = Color(0.85, 0.05, 0.07)

var _a: float = 0.0
var _tween: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_FIT.bind(self)
	hide()


## Un latido: sube a PEAK en el primer 30 % y baja a 0.
func pulse() -> void:
	if _tween:
		_tween.kill()
	show()
	_tween = create_tween()
	_tween.tween_method(_set_alpha, 0.0, PEAK, TIME * 0.3).set_ease(Tween.EASE_OUT)
	_tween.tween_method(_set_alpha, PEAK, 0.0, TIME * 0.7).set_ease(Tween.EASE_IN)
	_tween.tween_callback(hide)


## Para las pruebas: alfa actual de la viñeta.
func alpha() -> float:
	return _a


func _set_alpha(value: float) -> void:
	_a = value
	queue_redraw()


func _draw() -> void:
	if _a <= 0.0:
		return
	var w: float = size.x
	var h: float = size.y
	var d: float = minf(DEPTH, minf(w, h) * 0.5)
	var edge: Color = Color(COLOR, _a)
	var clear: Color = Color(COLOR, 0.0)
	var o: Array[Vector2] = [Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]
	var n: Array[Vector2] = [Vector2(d, d), Vector2(w - d, d), Vector2(w - d, h - d), Vector2(d, h - d)]
	for i: int in 4:
		var j: int = (i + 1) % 4
		draw_polygon(PackedVector2Array([o[i], o[j], n[j], n[i]]), PackedColorArray([edge, edge, clear, clear]))
