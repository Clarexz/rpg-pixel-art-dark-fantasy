class_name ArcMenu
extends Control
## Menú en arco alrededor de la base del pulgar. El pulgar gira sobre su base
## (la esquina inferior del lado de la mano), así que los sectores de un anillo
## alrededor de esa esquina quedan igual de cerca de él.
##
## Cada entrada es un sector anular: {text, color, ring, a0, a1, disabled} y,
## opcionalmente, {icon: &"sword"/&"shield"/&"back", arrow: &"izq"/&"centro"/&"der",
## font_max, hint: línea chica bajo el texto, rune: 0-5 = runa de canción}. Anillos 0 y 1: los de siempre; 2 = botón central (disco r 0-118);
## 3 = franja exterior (r 458-500); 4 = sector de bloqueo del turno del rival (r 374-500, aro de afuera,
## 1.6 veces el grosor de un anillo; deja libre la línea de PA/PM, r 344-366).
## Ángulos en grados medidos desde el pivote P, para mano derecha: 180 apunta a
## la izquierda y 270 hacia arriba. En zurdo todo se espeja en horizontal.
## Reacciona al TOCAR (no al soltar), igual que los botones de DuelUI.

signal pressed(index: int)

## Radios de cada anillo (0 = interior, el más usado; 1 = exterior).
## El anillo 4 es el bloqueo del turno del rival: reemplaza al anillo 1 con un
## aro más grueso (374-500). En ese turno no hay franja "Terminar turno" (458-500).
const RING_IN: Array[float] = [220.0, 370.0, 0.0, 458.0, 374.0]
const RING_OUT: Array[float] = [340.0, 450.0, 118.0, 500.0, 500.0]
## Radio (sin escalar) del ícono y de la flecha en cada anillo.
const ICON_R: Array[float] = [262.0, 395.0, 70.0, 479.0, 415.0]
const ARROW_R: Array[float] = [305.0, 428.0, 70.0, 479.0, 463.0]
const RING_COUNT: int = 5
## Cuánto aguantan los toques fuera del sector (px): los huecos van al vecino.
const HIT_TOLERANCE: float = 16.0
const OUTLINE_W: float = 4.0
const STEP_DEG: float = 3.0
const SHOW_TIME: float = 0.18
const RING_DELAY: float = 0.05
const PRESS_TIME: float = 0.15
const MARK_TIME: float = 0.25
const START_SCALE: float = 0.85
## Al tocar, el sector se "hunde" hacia el pivote y vuelve con un rebote corto.
const PRESS_SCALE: float = 0.94
const REBOUND_TIME: float = 0.14
## Chispas del toque: cantidad, vida (s) y rapidez inicial (px/s, mín y máx).
const SPARK_COUNT: int = 7
const SPARK_LIFE: float = 0.25
const SPARK_SPEED: Vector2 = Vector2(150.0, 290.0)
const RUNE_SIZE: float = 60.0
const FONT_MAX: int = 34
const FONT_MIN: int = 18

var left_handed: bool = false:
	set(value):
		left_handed = value
		queue_redraw()
## Separación entre el pivote y el borde inferior (la zona segura de abajo).
var bottom_margin: float = 24.0:
	set(value):
		bottom_margin = value
		queue_redraw()

var _entries: Array[Dictionary] = []
var _pressed: int = -1
var _down_ms: int = -1000
var _show_t: Array[float] = [1.0, 1.0, 1.0, 1.0, 1.0]
var _tween: Tween
var _marked: int = -1
## Sector que late en dorado (siguiente nota de la canción), o -1.
var _pulse: int = -1
var _pulse_t: float = 0.0
var _mark_color: Color = Color.WHITE
## Animación del toque: tiempo desde que se tocó (-1 = ninguna) y su sector.
var _press_t: float = -1.0
var _press_idx: int = -1
## Chispas: {p, v, t, rot, kind, color} (se dibujan en coordenadas locales).
var _sparks: Array[Dictionary] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Efectos del bloqueo (QTE): carga del sector (0..1, desde el borde interior),
## fracción final que es la ventana perfecta, sector candado / elegido, destello
## y desplazamiento del arco (sacudida). -1 = ninguno.
var _charge_idx: int = -1
var _charge: float = 0.0
var _charge_win: float = 0.0
## Color de la carga: azul (bloqueo) o el naranja de CombatStyle.MELEE (apertura).
var _charge_color: Color = CombatStyle.BLOCK
var _lock_idx: int = -1
var _sel_idx: int = -1
var _flash_idx: int = -1
var _flash_color: Color = Color.WHITE
var _flash_a: float = 0.0
var _fx_off: Vector2 = Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	resized.connect(queue_redraw)


## entries: [{text, color, ring, a0, a1, disabled}]. animate = se despliegan
## desde el pivote (escala 0.85 a 1 y aparecen, el anillo interior primero).
func set_entries(entries: Array[Dictionary], animate: bool = true) -> void:
	_entries = entries
	_pressed = -1
	_marked = -1
	_press_t = -1.0
	_press_idx = -1
	_sparks.clear()
	set_pulse(-1)
	if _tween:
		_tween.kill()
	if animate:
		_show_t = [0.0, 0.0, 0.0, 0.0, 0.0]
		_tween = create_tween().set_parallel()
		for ring: int in RING_COUNT:
			_tween.tween_method(_set_show.bind(ring), 0.0, 1.0, SHOW_TIME) \
					.set_delay(RING_DELAY * (ring % 2)).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	else:
		_show_t = [1.0, 1.0, 1.0, 1.0, 1.0]
	queue_redraw()


## Enciende o apaga una entrada sin volver a desplegar el menú.
func set_entry_disabled(index: int, disabled: bool) -> void:
	if index < 0 or index >= _entries.size():
		return
	_entries[index].disabled = disabled
	queue_redraw()


## Hace latir un borde dorado en una entrada (-1 = ninguna).
func set_pulse(index: int) -> void:
	_pulse = index if index < _entries.size() else -1
	set_process(_pulse >= 0 or _fx_active())
	queue_redraw()


## Carga del sector: `frac` (0..1) de lleno desde el borde interior; `win_frac`
## = parte final (ventana perfecta) que se marca en dorado. `color` = el del
## relleno (azul de bloqueo por defecto; naranja para las aperturas).
func set_charge(index: int, frac: float, win_frac: float, color: Color = CombatStyle.BLOCK) -> void:
	_charge_idx = index if index < _entries.size() else -1
	_charge = clampf(frac, 0.0, 1.0)
	_charge_win = clampf(win_frac, 0.0, 1.0)
	_charge_color = color
	queue_redraw()


## Para las pruebas: sector que se está cargando (-1 = ninguno) y su color.
func charge_index() -> int:
	return _charge_idx


func charge_color() -> Color:
	return _charge_color


## Color del relleno de la carga (lo comparte la casilla de la fila del aviso).
## Azul de bloqueo: se aclara con el progreso. Naranja: se aviva en vez de
## lavarse a pálido.
static func charge_fill_color(base: Color, frac: float) -> Color:
	if base != CombatStyle.BLOCK:
		return base.darkened(0.15).lerp(Color(1.0, 0.62, 0.18), frac).lightened(0.12 * frac)
	return base.lightened(0.1 + 0.5 * frac)


## Chispas cortas en el centro de un sector (acierto de una apertura).
func burst_entry(index: int, color: Color) -> void:
	if index < 0 or index >= _entries.size():
		return
	var e: Dictionary = _entries[index]
	_spawn_sparks(_polar(pivot(), _mid_radius(e), (float(e.a0) + float(e.a1)) * 0.5), color)
	set_process(true)


func clear_charge() -> void:
	set_charge(-1, 0.0, 0.0)


## Sector oscurecido con una X (toque rechazado). -1 = ninguno.
func set_locked(index: int) -> void:
	_lock_idx = index if index < _entries.size() else -1
	queue_redraw()


## Sector con borde azul brillante (la elección actual). -1 = ninguno.
func set_selected(index: int) -> void:
	_sel_idx = index if index < _entries.size() else -1
	queue_redraw()


## Destello de color sobre un sector; `alpha` 0 lo apaga. Pensado para tween_method.
func set_flash(alpha: float, index: int, color: Color) -> void:
	_flash_idx = index if alpha > 0.0 and index < _entries.size() else -1
	_flash_color = color
	_flash_a = alpha
	queue_redraw()


## Desplazamiento de todo el arco (sacudida corta).
func set_fx_offset(off: Vector2) -> void:
	_fx_off = off
	queue_redraw()


func clear_block_fx() -> void:
	_charge_idx = -1
	_lock_idx = -1
	_sel_idx = -1
	_flash_idx = -1
	_fx_off = Vector2.ZERO
	queue_redraw()


func pulse_index() -> int:
	return _pulse


func _fx_active() -> bool:
	return _press_t >= 0.0 or not _sparks.is_empty()


## Para las pruebas: ¿hay animación de toque o chispas en curso?
func fx_active() -> bool:
	return _fx_active()


## Para las pruebas: cuántas chispas hay vivas.
func spark_count() -> int:
	return _sparks.size()


func _process(delta: float) -> void:
	_pulse_t += delta
	if _press_t >= 0.0:
		_press_t += delta
		if _press_t >= PRESS_TIME + REBOUND_TIME:
			_press_t = -1.0
			_press_idx = -1
	var i: int = _sparks.size() - 1
	while i >= 0:
		var sp: Dictionary = _sparks[i]
		sp.t = float(sp.t) + delta
		if float(sp.t) >= SPARK_LIFE:
			_sparks.remove_at(i)
		else:
			sp.p = Vector2(sp.p) + Vector2(sp.v) * delta
			sp.v = Vector2(sp.v) * maxf(0.0, 1.0 - 5.0 * delta)
		i -= 1
	queue_redraw()
	if _pulse < 0 and not _fx_active():
		set_process(false)


## Escala del sector tocado `t` segundos después del toque: baja a PRESS_SCALE
## durante PRESS_TIME y vuelve con un rebote (TRANS_BACK) en REBOUND_TIME.
static func press_scale(t: float) -> float:
	if t < 0.0:
		return 1.0
	if t < PRESS_TIME:
		return lerpf(1.0, PRESS_SCALE, sin(t / PRESS_TIME * PI * 0.5))
	var u: float = clampf((t - PRESS_TIME) / REBOUND_TIME, 0.0, 1.0) - 1.0
	var back: float = 1.0 + 3.0 * u * u * u + 2.0 * u * u  # ease-out back, sobrepaso ~1.7%
	return lerpf(PRESS_SCALE, 1.0, back)


func _spawn_sparks(at: Vector2, color: Color) -> void:
	var light: Color = color.lightened(0.6)
	light.a = 1.0
	for n: int in SPARK_COUNT:
		var a: float = _rng.randf() * TAU
		var v: Vector2 = Vector2.from_angle(a) * _rng.randf_range(SPARK_SPEED.x, SPARK_SPEED.y)
		_sparks.append({"p": at, "v": v, "t": 0.0, "rot": a, "kind": n % 2, "color": light})


## Resalta una entrada un instante (aclarada, con el tinte de `color`).
func mark_entry(index: int, color: Color = Color.WHITE) -> void:
	if index < 0 or index >= _entries.size():
		return
	_marked = index
	_mark_color = color
	queue_redraw()
	get_tree().create_timer(MARK_TIME).timeout.connect(_release_mark.bind(index))


func _release_mark(index: int) -> void:
	if _marked == index:
		_marked = -1
		queue_redraw()


func entry_count() -> int:
	return _entries.size()


## Pivote P en coordenadas locales: esquina inferior del lado de la mano.
func pivot() -> Vector2:
	return Vector2(0.0 if left_handed else size.x, size.y - bottom_margin)


## Punto (global) del centro del sector: radio y ángulo medios. Para las pruebas
## y para saber dónde cae cada entrada.
func point_for(index: int) -> Vector2:
	var e: Dictionary = _entries[index]
	return get_global_transform() * _polar(pivot(), _mid_radius(e), (float(e.a0) + float(e.a1)) * 0.5)


## Índice de la entrada bajo un punto local, o -1. Los huecos entre sectores
## se resuelven al vecino más cercano (con HIT_TOLERANCE de margen).
func index_at(local: Vector2) -> int:
	var k: float = _scale()
	var v: Vector2 = local - pivot()
	if left_handed:
		v.x = -v.x
	var r: float = v.length()
	var theta: float = fposmod(rad_to_deg(atan2(v.y, v.x)), 360.0)
	var best: int = -1
	var best_d: float = HIT_TOLERANCE
	for i: int in _entries.size():
		var e: Dictionary = _entries[i]
		var ring: int = int(e.ring)
		var dr: float = maxf(0.0, maxf(RING_IN[ring] * k - r, r - RING_OUT[ring] * k))
		var da: float = maxf(0.0, maxf(float(e.a0) - theta, theta - float(e.a1)))
		var d: float = Vector2(dr, deg_to_rad(da) * r).length()
		if d < best_d:
			best_d = d
			best = i
	return best


func _has_point(point: Vector2) -> bool:
	return visible and index_at(point) >= 0


func _gui_input(event: InputEvent) -> void:
	var pos: Vector2
	var down: bool
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		pos = (event as InputEventMouseButton).position
		down = (event as InputEventMouseButton).pressed
	elif event is InputEventScreenTouch:
		pos = (event as InputEventScreenTouch).position
		down = (event as InputEventScreenTouch).pressed
	else:
		return
	accept_event()
	if not down:
		_down_ms = -1000
		return
	# El toque llega como ScreenTouch y como clic emulado: contar uno solo.
	var now: int = Time.get_ticks_msec()
	if now - _down_ms < 250:
		return
	_down_ms = now
	var i: int = index_at(pos)
	if i < 0 or bool(_entries[i].get("disabled", false)):
		return
	_pressed = i
	_press_t = 0.0
	_press_idx = i
	_spawn_sparks(pos, Color(_entries[i].color))
	set_process(true)
	queue_redraw()
	get_tree().create_timer(PRESS_TIME).timeout.connect(_release_press.bind(i))
	pressed.emit(i)


func _release_press(i: int) -> void:
	if _pressed == i:
		_pressed = -1
		queue_redraw()


func _set_show(value: float, ring: int) -> void:
	_show_t[ring] = value
	queue_redraw()


# --- Geometría -------------------------------------------------------------------

## Escala los radios si la pantalla es más angosta que 720.
func _scale() -> float:
	return ArcMenu.scale_for(size.x)


func _mid_radius(e: Dictionary) -> float:
	var ring: int = int(e.ring)
	return (RING_IN[ring] + RING_OUT[ring]) * 0.5 * _scale()


func _polar(p: Vector2, r: float, deg: float) -> Vector2:
	return ArcMenu.polar(p, r, deg, left_handed)


## Punto a distancia r y ángulo deg (grados, 180 = izquierda, 270 = arriba)
## de p; en zurdo se espeja en horizontal. Lo comparte el HUD del jugador.
static func polar(p: Vector2, r: float, deg: float, mirrored: bool) -> Vector2:
	var a: float = deg_to_rad(deg)
	var dx: float = cos(a) * r
	return p + Vector2(-dx if mirrored else dx, sin(a) * r)


## Escala de los radios para un ancho de pantalla dado.
static func scale_for(width: float) -> float:
	return clampf(width / 720.0, 0.6, 1.0)


## Polígono del sector, encogido `inset` px por todos los lados.
func _sector_points(e: Dictionary, inset: float) -> PackedVector2Array:
	var k: float = _scale()
	var ring: int = int(e.ring)
	var r0: float = maxf(RING_IN[ring] * k, 1.0) + inset
	var r1: float = RING_OUT[ring] * k - inset
	# El recorte en ángulo es constante en px: se convierte con cada radio.
	var a0: float = float(e.a0)
	var a1: float = float(e.a1)
	var p: Vector2 = pivot()
	var pts: PackedVector2Array = PackedVector2Array()
	var da_out: float = rad_to_deg(inset / r1)
	var da_in: float = rad_to_deg(inset / r0)
	var steps: int = maxi(2, ceili((a1 - a0) / STEP_DEG))
	for s: int in steps + 1:
		var t: float = float(s) / steps
		pts.append(_polar(p, r1, lerpf(a0 + da_out, a1 - da_out, t)))
	if RING_IN[ring] <= 0.0:
		# Disco: el borde interior es el propio pivote.
		pts.append(p)
		return pts
	for s: int in steps + 1:
		var t: float = 1.0 - float(s) / steps
		pts.append(_polar(p, r0, lerpf(a0 + da_in, a1 - da_in, t)))
	return pts


# --- Dibujo ----------------------------------------------------------------------

func _draw() -> void:
	var p: Vector2 = pivot()
	for i: int in _entries.size():
		var e: Dictionary = _entries[i]
		var ring: int = int(e.ring)
		var t: float = _show_t[ring]
		if t <= 0.0:
			continue
		var sc: float = lerpf(START_SCALE, 1.0, t)
		if i == _press_idx:
			sc *= press_scale(_press_t)
		# Escala alrededor de P: los sectores se despliegan desde la esquina.
		var base: Transform2D = Transform2D(0.0, Vector2(sc, sc), 0.0, p * (1.0 - sc) + _fx_off)
		draw_set_transform_matrix(base)
		var color: Color = e.color
		var disabled: bool = bool(e.get("disabled", false))
		if disabled:
			color = color.darkened(0.65)
			color.s *= 0.4
		elif i == _pressed:
			color = color.lightened(0.35)
		elif i == _marked:
			color = color.lerp(_mark_color, 0.35).lightened(0.35)
		var fade: Color = Color(1, 1, 1, t)
		var pts: PackedVector2Array = _sector_points(e, OUTLINE_W * 0.5)
		# Sombra suave hacia abajo y afuera.
		var shadow: PackedVector2Array = PackedVector2Array()
		for q: Vector2 in pts:
			shadow.append(q + Vector2(-4 if left_handed else 4, 4))
		draw_colored_polygon(shadow, Color(0, 0, 0, 0.5 * t))
		draw_colored_polygon(pts, color * fade)
		# Brillo sutil: línea clara dentro del borde.
		var glow: PackedVector2Array = _sector_points(e, OUTLINE_W + 3.0)
		glow.append(glow[0])
		draw_polyline(glow, Color(1, 1, 1, 0.22 * t), 2.0, true)
		pts.append(pts[0])
		draw_polyline(pts, CombatStyle.OUTLINE * fade, OUTLINE_W, true)
		if i == _pulse and not disabled:
			var beat: float = 0.5 + 0.5 * sin(_pulse_t * TAU * 1.2)
			var gold: PackedVector2Array = _sector_points(e, OUTLINE_W + 1.0)
			gold.append(gold[0])
			draw_polyline(gold, Color(1.0, 0.85, 0.3, (0.35 + 0.6 * beat) * t), 4.0 + 3.0 * beat, true)
		_draw_block_fx(i, e, t)
		_draw_label(e, t, disabled, base)
		_draw_icons(e, t, disabled, base)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	_draw_sparks()


## Polígono de una banda del sector entre los radios r0 y r1 (px ya escalados).
func _band_points(e: Dictionary, r0: float, r1: float, inset: float) -> PackedVector2Array:
	var a0: float = float(e.a0)
	var a1: float = float(e.a1)
	var p: Vector2 = pivot()
	var da_out: float = rad_to_deg(inset / maxf(r1, 1.0))
	var da_in: float = rad_to_deg(inset / maxf(r0, 1.0))
	var steps: int = maxi(2, ceili((a1 - a0) / STEP_DEG))
	var pts: PackedVector2Array = PackedVector2Array()
	for s: int in steps + 1:
		pts.append(_polar(p, r1, lerpf(a0 + da_out, a1 - da_out, float(s) / steps)))
	for s: int in steps + 1:
		pts.append(_polar(p, r0, lerpf(a0 + da_in, a1 - da_in, 1.0 - float(s) / steps)))
	return pts


## Arco fino a radio r a lo largo del sector.
func _arc_line(e: Dictionary, r: float, inset: float) -> PackedVector2Array:
	var a0: float = float(e.a0) + rad_to_deg(inset / maxf(r, 1.0))
	var a1: float = float(e.a1) - rad_to_deg(inset / maxf(r, 1.0))
	var steps: int = maxi(2, ceili((a1 - a0) / STEP_DEG))
	var pts: PackedVector2Array = PackedVector2Array()
	for s: int in steps + 1:
		pts.append(_polar(pivot(), r, lerpf(a0, a1, float(s) / steps)))
	return pts


## Efectos del QTE de bloqueo sobre el sector `i` (carga, candado, elegido, destello).
func _draw_block_fx(i: int, e: Dictionary, t: float) -> void:
	var k: float = _scale()
	var ring: int = int(e.ring)
	var r0: float = RING_IN[ring] * k
	var r1: float = RING_OUT[ring] * k
	var ins: float = OUTLINE_W * 0.5
	if i == _charge_idx:
		var dark: Color = _charge_color.darkened(0.6)
		dark.a = 0.85 * t
		draw_colored_polygon(_sector_points(e, ins), dark)
		var rf: float = lerpf(r0, r1, _charge)
		if rf - r0 > 3.0:
			var fill: Color = charge_fill_color(_charge_color, _charge)
			fill.a = t
			draw_colored_polygon(_band_points(e, r0 + ins, rf - ins * (1.0 if _charge < 1.0 else 0.0), ins), fill)
			var edge: Color = Color(0.85, 0.93, 1.0, 0.8 * t)
			if _charge_color != CombatStyle.BLOCK:
				edge = Color(1.0, 0.9, 0.7, 0.85 * t)
			draw_polyline(_arc_line(e, rf, ins + 2.0), edge, 3.0, true)
		if _charge_win > 0.0:
			var rw: float = lerpf(r0, r1, 1.0 - _charge_win)
			var in_win: bool = _charge >= 1.0 - _charge_win
			var band: Color = Color(1.0, 0.85, 0.3, (0.38 if in_win else 0.22) * t)
			draw_colored_polygon(_band_points(e, rw, r1 - ins, ins), band)
			var gold: Color = Color(1.0, 0.85, 0.3, t)
			draw_polyline(_arc_line(e, rw, ins + 2.0), gold, 3.0, true)
			draw_polyline(_arc_line(e, r1 - ins - 3.0, ins + 2.0), gold, 2.0, true)
	if i == _sel_idx:
		var sel: PackedVector2Array = _sector_points(e, OUTLINE_W + 1.0)
		sel.append(sel[0])
		draw_polyline(sel, Color(0.55, 0.82, 1.0, t), 5.0, true)
	if i == _lock_idx:
		draw_colored_polygon(_sector_points(e, ins), Color(0, 0, 0, 0.6 * t))
		var c: Vector2 = _polar(pivot(), _mid_radius(e), (float(e.a0) + float(e.a1)) * 0.5)
		var d: float = 15.0 * k
		var grey: Color = Color(0.7, 0.7, 0.74, 0.65 * t)
		for dir: Vector2 in [Vector2(1, 1), Vector2(1, -1)]:
			draw_line(c - dir * d, c + dir * d, grey, 6.0, true)
	if i == _flash_idx:
		var fc: Color = _flash_color
		fc.a = _flash_a * t
		draw_colored_polygon(_sector_points(e, ins), fc)


## Chispas del toque: rombos y rayitas claras que se desvanecen.
func _draw_sparks() -> void:
	for sp: Dictionary in _sparks:
		var life: float = 1.0 - float(sp.t) / SPARK_LIFE
		var col: Color = sp.color
		col.a = life
		var c: Vector2 = sp.p
		var dir: Vector2 = Vector2.from_angle(float(sp.rot))
		var s: float = 3.0 + 6.0 * life
		if int(sp.kind) == 0:
			var perp: Vector2 = dir.orthogonal()
			draw_colored_polygon(PackedVector2Array([c + dir * s * 1.3, c + perp * s * 0.6, c - dir * s * 1.3, c - perp * s * 0.6]), col)
		else:
			draw_line(c - dir * s * 1.2, c + dir * s * 1.2, col, 3.0)


## Texto girado a lo largo del arco (tangente), nunca de cabeza.
func _draw_label(e: Dictionary, alpha: float, disabled: bool, base: Transform2D) -> void:
	var font: Font = CombatStyle.title_font()
	var mid_deg: float = (float(e.a0) + float(e.a1)) * 0.5
	var center: Vector2 = _polar(pivot(), _mid_radius(e), mid_deg)
	var radial: Vector2 = (center - pivot()).normalized()
	var tangent: Vector2 = Vector2(-radial.y, radial.x)
	if tangent.x < 0.0:
		tangent = -tangent
	var text: String = String(e.get("text", ""))
	if text.is_empty():
		return
	var lines: PackedStringArray = text.split("\n")
	var text_lines: int = lines.size()
	var hint: String = String(e.get("hint", ""))
	if not hint.is_empty():
		lines.append(hint)
	var ring: int = int(e.ring)
	var k: float = _scale()
	var r: float = _mid_radius(e)
	# Espacio disponible: cuerda del arco (a lo largo) y grosor del anillo.
	var arc_room: float = deg_to_rad(float(e.a1) - float(e.a0)) * r * 0.82
	var thick_room: float = (RING_OUT[ring] - RING_IN[ring]) * k * 0.8
	var font_max: int = int(e.get("font_max", FONT_MAX))
	var font_min: int = mini(FONT_MIN, font_max)
	var main_size: int = font_max
	var sizes: Array[int] = []
	var total_h: float = 0.0
	while true:
		sizes.clear()
		total_h = 0.0
		var widest: float = 0.0
		for line: String in lines:
			var fs: int = main_size
			if _is_hint(line) or sizes.size() >= text_lines:
				fs = maxi(FONT_MIN - 4, roundi(main_size * 0.62))
			sizes.append(fs)
			total_h += fs * 1.15
			widest = maxf(widest, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		if main_size <= font_min or (widest <= arc_room and total_h <= thick_room):
			break
		main_size -= 2
	var col: Color = Color(1, 1, 1, (0.3 if disabled else 1.0) * alpha)
	var outline: Color = CombatStyle.OUTLINE
	outline.a = alpha
	# La base del texto se gira con el ángulo de la tangente.
	var ang: float = tangent.angle()
	draw_set_transform_matrix(base * Transform2D(ang, center))
	var y: float = -total_h * 0.5
	for li: int in lines.size():
		var fs: int = sizes[li]
		var w: float = font.get_string_size(lines[li], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var baseline: float = y + fs * 0.95
		var at: Vector2 = Vector2(-w * 0.5, baseline)
		draw_string_outline(font, at, lines[li], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, outline)
		draw_string(font, at, lines[li], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		y += fs * 1.15
	draw_set_transform_matrix(base)


func _is_hint(line: String) -> bool:
	return line.begins_with("(")


# --- Íconos (dibujados por código) -------------------------------------------------

func _draw_icons(e: Dictionary, alpha: float, disabled: bool, base: Transform2D) -> void:
	var icon: StringName = e.get("icon", &"")
	var arrow: StringName = e.get("arrow", &"")
	var rune: int = int(e.get("rune", -1))
	if icon == &"" and arrow == &"" and rune < 0:
		return
	draw_set_transform_matrix(base)
	var ring: int = int(e.ring)
	var k: float = _scale()
	var mid_deg: float = (float(e.a0) + float(e.a1)) * 0.5
	var col: Color = Color(0.92, 0.92, 0.95, (0.3 if disabled else 1.0) * alpha)
	var line: Color = Color(1, 1, 1, (0.3 if disabled else 1.0) * alpha)
	var out: Color = CombatStyle.OUTLINE
	out.a = alpha
	if rune >= 0:
		var rc: Color = CombatStyle.RUNE_INK
		rc.a = (0.3 if disabled else 1.0) * alpha
		CombatStyle.draw_rune(self, rune, _polar(pivot(), _mid_radius(e), mid_deg), RUNE_SIZE * k, rc)
	var ic: Vector2 = _polar(pivot(), ICON_R[ring] * k, mid_deg)
	match icon:
		&"sword":
			_draw_sword(ic, col, out, k)
		&"shield":
			_draw_shield(ic, col, out, k)
		&"back":
			_draw_back(ic, line, out, k)
	if arrow != &"":
		_draw_arrow(_polar(pivot(), ARROW_R[ring] * k, mid_deg), arrow, line, out, 13.0 * k)
	draw_set_transform_matrix(base)


func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var o: PackedVector2Array = pts.duplicate()
	o.append(pts[0])
	return o


func _draw_sword(c: Vector2, col: Color, out: Color, k: float) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for q: Vector2 in [Vector2(-14, 14), Vector2(10, -10), Vector2(16, -16), Vector2(14, -8), Vector2(-10, 16)]:
		pts.append(c + q * k)
	draw_colored_polygon(pts, col)
	draw_polyline(_closed(pts), out, 3.0, true)
	draw_line(c + Vector2(-13, 3) * k, c + Vector2(-3, 13) * k, out, 6.0)
	draw_line(c + Vector2(-12, 4) * k, c + Vector2(-4, 12) * k, col, 3.0)


func _draw_shield(c: Vector2, col: Color, out: Color, k: float) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for q: Vector2 in [Vector2(-14, -14), Vector2(14, -14), Vector2(14, 2), Vector2(0, 16), Vector2(-14, 2)]:
		pts.append(c + q * k)
	draw_colored_polygon(pts, col)
	draw_polyline(_closed(pts), out, 3.0, true)


func _draw_arrow(c: Vector2, dir: StringName, col: Color, out: Color, s: float) -> void:
	var ang: float = {&"izq": PI, &"centro": -PI * 0.5, &"der": 0.0}.get(dir, 0.0)
	var v: Vector2 = Vector2.from_angle(ang)
	var tip: Vector2 = c + v * s
	var tail: Vector2 = c - v * s
	var heads: Array[Vector2] = []
	for da: float in [deg_to_rad(150.0), deg_to_rad(-150.0)]:
		heads.append(tip + Vector2.from_angle(ang + da) * s * 0.8)
	for pass_i: int in 2:
		var w: float = 9.0 if pass_i == 0 else 5.0
		var cc: Color = out if pass_i == 0 else col
		draw_line(tail, tip, cc, w)
		for h: Vector2 in heads:
			draw_line(tip, h, cc, w)


## Flecha curva "volver" (↩): arco de ~250° con la punta en el extremo.
func _draw_back(c: Vector2, col: Color, out: Color, k: float) -> void:
	var r: float = 22.0 * k
	var a0: float = deg_to_rad(-150.0)
	var a1: float = deg_to_rad(100.0)
	var arc: PackedVector2Array = PackedVector2Array()
	for s: int in 16:
		arc.append(c + Vector2.from_angle(lerpf(a0, a1, float(s) / 15.0)) * r)
	var tang: Vector2 = Vector2.from_angle(a1 + PI * 0.5)
	var tip: Vector2 = arc[arc.size() - 1] + tang * 4.0 * k
	var heads: Array[Vector2] = []
	for da: float in [deg_to_rad(150.0), deg_to_rad(-150.0)]:
		heads.append(tip + tang.rotated(da) * 15.0 * k)
	for pass_i: int in 2:
		var w: float = 10.0 if pass_i == 0 else 6.0
		var cc: Color = out if pass_i == 0 else col
		draw_polyline(arc, cc, w, true)
		for h: Vector2 in heads:
			draw_line(tip, h, cc, w)
