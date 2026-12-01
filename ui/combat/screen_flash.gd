extends ColorRect
## Destello de pantalla completa (hechizos, golpes, victoria). Es top_level y
## cubre el rect visible real, no el del SafeArea (ver screen_fit.gd).
## Sin class_name a propósito: DuelUI la carga con preload.

const _FIT: GDScript = preload("res://ui/combat/screen_fit.gd")

var _tween: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	modulate.a = 0.0
	_FIT.bind(self)


func fire(flash_color: Color, strength: float) -> void:
	color = flash_color
	modulate.a = strength
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "modulate:a", 0.0, 0.3)
