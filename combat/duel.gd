class_name Duel
extends CanvasLayer
## Reglas del duelo por turnos (estilo Expedition 33, pero a una mano).
##
## Tu turno: menú Cuerpo a cuerpo / Hechizos / Items / Huir.
## - Cuerpo a cuerpo: fila de abajo = atacar izq/centro/der. Cada golpe
##   cuesta PA; puedes encadenar golpes mientras te alcance. El enemigo cubre
##   un lado (al azar... y un rival, cuando te conoce: ver rivals/rival_tactics.gd).
## - Hechizos: eliges uno y tocas su "canción" (3-4 casillas) en la misma
##   cuadrícula. Cuesta PM. Si la tocas con ritmo parejo, sale más fuerte.
## - Items: los de tu inventario (items/inventory.gd). Gasta el turno.
## - Huir: más fácil entre más débil es el enemigo según tu piedra.
## Turno del enemigo = una "ronda" de varios beats. Cada beat es un golpe
## (se bloquea con la fila de arriba del mismo lado; si bloqueas justo antes
## del golpe es perfecto, no te hace daño y recuperas PA) o una apertura (el
## enemigo se descubre: golpea la fila de abajo del mismo lado a tiempo). Los
## golpes salen de su patrón (combat/enemy_ai.gd): simple, combo, finta o
## cargado. Antes de ejecutar la ronda hay una muestra: la UI recorre los beats
## en orden (con las fintas ya decididas) y los toques de esa fase no cuentan.
## Según qué tan bien te fue en la ronda, tu siguiente turno pega
## con un multiplicador (0.5x a 2x).
##
## Todo el flujo usa `await` (como async/await en JS): el código se lee en
## orden aunque espere toques del jugador y animaciones.

signal finished(result: StringName)  # &"win", &"lose" o &"fled"
## Ya se actualizó la memoria del rival (el mundo la guarda en disco).
signal memory_saved(memory: RivalMemory)
## Cada beat de la fase de muestra (lo mismo que recibe la UI en round_show;
## sirve para las pruebas).
signal round_shown(index: int, kind: StringName, side: int, feint: bool, seconds: float)
## Empieza uno de tus turnos con la guardia del rival rota (index 1 o 2 de total).
## Lo mismo que recibe la UI en bonus_turn; sirve para las pruebas.
signal bonus_turn_started(index: int, total: int)
## La guardia rota se recuperó (lo mismo que recibe la UI en posture_recover).
signal guard_recovered

const PLAYER_MAX_HP: int = 100
const PA_MAX: int = 10
const PA_START: int = 4
const PA_PER_TURN: int = 3
const ATTACK_COST: int = 2
const PERFECT_REFUND: int = 2
const PM_MAX: int = 12
const PM_START: int = 6
const PM_PER_TURN: int = 2
const FIRST_STRIKE_DAMAGE: int = 15
const HIT_DAMAGE: int = 14
## Daño del golpe extra de un rival que "ataca más seguido".
const EXTRA_STRIKE_DAMAGE: int = 13
## Fracción del daño que recibes con un bloqueo normal (no perfecto).
const BLOCK_DAMAGE_MULT: float = 0.35
## Segundos antes del impacto en los que bloquear cuenta como perfecto.
const PERFECT_WINDOW: float = 0.25
## Segundos que la fila de bloqueo no responde después de cada toque aceptado
## (para que machacar el botón no sirva).
const BLOCK_RETRY_LOCK: float = 0.3
## Duración del hitstop de un bloqueo perfecto.
const PERFECT_HITSTOP: float = 0.12
## Segundos que tardan las runas del hechizo en llegar al enemigo antes del daño.
const SPELL_TRAVEL: float = 0.45
## Probabilidad de huir según lo que lee tu piedra del enemigo.
const FLEE_CHANCE: Dictionary = {&"weaker": 0.85, &"similar": 0.65, &"stronger": 0.4, &"broken": 0.25}
const FLEE_WORD: Dictionary = {&"weaker": "fácil", &"similar": "parejo", &"stronger": "difícil", &"broken": "muy difícil"}
## En qué punto del aviso cambia de lado la finta (0.5 = a la mitad).
const FEINT_SWITCH_AT: float = 0.5
## Pausa entre golpes de un combo (más corta que entre golpes normales).
const COMBO_GAP: float = 0.15
## Cuánto baja la vista en el duelo para ver al enemigo completo.
const DUEL_PITCH_DEG: float = -12.0
## Tiempo máximo entre notas de una canción.
const NOTE_TIMEOUT: float = 1.6
## Fracción de los beats de una ronda que son aperturas (se redondea).
const OPENING_RATIO: float = 0.4
## Segundos de aviso de una apertura antes de que se cierre.
const OPENING_WINDUP: float = 0.7
## Últimos segundos de la apertura en los que tu toque cuenta como acierto.
const OPENING_WINDOW: float = 0.35
## Duración del hitstop de una apertura acertada.
const OPENING_HITSTOP: float = 0.05
## Segundos máximos que se muestra cada beat en la fase de muestra.
const SHOW_BEAT_MAX: float = 0.75
## Segundos máximos que dura toda la muestra (repartidos entre los beats).
const SHOW_MAX: float = 5.25
## Pausa entre el final de la muestra y el primer beat real.
const SHOW_PAUSE: float = 0.6
## Espera tras round_start para que pase la franja "TURNO DEL RIVAL" antes
## de la muestra (franja 0.6 s + 0.1). Alinear con TurnBanner si cambia.
const ROUND_INTRO: float = 0.7
## Pausa entre beats de una ronda.
const BEAT_GAP: float = 0.2
## Segundos que se muestra el resultado de la ronda.
const ROUND_RESULT_HOLD: float = 0.8
## Intentos de repartir las aperturas sin que queden dos seguidas.
const OPENING_SPREAD_TRIES: int = 12
## Puntos de cada beat de la ronda.
const POINTS_PERFECT: float = 1.0
const POINTS_BLOCK: float = 0.75
const POINTS_OPENING: float = 1.0
## Multiplicador por porcentaje de la ronda: con menos de ROUND_STEPS[i] da
## ROUND_MULTS[i]. (Arreglos de float y no Vector2: este redondea a 32 bits.)
const ROUND_STEPS: Array[float] = [0.4, 0.6, 0.8, 1.0]
const ROUND_MULTS: Array[float] = [0.5, 0.75, 1.0, 1.5]
## Multiplicador de una ronda perfecta (100%).
const ROUND_MULT_PERFECT: float = 2.0
## Tope del multiplicador total de un hechizo (ritmo x ronda).
const SPELL_MULT_CAP: float = 2.5
## Postura del rival: lo que le quita cada cosa (ver _damage_posture).
## Apertura acertada.
const POSTURE_OPENING: float = 20.0
## Bloqueo perfecto.
const POSTURE_PERFECT: float = 12.0
## Bloqueo normal.
const POSTURE_BLOCK: float = 4.0
## Cada golpe tuyo cuerpo a cuerpo.
const POSTURE_HIT: float = 8.0
## Trueno (si el aturdimiento hace efecto).
const POSTURE_THUNDER: float = 25.0
## Mientras el rival carga, todo daño de postura se multiplica por esto.
const POSTURE_CHARGING_MULT: float = 2.0
## Con la guardia rota, tus golpes y hechizos pegan x1.5 (con tope).
const BREAK_MULT: float = 1.5
const BREAK_MULT_CAP: float = 3.0
## Cuánta postura tiene al empezar si le pegaste primero (fracción del máximo).
const POSTURE_START_ADVANTAGE: float = 0.5
## Turnos tuyos seguidos que dura la guardia rota.
const BROKEN_TURNS: int = 2

## Las 4 casillas equipadas. song usa las casillas de la cuadrícula:
## 0 1 2 = fila de arriba (izq, centro, der), 3 4 5 = fila de abajo.
const SPELLS: Array[Dictionary] = [
	{"name": "Fuego", "cost": 4, "song": [3, 1, 5], "kind": &"damage", "power": 20},
	{"name": "Curar", "cost": 4, "song": [4, 1, 4], "kind": &"heal", "power": 25},
	{"name": "Égida", "cost": 3, "song": [0, 2, 1], "kind": &"aegis", "power": 0},
	{"name": "Trueno", "cost": 6, "song": [5, 2, 0, 3], "kind": &"stun", "power": 12},
]
const SIDE_WORD: Array[String] = ["izquierda", "centro", "derecha"]

# Estado visible para las pruebas automáticas.
var phase: StringName = &"idle"
var hp: int = PLAYER_MAX_HP
var pa: int = PA_START
var pm: int = PM_START
var telegraph_side: int = -1
## true mientras el aviso actual es una finta que todavía no cambia de lado.
var telegraph_is_feint: bool = false
## Momento del impacto del ataque actual del enemigo (segundos, ver _now()).
var impact_at: float = 0.0
## Hasta cuándo (misma escala que impact_at) la fila de bloqueo rechaza toques.
var block_locked_until: float = 0.0
## Toques aceptados en el golpe actual.
var block_presses: int = 0
## Multiplicador que ganaste en la última ronda del rival; vale para tu turno
## y vuelve a 1.0 al terminarlo.
var round_multiplier: float = 1.0
## Porcentaje (0..1) de la última ronda.
var last_round_percent: float = 0.0
## Tipo de cada beat de la ronda actual, en orden: &"strike", &"opening",
## &"charge" (marcador "empieza a cargar", no puntúa) o &"charged" (el golpe
## cargado que se suelta; puntúa como un golpe).
var round_kinds: Array[StringName] = []
## Puntos de cada beat ya jugado de la ronda actual.
var round_points: Array[float] = []
var result: StringName = &""
var stats: Dictionary = {}
## Movimiento que el enemigo usó (o está cargando) en su último turno.
var last_move: EnemyMove
## true si el enemigo está cargando un golpe fuerte para su próximo turno.
var charging: bool = false
## Postura del rival (0 = guardia rota) y su máximo.
var posture: float = 0.0
var posture_max: float = 1.0
## true mientras la guardia está rota: pierde sus rondas y tus golpes pegan más.
var guard_broken: bool = false
## Turnos tuyos que le quedan a la guardia rota.
var broken_turns_left: int = 0
## Items que ganaste al vencer (nombres), para mostrar y para las pruebas.
var loot_won: PackedStringArray = []
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Segundos que se muestra cada beat en la fase de muestra de la ronda actual.
var show_beat: float = 0.0

var _player: Player
var _enemy: Enemy
var _settings: ControlSettings
## Memoria del rival (null si es un enemigo común: esos no recuerdan).
var _memory: RivalMemory
var _inventory: Inventory
## Cómo pelea en ESTE duelo (un rival lo saca de su memoria al empezar).
var _tactics: RivalTactics
## Lo que va pasando en este duelo; al final se entrega a la memoria.
var _encounter: Encounter
## Id de la zona donde se pelea (lo pone World al cargar la zona).
var zone_id: StringName = &"greybox"
var _transition: PixelateTransition
var _reading: PowerReading
var _step: int = 0
## Si la ronda actual incluye una carga: el movimiento y el índice de su marcador.
var _charge_move: EnemyMove
var _charge_at: int = -1
var _aegis: bool = false
var _enemy_stunned: bool = false
var _token: int = 0
var _player_turn_active: bool = false

@onready var _ui: DuelUI = $SafeArea/DuelUI


func _ready() -> void:
	layer = 10
	rng.randomize()


func is_active() -> bool:
	return phase != &"idle"


## Llama a la UI solo si tiene ese método (la UI nueva del combate los agrega).
func _ui_call(method: StringName, args: Array = []) -> void:
	if _ui.has_method(method):
		# Si la UI aún no acepta todos los datos nuevos, se recortan los de sobra.
		var accepts: int = Callable(_ui, method).get_argument_count()
		_ui.callv(method, args.slice(0, accepts) if args.size() > accepts else args)


## memory = la memoria de ESE rival, o null si es un enemigo común.
func start(player: Player, enemy: Enemy, advantage: StringName, settings: ControlSettings,
		memory: RivalMemory, inventory: Inventory, transition: PixelateTransition) -> void:
	_player = player
	_enemy = enemy
	_settings = settings
	_memory = memory if enemy.is_rival() else null
	_inventory = inventory
	_transition = transition
	if _memory != null:
		_tactics = RivalTactics.plan(enemy.data as RivalData, _memory)
	else:
		_tactics = RivalTactics.for_enemy(enemy.data)
	_reading = Piedra.scan(enemy.data, _memory)
	_encounter = Encounter.new()
	_encounter.rival_id = enemy.data.id
	_encounter.zone = zone_id
	_encounter.is_rival = _memory != null
	_encounter.advantage = advantage
	hp = PLAYER_MAX_HP
	pa = PA_START
	pm = PM_START
	result = &""
	_aegis = false
	_enemy_stunned = false
	charging = false
	last_move = null
	loot_won = []
	_step = 0
	round_multiplier = 1.0
	last_round_percent = 0.0
	round_kinds = []
	round_points = []
	_charge_move = null
	_charge_at = -1
	stats = {"perfect": 0, "blocked": 0, "hit": 0, "attacks": 0, "spells": 0, "feints_bitten": 0,
			"openings_hit": 0, "openings_total": 0, "breaks": 0}
	posture_max = float(enemy.data.posture_max)
	posture = posture_max * POSTURE_START_ADVANTAGE if advantage == &"player" else posture_max
	guard_broken = false
	broken_turns_left = 0
	_player_turn_active = false
	_ui_call(&"posture_changed", [posture, posture_max])
	_run(advantage)


## Probabilidad de huir de este enemigo (según la lectura de tu piedra).
func flee_chance() -> float:
	return float(FLEE_CHANCE.get(_reading.tier, 0.65))


# --- Flujo principal -------------------------------------------------------

func _run(advantage: StringName) -> void:
	phase = &"intro"
	await _intro(advantage)
	if advantage == &"rival":
		await _enemy_turn()
	while not _is_over():
		await _player_turn()
		if _is_over():
			break
		if guard_broken or _enemy_stunned:
			# Una sola ronda perdida aunque se junten la guardia rota y el aturdimiento.
			var broken: bool = guard_broken
			_enemy_stunned = false
			_ui.prompt(("%s tiene la guardia rota y pierde su turno." if broken
					else "%s está aturdido y pierde su turno.") % _enemy.display_name)
			await _wait(0.9)
			continue
		await _enemy_turn()
	await _outro()


func _is_over() -> bool:
	if result == &"fled":
		return true
	if _enemy.hp <= 0:
		result = &"win"
	elif hp <= 0:
		result = &"lose"
	return result != &""


func _intro(advantage: StringName) -> void:
	_player.controls_enabled = false
	_player.attack_held = false
	Sfx.play(&"engage")
	_settings.pulse(3.0)
	await _transition.cover(0.3)

	# Acomodar la escena "en el lugar": el enemigo queda enfrente de ti.
	var to_enemy: Vector3 = _enemy.global_position - _player.global_position
	to_enemy.y = 0.0
	var dir: Vector3 = to_enemy.normalized() if to_enemy.length() > 0.1 else -_player.global_basis.z
	_player.face_direction(dir)
	var spot: Vector3 = _player.global_position + dir * _enemy.data.duel_distance
	spot.y = _player.global_position.y
	_enemy.enter_duel(spot, _player.global_position)
	_enemy.view_right = _player.global_basis.x
	_player.duel_pitch = deg_to_rad(DUEL_PITCH_DEG)
	_player.lower_weapon(true)

	_ui.left_handed = _settings.left_handed
	_ui.apply_hand()
	_ui.banner("")
	_ui.status("")
	_ui.hide_song()
	_ui.clear_telegraph()
	# Saludo (un rival: según lo que recuerda) + lectura de tu piedra.
	var line: String
	if _memory != null:
		var fame: String = Piedra.record.fame_title(_encounter.zone)
		line = "%s: \"%s\"" % [_enemy.display_name,
				RivalDialogue.greeting(_enemy.data as RivalData, _memory, _tactics, fame)]
	else:
		line = _enemy.data.line_first_meet if not _enemy.data.line_first_meet.is_empty() \
				else "¡%s te cierra el paso!" % _enemy.display_name
	_ui.say("%s\n◆ Piedra: %s." % [line, _reading.text])
	if advantage == &"player":
		_enemy.hp = maxi(_enemy.hp - FIRST_STRIKE_DAMAGE, 1)
		pa += 2
		_ui.prompt("¡Golpeaste primero! Empiezas tú con +2 PA.")
	else:
		_ui.prompt("¡Te alcanzó! Ataca primero.")
	_refresh()
	_ui.show_menu(FLEE_WORD.get(_reading.tier, ""))
	_ui.set_rows(DuelUI.Rows.NONE)
	_ui.show()
	await _transition.reveal(0.3)
	if advantage == &"player":
		_enemy.hurt(1)
		_ui.float_text("-%d" % FIRST_STRIKE_DAMAGE, Color.WHITE, 1)
		Sfx.play(&"hit")
	await _wait(0.7)


func _outro() -> void:
	phase = &"outro"
	charging = false
	_ui.clear_telegraph()
	_ui.hide_song()
	_ui.status("")
	_ui.show_grid(DuelUI.Rows.NONE, false, false)
	match result:
		&"win":
			_enemy.die()
			Sfx.play(&"perfect", 0.7)
			_ui.banner("¡VICTORIA!")
			var said: String = RivalDialogue.defeated(_enemy.data)
			_ui.say("%s: \"%s\"" % [_enemy.display_name, said] if _memory != null else said)
			loot_won = _inventory.roll_loot(_enemy.data.loot, rng)
		&"lose":
			Sfx.play(&"hurt", 0.6)
			_ui.banner("Caíste...")
			_ui.say("%s: \"Vuelve cuando seas más fuerte.\"" % _enemy.display_name if _memory != null
					else "%s te deja tirado y se va." % _enemy.display_name)
		&"fled":
			_ui.banner("Huiste")
			_ui.say("%s: \"¡Eso, corre!\"" % _enemy.display_name if _memory != null
					else "Te escapas. %s te pierde de vista." % _enemy.display_name)
	_inventory.save()
	var notes: PackedStringArray = []
	if not loot_won.is_empty():
		notes.append("Botín: %s." % ", ".join(loot_won))
	var absorbed: bool = _save_encounter()
	if absorbed:
		notes.append("Absorbes un fragmento de su piedra. Tu piedra: nivel %d." % Piedra.record.level())
	_ui.prompt(" ".join(notes))
	await _wait(1.4 if notes.is_empty() else 2.2)
	await _transition.cover(0.3)
	_ui.hide()
	_ui.banner("")
	_enemy.leave_duel(result)
	_player.duel_pitch = 0.0
	_player.lower_weapon(false)
	match result:
		&"lose":
			_player.respawn()
		&"fled":
			# Te alejas unos pasos del enemigo.
			var away: Vector3 = _player.global_basis.z * 3.0
			_player.move_and_collide(away)
	_player.controls_enabled = true
	await _transition.reveal(0.3)
	phase = &"idle"
	finished.emit(result)


# --- Tu turno ---------------------------------------------------------------

func _player_turn() -> void:
	_player_turn_active = true
	_ui_call(&"set_multiplier", [_hit_mult()])
	if guard_broken:
		var index: int = BROKEN_TURNS - broken_turns_left + 1
		_ui_call(&"bonus_turn", [index, BROKEN_TURNS])
		bonus_turn_started.emit(index, BROKEN_TURNS)
	await _player_actions()
	_player_turn_active = false
	# El multiplicador solo vale para este turno.
	round_multiplier = 1.0
	_ui_call(&"set_multiplier", [1.0])
	if guard_broken and _enemy.hp > 0:
		broken_turns_left -= 1
		if broken_turns_left <= 0:
			_recover_guard()


## Multiplicador efectivo de tus golpes: el de la ronda, x BREAK_MULT con la guardia rota.
func _hit_mult() -> float:
	if guard_broken:
		return minf(round_multiplier * BREAK_MULT, BREAK_MULT_CAP)
	return round_multiplier


## Quita postura al rival. Con la guardia rota no hace nada; si llega a 0, la rompe.
func _damage_posture(amount: float) -> void:
	if guard_broken:
		return
	posture = maxf(posture - amount * (POSTURE_CHARGING_MULT if charging else 1.0), 0.0)
	_ui_call(&"posture_changed", [posture, posture_max])
	if posture <= 0.0:
		await _break_guard()


func _break_guard() -> void:
	posture = 0.0
	guard_broken = true
	broken_turns_left = BROKEN_TURNS
	stats.breaks += 1
	if charging:
		_cancel_charge()
	_ui_call(&"posture_changed", [posture, posture_max])
	_ui_call(&"posture_break", [])
	_ui.float_text("¡Guardia rota!", Color(1, 0.85, 0.3), 1)
	_ui.prompt("¡Guardia rota!")
	Sfx.play(&"perfect", 0.6)
	_settings.pulse(3.0)
	if _player_turn_active:
		# Roto en tu turno: este turno cuenta como el primero de los dos.
		_ui_call(&"set_multiplier", [_hit_mult()])
		_ui_call(&"bonus_turn", [1, BROKEN_TURNS])
		bonus_turn_started.emit(1, BROKEN_TURNS)
	await _hitstop(0.1)


func _recover_guard() -> void:
	guard_broken = false
	broken_turns_left = 0
	posture = posture_max
	_ui_call(&"posture_recover", [])
	guard_recovered.emit()
	_ui_call(&"posture_changed", [posture, posture_max])


func _player_actions() -> void:
	pa = mini(pa + PA_PER_TURN, PA_MAX)
	pm = mini(pm + PM_PER_TURN, PM_MAX)
	_refresh()
	while true:
		phase = &"menu"
		_ui.show_menu(FLEE_WORD.get(_reading.tier, ""))
		_ui.prompt("Tu turno. Elige qué hacer." if not charging
				else "¡Está cargando un golpe fuerte! Córtalo con Trueno o prepárate con Égida.")
		var ev: Array = await _next_event()
		if ev[0] == &"end":
			# Terminar el turno sin actuar: los PA y PM no gastados se conservan.
			Sfx.play(&"tick")
			return
		if ev[0] != &"menu":
			continue
		Sfx.play(&"tick")
		_settings.pulse(0.4)
		var acted: bool = false
		match ev[1]:
			0:
				acted = await _melee()
			1:
				acted = await _spells()
			2:
				acted = await _use_items()
			3:
				acted = await _flee()
		if acted:
			return


func _melee() -> bool:
	phase = &"melee"
	var attacks: int = 0
	_ui.show_grid(DuelUI.Rows.BOTTOM, true, true)
	while true:
		_refresh()
		var can: bool = pa >= ATTACK_COST
		_ui.set_rows(DuelUI.Rows.BOTTOM if can else DuelUI.Rows.NONE)
		if not can:
			if attacks > 0:
				_ui.prompt("Sin PA. Termina tu turno.")
				await _wait(0.6)
				return true
			_ui.prompt("No te alcanzan los PA (%d por golpe)." % ATTACK_COST)
		else:
			_ui.prompt("Ataca por izq/centro/der (%d PA por golpe)." % ATTACK_COST)
		phase = &"melee"
		var ev: Array = await _next_event()
		match ev[0]:
			&"back":
				if attacks == 0:
					return false
			&"end":
				return true
			&"cell":
				if ev[1] >= 3 and can:
					attacks += 1
					_ui.set_back_visible(false)
					await _player_attack(ev[1] - 3)
					if _enemy.hp <= 0:
						return true
	return true


func _player_attack(side: int) -> void:
	phase = &"busy"
	pa -= ATTACK_COST
	stats.attacks += 1
	_encounter.attack_sides[side] += 1
	_ui.mark(&"cell", side + 3)
	_player.swing(side)
	Sfx.play(&"swing")
	await _wait(0.08)
	var damage: int = roundi(HIT_DAMAGE * _hit_mult())
	_enemy.hp -= damage
	_enemy.hurt(side)
	Sfx.play(&"hit")
	_settings.pulse(2.2)
	_player.shake(0.03, 0.1)
	_ui.float_text("-%d" % damage, Color.WHITE, side)
	await _hitstop(0.07)
	if _enemy.hp > 0:
		await _damage_posture(POSTURE_HIT)
	_refresh()
	await _wait(0.18)


## Qué lado cubre el enemigo. Al principio adivina; un rival que ya te
## conoce (memoria) cubre tu lado favorito la mayoría de las veces.
## (Ya no se usa al atacar; se conserva para las pruebas de la memoria.)
func _pick_guard() -> int:
	return _tactics.pick_guard(rng)


func _spells() -> bool:
	while true:
		phase = &"spell_pick"
		_ui.show_spells(SPELLS, pm)
		_ui.prompt("Elige un hechizo.")
		var ev: Array = await _next_event()
		if ev[0] == &"back":
			return false
		if ev[0] == &"spell" and pm >= int(SPELLS[ev[1]].cost):
			return await _cast(ev[1])
	return false


## Tocar la canción del hechizo nota por nota.
func _cast(index: int) -> bool:
	var spell: Dictionary = SPELLS[index]
	var song: Array = spell.song
	phase = &"song"
	_ui.show_grid(DuelUI.Rows.BOTH, false, false, true)
	_ui.show_song(song, 0, _settings.show_song_hints)
	_ui.prompt("Toca la canción de %s." % spell.name)
	var times: Array[float] = []
	var i: int = 0
	while i < song.size():
		var ev: Array = await _next_event(NOTE_TIMEOUT if i > 0 else NOTE_TIMEOUT * 2.0)
		if ev[0] == &"timeout":
			return await _fizzle(index, spell, "Se te fue el ritmo...")
		if ev[0] != &"cell":
			continue
		var cell: int = ev[1]
		Sfx.note(cell)
		_settings.pulse(0.6)
		_ui.mark(&"cell", cell)
		if cell != int(song[i]):
			return await _fizzle(index, spell, "Nota equivocada...")
		times.append(_now())
		i += 1
		_ui.show_song(song, i, _settings.show_song_hints)
	pm -= int(spell.cost)
	stats.spells += 1
	var in_rhythm: bool = _rhythm_ok(times)
	var mult: float = 1.5 if in_rhythm else 1.0
	phase = &"busy"
	# Las runas viajan hacia el enemigo; el efecto llega después.
	_ui_call(&"spell_result", [index, true])
	Sfx.play(&"spell")
	_settings.pulse(2.5)
	await _wait(SPELL_TRAVEL)
	_ui.hide_song()
	if in_rhythm:
		_ui.float_text("¡En ritmo! x1.5", Color(1, 0.85, 0.3), 1)
	var total_mult: float = mult
	if spell.kind in [&"damage", &"stun"]:
		# El multiplicador de la ronda se suma al del ritmo, con tope.
		if guard_broken:
			total_mult = minf(mult * round_multiplier * BREAK_MULT, BREAK_MULT_CAP)
		else:
			total_mult = minf(mult * round_multiplier, SPELL_MULT_CAP)
	var power: int = int(int(spell.power) * total_mult)
	var vs: float = _tactics.spell_multiplier(spell.name)
	if spell.kind in [&"damage", &"stun"]:
		power = int(power * vs)
		if vs < 1.0:
			_ui.float_text("¡Lo resiste!", Color(0.7, 0.7, 0.8), 2)
		elif vs > 1.0:
			_ui.float_text("¡Su debilidad!", Color(1, 0.85, 0.3), 2)
	_encounter.add_spell(spell.name)
	match spell.kind:
		&"damage":
			_enemy.hp -= power
			_enemy.hurt(1)
			_ui.flash(Color(1, 0.5, 0.1), 0.4)
			_ui.float_text("Fuego -%d" % power, Color(1, 0.6, 0.2), 0)
			await _hitstop(0.1)
		&"heal":
			hp = mini(hp + power, PLAYER_MAX_HP)
			_ui.flash(Color(0.3, 1, 0.5), 0.3)
			_ui.float_text("+%d PV" % power, Color(0.5, 1, 0.6), 2)
		&"aegis":
			_aegis = true
			_ui.flash(Color(0.4, 0.6, 1), 0.3)
			_ui.float_text("Égida: mitad de daño", Color(0.6, 0.8, 1), 2)
		&"stun":
			_enemy.hp -= power
			_enemy.hurt(1)
			_enemy_stunned = true
			_ui.flash(Color(1, 1, 0.6), 0.5)
			_ui.float_text("Trueno -%d ¡aturdido!" % power, Color(1, 1, 0.6), 0)
			if _enemy.hp > 0:
				await _damage_posture(POSTURE_THUNDER)
			if charging:
				_cancel_charge()
			await _hitstop(0.1)
	if _enemy.hp <= 0:
		_encounter.finisher = spell.name
	_refresh()
	await _wait(0.7)
	return true


func _fizzle(index: int, spell: Dictionary, why: String) -> bool:
	phase = &"busy"
	_ui_call(&"spell_result", [index, false])
	pm -= int(spell.cost) / 2
	Sfx.play(&"fizzle")
	_settings.pulse(0.8)
	_ui.float_text(why, Color(0.7, 0.7, 0.8), 1)
	_ui.hide_song()
	_refresh()
	await _wait(0.8)
	return true


## Ritmo parejo: el tiempo entre notas casi no cambia (y no es eterno).
func _rhythm_ok(times: Array[float]) -> bool:
	if times.size() < 3:
		return false
	var gaps: Array[float] = []
	for i: int in range(1, times.size()):
		gaps.append(times[i] - times[i - 1])
	var lo: float = gaps.min()
	var hi: float = gaps.max()
	return lo >= 0.15 and hi <= 1.0 and hi - lo <= 0.18


func _use_items() -> bool:
	while true:
		phase = &"items"
		var entries: Array[Dictionary] = _inventory.entries()
		_ui.show_items(entries)
		_ui.prompt("Usar un item gasta tu turno.")
		var ev: Array = await _next_event()
		if ev[0] == &"back":
			return false
		if ev[0] != &"item":
			continue
		var id: StringName = entries[ev[1]].id
		if not _inventory.take(id):
			continue
		await _apply_item(id)
		return true
	return false


func _apply_item(id: StringName) -> void:
	var def: Dictionary = Inventory.CATALOG[id]
	var power: int = int(def.power)
	phase = &"busy"
	match def.kind:
		&"heal":
			Sfx.play(&"spell", 1.3)
			hp = mini(hp + power, PLAYER_MAX_HP)
			_ui.float_text("+%d PV" % power, Color(0.5, 1, 0.6), 2)
		&"mana":
			Sfx.play(&"spell", 1.3)
			pm = mini(pm + power, PM_MAX)
			_ui.float_text("+%d PM" % power, Color(0.5, 0.7, 1), 2)
		&"bomb":
			# Daño fijo: no lo bloquea ni lo resiste.
			Sfx.play(&"hit", 0.6)
			_settings.pulse(2.5)
			_enemy.hp -= power
			_enemy.hurt(1)
			_ui.flash(Color(0.9, 0.6, 0.4), 0.4)
			_ui.float_text("¡Bum! -%d" % power, Color(1, 0.7, 0.4), 1)
			await _hitstop(0.08)
	_refresh()
	await _wait(0.6)


func _flee() -> bool:
	phase = &"busy"
	_ui.prompt("Intentas huir...")
	await _wait(0.5)
	if rng.randf() < flee_chance():
		result = &"fled"
		Sfx.play(&"swing", 0.7)
		return true
	Sfx.play(&"fizzle")
	_ui.float_text("¡No pudiste huir!", Color(1, 0.6, 0.5), 1)
	await _wait(0.6)
	return true


# --- Turno del enemigo ----------------------------------------------------------

func _enemy_turn() -> void:
	_encounter.turns += 1
	if not guard_broken:
		posture = minf(posture + posture_max * _enemy.data.posture_regen, posture_max)
		_ui_call(&"posture_changed", [posture, posture_max])
	phase = &"rival"
	var releasing: bool = charging
	var beats: Array[Dictionary] = _build_round()
	if releasing:
		# Suelta el golpe que cargó el turno pasado (es el primer beat).
		charging = false
		_ui.status("")
		_ui.prompt("¡%s suelta %s! Bloquea los escudos y golpea las espadas." % [_enemy.display_name, last_move.display_name])
	else:
		_ui.prompt("¡Turno de %s! Bloquea los escudos y golpea las espadas." % _enemy.display_name)
	_ui.show_grid(DuelUI.Rows.BOTH, false, false)
	_ui_call(&"round_start", [round_kinds])
	await _show_round(beats)
	round_points = []
	for i: int in beats.size():
		var beat: Dictionary = beats[i]
		var points: float = 0.0
		if beat.kind == &"charge":
			# Marcador: no puntúa ni se toca.
			await _start_charge(_charge_move)
			_ui.prompt("¡Está cargando: aprovecha!")
		else:
			if beat.kind == &"opening":
				points = await _opening(int(beat.side), i)
			else:
				points = await _strike(beat.move, int(beat.side), bool(beat.feint), int(beat.damage), i, int(beat.shown))
			round_points.append(points)
		if hp <= 0 or guard_broken:
			# Guardia rota a media ronda: se corta tras este beat.
			break
		if i < beats.size() - 1:
			var same_combo: bool = int(beat.combo) != -1 and int(beats[i + 1].get("combo", -1)) == int(beat.combo)
			await _wait(COMBO_GAP if same_combo else BEAT_GAP)
	var percent: float = 0.0
	if not round_points.is_empty():
		var total: float = 0.0
		for p: float in round_points:
			total += p
		percent = total / round_points.size()
	last_round_percent = percent
	var mult: float = multiplier_for(percent)
	if hp > 0 and not guard_broken:
		await _extra_strikes()
	_aegis = false
	telegraph_side = -1
	if hp > 0:
		_ui_call(&"round_result", [percent, mult])
		round_multiplier = mult
		await _wait(ROUND_RESULT_HOLD)


## Fase de muestra: la UI recorre los beats de la ronda (con el lado que se
## verá en cada uno) y luego hace una pausa. Los toques de aquí se ignoran:
## nadie espera eventos en este tramo (_next_event) y las señales sin
## oyente se pierden, así que ninguno llega al primer aviso.
func _show_round(beats: Array[Dictionary]) -> void:
	phase = &"round_show"
	await _wait(ROUND_INTRO)
	show_beat = minf(SHOW_BEAT_MAX, SHOW_MAX / maxi(beats.size(), 1))
	for i: int in beats.size():
		var beat: Dictionary = beats[i]
		var feint: bool = bool(beat.get("feint", false))
		var side: int = int(beat.get("shown", beat.side))
		_ui_call(&"round_show", [i, beat.kind, side, feint, show_beat])
		round_shown.emit(i, beat.kind, side, feint, show_beat)
		await _wait(show_beat)
	_ui_call(&"round_go", [SHOW_PAUSE])
	await _wait(SHOW_PAUSE)


## Multiplicador de tu próximo turno según el porcentaje (0..1) de la ronda.
static func multiplier_for(percent: float) -> float:
	for i: int in ROUND_STEPS.size():
		if percent < ROUND_STEPS[i]:
			return ROUND_MULTS[i]
	return ROUND_MULT_PERFECT


## Arma la ronda: qué beats tiene, en qué orden y de qué lado. Los golpes salen
## del patrón (gasta pasos), las aperturas se reparten al azar.
func _build_round() -> Array[Dictionary]:
	var total: int = maxi(_enemy.data.round_beats, 1)
	var openings: int = roundi(total * OPENING_RATIO)
	var strikes: int = total - openings
	var strike_beats: Array[Dictionary] = []
	_charge_move = null
	_charge_at = -1
	if charging and last_move != null:
		# El golpe cargado sale primero.
		var charged_beat: Dictionary = _strike_beat(last_move, rng.randi_range(0, 2), false, last_move.damage, -1)
		charged_beat.kind = &"charged"
		strike_beats.append(charged_beat)
	var combo_id: int = 0
	var carry_on: bool = true
	while carry_on and strike_beats.size() < strikes:
		var move: EnemyMove = EnemyAI.choose(_enemy.data, _step, float(_enemy.hp) / _enemy.max_hp)
		_step += 1
		last_move = move
		match move.kind:
			EnemyMove.Kind.COMBO:
				var hits: int = mini(move.hits, strikes - strike_beats.size())
				for side: int in EnemyAI.combo_sides(hits, rng):
					strike_beats.append(_strike_beat(move, side, false, move.damage, combo_id))
				combo_id += 1
			EnemyMove.Kind.FEINT:
				strike_beats.append(_strike_beat(move, rng.randi_range(0, 2), true, move.damage, -1))
			EnemyMove.Kind.CHARGED:
				# Se empieza a cargar aquí: lo que falta de la ronda son aperturas.
				_charge_move = move
				carry_on = false
			_:
				strike_beats.append(_strike_beat(move, rng.randi_range(0, 2), false, move.damage, -1))
	var beats: Array[Dictionary] = _spread_openings(strike_beats, openings)
	if _charge_move != null:
		_charge_at = beats.size()
		beats.append({"kind": &"charge", "side": -1, "feint": false, "combo": -1})
		for n: int in strikes - strike_beats.size():
			beats.append(_opening_beat())
	round_kinds = []
	for b: Dictionary in beats:
		round_kinds.append(b.kind)
	return beats


func _strike_beat(move: EnemyMove, side: int, feint: bool, damage: int, combo: int) -> Dictionary:
	# "shown" = el lado que se muestra primero (en una finta, el falso).
	var shown: int = EnemyAI.feint_side(side, rng) if feint else side
	return {"kind": &"strike", "side": side, "shown": shown, "feint": feint, "move": move, "damage": damage, "combo": combo}


func _opening_beat() -> Dictionary:
	return {"kind": &"opening", "side": _pick_opening_side(), "combo": -1}


## Mezcla las aperturas entre los golpes: nunca en el beat 0 (si hay golpes) y,
## cuando se puede, sin dos seguidas.
func _spread_openings(strike_beats: Array[Dictionary], openings: int) -> Array[Dictionary]:
	var beats: Array[Dictionary] = []
	var count: int = strike_beats.size() + openings
	var is_opening: Array[bool] = []
	is_opening.resize(count)
	is_opening.fill(false)
	if strike_beats.is_empty():
		is_opening.fill(true)
	elif openings > 0:
		var slots: Array[int] = []
		for i: int in range(1, count):
			slots.append(i)
		var pick: Array[int] = []
		for attempt: int in OPENING_SPREAD_TRIES:
			# Fisher-Yates con el rng del duelo (así es determinista con semilla).
			for i: int in range(slots.size() - 1, 0, -1):
				var j: int = rng.randi_range(0, i)
				var tmp: int = slots[i]
				slots[i] = slots[j]
				slots[j] = tmp
			pick = slots.slice(0, openings)
			pick.sort()
			var adjacent: bool = false
			for k: int in range(1, pick.size()):
				if pick[k] == pick[k - 1] + 1:
					adjacent = true
			if not adjacent:
				break
		for i: int in pick:
			is_opening[i] = true
	var next_strike: int = 0
	for i: int in count:
		if is_opening[i]:
			beats.append(_opening_beat())
		else:
			beats.append(strike_beats[next_strike])
			next_strike += 1
	return beats


## Lado de una apertura: al azar, pero un rival que te conoce evita el lado
## que más pegas (así sus aperturas caen donde pegas menos).
func _pick_opening_side() -> int:
	var side: int = rng.randi_range(0, 2)
	if _tactics.guard_side != -1 and rng.randf() < _tactics.guard_chance and side == _tactics.guard_side:
		side = (side + 1 + rng.randi_range(0, 1)) % 3
	return side


## Un rival que aprendió a "atacar más seguido" agrega un golpe al final.
## No cuentan para el porcentaje de la ronda.
func _extra_strikes() -> void:
	for n: int in _tactics.extra_strikes:
		if hp <= 0 or guard_broken:
			return
		await _wait(0.4)
		var quick: EnemyMove = EnemyMove.make(&"extra", "Golpe extra", EnemyMove.Kind.SIMPLE, EXTRA_STRIKE_DAMAGE)
		await _strike(quick, rng.randi_range(0, 2), false, EXTRA_STRIKE_DAMAGE)
	telegraph_side = -1


func _start_charge(move: EnemyMove) -> void:
	charging = true
	phase = &"busy"
	_enemy.charge_up()
	Sfx.play(&"windup", 0.6)
	_settings.pulse(2.0)
	_ui.status("⚡ Cargando %s" % move.display_name)
	_ui.flash(Color(1, 0.85, 0.3), 0.25)
	_ui.prompt("¡%s está cargando %s! El próximo turno pega fuerte: córtalo con Trueno o usa Égida." % [_enemy.display_name, move.display_name])
	await _wait(1.6)


func _cancel_charge() -> void:
	charging = false
	_enemy.cancel_charge()
	_ui.status("")
	_ui.float_text("¡Carga cortada!", Color(1, 1, 0.6), 2)


## Un golpe del enemigo: aviso (o finta), esperar tu bloqueo, resolver.
## beat_index = lugar en la ronda (-1 si es un golpe extra). shown_side = lado
## falso de la finta (lo decide _build_round; -1 = se elige aquí). Devuelve los
## puntos que cuenta para la ronda.
func _strike(move: EnemyMove, side: int, feint: bool, base_damage: int, beat_index: int = -1, shown_side: int = -1) -> float:
	var windup: float = _tactics.pick_windup_for(move.windup, rng)
	impact_at = _now() + windup
	phase = &"block"
	var shown: int = shown_side if shown_side != -1 else (EnemyAI.feint_side(side, rng) if feint else side)
	telegraph_side = shown
	telegraph_is_feint = feint
	_ui.telegraph(shown, windup, PERFECT_WINDOW, feint)
	_enemy.telegraph(shown, windup)
	Sfx.play(&"windup")
	var switch_at: float = impact_at - windup * (1.0 - FEINT_SWITCH_AT) if feint else INF
	block_presses = 0
	block_locked_until = 0.0
	_ui_call(&"block_telegraph", [shown, windup, PERFECT_WINDOW, beat_index])
	var first_side: int = -1
	var first_at: float = 0.0
	var last_side: int = -1
	# Esperar toques hasta el impacto. Cada toque aceptado bloquea la fila un
	# momento (BLOCK_RETRY_LOCK): puedes corregir, pero machacar no sirve.
	while true:
		var now: float = _now()
		if telegraph_is_feint and now >= switch_at:
			telegraph_is_feint = false
			telegraph_side = side
			_ui.retarget(side)
			_enemy.feint_switch(side, impact_at - now)
			Sfx.play(&"swing", 1.4)
		var remaining: float = impact_at - _now()
		if remaining <= 0.0:
			break
		var wait_for: float = remaining
		if telegraph_is_feint:
			wait_for = minf(remaining, maxf(switch_at - _now(), 0.01))
		var ev: Array = await _next_event(wait_for)
		if ev[0] == &"cell" and ev[1] < 3:
			if _now() < block_locked_until:
				_ui_call(&"block_press", [ev[1], false])
				continue
			block_presses += 1
			last_side = ev[1]
			if block_presses == 1:
				first_side = ev[1]
				first_at = _now()
			block_locked_until = _now() + BLOCK_RETRY_LOCK
			_ui.mark(&"cell", last_side)
			Sfx.play(&"tick")
			_ui_call(&"block_press", [ev[1], true])
	phase = &"busy"
	telegraph_is_feint = false
	_ui.clear_telegraph()
	_enemy.strike()
	var damage: int = base_damage
	if _aegis:
		damage = damage / 2
	if block_presses == 1 and first_side == side and impact_at - first_at <= PERFECT_WINDOW:
		stats.perfect += 1
		pa = mini(pa + PERFECT_REFUND, PA_MAX)
		_ui_call(&"block_feedback", [side, &"perfect"])
		Sfx.play(&"perfect")
		_settings.pulse(3.5)
		_ui.flash(Color(1, 0.85, 0.3), 0.3)
		_ui.float_text("¡PERFECTO! +%d PA" % PERFECT_REFUND, Color(1, 0.85, 0.3), side)
		_refresh()
		await _hitstop(PERFECT_HITSTOP)
		await _damage_posture(POSTURE_PERFECT)
		return POINTS_PERFECT
	var points: float = 0.0
	var blocked: bool = last_side == side
	if blocked:
		points = POINTS_BLOCK
		stats.blocked += 1
		damage = ceili(damage * BLOCK_DAMAGE_MULT)
		_ui_call(&"block_feedback", [side, &"normal"])
		Sfx.play(&"block")
		_settings.pulse(1.5)
		_ui.float_text("Bloqueo -%d" % damage, Color(0.6, 0.8, 1.0), side)
		await _hitstop(0.05)
	else:
		stats.hit += 1
		var bitten: bool = feint and block_presses > 0 and first_at < switch_at
		if bitten:
			stats.feints_bitten += 1
		_ui_call(&"block_feedback", [side, &"fail"])
		Sfx.play(&"hurt")
		_settings.pulse(3.0)
		_player.shake(0.08 if damage < 20 else 0.14, 0.22)
		_ui.flash(Color(0.9, 0.1, 0.1), 0.45)
		var why: String = ""
		if bitten:
			why = " ¡Era una finta!"
		elif last_side != -1:
			why = " (era %s)" % SIDE_WORD[side]
		_ui.float_text("-%d%s" % [damage, why], Color(1, 0.4, 0.4), side)
		await _hitstop(0.08)
	hp = maxi(hp - damage, 0)
	_refresh()
	if blocked:
		await _damage_posture(POSTURE_BLOCK)
	return points


## Una apertura: el enemigo se descubre de un lado. Toca la fila de abajo de
## ese lado en los últimos OPENING_WINDOW segundos. Fallar no hace daño.
## Devuelve los puntos para la ronda.
func _opening(side: int, beat_index: int) -> float:
	impact_at = _now() + OPENING_WINDUP
	telegraph_side = side
	telegraph_is_feint = false
	phase = &"opening"
	block_presses = 0
	block_locked_until = 0.0
	_ui_call(&"opening_telegraph", [side, OPENING_WINDUP, OPENING_WINDOW, beat_index])
	var hit: bool = false
	while true:
		var remaining: float = impact_at - _now()
		if remaining <= 0.0:
			break
		var ev: Array = await _next_event(remaining)
		# Los toques de la fila de arriba se ignoran en una apertura.
		if ev[0] == &"cell" and ev[1] >= 3:
			var tapped: int = ev[1] - 3
			if _now() < block_locked_until:
				_ui_call(&"opening_press", [tapped, false])
				continue
			block_presses += 1
			block_locked_until = _now() + BLOCK_RETRY_LOCK
			_ui_call(&"opening_press", [tapped, true])
			if tapped == side and impact_at - _now() <= OPENING_WINDOW:
				hit = true
	phase = &"busy"
	stats.openings_total += 1
	_ui_call(&"opening_feedback", [side, hit])
	if hit:
		stats.openings_hit += 1
		Sfx.play(&"block", 1.3)
		_settings.pulse(1.5)
		await _hitstop(OPENING_HITSTOP)
		await _damage_posture(POSTURE_OPENING)
	return POINTS_OPENING if hit else 0.0


# --- Utilidades ---------------------------------------------------------------

## Entrega lo que pasó a la memoria de ESTE rival (si es rival) y a tu piedra.
## Es el único lugar donde un duelo cambia algo fuera de sí mismo.
## Devuelve true si absorbiste un fragmento de piedra nuevo.
func _save_encounter() -> bool:
	_encounter.result = result
	_encounter.perfect_blocks = int(stats.perfect)
	_encounter.blocks = int(stats.blocked)
	_encounter.hits_taken = int(stats.hit)
	if _memory != null:
		_memory.record(_encounter)
	var absorbed: bool = Piedra.record.record(_encounter)
	Piedra.save()
	if _memory != null:
		memory_saved.emit(_memory)
	return absorbed


func _refresh() -> void:
	_ui.set_rival(_enemy.display_name, maxi(_enemy.hp, 0), _enemy.max_hp)
	_ui.set_stats(hp, PLAYER_MAX_HP, pa, PA_MAX, pm, PM_MAX)


## Espera el siguiente toque en la UI, o &"timeout" si pasa `timeout`.
## Devuelve [kind, value]. El _token invalida timers viejos.
func _next_event(timeout: float = -1.0) -> Array:
	_token += 1
	var my: int = _token
	if timeout > 0.0:
		get_tree().create_timer(timeout, false).timeout.connect(func() -> void:
			if my == _token:
				_ui.event.emit(&"timeout", -1))
	var ev: Array = await _ui.event
	_token += 1
	return ev


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


## "Hitstop": congelar el juego unos milisegundos al pegar. Es lo que hace
## que un golpe se SIENTA pesado (lo usan casi todos los juegos de pelea).
func _hitstop(seconds: float) -> void:
	Engine.time_scale = 0.05
	await get_tree().create_timer(seconds, false, false, true).timeout
	Engine.time_scale = 1.0


func _now() -> float:
	return Time.get_ticks_usec() / 1_000_000.0
