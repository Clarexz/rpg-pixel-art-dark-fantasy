extends Node
## Prueba automática de la postura del rival:
## a) al empezar vale 50% con ventaja tuya y 100% si te alcanzó,
## b) apertura acertada, bloqueo perfecto, bloqueo normal y tu golpe le quitan
## POSTURE_OPENING / POSTURE_PERFECT / POSTURE_BLOCK / POSTURE_HIT,
## c) mientras carga (gólem) todo se duplica y romperla corta la carga,
## d) romper a media ronda corta la ronda (sin golpes extra), el % y el
## multiplicador salen de los beats jugados,
## e) con la guardia rota el rival pierde su ronda y juegas 2 turnos seguidos
## con daño x1.5 (tope x3), y se avisa con bonus_turn (1,2) y (2,2),
## f) después vuelve con la postura llena (guard_recovered),
## g) regenera posture_regen al empezar su ronda,
## h) el carroñero se rompe con una ronda perfecta,
## i) romper en tu turno cuenta como el primero de los 2 turnos.
## Corre en CI con: godot --headless --path . res://tools/tests/posture_test.tscn

const WORLD: PackedScene = preload("res://world/world.tscn")

var _failures: PackedStringArray = []
var _world: World
var _player: Player
var _duel: Duel
var _ui: DuelUI
var _enemy: Enemy
## Cambios de postura vistos (nuevo - anterior), en orden.
var _deltas: Array[float] = []
var _sampling: bool = false
var _sample_id: int = 0
## Lo que Duel avisó con bonus_turn_started: [index, total].
var _bonus: Array = []
## Cuántas veces se recuperó la guardia, y la postura en ese momento.
var _recovered: int = 0
var _posture_at_recover: float = -1.0


func _ready() -> void:
	RivalRegistry.save_enabled = false
	Piedra.save_enabled = false
	Piedra.use_record(PlayerRecord.new())
	Inventory.save_enabled = false
	_world = WORLD.instantiate() as World
	_world.start_zone = load(World.PRACTICE_ZONE)
	add_child(_world)
	_player = _world.get_node("Player")
	_duel = _world.get_node("Duel")
	_ui = _duel.get_node("SafeArea/DuelUI")
	await _frames(10)
	_player.settings.haptics_enabled = false
	_duel.rng.seed = 21
	_duel.bonus_turn_started.connect(func(i: int, t: int) -> void: _bonus.append([i, t]))
	_duel.guard_recovered.connect(func() -> void:
		_recovered += 1
		_posture_at_recover = _duel.posture)
	await _run()
	if _failures.is_empty():
		print("POSTURE TEST OK")
		get_tree().quit(0)
	else:
		for f: String in _failures:
			printerr("POSTURE TEST FAIL: ", f)
		get_tree().quit(1)


func _run() -> void:
	# Lobo (te alcanzó): empieza con la postura llena.
	print("Paso 1: con ventaja del rival la postura empieza al 100%.")
	var wolf: Enemy = _world.zone.get_node("Enemies/AshWolf")
	_enemy = wolf
	_player.global_position = wolf.global_position + Vector3(0, 0, 2.0)
	_world._on_enemy_engaged(wolf, &"rival")
	_check(is_equal_approx(_duel.posture_max, float(wolf.data.posture_max)) and _duel.posture_max == 100.0, "el lobo debía tener posture_max 100 (%.1f)" % _duel.posture_max)
	_check(is_equal_approx(_duel.posture, _duel.posture_max), "con ventaja del rival la postura debía ser 100%% (%.1f)" % _duel.posture)
	_check(not _duel.guard_broken and _duel.broken_turns_left == 0, "no debía empezar rota")
	await _until(func() -> bool: return _duel.phase == &"menu", 40.0)
	_check(_duel.phase == &"menu", "el lobo no llegó a tu turno (fase %s)" % _duel.phase)
	await _kill()

	# Carroñero (ventaja tuya): empieza al 50%.
	print("Paso 2: con ventaja tuya la postura empieza al 50%.")
	var scav: Enemy = _world.zone.get_node("Enemies/Scavenger")
	_enemy = scav
	_player.global_position = scav.global_position + Vector3(0, 0, 2.0)
	_world._on_enemy_engaged(scav, &"player")
	_check(_duel.posture_max == 40.0, "el carroñero debía tener posture_max 40 (%.1f)" % _duel.posture_max)
	_check(is_equal_approx(_duel.posture, 20.0), "con ventaja tuya la postura debía ser 50%% = 20 (%.1f)" % _duel.posture)
	await _until(func() -> bool: return _duel.phase == &"menu", 8.0)
	_check(_duel.phase == &"menu", "el duelo no llegó al menú (fase %s)" % _duel.phase)

	# Para medir sin que se rompa: un máximo enorme.
	_duel.posture_max = 1000.0
	_duel.posture = 1000.0

	# b) Ronda perfecta: cada golpe -12 y cada apertura -20.
	print("Paso 3: bloqueo perfecto quita 12 y apertura acertada quita 20.")
	_duel._step = 0
	_start_sampling()
	_send(&"end", 0)
	await _play_round(0.1, true)
	_stop_sampling()
	_check_deltas([Duel.POSTURE_PERFECT, Duel.POSTURE_OPENING], 0.0, "ronda perfecta")
	_check(_duel.round_multiplier == 2.0, "la ronda perfecta debía dar x2 (%.2f)" % _duel.round_multiplier)

	# b) Tu golpe quita 8.
	print("Paso 4: tu golpe cuerpo a cuerpo quita 8.")
	_start_sampling()
	await _hit(Duel.HIT_DAMAGE * 2, true)
	_stop_sampling()
	_check(_deltas.size() == 1 and is_equal_approx(_deltas[0], -Duel.POSTURE_HIT), "un golpe debía quitar %.0f (%s)" % [Duel.POSTURE_HIT, str(_deltas)])

	# b) Bloqueo normal quita 4 (las aperturas falladas no quitan nada) y g) regenera.
	print("Paso 5: bloqueo normal quita 4; al empezar la ronda recupera posture_regen.")
	_duel.posture = 500.0
	_duel._step = 0
	_start_sampling()
	_send(&"end", 0)
	await _play_round(0.3, false)
	_stop_sampling()
	var regen: float = _duel.posture_max * float(scav.data.posture_regen)
	_check(not _deltas.is_empty() and is_equal_approx(_deltas[0], regen), "al empezar la ronda debía recuperar %.0f (%s)" % [regen, str(_deltas)])
	_deltas.remove_at(0)
	_check_deltas([Duel.POSTURE_BLOCK], 0.0, "bloqueo normal")

	# h) + d) Con el máximo real, una ronda perfecta rompe la guardia a media ronda.
	print("Paso 6: ronda perfecta del carroñero: se rompe a media ronda y la ronda se corta.")
	_duel.posture_max = float(scav.data.posture_max)
	_duel.posture = _duel.posture_max
	_duel._step = 0
	_duel._tactics.extra_strikes = 1  # si hubiera golpe extra, se notaría
	_enemy.hp = _enemy.max_hp
	_bonus.clear()
	var strikes0: int = int(_duel.stats.perfect + _duel.stats.blocked + _duel.stats.hit)
	_send(&"end", 0)
	await _play_round(0.1, true)
	var beats: int = _duel.round_kinds.size()
	_check(_duel.guard_broken and _duel.posture == 0.0, "la ronda perfecta debía romper la guardia (postura %.1f)" % _duel.posture)
	_check(_duel.broken_turns_left == 2 and _duel.stats.breaks == 1, "debía quedar rota 2 turnos y contar 1 ruptura (%d, %s)" % [_duel.broken_turns_left, str(_duel.stats)])
	_check(_duel.round_points.size() < beats, "la ronda debía cortarse (%d puntos de %d beats)" % [_duel.round_points.size(), beats])
	var played_strikes: int = 0
	for i: int in _duel.round_points.size():
		if _duel.round_kinds[i] == &"strike":
			played_strikes += 1
	var strikes1: int = int(_duel.stats.perfect + _duel.stats.blocked + _duel.stats.hit)
	_check(strikes1 - strikes0 == played_strikes, "no debía haber golpes extra (%d golpes, %d de la ronda)" % [strikes1 - strikes0, played_strikes])
	_check(_duel.last_round_percent == 1.0 and _duel.round_multiplier == 2.0, "el %% y el multiplicador salen de los beats jugados (%.2f, x%.2f)" % [_duel.last_round_percent, _duel.round_multiplier])
	_duel._tactics.extra_strikes = 0
	# e) Turno 1 de 2: daño x min(2.0 x 1.5, 3.0).
	print("Paso 7: guardia rota: el rival pierde su ronda y juegas 2 turnos con daño x1.5.")
	_check(_bonus == [[1, 2]], "bonus_turn debía avisar (1, 2) al empezar el primer turno (%s)" % str(_bonus))
	var recovered0: int = _recovered
	_check(_duel.phase == &"menu", "debía ser tu turno (fase %s)" % _duel.phase)
	await _hit(roundi(Duel.HIT_DAMAGE * minf(2.0 * Duel.BREAK_MULT, Duel.BREAK_MULT_CAP)))
	_check(_duel.posture == 0.0, "con la guardia rota la postura no debe cambiar")
	_check(_duel.guard_broken and _duel.broken_turns_left == 1, "tras el primer turno debía quedar 1 turno roto (%d)" % _duel.broken_turns_left)
	# El rival no juega: no hay ronda y vuelves a tener turno.
	var skipped1: bool = await _enemy_skipped()
	_check(skipped1, "el rival debía perder su ronda con la guardia rota")
	_check(_bonus == [[1, 2], [2, 2]], "bonus_turn debía avisar (2, 2) al empezar el segundo turno (%s)" % str(_bonus))
	_check(_recovered == recovered0, "la guardia no debía recuperarse todavía")
	# Segundo turno: el multiplicador de la ronda ya no vale; queda x1.5.
	await _hit(roundi(Duel.HIT_DAMAGE * Duel.BREAK_MULT))
	# f) Recupera la guardia y vuelve la ronda del rival.
	print("Paso 8: tras el segundo turno vuelve con la postura llena y juega su ronda.")
	await _until(func() -> bool: return _duel.phase in [&"rival", &"round_show"], 3.0)
	_check(_recovered == recovered0 + 1, "guard_recovered debía emitirse una vez (%d)" % (_recovered - recovered0))
	_check(not _duel.guard_broken and _duel.broken_turns_left == 0, "la guardia debía estar recuperada")
	_check(is_equal_approx(_posture_at_recover, _duel.posture_max), "al recuperarse la postura debía estar llena (%.1f)" % _posture_at_recover)
	_check(_duel.phase in [&"rival", &"round_show"], "el rival debía jugar su ronda (fase %s)" % _duel.phase)
	await _play_round(-1.0, false)
	await _kill()

	# c) Gólem: cargando, la postura baja el doble y romperla corta la carga.
	print("Paso 9: gólem cargando: todo daño de postura x2; romperla corta la carga y cuenta como turno 1.")
	var golem: Enemy = _world.zone.get_node("Enemies/SlagGolem")
	_enemy = golem
	_player.global_position = golem.global_position + Vector3(0, 0, 2.0)
	_world._on_enemy_engaged(golem, &"player")
	_check(_duel.posture_max == 120.0 and is_equal_approx(_duel.posture, 60.0), "el gólem debía empezar con 60 de 120 (%.1f de %.1f)" % [_duel.posture, _duel.posture_max])
	await _until(func() -> bool: return _duel.phase == &"menu", 8.0)
	_duel._step = 0  # Puñetazo y luego Aplastar (cargado)
	_send(&"end", 0)
	await _play_round(-1.0, false)
	_check(_duel.charging, "el gólem no quedó cargando")
	_duel.posture_max = 1000.0
	_duel.posture = 1000.0
	_start_sampling()
	await _hit(-1, true)
	_stop_sampling()
	_check(_deltas.size() == 1 and is_equal_approx(_deltas[0], -Duel.POSTURE_HIT * Duel.POSTURE_CHARGING_MULT), "cargando, un golpe debía quitar %.0f (%s)" % [Duel.POSTURE_HIT * Duel.POSTURE_CHARGING_MULT, str(_deltas)])
	# Ahora rompe la guardia con un golpe, a mitad de tu turno.
	_duel.posture = 10.0
	_bonus.clear()
	var breaks0: int = int(_duel.stats.breaks)
	await _hit(-1, true)
	_check(_duel.guard_broken and _duel.stats.breaks == breaks0 + 1, "el golpe debía romper la guardia")
	_check(not _duel.charging, "al romperse la guardia la carga debía cortarse")
	_check(_bonus == [[1, 2]], "romper en tu turno debía avisar bonus_turn (1, 2) al instante (%s)" % str(_bonus))
	_check(_duel.broken_turns_left == 2, "al romperse debían quedar 2 turnos (%d)" % _duel.broken_turns_left)
	# Ese turno cuenta como el primero: al terminarlo queda 1, el rival no juega y el siguiente es el 2.
	_send(&"end", 0)
	var skipped: bool = await _enemy_skipped()
	_check(skipped, "tras romper en tu turno el rival debía perder su ronda")
	_check(_bonus == [[1, 2], [2, 2]], "el siguiente turno debía avisar bonus_turn (2, 2) (%s)" % str(_bonus))
	_check(_duel.guard_broken and _duel.broken_turns_left == 1, "debía quedar 1 turno roto (%d)" % _duel.broken_turns_left)
	await _kill()


## Un golpe cuerpo a cuerpo en tu turno (menú -> melee -> cuadro 4). expected >= 0:
## debe quitar esa vida. Si stay = true, deja tu turno abierto (en melee).
func _hit(expected: int, stay: bool = false) -> void:
	_enemy.hp = _enemy.max_hp
	if _duel.phase != &"melee":
		await _until(func() -> bool: return _duel.phase == &"menu", 20.0)
		_send(&"menu", 0)
		await _until(func() -> bool: return _duel.phase == &"melee", 2.0)
	var before: int = _enemy.hp
	_send(&"cell", 4)
	await _until(func() -> bool: return _duel.phase == &"melee", 3.0)
	if expected >= 0:
		_check(before - _enemy.hp == expected, "el golpe debía hacer %d (hizo %d)" % [expected, before - _enemy.hp])
	if not stay:
		_send(&"end", 0)


## Después de terminar tu turno con la guardia rota: espera ~1.5 s y devuelve
## true si el rival NO jugó ronda (nunca hubo fase de ronda) y volvió tu menú.
func _enemy_skipped() -> bool:
	var end: float = _now() + 1.6
	var clean: bool = true
	while _now() < end:
		if _duel.phase in [&"rival", &"round_show", &"block", &"opening"]:
			clean = false
		if _duel.phase == &"menu" and _now() > end - 0.5:
			break
		await _frames(1)
	return clean and _duel.phase == &"menu"


## Comprueba los cambios de postura de una ronda con los beats de round_kinds:
## cada golpe resta `per_strike`, cada apertura resta `per_opening`.
## (strike_amount, opening_amount) en `amounts`; `extra` = lo que sobra (0).
func _check_deltas(amounts: Array, _extra: float, who: String) -> void:
	var want: Array[float] = []
	for k: StringName in _duel.round_kinds:
		if k == &"strike" or k == &"charged":
			want.append(-float(amounts[0]))
		elif k == &"opening" and amounts.size() > 1:
			want.append(-float(amounts[1]))
	_check(_deltas.size() == want.size(), "%s: se esperaban %d cambios y hubo %d (%s)" % [who, want.size(), _deltas.size(), str(_deltas)])
	for i: int in mini(_deltas.size(), want.size()):
		_check(is_equal_approx(_deltas[i], want[i]), "%s: el cambio %d debía ser %.0f y fue %.1f (%s)" % [who, i, want[i], _deltas[i], str(_deltas)])


## Remata al enemigo y espera a que termine el duelo.
func _kill() -> void:
	await _until(func() -> bool: return _duel.phase == &"menu", 25.0)
	_enemy.hp = 1
	if _duel.phase != &"melee":
		_send(&"menu", 0)
		await _until(func() -> bool: return _duel.phase == &"melee", 2.0)
	_send(&"cell", 3)
	await _until(func() -> bool: return not _duel.is_active(), 15.0)
	_check(not _duel.is_active(), "el duelo no terminó al rematar")


## Anota cada cambio de postura (nuevo - anterior) en _deltas.
func _start_sampling() -> void:
	_deltas.clear()
	_sampling = true
	_sample_id += 1
	var mine: int = _sample_id
	var last: float = _duel.posture
	while mine == _sample_id and _sampling:
		await get_tree().process_frame
		if mine == _sample_id and _duel.posture != last:
			_deltas.append(_duel.posture - last)
			last = _duel.posture


func _stop_sampling() -> void:
	_sampling = false
	_sample_id += 1
	await get_tree().process_frame


## Juega la ronda del enemigo hasta que vuelve tu menú. lead > 0: toca el bloqueo
## `lead` segundos antes del impacto (0.1 = perfecto, 0.3 = normal); lead < 0: no
## bloquea. open_hit: acierta las aperturas.
func _play_round(lead: float, open_hit: bool) -> void:
	await _until(func() -> bool: return _duel.phase in [&"rival", &"round_show", &"block", &"opening"], 3.0)
	var last_impact: float = -1.0
	var end: float = _now() + 30.0
	while _duel.phase != &"menu" and _duel.is_active() and _now() < end:
		var ph: StringName = _duel.phase
		if ph in [&"block", &"opening"] and _duel.impact_at != last_impact:
			last_impact = _duel.impact_at
			var side: int = _duel.telegraph_side
			if ph == &"block" and lead > 0.0:
				var w: float = _duel.impact_at - lead - _now()
				if w > 0.0:
					await _seconds(w)
				_send(&"cell", side)
			elif ph == &"opening" and open_hit:
				var w2: float = _duel.impact_at - Duel.OPENING_WINDOW * 0.5 - _now()
				if w2 > 0.0:
					await _seconds(w2)
				_send(&"cell", side + 3)
		await _frames(1)
	await _frames(2)


## Manda un toque directo a la UI (como si se hubiera pulsado el botón).
func _send(kind: StringName, value: int) -> void:
	_ui.event.emit(kind, value)


func _now() -> float:
	return Time.get_ticks_usec() / 1_000_000.0


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures.append(message)


func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame


func _seconds(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _until(condition: Callable, timeout: float) -> void:
	var end: float = Time.get_ticks_msec() + timeout * 1000.0
	while not condition.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
