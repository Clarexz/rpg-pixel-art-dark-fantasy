class_name PlayerHud
extends Control
## Estado del jugador en combate, integrado en el arco del menú: PV como un
## arco largo, y PA / PM como segmentos curvos, uno por punto máximo (encendido =
## disponible, apagado = gastado). Dibujado por código, a pantalla completa y
## por debajo del ArcMenu (que comparte pivote y geometría).
##
## Pivote = el del arco (esquina de la mano). Base de piedra grande detrás del
## arco; PV y PA/PM caen justo en los bordes de los anillos.
## Ángulos como en ArcMenu (diestro: 180 = izquierda, 270 = arriba; zurdo espeja).

const BOTTOM_MARGIN: float = 24.0
## Radio de la base cuando está la franja de Terminar turno.
const STRIP_R: float = 506.0
## Centro del número de PV respecto al pivote (diestro; zurdo espeja x).
const NUM_OFFSET: Vector2 = Vector2(-146.0, -34.0)
const STEP_DEG: float = 3.0
const SEG_GAP_DEG: float = 1.6

const COLOR_HP: Color = Color8(196, 40, 44)
const COLOR_PA: Color = CombatStyle.MELEE
const COLOR_PM: Color = Color8(140, 120, 255)
const COLOR_OFF: Color = Color8(40, 34, 46)
const COLOR_STONE: Color = Color8(22, 17, 28, 230)

const HP_FLASH_TIME: float = 0.35
const PIP_ANIM_TIME: float = 0.25
## Cascada de PA/PM: pausa entre un segmento y el siguiente.
const PIP_STEP: float = 0.04
## Estela de los PV perdidos y temblor del número al recibir un golpe.
const TRAIL_HOLD: float = 0.35
const TRAIL_SHRINK: float = 0.3
const NUM_SHAKE_TIME: float = 0.3

## Rangos de ángulo: PA junto al suelo, PM hacia arriba.
const PA_A: Vector2 = Vector2(182.0, 223.0)
const PM_A: Vector2 = Vector2(227.0, 268.0)
const HP_A: Vector2 = Vector2(182.0, 268.0)

var left_handed: bool = false:
	set(value):
		left_handed = value
		queue_redraw()

## Franja exterior (Terminar turno) visible: la base de piedra llega hasta r 506.
var strip: bool = false:
	set(value):
		if value == strip:
			return
		strip = value
		queue_redraw()

var _hp: int = 0
var _max_hp: int = 1
var _pa: int = 0
var _max_pa: int = 0
var _pm: int = 0
var _max_pm: int = 0
var _started: bool = false
var _hp_flash: float = 0.0
## Tiempo restante de la animación de cada pip (1 → 0) y su sentido:
## +1 = se acaba de recuperar, -1 = se acaba de gastar.
var _pip_t: Dictionary = {&"pa": [], &"pm": []}
var _pip_dir: Dictionary = {&"pa": [], &"pm": []}
## Espera (s) antes de que empiece la animación de cada pip (cascada); -1 = ninguna.
## Mientras espera, el pip se ve como estaba antes del cambio.
var _pip_delay: Dictionary = {&"pa": [], &"pm": []}
var _trail_hp: float = 1.0
var _trail_wait: float = 0.0
var _trail_from: float = 1.0
var _trail_t: float = 0.0
var _num_shake: float = 0.0
## Las barritas de PA/PM se dibujan en una capa aparte que DuelUI pone ENCIMA del
## arco (ver overlay()): así se ven sobre los sectores altos del bloqueo.
var _overlay: Control
## Lienzo donde dibujan _outline y _segments: el propio HUD o la capa de encima.
var _cv: CanvasItem = self


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	set_process(false)


func _ready() -> void:
	resized.connect(queue_redraw)


## Capa de PA/PM, de pantalla completa. Quien la crea debe agregarla DESPUÉS del
## arco y atenuarla junto con el HUD. Se vuelve a dibujar cada vez que el HUD se dibuja.
func overlay() -> Control:
	if _overlay == null:
		_overlay = Control.new()
		_overlay.name = "HudBars"
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
		_overlay.draw.connect(_draw_overlay)
		draw.connect(_overlay.queue_redraw)
		resized.connect(_overlay.queue_redraw)
	return _overlay


func _draw_overlay() -> void:
	_cv = _overlay
	var g: Dictionary = _geo()
	var k: float = _scale()
	_segments(&"pa", COLOR_PA, g, k)
	_segments(&"pm", COLOR_PM, g, k)
	_cv = self


# --- Geometría compartida ----------------------------------------------------

func _scale() -> float:
	return ArcMenu.scale_for(size.x)


## Pivote local; coincide con ArcMenu.pivot().
func pivot() -> Vector2:
	return Vector2(0.0 if left_handed else size.x, size.y - BOTTOM_MARGIN)


## Radio exterior de la base (para las pruebas): lo que ocupa el HUD desde su pivote.
func dial_radius() -> float:
	return _full_r() * _scale()


## Radio exterior de la base (sin escalar).
func _full_r() -> float:
	return STRIP_R if strip else 462.0


## Geometría (radios sin escalar).
func _geo() -> Dictionary:
	return {"base": Vector2(170.0, _full_r()), "base_a": Vector2(179.0, 271.0),
			"hp": Vector2(184.0, 208.0), "seg": Vector2(344.0, 366.0),
			"num_size": 28}


func _pt(r: float, deg: float) -> Vector2:
	return ArcMenu.polar(pivot(), r, deg, left_handed)


## Sector anular (o de disco si r0 <= 0), r en px reales.
func _sector(r0: float, r1: float, a0: float, a1: float) -> PackedVector2Array:
	var pts: PackedVector2Array = PackedVector2Array()
	var steps: int = maxi(2, ceili(absf(a1 - a0) / STEP_DEG))
	for s: int in steps + 1:
		pts.append(_pt(r1, lerpf(a0, a1, float(s) / steps)))
	if r0 <= 0.5:
		pts.append(pivot())
	else:
		for s: int in steps + 1:
			pts.append(_pt(r0, lerpf(a1, a0, float(s) / steps)))
	return pts


func _seg_range(kind: StringName) -> Vector2:
	return PA_A if kind == &"pa" else PM_A


## Ángulos (a0, a1) del segmento i de `kind`, ya con el hueco entre segmentos.
func _seg_angles(kind: StringName, i: int) -> Vector2:
	var rng: Vector2 = _seg_range(kind)
	var n: int = maxi(pip_count(kind), 1)
	var step: float = (rng.y - rng.x) / n
	return Vector2(rng.x + i * step + SEG_GAP_DEG * 0.5, rng.x + (i + 1) * step - SEG_GAP_DEG * 0.5)


## Para las pruebas: rectángulo global que envuelve al segmento i de `kind`.
func segment_rect_global(kind: StringName, i: int) -> Rect2:
	var g: Dictionary = _geo()
	var k: float = _scale()
	var seg: Vector2 = g.seg
	var a: Vector2 = _seg_angles(kind, i)
	var pts: PackedVector2Array = _sector(seg.x * k, seg.y * k, a.x, a.y)
	var xf: Transform2D = get_global_transform()
	var r: Rect2 = Rect2(xf * pts[0], Vector2.ZERO)
	for q: Vector2 in pts:
		r = r.expand(xf * q)
	return r


# --- Datos -------------------------------------------------------------------

func set_stats(hp: int, max_hp: int, pa: int, max_pa: int, pm: int, max_pm: int) -> void:
	if _started:
		if hp < _hp:
			_hp_flash = 1.0
			_num_shake = 1.0
			if _trail_hp < _hp:
				_trail_hp = float(_hp)
			_trail_wait = TRAIL_HOLD
			_trail_t = 0.0
		elif _trail_hp < hp:
			_trail_hp = float(hp)
		_note_change(&"pa", _pa, pa, max_pa)
		_note_change(&"pm", _pm, pm, max_pm)
	else:
		_pip_t[&"pa"] = _zeros(max_pa)
		_pip_dir[&"pa"] = _zeros(max_pa)
		_pip_t[&"pm"] = _zeros(max_pm)
		_pip_dir[&"pm"] = _zeros(max_pm)
		_pip_delay[&"pa"] = _zeros(max_pa, -1.0)
		_pip_delay[&"pm"] = _zeros(max_pm, -1.0)
		_trail_hp = float(hp)
	_started = true
	_hp = hp
	_max_hp = maxi(max_hp, 1)
	_trail_hp = clampf(_trail_hp, float(_hp), float(_max_hp))
	_pa = pa
	_max_pa = max_pa
	_pm = pm
	_max_pm = max_pm
	_wake()
	queue_redraw()


## Para las pruebas: cuántos segmentos hay de "pa" o "pm" y cuántos están encendidos.
func pip_count(kind: StringName) -> int:
	return _max_pa if kind == &"pa" else _max_pm


func lit_count(kind: StringName) -> int:
	return clampi(_pa if kind == &"pa" else _pm, 0, pip_count(kind))


func hp_value() -> int:
	return _hp


## Hasta dónde llega la estela blanca (en PV). Igual a hp_value() cuando no hay estela.
func trail_value() -> float:
	return _trail_hp


func _zeros(n: int, value: float = 0.0) -> Array:
	var a: Array = []
	a.resize(maxi(n, 0))
	a.fill(value)
	return a


## Marca qué segmentos cambiaron y los pone en cascada (PIP_STEP entre cada uno):
## al gastar se apagan desde el último encendido; al recuperar se encienden
## desde el primero apagado.
func _note_change(kind: StringName, before: int, after: int, new_max: int) -> void:
	var t: Array = _pip_t[kind]
	var dir: Array = _pip_dir[kind]
	var delay: Array = _pip_delay[kind]
	while t.size() < new_max:
		t.append(0.0)
		dir.append(0.0)
		delay.append(-1.0)
	while t.size() > new_max:
		t.pop_back()
		dir.pop_back()
		delay.pop_back()
	var lo: int = clampi(mini(before, after), 0, new_max)
	var hi: int = clampi(maxi(before, after), 0, new_max)
	var spend: bool = after < before
	for k: int in hi - lo:
		var i: int = hi - 1 - k if spend else lo + k
		dir[i] = -1.0 if spend else 1.0
		if k == 0:
			t[i] = 1.0
			delay[i] = -1.0
		else:
			t[i] = 0.0
			delay[i] = PIP_STEP * k


func _wake() -> void:
	if not is_processing():
		set_process(true)


## Para las pruebas: ¿queda algún segmento animándose o esperando su turno?
func pips_busy() -> bool:
	for kind: StringName in [&"pa", &"pm"]:
		for i: int in (_pip_t[kind] as Array).size():
			if float(_pip_t[kind][i]) > 0.0 or float(_pip_delay[kind][i]) > 0.0:
				return true
	return false


func _process(delta: float) -> void:
	var busy: bool = false
	if _hp_flash > 0.0:
		_hp_flash = maxf(_hp_flash - delta / HP_FLASH_TIME, 0.0)
		busy = busy or _hp_flash > 0.0
	if _num_shake > 0.0:
		_num_shake = maxf(_num_shake - delta / NUM_SHAKE_TIME, 0.0)
		busy = busy or _num_shake > 0.0
	if _trail_hp > float(_hp):
		busy = true
		if _trail_wait > 0.0:
			_trail_wait -= delta
			if _trail_wait <= 0.0:
				_trail_from = _trail_hp
				_trail_t = 0.0
		else:
			_trail_t += delta / TRAIL_SHRINK
			_trail_hp = lerpf(_trail_from, float(_hp), clampf(_trail_t, 0.0, 1.0))
			if _trail_t >= 1.0:
				_trail_hp = float(_hp)
	for kind: StringName in [&"pa", &"pm"]:
		var t: Array = _pip_t[kind]
		var delay: Array = _pip_delay[kind]
		for i: int in t.size():
			if float(delay[i]) > 0.0:
				delay[i] = float(delay[i]) - delta
				busy = true
				if float(delay[i]) <= 0.0:
					delay[i] = -1.0
					t[i] = 1.0
			elif t[i] > 0.0:
				t[i] = maxf(t[i] - delta / PIP_ANIM_TIME, 0.0)
				busy = busy or t[i] > 0.0
	queue_redraw()
	if not busy:
		set_process(false)


# --- Dibujo ------------------------------------------------------------------

func _draw() -> void:
	var g: Dictionary = _geo()
	var k: float = _scale()
	var base: Vector2 = g.base
	var base_a: Vector2 = g.base_a
	# Sombra suave (polígonos un poco más grandes, cada vez más tenues) y base de piedra.
	for j: int in 3:
		var grow: float = 18.0 - 6.0 * j
		var sh: PackedVector2Array = _sector(maxf(base.x * k - grow, 0.0), base.y * k + grow, base_a.x - 1.0, base_a.y + 1.0)
		draw_colored_polygon(sh, Color(0, 0, 0, 0.1 + 0.05 * j))
	var stone: PackedVector2Array = _sector(base.x * k, base.y * k, base_a.x, base_a.y)
	draw_colored_polygon(stone, COLOR_STONE)
	_outline(stone, CombatStyle.OUTLINE, 3.0)
	# PV: fondo oscuro y relleno proporcional.
	var hp: Vector2 = g.hp
	var back: PackedVector2Array = _sector(hp.x * k, hp.y * k, HP_A.x, HP_A.y)
	draw_colored_polygon(back, COLOR_HP.darkened(0.72))
	var frac: float = clampf(float(_hp) / float(_max_hp), 0.0, 1.0)
	var trail: float = clampf(_trail_hp / float(_max_hp), 0.0, 1.0)
	if trail > frac:
		var a0: float = HP_A.x + (HP_A.y - HP_A.x) * frac
		draw_colored_polygon(_sector(hp.x * k, hp.y * k, a0, HP_A.x + (HP_A.y - HP_A.x) * trail), Color(1, 1, 1, 0.92))
	if frac > 0.0:
		var fill: PackedVector2Array = _sector(hp.x * k, hp.y * k, HP_A.x, HP_A.x + (HP_A.y - HP_A.x) * frac)
		draw_colored_polygon(fill, COLOR_HP.lerp(Color.WHITE, _hp_flash))
		_outline(fill, CombatStyle.OUTLINE, 3.0)
	_outline(back, CombatStyle.OUTLINE, 3.0)
	_draw_number(g, k)
	if _overlay == null:
		_segments(&"pa", COLOR_PA, g, k)
		_segments(&"pm", COLOR_PM, g, k)


func _outline(pts: PackedVector2Array, color: Color, w: float) -> void:
	var o: PackedVector2Array = pts.duplicate()
	o.append(pts[0])
	_cv.draw_polyline(o, color, w, true)


## Rectángulo (local) del número de PV, recto (sin girar): entre el botón
## central (r 118) y la barra de PV (r 184), cerca de la base.
func number_rect() -> Rect2:
	var g: Dictionary = _geo()
	var k: float = _scale()
	var fs: int = g.num_size
	var font: Font = CombatStyle.title_font()
	var w: float = font.get_string_size(str(_hp), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var h: float = font.get_height(fs)
	var c: Vector2 = pivot() + Vector2(NUM_OFFSET.x * k * (-1.0 if left_handed else 1.0), NUM_OFFSET.y * k)
	return Rect2(c - Vector2(w, h) * 0.5, Vector2(w, h))


## Número de PV, horizontal (nunca girado).
func _draw_number(g: Dictionary, _k: float) -> void:
	var font: Font = CombatStyle.title_font()
	var fs: int = g.num_size
	var r: Rect2 = number_rect()
	var at: Vector2 = Vector2(r.position.x, r.position.y + font.get_ascent(fs))
	if _num_shake > 0.0:
		at += Vector2(sin(_num_shake * 47.0) * 4.0, cos(_num_shake * 39.0) * 2.5) * _num_shake
	var text: String = str(_hp)
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, CombatStyle.OUTLINE)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


func _segments(kind: StringName, color: Color, g: Dictionary, k: float) -> void:
	var seg: Vector2 = g.seg
	var t: Array = _pip_t[kind]
	var dir: Array = _pip_dir[kind]
	var delay: Array = _pip_delay[kind]
	var lit: int = lit_count(kind)
	for i: int in pip_count(kind):
		var a: Vector2 = _seg_angles(kind, i)
		var anim: float = t[i] if i < t.size() else 0.0
		var d: float = dir[i] if i < dir.size() else 0.0
		var waiting: bool = i < delay.size() and float(delay[i]) > 0.0
		var on: bool = i < lit
		var fill: Color = color if on else COLOR_OFF
		var grow: float = 0.0
		var halo: float = 0.0
		if waiting:
			# Espera su turno en la cascada: se ve como antes del cambio.
			on = d < 0.0
			fill = color if on else COLOR_OFF
		elif anim > 0.0:
			if d < 0.0:
				# Gastado: destello blanco que se apaga hacia el color de apagado.
				on = true
				grow = 5.0 * anim
				fill = Color.WHITE.lerp(COLOR_OFF, 1.0 - anim)
			else:
				# Recuperado: se enciende y el brillo crece y se va.
				on = true
				var p: float = 1.0 - anim
				grow = 3.5 * sin(p * PI)
				halo = sin(p * PI)
				fill = COLOR_OFF.lerp(color, p).lerp(Color.WHITE, 0.35 * halo)
		var r0: float = seg.x * k - grow
		var r1: float = seg.y * k + grow
		if halo > 0.0:
			var gl: PackedVector2Array = _sector(r0 - 6.0 * halo, r1 + 6.0 * halo, a.x - 0.8 * halo, a.y + 0.8 * halo)
			_cv.draw_colored_polygon(gl, Color(color.lightened(0.5), 0.45 * halo))
		var pts: PackedVector2Array = _sector(r0, r1, a.x, a.y)
		_cv.draw_colored_polygon(pts, fill)
		_outline(pts, CombatStyle.OUTLINE, 2.0)
		if on and not (anim > 0.0 and d < 0.0):
			var hl: PackedVector2Array = PackedVector2Array()
			for s: int in 7:
				hl.append(_pt(r1 - 3.0, lerpf(a.x + 0.4, a.y - 0.4, float(s) / 6.0)))
			_cv.draw_polyline(hl, color.lightened(0.45), 3.0, true)
