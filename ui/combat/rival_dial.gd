class_name RivalDial
extends Control
## Zona del rival en combate: un "dial espejo" del dial del jugador. Cuarto de
## disco en la esquina SUPERIOR contraria a la mano, abierto hacia el centro:
## base de piedra, vida del rival en curva, gema de su piedra, su nombre
## siguiendo la curva y, debajo, su estado y la lectura de la piedra.
## Dibujado por código, a pantalla completa, sin recibir toques.
##
## Ángulos propios del dial: 0 = a lo largo de la orilla de arriba (hacia el
## centro), 90 = pegado a la pared. En zurdo todo se espeja en horizontal.

## Margen superior al pivote (DuelUI ya está dentro de la zona segura).
const TOP_MARGIN: float = 8.0
const BASE_R: float = 236.0
## Barra de postura: aro delgado pegado por fuera de la base (r 240-252, con su
## borde llega a ~254). POST_PAD es lo que la base "crece" por ella: el estado, la
## lectura de la piedra y el globo se corren esa distancia.
const POST_R0: float = 240.0
const POST_R1: float = 252.0
const POST_PAD: float = 20.0
const POST_A0: float = 2.0
const POST_A1: float = 88.0
const POST_SHARDS: int = 9
const POST_BREAK_TIME: float = 0.35
const POST_RECOVER_TIME: float = 0.4
const SHAKE_DIAL_TIME: float = 0.22
const HP_R0: float = 176.0
const HP_R1: float = 204.0
const HP_A0: float = 2.0
const HP_A1: float = 88.0
const GEM_R: float = 88.0
const GEM_SIZE: float = 24.0
const MID_A: float = 45.0
## Arco disponible para el nombre y radios de sus renglones.
const NAME_ARC_DEG: float = 84.0
const NAME_R_ONE: float = 140.0
const NAME_R_TWO: Vector2 = Vector2(132.0, 158.0)
const NAME_SIZE_MAX: int = 24
const NAME_SIZE_MIN: int = 16
const STEP_DEG: float = 3.0
const HP_FLASH_TIME: float = 0.35
## Estela de la vida perdida: se queda en blanco y luego se encoge al valor nuevo.
const TRAIL_HOLD: float = 0.35
const TRAIL_SHRINK: float = 0.3
## Espacio entre la base y el globo de diálogo (para DuelUI).
const BUBBLE_GAP: float = 72.0
## Lectura de la piedra: tamaño, separación de la base y margen a la orilla.
const READING_SIZE: int = 20
const READING_GAP: float = 12.0
const READING_MARGIN: float = 16.0

const COLOR_HP: Color = Color8(196, 40, 44)
const COLOR_STONE: Color = Color8(22, 17, 28, 230)
## Color de la gema del rival (más adelante, uno por rival).
const GEM_COLOR: Color = Color8(110, 200, 190)
const COLOR_STATUS: Color = Color(1, 0.85, 0.3)
const COLOR_POSTURE: Color = Color8(225, 205, 150)
const COLOR_POSTURE_BACK: Color = Color8(66, 56, 44, 235)
## Pedazos de la barra rota: hueso apagado y ceniza, con filo dorado (no rojo: la vida ya lo es).
const SHARD_COLORS: Array[Color] = [Color8(150, 146, 138), Color8(176, 166, 144)]
const SHARD_EDGE: Color = Color8(232, 190, 80)

var left_handed: bool = false:
	set(value):
		left_handed = value
		queue_redraw()
var gem_color: Color = GEM_COLOR:
	set(value):
		gem_color = value
		queue_redraw()
var status_text: String = "":
	set(value):
		status_text = value
		queue_redraw()
## Líneas de lectura de la piedra (cada una empieza con "◆").
var reading_text: String = "":
	set(value):
		reading_text = value
		queue_redraw()

var _name: String = ""
var _lines: PackedStringArray = PackedStringArray()
var _name_size: int = NAME_SIZE_MAX
var _hp: int = 1
var _max_hp: int = 1
var _started: bool = false
var _hp_flash: float = 0.0
## Estela: PV (en unidades de vida) hasta donde llega lo recién perdido.
var _trail_hp: float = 1.0
var _trail_wait: float = 0.0
var _trail_from: float = 1.0
var _trail_t: float = 0.0
## Postura (ver set_posture / break_posture / recover_posture).
var _post_on: bool = false
var _post: float = 0.0
var _post_max: float = 1.0
var _post_trail: float = 0.0
var _post_wait: float = 0.0
var _post_from: float = 0.0
var _post_t: float = 0.0
var _broken: bool = false
## 0 = pedazos en su sitio, 1 = dispersos del todo.
var _spread: float = 0.0
## 0..1 mientras la barra se recompone (-1 = no).
var _rec: float = -1.0
var _shards: Array[Dictionary] = []
var _post_tween: Tween
var _dial_tween: Tween


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	set_process(false)


func _ready() -> void:
	resized.connect(_on_resized)


func _on_resized() -> void:
	_fit_name()
	queue_redraw()


# --- Geometría ---------------------------------------------------------------

func _scale() -> float:
	return ArcMenu.scale_for(size.x)


func pivot() -> Vector2:
	return Vector2(size.x if left_handed else 0.0, TOP_MARGIN)


## Radio exterior de la base, en px reales.
func dial_radius() -> float:
	return BASE_R * _scale()


## Y (local) donde puede empezar el globo de diálogo: justo bajo el dial y su texto.
func bubble_top() -> float:
	return pivot().y + (BASE_R + POST_PAD + BUBBLE_GAP) * _scale()


func _pt(r: float, deg: float) -> Vector2:
	return ArcMenu.polar(pivot(), r, deg, left_handed)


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


# --- Datos -------------------------------------------------------------------

func set_rival(rival_name: String, hp: int, max_hp: int) -> void:
	var same: bool = rival_name == _name
	if _started and same and hp < _hp:
		_hp_flash = 1.0
		if _trail_hp < _hp:
			_trail_hp = float(_hp)  # un golpe nuevo con la estela a medias: parte de la vida anterior
		_trail_wait = TRAIL_HOLD
		_trail_t = 0.0
		set_process(true)
	elif _trail_hp < hp or not same or not _started:
		_trail_hp = float(hp)
	_started = true
	_hp = hp
	_max_hp = maxi(max_hp, 1)
	_trail_hp = clampf(_trail_hp, float(_hp), float(_max_hp))
	if rival_name != _name:
		_name = rival_name
		_fit_name()
	queue_redraw()


func hp_value() -> int:
	return _hp


func max_hp_value() -> int:
	return _max_hp


## Hasta dónde llega la estela blanca (en PV). Igual a hp_value() cuando no hay estela.
func trail_value() -> float:
	return _trail_hp


## Renglones del nombre ya ajustados (mayúsculas, quizá recortados con "…").
func name_lines() -> PackedStringArray:
	return _lines


func name_font_size() -> int:
	return _name_size


func _process(delta: float) -> void:
	_hp_flash = maxf(_hp_flash - delta / HP_FLASH_TIME, 0.0)
	if _trail_hp > float(_hp):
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
	if _post_trail > _post:
		if _post_wait > 0.0:
			_post_wait -= delta
			if _post_wait <= 0.0:
				_post_from = _post_trail
				_post_t = 0.0
		else:
			_post_t += delta / TRAIL_SHRINK
			_post_trail = lerpf(_post_from, _post, clampf(_post_t, 0.0, 1.0))
			if _post_t >= 1.0:
				_post_trail = _post
	queue_redraw()
	if _hp_flash <= 0.0 and _trail_hp <= float(_hp) and _post_trail <= _post:
		set_process(false)


# --- Postura -----------------------------------------------------------------

## Valor de la postura (0..max). La barra se vacía como la vida: anclada abajo,
## con una estela corta. Con la guardia rota no cambia nada hasta recover_posture.
func set_posture(value: float, max_value: float) -> void:
	var m: float = maxf(max_value, 0.001)
	var v: float = clampf(value, 0.0, m)
	if _post_on and not _broken and v < _post:
		if _post_trail < _post:
			_post_trail = _post
		_post_wait = TRAIL_HOLD
		_post_t = 0.0
		set_process(true)
	elif not _post_on or _post_trail < v:
		_post_trail = v
	_post_on = true
	_post = v
	_post_max = m
	_post_trail = clampf(_post_trail, _post, _post_max)
	queue_redraw()


func posture_value() -> float:
	return _post


func posture_max() -> float:
	return _post_max


func posture_visible() -> bool:
	return _post_on


func posture_trail() -> float:
	return _post_trail


func posture_broken() -> bool:
	return _broken


## 0 = pedazos en su sitio, 1 = dispersos del todo (para las pruebas).
func posture_spread() -> float:
	return _spread


func posture_recovering() -> bool:
	return _rec >= 0.0


func shard_count() -> int:
	return _shards.size()


## Contorno (local) del aro completo, con su borde: la zona que ocupa la barra.
func posture_outline() -> PackedVector2Array:
	var k: float = _scale()
	return _sector(POST_R0 * k - 1.5, POST_R1 * k + 1.5, POST_A0, POST_A1)


func _kill_post_tween() -> void:
	if _post_tween:
		_post_tween.kill()
		_post_tween = null


## La guardia se rompe: la barra salta en pedazos y queda rota hasta recover_posture.
func break_posture() -> void:
	_post_on = true
	_kill_post_tween()
	_broken = true
	_rec = -1.0
	_post = 0.0
	_post_trail = 0.0
	_make_shards()
	shake_dial(7.0)
	if is_inside_tree():
		_spread = 0.0
		_post_tween = create_tween()
		_post_tween.tween_method(_set_spread, 0.0, 1.0, POST_BREAK_TIME).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_spread = 1.0
	queue_redraw()


## Los pedazos se recomponen y la barra se llena de nuevo, con un brillo.
func recover_posture() -> void:
	_post_on = true
	_kill_post_tween()
	if not _broken:
		_post = _post_max
		_post_trail = _post_max
		queue_redraw()
		return
	_rec = 0.0
	if is_inside_tree():
		_post_tween = create_tween()
		_post_tween.tween_method(_set_recover, 0.0, 1.0, POST_RECOVER_TIME)
		_post_tween.tween_callback(_finish_recover)
	else:
		_finish_recover()


func _set_spread(v: float) -> void:
	_spread = v
	queue_redraw()


func _set_recover(v: float) -> void:
	_rec = v
	queue_redraw()


func _finish_recover() -> void:
	_broken = false
	_rec = -1.0
	_spread = 0.0
	_post = _post_max
	_post_trail = _post_max
	queue_redraw()


## Cada pedazo sale con un desplazamiento y un giro propios (semilla fija: se ve igual siempre).
func _make_shards() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	_shards.clear()
	for i: int in POST_SHARDS:
		_shards.append({
			"radial": rng.randf_range(-8.0, 6.0),
			"slide": rng.randf_range(-10.0, 10.0),
			"rot": rng.randf_range(-0.5, 0.5),
		})


## Sacudida corta del dial (no mueve el resto de la pantalla).
func shake_dial(amp: float) -> void:
	if _dial_tween:
		_dial_tween.kill()
	position = Vector2.ZERO
	if not is_inside_tree():
		return
	_dial_tween = create_tween()
	_dial_tween.tween_method(_shake_dial_step.bind(amp), 0.0, 1.0, SHAKE_DIAL_TIME)
	_dial_tween.tween_callback(func() -> void: position = Vector2.ZERO)


func _shake_dial_step(u: float, amp: float) -> void:
	var t: float = u * 28.0
	position = Vector2(sin(t * 1.7), cos(t * 2.3)) * amp * (1.0 - u) * _scale()


func _draw_posture(k: float) -> void:
	if not _post_on:
		return
	var back: PackedVector2Array = _sector(POST_R0 * k, POST_R1 * k, POST_A0, POST_A1)
	draw_colored_polygon(back, COLOR_POSTURE_BACK)
	if _broken:
		_draw_shards(k)
	else:
		var frac: float = clampf(_post / _post_max, 0.0, 1.0)
		var trail: float = clampf(_post_trail / _post_max, 0.0, 1.0)
		var span: float = POST_A1 - POST_A0
		if trail > frac:
			draw_colored_polygon(_sector(POST_R0 * k, POST_R1 * k, POST_A1 - span * trail, POST_A1 - span * frac), Color(1, 1, 1, 0.92))
		if frac > 0.0:
			var fill: PackedVector2Array = _sector(POST_R0 * k, POST_R1 * k, POST_A1 - span * frac, POST_A1)
			draw_colored_polygon(fill, COLOR_POSTURE)
			_outline(fill, CombatStyle.OUTLINE, 2.0)
	_outline(back, CombatStyle.OUTLINE, 3.0)
	if _rec >= 0.0:
		var glow: float = sin(PI * clampf(_rec, 0.0, 1.0))
		draw_colored_polygon(_sector(POST_R0 * k - 1.5, POST_R1 * k + 1.5, POST_A0, POST_A1), Color(1.0, 0.95, 0.7, 0.85 * glow))


func _draw_shards(k: float) -> void:
	# Dispersión: el salto (con rebote) o, al recomponerse, de vuelta a su sitio.
	var e: float = _spread
	if _rec >= 0.0:
		var q: float = 1.0 - clampf(_rec, 0.0, 1.0)
		e = q * q
	var span: float = POST_A1 - POST_A0
	var gap: float = 1.2
	for i: int in mini(_shards.size(), POST_SHARDS):
		var a0: float = POST_A0 + span * float(i) / POST_SHARDS + gap * 0.5
		var a1: float = POST_A0 + span * float(i + 1) / POST_SHARDS - gap * 0.5
		var pts: PackedVector2Array = _sector(POST_R0 * k, POST_R1 * k, a0, a1)
		var mid: Vector2 = _pt((POST_R0 + POST_R1) * 0.5 * k, (a0 + a1) * 0.5)
		var radial: Vector2 = (mid - pivot()).normalized()
		var tangent: Vector2 = Vector2(-radial.y, radial.x)
		var sh: Dictionary = _shards[i]
		var off: Vector2 = (radial * float(sh.radial) + tangent * float(sh.slide)) * k * e
		var rot: float = float(sh.rot) * e
		var moved: PackedVector2Array = PackedVector2Array()
		for p: Vector2 in pts:
			moved.append(mid + (p - mid).rotated(rot) + off)
		var col: Color = SHARD_COLORS[i % 2]
		if _rec >= 0.0:
			col = col.lerp(COLOR_POSTURE, clampf(_rec, 0.0, 1.0))
		draw_colored_polygon(moved, col)
		_outline(moved, CombatStyle.OUTLINE, 3.5)
		_outline(moved, SHARD_EDGE, 1.8)


# --- Ajuste del nombre -------------------------------------------------------

func _text_w(text: String, fs: int) -> float:
	return CombatStyle.title_font().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


## Largo de arco disponible a un radio (sin escalar) para el escalado actual.
func _arc_len(r: float) -> float:
	return deg_to_rad(NAME_ARC_DEG) * r * _scale()


## Parte las palabras en dos renglones lo más balanceados posible (según el
## ancho relativo a cada arco).
func _best_split(words: PackedStringArray, fs: int) -> PackedStringArray:
	var best: PackedStringArray = PackedStringArray()
	var best_score: float = INF
	for cut: int in range(1, words.size()):
		var l1: String = " ".join(words.slice(0, cut))
		var l2: String = " ".join(words.slice(cut))
		var score: float = maxf(_text_w(l1, fs) / _arc_len(NAME_R_TWO.x), _text_w(l2, fs) / _arc_len(NAME_R_TWO.y))
		if score < best_score:
			best_score = score
			best = PackedStringArray([l1, l2])
	return best


## Recorta con "…" hasta que quepa en `max_w`.
func _trim(text: String, fs: int, max_w: float) -> String:
	if _text_w(text, fs) <= max_w:
		return text
	var t: String = text
	while t.length() > 1 and _text_w(t + "…", fs) > max_w:
		t = t.substr(0, t.length() - 1)
	return t.strip_edges() + "…"


func _fit_name() -> void:
	var text: String = _name.strip_edges().to_upper()
	_lines = PackedStringArray([text])
	_name_size = NAME_SIZE_MAX
	if text.is_empty():
		return
	# (a) Un renglón, bajando el tamaño.
	for fs: int in range(NAME_SIZE_MAX, NAME_SIZE_MIN - 1, -1):
		if _text_w(text, fs) <= _arc_len(NAME_R_ONE):
			_name_size = fs
			return
	var words: PackedStringArray = text.split(" ", false)
	if words.size() >= 2:
		# (b) Dos renglones concéntricos, el mayor tamaño que quepa.
		for fs: int in range(NAME_SIZE_MAX, NAME_SIZE_MIN - 1, -1):
			var two: PackedStringArray = _best_split(words, fs)
			if _text_w(two[0], fs) <= _arc_len(NAME_R_TWO.x) and _text_w(two[1], fs) <= _arc_len(NAME_R_TWO.y):
				_lines = two
				_name_size = fs
				return
		# (c) Aún no cabe: tamaño mínimo y recorte con "…".
		_name_size = NAME_SIZE_MIN
		var cut: PackedStringArray = _best_split(words, _name_size)
		_lines = PackedStringArray([
			_trim(cut[0], _name_size, _arc_len(NAME_R_TWO.x)),
			_trim(cut[1], _name_size, _arc_len(NAME_R_TWO.y))])
		return
	_name_size = NAME_SIZE_MIN
	_lines = PackedStringArray([_trim(text, _name_size, _arc_len(NAME_R_ONE))])


# --- Dibujo ------------------------------------------------------------------

func _draw() -> void:
	var k: float = _scale()
	# Sombra suave y base de piedra (mismo estilo que la del jugador).
	for j: int in 3:
		var grow: float = 18.0 - 6.0 * j
		var sh: PackedVector2Array = _sector(0.0, BASE_R * k + grow, -1.0, 91.0)
		draw_colored_polygon(sh, Color(0, 0, 0, 0.1 + 0.05 * j))
	var stone: PackedVector2Array = _sector(0.0, BASE_R * k, 0.0, 90.0)
	draw_colored_polygon(stone, COLOR_STONE)
	_outline(stone, CombatStyle.OUTLINE, 3.0)
	# Vida: anclada al extremo de abajo (pegado a la pared); lo vacío crece desde arriba.
	var back: PackedVector2Array = _sector(HP_R0 * k, HP_R1 * k, HP_A0, HP_A1)
	draw_colored_polygon(back, COLOR_HP.darkened(0.72))
	var frac: float = clampf(float(_hp) / float(_max_hp), 0.0, 1.0)
	var trail: float = clampf(_trail_hp / float(_max_hp), 0.0, 1.0)
	if trail > frac:
		var span: float = HP_A1 - HP_A0
		draw_colored_polygon(_sector(HP_R0 * k, HP_R1 * k, HP_A1 - span * trail, HP_A1 - span * frac), Color(1, 1, 1, 0.92))
	if frac > 0.0:
		var fill: PackedVector2Array = _sector(HP_R0 * k, HP_R1 * k, HP_A1 - (HP_A1 - HP_A0) * frac, HP_A1)
		draw_colored_polygon(fill, COLOR_HP.lerp(Color.WHITE, _hp_flash))
		_outline(fill, CombatStyle.OUTLINE, 3.0)
	_outline(back, CombatStyle.OUTLINE, 3.0)
	_draw_posture(k)
	_draw_gem(k)
	_draw_name(k)
	_draw_notes(k)


func _outline(pts: PackedVector2Array, color: Color, w: float) -> void:
	var o: PackedVector2Array = pts.duplicate()
	o.append(pts[0])
	draw_polyline(o, color, w, true)


## Centro global de la gema del dial.
func gem_global() -> Vector2:
	return get_global_transform() * _pt(GEM_R * _scale(), MID_A)


func _draw_gem(k: float) -> void:
	var c: Vector2 = _pt(GEM_R * k, MID_A)
	var s: float = GEM_SIZE * k
	var body: PackedVector2Array = PackedVector2Array([
		c + Vector2(0, -s), c + Vector2(s * 0.8, 0), c + Vector2(0, s), c + Vector2(-s * 0.8, 0)])
	draw_colored_polygon(body, gem_color)
	_outline(body, CombatStyle.OUTLINE, 3.0)
	var shine: PackedVector2Array = PackedVector2Array([
		c + Vector2(0, -s * 0.6), c + Vector2(s * 0.35, 0), c + Vector2(0, -s * 0.1), c + Vector2(-s * 0.35, 0)])
	draw_colored_polygon(shine, gem_color.lightened(0.7))


func _draw_name(k: float) -> void:
	if _lines.is_empty() or _lines[0].is_empty():
		return
	if _lines.size() == 1:
		_draw_arc_text(_lines[0], NAME_R_ONE * k)
	else:
		_draw_arc_text(_lines[0], NAME_R_TWO.x * k)
		_draw_arc_text(_lines[1], NAME_R_TWO.y * k)


## Cada letra va colocada y girada a lo largo del arco de radio r, centrada en
## el ángulo medio; lee de izquierda a derecha (nunca de cabeza).
func _draw_arc_text(text: String, r: float) -> void:
	var font: Font = CombatStyle.title_font()
	var fs: int = _name_size
	var adv: Array[float] = []
	var total: float = 0.0
	for i: int in text.length():
		var w: float = font.get_string_size(text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		adv.append(w)
		total += w
	var total_deg: float = rad_to_deg(total / r)
	var walked: float = 0.0
	for i: int in text.length():
		var d: float = rad_to_deg((walked + adv[i] * 0.5) / r)
		walked += adv[i]
		var deg: float = MID_A + total_deg * 0.5 - d if not left_handed else MID_A - total_deg * 0.5 + d
		var rot: float = deg_to_rad(deg - 90.0) if not left_handed else deg_to_rad(90.0 - deg)
		if text[i] == " ":
			continue
		draw_set_transform_matrix(Transform2D(rot, _pt(r, deg)))
		var at: Vector2 = Vector2(-adv[i] * 0.5, fs * 0.35)
		draw_string_outline(font, at, text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, CombatStyle.OUTLINE)
		draw_string(font, at, text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## Estado bajo la base (alineado a su orilla) y lectura de la piedra a su lado.
func _draw_notes(k: float) -> void:
	var font: Font = get_theme_default_font()
	var w: float = minf(size.x * 0.45, 320.0)
	var x: float = 12.0 if not left_handed else size.x - 12.0 - w
	var align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT if not left_handed else HORIZONTAL_ALIGNMENT_RIGHT
	var y: float = pivot().y + (BASE_R + POST_PAD) * k + 26.0
	if not status_text.is_empty():
		draw_string_outline(font, Vector2(x, y), status_text, align, w, 24, 6, CombatStyle.OUTLINE)
		draw_string(font, Vector2(x, y), status_text, align, w, 24, COLOR_STATUS)
	var r: Rect2 = reading_rect()
	if r.size != Vector2.ZERO:
		var pos: Vector2 = Vector2(r.position.x, r.position.y + font.get_ascent(READING_SIZE))
		draw_multiline_string_outline(font, pos, reading_text, align, r.size.x, READING_SIZE, -1, 5, CombatStyle.OUTLINE)
		draw_multiline_string(font, pos, reading_text, align, r.size.x, READING_SIZE, -1, gem_color)


## Y (local) del eje del dial: la altura de la gema.
func axis_y() -> float:
	return _pt(GEM_R * _scale(), MID_A).y


## Rectángulo (local) de la lectura de la piedra: a la derecha de la base (zurdo:
## a la izquierda), con su centro vertical en el eje del dial. Vacío si no hay lectura.
func reading_rect() -> Rect2:
	if reading_text.is_empty():
		return Rect2()
	var font: Font = get_theme_default_font()
	var gap: float = (BASE_R + POST_PAD) * _scale() + READING_GAP
	var avail: float = size.x - gap - READING_MARGIN
	if avail < 40.0:
		return Rect2()
	var natural: Vector2 = font.get_multiline_string_size(reading_text, HORIZONTAL_ALIGNMENT_LEFT, -1, READING_SIZE)
	var ts: Vector2 = natural
	if natural.x > avail:
		ts = font.get_multiline_string_size(reading_text, HORIZONTAL_ALIGNMENT_LEFT, avail, READING_SIZE)
	var x: float = pivot().x + gap if not left_handed else pivot().x - gap - avail
	return Rect2(Vector2(x, axis_y() - ts.y * 0.5), Vector2(avail, ts.y))
