class_name DuelUI
extends Control
## Pantalla del duelo, pensada para UN pulgar en vertical:
##
##   ┌───────────────────┐
##   │◜LOBO◝ ¡aviso!     │  arriba: dial del rival (esquina contraria a la mano)
##   │ Cargando…         │  y el aviso de turno a su lado
##   │  ( "La última…" ) │  globo con lo que dice el rival
##   │   [→][←] COMBO x2 │  fila de casillas con el lado de cada golpe, sobre el rival
##   │                   │
##   │      ᚠ ᚢ ᚦ  (canción)│  fila de runas (solo al tocar una canción)
##   │              ◜◜◜◜ │  el arco de tu mano (menú, ataque, hechizos...)
##   │ PV/PA/PM  ◜◜◜◜◜◜ │  con tus PV/PA/PM integrados en su base
##   └───────────────────┘
##
## No conoce las reglas: muestra lo que Duel le pide y avisa con `event`
## qué tocaste ("signal up"). Los botones se crean por código, como un
## componente que hace `items.map(...)`. Todo lo que eliges va en el arco.

signal event(kind: StringName, value: int)

## Qué fila(s) de la cuadrícula se pueden tocar.
enum Rows { NONE, TOP, BOTTOM, BOTH }

## Menú del turno en arco alrededor de la base del pulgar (ver ArcMenu).
## Ángulos en grados desde el pivote (mano derecha): 180 = izquierda, 270 = arriba.
## Anillo 0 (interior) = lo más usado; anillo 1 (exterior) = lo menos usado.
const ARC: Array[Dictionary] = [
	{"text": "CUERPO A\nCUERPO", "color": CombatStyle.MELEE, "ring": 0, "a0": 182.0, "a1": 223.0},
	{"text": "HECHIZOS", "color": CombatStyle.SPELL, "ring": 0, "a0": 227.0, "a1": 268.0},
	{"text": "ITEMS", "color": CombatStyle.ITEMS, "ring": 1, "a0": 182.0, "a1": 223.0},
	{"text": "HUIR", "color": CombatStyle.FLEE, "ring": 1, "a0": 227.0, "a1": 268.0},
]
## Hechizos e items: rangos de 1 o 2 entradas por anillo (interior primero)
## y de 3 por anillo cuando son 5 o 6.
const LIST_SPANS_2: Array[Vector2] = [Vector2(182.0, 223.0), Vector2(227.0, 268.0)]
const LIST_SPAN_1: Vector2 = Vector2(182.0, 268.0)
## Cuadrícula en arco (atacar/bloquear/canción): rangos de cada dirección, de la
## orilla (abajo) hacia arriba en diestro: izq, centro, der.
const GRID_SPANS: Array[Vector2] = [Vector2(182.0, 208.0), Vector2(210.0, 238.0), Vector2(240.0, 268.0)]
const GRID_DIRS: Array[StringName] = [&"izq", &"centro", &"der"]
const BACK_SPAN: Vector2 = Vector2(180.0, 270.0)
const END_SPAN: Vector2 = Vector2(182.0, 268.0)
## Después de cambiar el arco, ignorar toques un instante: si no, el mismo
## pulgar que tocó "Hechizos" "toca" el sector nuevo que aparece debajo.
const SWAP_LOCK_MS: int = 150
const SONG_H: float = 70.0
const SONG_GAP: float = 6.0
## Habla del rival: `Nombre: "texto"`. Cualquier otra línea es narración.
const _SPEECH_RE: String = "^[^:\\n]+:\\s*[\"“«](.*)[\"”»]$"
const PROMPT_W: float = 440.0
const PROMPT_GAP: float = 12.0
const PROMPT_SIZE: int = 22
const PROMPT_EDGE: float = 8.0
## Renglones máximos del aviso: la caja crece hasta este tope (ver _layout_prompt).
const PROMPT_LINES: int = 3
## Radio exterior del bloqueo del turno del rival (ArcMenu.RING_OUT[4]).
const BLOCK_REACH: float = 500.0
## Números flotantes: tamaño del número y del resto del texto.
const FLOAT_NUM_SIZE: int = 44
const FLOAT_WORD_SIZE: int = 26
const FLOAT_TIME: float = 0.8
const FLOAT_RISE: float = 60.0
## Sacudida de pantalla: duración y amplitud (UI-units) al pegar / al ser golpeado.
const SHAKE_TIME: float = 0.15
const SHAKE_HIT: float = 6.0
const SHAKE_HURT: float = 9.0
## Metros que mueve h_offset/v_offset de la cámara 3D por cada px de sacudida.
const CAM_UNITS_PER_PX: float = 0.004
const _VIGNETTE: GDScript = preload("res://ui/combat/hit_vignette.gd")
const _TURN_BANNER: GDScript = preload("res://ui/combat/turn_banner.gd")
const _END_BANNER: GDScript = preload("res://ui/combat/end_banner.gd")
## Fundido del arco al salir un cartel final.
const ARC_FADE: float = 0.15
## Fundido del HUD (dial, PV, PA/PM, dial del rival, globo, aviso) al salir el cartel.
const HUD_FADE: float = 0.3
## QTE de bloqueo: tiempos de los efectos (s) y sacudida del arco (px).
const BLOCK_RETRY_LOCK_DEFAULT: float = 0.3
const PERFECT_TEXT_TIME: float = 0.6
const NORMAL_FLASH_TIME: float = 0.25
const FAIL_BLINK_TIME: float = 0.35
const ARC_SHAKE_PX: float = 6.0
const ARC_SHAKE_TIME: float = 0.2
const PERFECT_GOLD: Color = Color(1.0, 0.85, 0.3)
const NORMAL_FLASH: Color = Color(0.72, 0.86, 1.0)

## Ajustes de controles (vibración y sacudida). Duel los pasa a `start`, pero no
## a DuelUI: si nadie lo asigna, se busca en los padres (`_settings` de Duel).
var settings: ControlSettings

var left_handed: bool = false

var _rival_name: String = ""
var _root: VBoxContainer
var _SPEECH: RegEx = _make_speech_re()
var _dial: RivalDial
var _bubble: SpeechBubble
var _prompt: Label
var _hud: PlayerHud
var _song: SongDisplay
var _spell_fx: SpellFx
var _arc: ArcMenu
var _telegraph: TelegraphView
var _flash: ColorRect
var _vignette: Control
var _rival_hp: int = 0
var _rival_seen: bool = false
var _my_hp: int = 0
var _my_seen: bool = false
var _num_re: RegEx
var _shake_tween: Tween
var _shake_cam: Camera3D
var _shake_cam_base: Vector2 = Vector2.ZERO
var _shake_pos: Vector2 = Vector2.ZERO
var _shaking: bool = false
var _shake_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _turn_banner: Control
var _end_banner: Control
var _arc_fade: Tween
var _hud_fade: Tween
var _end_narr: String = ""
var _end_loot: String = ""
var _hud_bars: Control
## Hay un cartel final: la narración y el botín van dentro del cartel.
var _ending: bool = false
## Carga del sector de bloqueo: lado, inicio (µs, reloj real), aviso (s) y
## ventana perfecta (s). -1 = sin carga.
var _bc_side: int = -1
var _bc_start: int = 0
var _bc_windup: float = 0.0
var _bc_window: float = 0.0
## Toque rechazado: lado y fin (µs).
var _lock_side: int = -1
var _lock_end: int = 0
var _fx_tween: Tween
var _fx_label: Label
## De quién es el turno que ya se anunció: &"player", &"rival" o &"" (ninguno).
var _turn_owner: StringName = &""
var _pending_turn: StringName = &""
var _my_pa: int = 0
var _my_pm: int = 0
var _lock_until: int = 0
## Qué evento emite cada entrada de _arc ([kind, value]); vacío = menú principal.
var _grid_arc: bool = false
var _g_neutral: bool = false
var _arc_map: Array[Array] = []
var _g_rows: Rows = Rows.NONE
var _g_back: bool = false
var _g_end: bool = false
## La cuadrícula viene de show_grid (no de una lista de hechizos/items).
var _g_cells: bool = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = Theme.new()
	theme.default_font_size = 28
	_build()
	hide()
	visibility_changed.connect(_on_visibility_changed)


# --- API que usa Duel -------------------------------------------------------

func set_rival(rival_name: String, hp: int, max_hp: int) -> void:
	var hit: bool = _rival_seen and rival_name == _rival_name and hp < _rival_hp
	_rival_name = rival_name
	_rival_hp = hp
	_rival_seen = true
	_dial.set_rival(rival_name, hp, max_hp)
	if hit:
		shake(SHAKE_HIT)
		_pulse(0.4)


func set_stats(hp: int, max_hp: int, pa: int, max_pa: int, pm: int, max_pm: int) -> void:
	var hurt: bool = _my_seen and hp < _my_hp
	_my_hp = hp
	_my_seen = true
	_my_pa = pa
	_my_pm = pm
	_hud.set_stats(hp, max_hp, pa, max_pa, pm, max_pm)
	if hurt:
		_vignette.call("pulse")
		shake(SHAKE_HURT)
		_pulse(0.8)


## Para las pruebas: el HUD del jugador (integrado al arco).
func player_hud() -> PlayerHud:
	return _hud


## Estado del enemigo debajo de su barra (p. ej. "Cargando..."). "" = nada.
func status(text: String) -> void:
	_dial.status_text = text


## Separa tres cosas: la lectura de la piedra (líneas con "◆", al dial), el
## habla (una línea con la forma `Nombre: "texto"`, al globo, sin prefijo ni
## comillas) y la narración (todo lo demás: texto suelto en cursiva, sin globo,
## en el mismo lugar). Solo uno de los dos a la vez: manda el habla.
func say(text: String) -> void:
	var other: PackedStringArray = PackedStringArray()
	var reading: PackedStringArray = PackedStringArray()
	for line: String in text.split("\n"):
		var l: String = line.strip_edges()
		if l.begins_with("◆"):
			reading.append(l)
		elif not l.is_empty():
			other.append(l)
	var msg: String = "\n".join(other)
	var spoken: String = ""
	var narration: String = msg
	if _ending:
		_dial.reading_text = ""
		_bubble.say("")
		_bubble.narrate("")
		_end_banner.call("set_notes", msg, _end_loot)
		_end_narr = msg
		return
	var m: RegExMatch = _SPEECH.search(msg)
	if m:
		spoken = m.get_string(1).strip_edges()
		narration = ""
	_dial.reading_text = "\n".join(reading)
	_bubble.top_y = _dial.bubble_top()
	_bubble.say(spoken)
	_bubble.narrate(narration)
	_sync_row_top()


## El aviso va como una línea discreta justo encima del arco del jugador.
func prompt(text: String) -> void:
	if _ending:
		_end_loot = text
		_end_banner.call("set_notes", _end_narr, text)
		return
	_prompt.text = text
	_layout_prompt()


## Para las pruebas: el dial del rival y el texto del globo.
func rival_dial() -> RivalDial:
	return _dial


func speech_text() -> String:
	return _bubble.text()


func narration_text() -> String:
	return _bubble.narration()


## Para las pruebas: el globo/narración y el aviso.
func bubble() -> SpeechBubble:
	return _bubble


func prompt_label() -> Label:
	return _prompt


## Menú principal del turno: 4 sectores en arco alrededor de la base del pulgar
## (esquina inferior de tu mano). Los 2 más usados van en el anillo interior.
## flee_hint = qué tan fácil es huir según tu piedra ("fácil", "difícil"...).
func show_menu(flee_hint: String = "") -> void:
	_reset_arc()
	var entries: Array[Dictionary] = []
	for i: int in ARC.size():
		var e: Dictionary = ARC[i].duplicate()
		e.disabled = false
		if i == 3 and not flee_hint.is_empty():
			e.text = "HUIR\n(%s)" % flee_hint
		entries.append(e)
	# La franja "Terminar turno" (índice 4, no es un sector de ARC).
	entries.append({"text": "TERMINAR TURNO", "color": CombatStyle.NEUTRAL, "ring": 3,
			"a0": END_SPAN.x, "a1": END_SPAN.y, "disabled": false, "font_max": 18})
	_hud.strip = true
	_arc.left_handed = left_handed
	_arc.set_entries(entries, true)
	_arc.show()
	_layout_prompt()
	_announce_turn(&"player")


## Para las pruebas: punto global (centro) del sector `index` del menú en arco.
func menu_point(index: int) -> Vector2:
	return _arc.point_for(index)


## Para las pruebas: el menú en arco (visible solo con show_menu).
func arc_menu() -> ArcMenu:
	return _arc


## La cuadrícula de 6 celdas en el arco. Atacar/Bloquear con colores y flechas;
## con neutral = true (canciones) son 6 runas sobre piedra.
func show_grid(rows: Rows, back: bool, end: bool, neutral: bool = false) -> void:
	_reset_arc()
	_grid_arc = true
	_g_neutral = neutral
	_g_cells = true
	_g_rows = rows
	_g_back = back
	_g_end = end
	_hud.strip = end
	_build_grid_arc(true)
	_arc.show()
	_layout_prompt()
	if not neutral and rows == Rows.TOP and not back and not end:
		_announce_turn(&"rival")


func set_rows(rows: Rows) -> void:
	var was_block: bool = _block_layout()
	_g_rows = rows
	if not _grid_arc:
		return
	if _block_layout() != was_block:
		_build_grid_arc(false)
		_layout_prompt()
		return
	for cell: int in 6:
		var idx: int = _arc_map.find([&"cell", cell])
		if idx >= 0:
			_arc.set_entry_disabled(idx, not _row_on(rows, cell))


## Turno del rival (solo la fila de bloqueo, no canción, sin franja): los 3
## sectores de bloqueo van en el aro de afuera, más grueso (r 374-500); los de
## ataque se quedan en el aro de adentro, apagados.
func _block_layout() -> bool:
	return _grid_arc and _g_cells and not _g_neutral and _g_rows == Rows.TOP and not _g_end


func _row_on(rows: Rows, cell: int) -> bool:
	var top: bool = cell < 3
	return rows == Rows.BOTH or (rows == Rows.TOP and top) or (rows == Rows.BOTTOM and not top)


## Deja el arco listo para un menú nuevo: sin canción, sin franja, sin toques
## viejos (el mismo pulgar no "toca" el sector nuevo que aparece debajo).
func _reset_arc() -> void:
	_grid_arc = false
	_g_cells = false
	_g_neutral = false
	_arc_map.clear()
	_hud.strip = false
	_song.hide()
	_telegraph.hide_row()
	_end_arc_fade()
	_stop_charge()
	_unlock()
	_arc.set_selected(-1)
	_lock_until = Time.get_ticks_msec() + SWAP_LOCK_MS
	_arc.left_handed = left_handed


func _build_grid_arc(animate: bool) -> void:
	var entries: Array[Dictionary] = []
	_arc_map.clear()
	# En turno del rival el bloqueo va en el aro 4 (r 374-500) en vez del 1.
	var wide: bool = _block_layout()
	# En zurdo el arco se espeja: se invierte el orden para que "izq" siga a la izquierda.
	for ring: int in 2:
		for d: int in 3:
			var span: Vector2 = GRID_SPANS[2 - d if left_handed else d]
			var cell: int = d + (3 if ring == 0 else 0)
			var e: Dictionary = {"text": "", "ring": 4 if (wide and ring == 1) else ring,
					"a0": span.x, "a1": span.y,
					"disabled": not _row_on(_g_rows, cell)}
			if _g_neutral:
				e.color = CombatStyle.RUNE_STONE
				e.rune = cell
			else:
				e.color = CombatStyle.MELEE if ring == 0 else CombatStyle.BLOCK
				e.icon = &"sword" if ring == 0 else &"shield"
				e.arrow = GRID_DIRS[d]
			entries.append(e)
			_arc_map.append([&"cell", cell])
	if _g_back:
		entries.append({"text": "", "color": CombatStyle.FLEE, "ring": 2, "a0": BACK_SPAN.x,
				"a1": BACK_SPAN.y, "disabled": false, "icon": &"back"})
		_arc_map.append([&"back", 0])
	if _g_end:
		entries.append({"text": "TERMINAR TURNO", "color": CombatStyle.NEUTRAL, "ring": 3,
				"a0": END_SPAN.x, "a1": END_SPAN.y, "disabled": false, "font_max": 18})
		_arc_map.append([&"end", 0])
	_arc.set_entries(entries, animate)
	_update_pulse()


## spells: [{name, cost, ...}]. Los que no alcanzan de PM se ven apagados.
func show_spells(spells: Array, pm: int) -> void:
	var entries: Array[Dictionary] = []
	for s: Dictionary in spells:
		entries.append({"text": String(s.name).to_upper(), "hint": "%d PM" % int(s.cost),
				"color": CombatStyle.SPELL, "disabled": pm < int(s.cost)})
	_show_list(entries, &"spell")


## items: [{name, desc, count}]. Los que se acabaron se ven apagados.
func show_items(items: Array) -> void:
	var entries: Array[Dictionary] = []
	for it: Dictionary in items:
		entries.append({"text": String(it.name).to_upper(), "hint": "x%d · %s" % [int(it.count), it.desc],
				"color": CombatStyle.ITEMS, "disabled": int(it.count) <= 0})
	_show_list(entries, &"item")


## Reparte las entradas en el arco como el menú principal: hasta 2 por anillo
## (interior primero); con 5 o 6, 3 por anillo. Volver va al centro.
func _show_list(entries: Array[Dictionary], kind: StringName) -> void:
	_reset_arc()
	_grid_arc = true
	_g_back = true
	var n: int = mini(entries.size(), 6)
	var per: int = 3 if n > 4 else 2
	var ring0: int = mini(per, n)
	for i: int in n:
		var ring: int = 0 if i < ring0 else 1
		var in_ring: int = ring0 if ring == 0 else n - ring0
		var j: int = i if ring == 0 else i - ring0
		var span: Vector2
		if per == 3:
			span = GRID_SPANS[j]
		elif in_ring == 1:
			span = LIST_SPAN_1
		else:
			span = LIST_SPANS_2[j]
		var e: Dictionary = entries[i]
		e.ring = ring
		e.a0 = span.x
		e.a1 = span.y
		_arc_map.append([kind, i])
	entries.resize(n)
	entries.append({"text": "", "color": CombatStyle.FLEE, "ring": 2, "a0": BACK_SPAN.x,
			"a1": BACK_SPAN.y, "disabled": false, "icon": &"back"})
	_arc_map.append([&"back", 0])
	_arc.set_entries(entries, true)
	_arc.show()
	_layout_prompt()


func set_back_visible(on: bool) -> void:
	if _grid_arc and on != _g_back:
		_g_back = on
		_build_grid_arc(false)


## Muestra la canción (fila de runas sobre el aviso). Con pistas, el sector de
## la siguiente nota late en dorado.
func show_song(song: Array, done: int, hints: bool) -> void:
	_song.song = song
	_song.done = done
	_song.hints = hints
	_song.show()
	_song.queue_redraw()
	_layout_prompt()
	_update_pulse()


## Resultado de la canción: las runas vuelan al dial del rival (ok) o se
## rompen (no ok). `index` (el hechizo) se guarda por si acaso; no se dibuja.
func spell_result(index: int, ok: bool) -> void:
	var runes: Array = _song.song.duplicate()
	if runes.is_empty():
		runes = [0, 1, 2]
	var rects: Array[Rect2] = []
	var w: float = SongDisplay.row_width(runes.size())
	var x0: float = (_song.size.x - w) * 0.5
	var y0: float = (_song.size.y - SongDisplay.TILE) * 0.5
	var origin: Vector2 = _song.get_global_transform().origin
	for i: int in runes.size():
		rects.append(Rect2(origin + Vector2(x0 + i * (SongDisplay.TILE + SongDisplay.TILE_GAP), y0),
				Vector2(SongDisplay.TILE, SongDisplay.TILE)))
	if is_instance_valid(_spell_fx):
		_spell_fx.queue_free()
	var fx: SpellFx = SpellFx.new()
	fx.spell_index = index
	fx.travel = _spell_travel()
	add_child(fx)
	fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var d: RivalDial = rival_dial()
	var target: Vector2 = d.gem_global() if d != null else size * 0.5
	fx.start(runes, rects, ok, target, ArcMenu.scale_for(size.x))
	_spell_fx = fx
	hide_song()


## Duración del viaje: Duel.SPELL_TRAVEL si existe; si no, la del efecto.
func _spell_travel() -> float:
	var duel: Script = load("res://combat/duel.gd") as Script
	if duel != null:
		var c: Dictionary = duel.get_script_constant_map()
		if c.has("SPELL_TRAVEL"):
			return float(c["SPELL_TRAVEL"])
	return SpellFx.SPELL_TRAVEL


## Para las pruebas: la fila de casillas del aviso del rival.
func telegraph_view() -> TelegraphView:
	return _telegraph


## Para las pruebas: hay un efecto de hechizo en marcha.
func spell_fx_active() -> bool:
	return is_instance_valid(_spell_fx) and not _spell_fx.is_queued_for_deletion()


func hide_song() -> void:
	_song.hide()
	_arc.set_pulse(-1)


## Hace latir el sector de la siguiente nota (solo con runas y pistas).
func _update_pulse() -> void:
	var idx: int = -1
	if _g_neutral and _song.visible and _song.hints and _song.done < _song.song.size():
		idx = _arc_map.find([&"cell", int(_song.song[_song.done])])
	_arc.set_pulse(idx)


## Aviso del golpe: la casilla del golpe actual de la fila del centro se
## ilumina con la flecha del lado (no marca el tiempo: eso lo hace la carga del
## sector). Sin preview es una sola casilla. feint = flecha morada con "?": va a
## cambiar de lado.
func telegraph(side: int, windup: float, perfect_window: float, feint: bool = false) -> void:
	_sync_row_top()
	_telegraph.start(side, windup, perfect_window, feint)


## La finta cambia de lado.
func retarget(side: int) -> void:
	_telegraph.retarget(side)
	if _bc_side >= 0:
		_bc_side = side
		_push_charge()


## Antes de un combo: muestra la fila completa de casillas (1, 2, 3).
func preview(sides: Array[int]) -> void:
	_sync_row_top()
	_telegraph.preview(sides)


## Fin de un golpe (Duel lo llama en cada impacto): resuelve la casilla actual;
## la fila se oculta sola al terminar el último golpe (ver TelegraphView).
func clear_telegraph() -> void:
	_telegraph.stop()
	_stop_charge()


## La fila no debe pisar el globo ni la narración del rival (quedan arriba).
func _sync_row_top() -> void:
	var bottom: float = 0.0
	var box: Rect2 = _bubble.box_rect()
	if box.size != Vector2.ZERO:
		bottom = box.end.y + SpeechBubble.TAIL_H
	var narr: Rect2 = _bubble.narration_rect()
	if narr.size != Vector2.ZERO:
		bottom = maxf(bottom, narr.end.y)
	_telegraph.top_limit = bottom + 10.0 if bottom > 0.0 else 0.0


# --- QTE de bloqueo -----------------------------------------------------------

## Empieza a llenar el sector del lado mostrado, del borde interior al exterior,
## en `windup` s (reloj real, como el impacto). La franja dorada marca los
## últimos `perfect_window` s.
func block_telegraph(side: int, windup: float, perfect_window: float) -> void:
	_end_block_fx()
	_arc.set_selected(-1)
	_bc_side = side
	_bc_start = Time.get_ticks_usec()
	_bc_windup = maxf(windup, 0.01)
	_bc_window = clampf(perfect_window, 0.0, _bc_windup)
	_push_charge()
	set_process(true)


## Un toque en el bloqueo: aceptado = queda elegido; rechazado = el sector se
## oscurece con una X durante BLOCK_RETRY_LOCK.
func block_press(side: int, accepted: bool) -> void:
	var idx: int = _block_index(side)
	if accepted:
		_arc.set_selected(idx)
		return
	_lock_side = side
	_lock_end = Time.get_ticks_usec() + int(_retry_lock() * 1_000_000.0)
	_arc.set_locked(idx)
	set_process(true)


## Resultado del golpe: &"perfect", &"normal" o &"fail". Termina la carga.
func block_feedback(side: int, kind: StringName) -> void:
	_telegraph.note_result(kind)
	_stop_charge()
	_unlock()
	_arc.set_selected(-1)
	_end_block_fx()
	var idx: int = _block_index(side)
	_fx_tween = create_tween().set_ignore_time_scale(true)
	match kind:
		&"perfect":
			_arc.set_flash(0.9, idx, PERFECT_GOLD)
			_fx_tween.tween_method(_arc.set_flash.bind(idx, PERFECT_GOLD), 0.9, 0.0, PERFECT_TEXT_TIME) \
					.set_ease(Tween.EASE_OUT)
			_perfect_text(idx)
		&"normal":
			_arc.set_flash(0.85, idx, NORMAL_FLASH)
			_fx_tween.tween_method(_arc.set_flash.bind(idx, NORMAL_FLASH), 0.85, 0.0, NORMAL_FLASH_TIME)
		_:
			var red: Color = Color(0.95, 0.12, 0.1)
			_fx_tween.tween_method(_fail_blink.bind(idx, red), 0.0, 1.0, FAIL_BLINK_TIME)
			_fx_tween.parallel().tween_method(_arc_shake_step, 0.0, 1.0, ARC_SHAKE_TIME)
			shake(SHAKE_HIT)
	_fx_tween.chain().tween_callback(_end_block_fx)
	set_process(true)


## Para las pruebas: progreso de la carga (0..1; 0 si no hay).
func block_charge() -> float:
	if _bc_side < 0:
		return 0.0
	return clampf(float(Time.get_ticks_usec() - _bc_start) / 1_000_000.0 / _bc_windup, 0.0, 1.0)


## Para las pruebas: lado que se está cargando (-1 = ninguno).
func block_charge_side() -> int:
	return _bc_side


## Para las pruebas: el sector de ese lado está bloqueado por un toque rechazado.
func block_locked(side: int) -> bool:
	return _lock_side == side and Time.get_ticks_usec() < _lock_end


## Para las pruebas: hay un destello/texto/sacudida de block_feedback en marcha.
func block_fx_active() -> bool:
	return (_fx_tween != null and _fx_tween.is_valid()) or is_instance_valid(_fx_label)


func block_fx_label() -> Label:
	return _fx_label if is_instance_valid(_fx_label) else null


func _block_index(side: int) -> int:
	if not (_grid_arc and _arc.visible) or side < 0 or side > 2:
		return -1
	return _arc_map.find([&"cell", side])


func _push_charge() -> void:
	_arc.set_charge(_block_index(_bc_side), block_charge(), _bc_window / _bc_windup)


func _stop_charge() -> void:
	_bc_side = -1
	_arc.clear_charge()


func _unlock() -> void:
	_lock_side = -1
	_arc.set_locked(-1)


## Lee Duel.BLOCK_RETRY_LOCK si existe (como _spell_travel); si no, 0.3 s.
func _retry_lock() -> float:
	var duel: Script = load("res://combat/duel.gd") as Script
	if duel != null:
		var c: Dictionary = duel.get_script_constant_map()
		if c.has("BLOCK_RETRY_LOCK"):
			return float(c["BLOCK_RETRY_LOCK"])
	return BLOCK_RETRY_LOCK_DEFAULT


func _fail_blink(u: float, idx: int, color: Color) -> void:
	# Tres parpadeos que se apagan.
	_arc.set_flash(0.7 * (1.0 - u) * (0.5 + 0.5 * sin(u * TAU * 3.0 - PI * 0.5)), idx, color)


func _arc_shake_step(u: float) -> void:
	var off: Vector2 = Vector2(_shake_rng.randf_range(-1.0, 1.0), _shake_rng.randf_range(-1.0, 1.0)) \
			* ARC_SHAKE_PX * (1.0 - u)
	_arc.set_fx_offset(off if u < 1.0 else Vector2.ZERO)


## "¡PERFECTO!" grande y dorado con rebote, cerca del sector.
func _perfect_text(idx: int) -> void:
	var l: Label = Label.new()
	l.text = "¡PERFECTO!"
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", CombatStyle.title_font())
	l.add_theme_font_size_override("font_size", 56)
	l.add_theme_color_override("font_color", PERFECT_GOLD)
	l.add_theme_color_override("font_outline_color", CombatStyle.OUTLINE)
	l.add_theme_constant_override("outline_size", 12)
	add_child(l)
	var sz: Vector2 = l.get_minimum_size()
	l.size = sz
	var at: Vector2 = size * 0.5
	if idx >= 0:
		at = get_global_transform().affine_inverse() * _arc.point_for(idx)
	l.position = Vector2(clampf(at.x - sz.x * 0.5 - 90.0, 8.0, maxf(size.x - sz.x - 8.0, 8.0)), maxf(at.y - 150.0, 8.0))
	l.pivot_offset = sz * 0.5
	l.scale = Vector2(0.3, 0.3)
	_fx_label = l
	var tw: Tween = create_tween().set_ignore_time_scale(true)
	tw.tween_property(l, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(PERFECT_TEXT_TIME - 0.25 - 0.15)
	tw.tween_property(l, "modulate:a", 0.0, 0.15)
	tw.tween_callback(l.queue_free)


func _end_block_fx() -> void:
	if _fx_tween != null:
		_fx_tween.kill()
		_fx_tween = null
	_arc.set_flash(0.0, -1, Color.WHITE)
	_arc.set_fx_offset(Vector2.ZERO)


func _process(_delta: float) -> void:
	if _bc_side >= 0:
		_push_charge()
	if _lock_side >= 0 and Time.get_ticks_usec() >= _lock_end:
		_unlock()
	if _bc_side < 0 and _lock_side < 0 and not block_fx_active():
		set_process(false)


## Ilumina un botón un instante (para que se note qué tocaste).
func mark(kind: StringName, value: int, color: Color = Color.WHITE) -> void:
	if not (_grid_arc and _arc.visible):
		return
	var idx: int = _arc_map.find([kind, value])
	if idx >= 0:
		_arc.mark_entry(idx, color)


## Texto que sube y se desvanece, a la altura del lado indicado (0..2). El número
## va grande (Cinzel 44) y las palabras alrededor más chicas (26). Aparece con
## rebote (escala 1.4 a 1), sube FLOAT_RISE px y se apaga solo en ~0.8 s.
func float_text(text: String, color: Color, side: int = 1) -> void:
	var box: HBoxContainer = HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	for part: Array in _float_parts(text):
		var l: Label = Label.new()
		l.text = part[0]
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		CombatStyle.style_title_label(l, part[1], 12 if part[1] >= FLOAT_NUM_SIZE else 8)
		l.add_theme_color_override("font_color", color)
		box.add_child(l)
	add_child(box)
	box.size = box.get_combined_minimum_size()
	box.pivot_offset = box.size * 0.5
	var x: float = size.x * [0.27, 0.5, 0.73][clampi(side, 0, 2)] - box.size.x * 0.5
	box.position = Vector2(clampf(x, 8.0, maxf(8.0, size.x - box.size.x - 8.0)), size.y * 0.40 - box.size.y * 0.5)
	box.scale = Vector2(1.4, 1.4)
	var tween: Tween = box.create_tween().set_parallel()
	tween.tween_property(box, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(box, "position:y", box.position.y - FLOAT_RISE, FLOAT_TIME).set_ease(Tween.EASE_OUT)
	tween.tween_property(box, "modulate:a", 0.0, FLOAT_TIME * 0.5).set_delay(FLOAT_TIME * 0.5)
	tween.chain().tween_callback(box.queue_free)


## Parte el texto en [texto, tamaño]: el primer número grande, lo demás chico.
## Sin número, todo va en un solo tamaño intermedio.
func _float_parts(text: String) -> Array[Array]:
	if _num_re == null:
		_num_re = RegEx.new()
		_num_re.compile("[+\\-x×]?\\d+(?:[.,]\\d+)?")
	var m: RegExMatch = _num_re.search(text)
	var parts: Array[Array] = []
	if m == null:
		parts.append([text, 32])
		return parts
	var pre: String = text.substr(0, m.get_start()).strip_edges()
	var post: String = text.substr(m.get_end()).strip_edges()
	if not pre.is_empty():
		parts.append([pre, FLOAT_WORD_SIZE])
	parts.append([m.get_string(), FLOAT_NUM_SIZE])
	if not post.is_empty():
		parts.append([post, FLOAT_WORD_SIZE])
	return parts


## Ajustes: el asignado o, si no, el `_settings` de algún padre (el de Duel).
func _settings_ref() -> ControlSettings:
	if settings != null:
		return settings
	var n: Node = get_parent()
	while n != null:
		var s: Variant = n.get("_settings")
		if s is ControlSettings:
			settings = s
			return settings
		n = n.get_parent()
	return null


func _pulse(strength: float) -> void:
	var st: ControlSettings = _settings_ref()
	if st != null:
		st.pulse(strength)


## Sacudida de pantalla de SHAKE_TIME s con amplitud decreciente (`amp` en
## UI-units). Mueve la cámara 3D activa (h_offset/v_offset) y, si no hay,
## el propio DuelUI. Solo si settings.screen_shake (sin ajustes: activa).
func shake(amp: float) -> void:
	var st: ControlSettings = _settings_ref()
	if st != null and not st.screen_shake:
		return
	_end_shake()
	_shake_cam = get_viewport().get_camera_3d() if is_inside_tree() else null
	if _shake_cam != null:
		_shake_cam_base = Vector2(_shake_cam.h_offset, _shake_cam.v_offset)
	else:
		_shake_pos = position
	_shaking = true
	_shake_tween = create_tween()
	_shake_tween.tween_method(_shake_step.bind(amp), 0.0, 1.0, SHAKE_TIME)
	_shake_tween.tween_callback(_end_shake)


func _shake_step(u: float, amp: float) -> void:
	var off: Vector2 = Vector2(_shake_rng.randf_range(-1.0, 1.0), _shake_rng.randf_range(-1.0, 1.0)) * amp * (1.0 - u)
	if _shake_cam != null and is_instance_valid(_shake_cam):
		_shake_cam.h_offset = _shake_cam_base.x + off.x * CAM_UNITS_PER_PX
		_shake_cam.v_offset = _shake_cam_base.y + off.y * CAM_UNITS_PER_PX
	else:
		position = _shake_pos + off


## Deja la cámara (o el DuelUI) donde estaba.
func _end_shake() -> void:
	if _shake_tween:
		_shake_tween.kill()
		_shake_tween = null
	if not _shaking:
		return
	_shaking = false
	if _shake_cam != null and is_instance_valid(_shake_cam):
		_shake_cam.h_offset = _shake_cam_base.x
		_shake_cam.v_offset = _shake_cam_base.y
	else:
		position = _shake_pos
	_shake_cam = null


func _exit_tree() -> void:
	_end_shake()


## Para las pruebas: ¿hay una sacudida en curso?
func is_shaking() -> bool:
	return _shaking


## Para las pruebas: la viñeta roja de golpe recibido.
func vignette() -> Control:
	return _vignette


func flash(color: Color, strength: float = 0.35) -> void:
	_flash.color = color
	_flash.modulate.a = strength
	create_tween().tween_property(_flash, "modulate:a", 0.0, 0.3)


## Cartel del final del duelo: "¡VICTORIA!", "Caíste..." o "Huiste". "" lo quita.
func banner(text: String) -> void:
	_end_banner.call("show_for", text, left_handed)
	_end_narr = ""
	_end_loot = ""
	if text.is_empty():
		_ending = false
		_end_arc_fade()
		_end_hud_fade()
		return
	_ending = true
	_turn_banner.call("clear")
	_telegraph.hide_row(true)
	_end_arc_fade()
	if _arc.visible:
		_arc_fade = create_tween()
		_arc_fade.tween_property(_arc, "modulate:a", 0.0, ARC_FADE)
		_arc_fade.tween_callback(_arc.hide)
	# El HUD (tuyo y del rival) se desvanece por completo; el cartel toma la pantalla.
	_end_hud_fade()
	_bubble.say("")
	_bubble.narrate("")
	_hud_fade = create_tween()
	_hud_fade.set_parallel()
	for n: CanvasItem in _fade_nodes():
		_hud_fade.tween_property(n, "modulate:a", 0.0, HUD_FADE)


## Para las pruebas: el cartel de turno y el del final.
func turn_banner() -> Control:
	return _turn_banner


func end_banner() -> Control:
	return _end_banner


## De quién es el turno ya anunciado (&"player", &"rival" o &"").
func turn_owner() -> StringName:
	return _turn_owner


## Lanza la franja de turno solo cuando el turno cambia de dueño.
func _announce_turn(who: StringName) -> void:
	if who == _turn_owner:
		return
	if not is_visible_in_tree():
		_pending_turn = who
		return
	_turn_owner = who
	_pending_turn = &""
	if who == &"player":
		_turn_banner.call("play", &"player", "TU TURNO", "%d PA · %d PM" % [_my_pa, _my_pm], left_handed)
	else:
		_turn_banner.call("play", &"rival", _rival_turn_text(), "", left_handed)


func _rival_turn_text() -> String:
	var n: String = _rival_name.strip_edges().to_upper()
	if n.begins_with("EL "):
		return "TURNO DEL " + n.substr(3)
	if n.begins_with("LA "):
		return "TURNO DE LA " + n.substr(3)
	return "TURNO DE " + n


func _fade_nodes() -> Array[CanvasItem]:
	return [_hud, _hud_bars, _dial, _bubble, _prompt, _song]


## Cancela el fundido del HUD y lo deja visible (para el siguiente duelo).
func _end_hud_fade() -> void:
	if _hud_fade:
		_hud_fade.kill()
		_hud_fade = null
	for n: CanvasItem in _fade_nodes():
		n.modulate.a = 1.0


## Para las pruebas: opacidad con la que se ve el HUD / el dial del rival.
func hud_alpha() -> float:
	return minf(_hud.modulate.a, _hud_bars.modulate.a)


func _end_arc_fade() -> void:
	if _arc_fade:
		_arc_fade.kill()
		_arc_fade = null
	_arc.modulate.a = 1.0


func _on_visibility_changed() -> void:
	_turn_owner = &""
	_turn_banner.call("clear")
	if not visible:
		_pending_turn = &""
		_end_banner.call("clear")
		_ending = false
		_end_arc_fade()
		_end_hud_fade()
		return
	if is_visible_in_tree() and _pending_turn != &"":
		_announce_turn(_pending_turn)


## Para las pruebas: punto global donde tocar para emitir ese evento: el
## centro del sector del arco.
func point_for(kind: StringName, value: int) -> Vector2:
	if _arc.visible:
		if kind == &"menu" and not _grid_arc:
			return _arc.point_for(value)
		var idx: int = _arc_map.find([kind, value]) if _grid_arc else -1
		if idx >= 0:
			return _arc.point_for(idx)
	return Vector2(-1000.0, -1000.0)


# --- Construcción -------------------------------------------------------------

func _build() -> void:
	var root: VBoxContainer = VBoxContainer.new()
	_root = root
	root.sort_children.connect(_layout_prompt)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	# Aviso de una línea arriba, junto al dial del rival (ver _layout_top).
	_prompt = Label.new()
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_prompt.max_lines_visible = PROMPT_LINES
	_prompt.add_theme_font_size_override("font_size", PROMPT_SIZE)
	_prompt.add_theme_color_override("font_outline_color", CombatStyle.OUTLINE)
	_prompt.add_theme_constant_override("outline_size", 8)

	var spacer: Control = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(spacer)

	var bottom_pad: Control = Control.new()
	bottom_pad.custom_minimum_size = Vector2(0, 24)
	bottom_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bottom_pad)

	# Rival: dial en la esquina de arriba contraria a la mano, globo y aviso.
	_dial = RivalDial.new()
	add_child(_dial)
	_bubble = SpeechBubble.new()
	add_child(_bubble)
	add_child(_prompt)
	# La canción: fila de runas encima del aviso (ver _layout_prompt).
	_song = SongDisplay.new()
	_song.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_song.hide()
	add_child(_song)
	resized.connect(_layout_top)

	# Tus PV/PA/PM: dibujados bajo el arco (ver PlayerHud).
	_hud = PlayerHud.new()
	add_child(_hud)

	# Menú en arco: encima de todo salvo el destello.
	_arc = ArcMenu.new()
	_arc.hide()
	_arc.pressed.connect(_on_arc_pressed)
	add_child(_arc)

	# Barritas de PA/PM: encima del arco (si no, los sectores altos las taparían).
	_hud_bars = _hud.overlay()
	add_child(_hud_bars)

	# Fila de casillas del aviso: sobre el HUD y bajo los carteles (viñeta, final, turno).
	_telegraph = TelegraphView.new()
	_telegraph.set_anchors_preset(Control.PRESET_FULL_RECT)
	_telegraph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_telegraph)

	_vignette = _VIGNETTE.new()
	add_child(_vignette)

	# Cartel del final: pantalla completa, encima del HUD que se desvanece.
	_end_banner = _END_BANNER.new()
	add_child(_end_banner)

	_turn_banner = _TURN_BANNER.new()
	add_child(_turn_banner)

	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.modulate.a = 0.0
	add_child(_flash)
	apply_hand()


## Pega los botones a la orilla de tu mano (derecha, o izquierda en zurdo).
func apply_hand() -> void:
	_arc.left_handed = left_handed
	_hud.left_handed = left_handed
	_dial.left_handed = left_handed
	_layout_top()


## El globo/narración va bajo el dial del rival. DuelUI ya vive dentro de la
## zona segura (SafeArea en duel.tscn), así que el margen superior es solo
## RivalDial.TOP_MARGIN.
func _layout_top() -> void:
	if _dial == null:
		return
	_bubble.top_y = _dial.bubble_top()
	_sync_row_top()
	_layout_prompt()


## El aviso: una línea discreta (hasta 3 renglones, 440 px) centrada del lado de
## la mano. Su borde de abajo queda 12 px sobre el punto más alto de la base de
## piedra del jugador (o del bloqueo, r 500, en el turno del rival). La altura se
## calcula con los renglones reales del texto (alto de línea + interlineado), así
## nunca se corta. La canción (fila de runas) va justo encima.
func _layout_prompt() -> void:
	if _prompt == null or _hud == null:
		return
	var w: float = minf(PROMPT_W, size.x - PROMPT_EDGE * 2.0)
	var k: float = ArcMenu.scale_for(size.x)
	var reach: float = PlayerHud.STRIP_R if _hud.strip else (BLOCK_REACH if _block_layout() else 462.0)
	var bottom: float = size.y - PlayerHud.BOTTOM_MARGIN - reach * k - PROMPT_GAP
	var x0: float = size.x - PROMPT_EDGE - w if not left_handed else PROMPT_EDGE
	# Con el ancho ya puesto el Label reparte el texto; se cuentan los renglones.
	var line_h: float = float(_prompt.get_line_height() + _prompt.get_theme_constant("line_spacing"))
	_prompt.size = Vector2(w, line_h * PROMPT_LINES + 8.0)
	var lines: int = clampi(_prompt.get_line_count(), 1, PROMPT_LINES)
	var h: float = ceilf(line_h * lines) + 8.0
	_prompt.position = Vector2(x0, bottom - h)
	_prompt.size = Vector2(w, h)
	_song.size = Vector2(w, SONG_H)
	_song.position = Vector2(x0, bottom - h - SONG_GAP - SONG_H)


func _make_speech_re() -> RegEx:
	var re: RegEx = RegEx.new()
	re.compile("(?s)" + _SPEECH_RE)
	return re


func _on_arc_pressed(index: int) -> void:
	if _grid_arc:
		if index < _arc_map.size():
			_emit(_arc_map[index][0] as StringName, _arc_map[index][1] as int)
		return
	if index >= ARC.size():
		_emit(&"end", 0)
		return
	_emit(&"menu", index)


func _emit(kind: StringName, value: int) -> void:
	if Time.get_ticks_msec() < _lock_until:
		return
	event.emit(kind, value)
