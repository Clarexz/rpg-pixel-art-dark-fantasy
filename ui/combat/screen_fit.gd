extends RefCounted
## Ayudante de los efectos de pantalla completa del combate (viñeta de golpe,
## flash, franja de turno, cartel final). DuelUI vive dentro de SafeArea, que le
## quita el margen del notch y de la barra de gestos; un efecto que hereda ese
## rect se ve como un recuadro. `bind` lo vuelve top_level y lo pega al rect
## visible REAL del viewport, y lo mantiene al día con `size_changed`.
## Uso: en `_init()` del Control, `ScreenFit.bind(self)`.
## Sin class_name a propósito: los scripts lo cargan con preload.


static func bind(c: Control) -> void:
	c.top_level = true
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.tree_entered.connect(_enter.bind(c))
	c.tree_exiting.connect(_exit.bind(c))


## Pega el control al rect visible del viewport (en unidades del juego).
static func fit(c: Control) -> void:
	if not c.is_inside_tree():
		return
	var r: Rect2 = c.get_viewport().get_visible_rect()
	c.position = r.position
	c.size = r.size


static func _enter(c: Control) -> void:
	var vp: Viewport = c.get_viewport()
	if vp != null and not vp.size_changed.is_connected(_changed.bind(c)):
		vp.size_changed.connect(_changed.bind(c))
	fit(c)


static func _exit(c: Control) -> void:
	var vp: Viewport = c.get_viewport()
	if vp != null and vp.size_changed.is_connected(_changed.bind(c)):
		vp.size_changed.disconnect(_changed.bind(c))


## Si el control tiene `_fit()` propio (end_banner, que reacomoda sus notas), lo usa.
static func _changed(c: Control) -> void:
	if c.has_method("_fit"):
		c.call("_fit")
	else:
		fit(c)
