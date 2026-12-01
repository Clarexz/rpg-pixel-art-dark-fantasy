extends Node
## Prueba automática de la ronda del rival (turno del enemigo con beats):
## a) la ronda tiene round_beats beats, sin apertura en el beat 0, ~40% de
## aperturas, sin dos seguidas y es determinista con semilla,
## b) multiplier_for, c) ronda perfecta = x2 y el siguiente golpe pega doble,
## d) ronda sin tocar = x0.5 y las aperturas falladas no quitan vida,
## e) tocar en la ventana de una apertura acierta y antes no, f) el
## multiplicador vuelve a 1.0 al terminar tu turno, g) gólem: tras la carga
## el resto de la ronda son aperturas y sigue cargando.
## Los toques se mandan emitiendo la señal de la UI. Corre en CI con:
## godot --headless --path . res://tools/tests/round_test.tscn

const WORLD: PackedScene = preload("res://world/world.tscn")

var _failures: PackedStringArray = []
var _world: World
var _player: Player
var _duel: Duel
var _ui: DuelUI
var _enemy: Enemy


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
	_duel.rng.seed = 5
	await _run()
	if _failures.is_empty():
		print("ROUND TEST OK")
		get_tree().quit(0)
	else:
		for f: String in _failures:
			printerr("ROUND TEST FAIL: ", f)
		get_tree().quit(1)


func _run() -> void:
	# El carroñero: 4 beats por ronda (golpe, apertura, golpe, apertura).
	_enemy = _world.zone.get_node("Enemies/Scavenger")
	_player.global_position = _enemy.global_position + Vector3(0, 0, 2.0)
	_world._on_enemy_engaged(_enemy, &"player")
	await _until(func() -> bool: return _duel.phase == &"menu", 8.0)
	_check(_duel.phase == &"menu", "el duelo no llegó al menú (fase %s)" % _duel.phase)
	_check(_duel.round_multiplier == 1.0, "antes de la primera ronda el multiplicador debe ser 1.0")

	# a) La forma de la ronda.
	print("Paso 1: la ronda tiene round_beats beats, sin apertura al inicio y ~40% de aperturas.")
	var total: int = _enemy.data.round_beats
	var expected_openings: int = roundi(total * Duel.OPENING_RATIO)
	for n: int in 30:
		_duel._step = n % 4
		var beats: Array[Dictionary] = _duel._build_round()
		var openings: int = _duel.round_kinds.count(&"opening")
		_check(beats.size() == total and _duel.round_kinds.size() == total, "la ronda no tiene %d beats (%d)" % [total, beats.size()])
		_check(_duel.round_kinds[0] == &"strike", "el beat 0 no debe ser una apertura (%s)" % str(_duel.round_kinds))
		_check(openings == expected_openings, "aperturas: se esperaban %d y hay %d" % [expected_openings, openings])
		for i: int in range(1, _duel.round_kinds.size()):
			_check(not (_duel.round_kinds[i] == &"opening" and _duel.round_kinds[i - 1] == &"opening"),
					"dos aperturas seguidas (%s)" % str(_duel.round_kinds))
	_duel.rng.seed = 9
	_duel._step = 0
	var first: Array[Dictionary] = _duel._build_round()
	_duel.rng.seed = 9
	_duel._step = 0
	var second: Array[Dictionary] = _duel._build_round()
	_check(first.size() == second.size(), "la ronda no es determinista con semilla")
	for i: int in mini(first.size(), second.size()):
		_check(first[i].kind == second[i].kind and first[i].side == second[i].side, "la ronda difiere con la misma semilla (beat %d)" % i)

	# b) El multiplicador según el porcentaje.
	print("Paso 2: multiplier_for por tramos.")
	for pair: Array in [[0.0, 0.5], [0.39, 0.5], [0.4, 0.75], [0.6, 1.0], [0.8, 1.5], [0.99, 1.5], [1.0, 2.0]]:
		_check(is_equal_approx(Duel.multiplier_for(pair[0]), pair[1]), "multiplier_for(%.2f) debía ser %.2f y fue %.2f" % [pair[0], pair[1], Duel.multiplier_for(pair[0])])

	# c) Ronda perfecta: x2 y el golpe siguiente pega doble.
	print("Paso 3: ronda perfecta = x2 y el siguiente golpe hace HIT_DAMAGE x 2.")
	_duel._step = 0
	_duel.hp = Duel.PLAYER_MAX_HP
	_send(&"end", 0)
	await _play_round(true)
	_check(_duel.last_round_percent == 1.0, "la ronda perfecta no dio 100%% (%.2f, %s)" % [_duel.last_round_percent, str(_duel.round_points)])
	_check(_duel.round_multiplier == 2.0, "la ronda perfecta no dio x2 (%.2f)" % _duel.round_multiplier)
	_check(_duel.stats.openings_hit == _duel.stats.openings_total and _duel.stats.openings_total == expected_openings, "no se acertaron todas las aperturas (%s)" % _duel.stats)
	await _hit_and_check(Duel.HIT_DAMAGE * 2)

	# d) Ronda sin tocar nada: x0.5 y las aperturas no quitan vida.
	print("Paso 4: ronda sin tocar = x0.5, y las aperturas falladas no hacen daño.")
	_duel._step = 0
	_duel.hp = Duel.PLAYER_MAX_HP
	var hits0: int = _duel.stats.hit
	_send(&"end", 0)
	await _play_round(false)
	_check(_duel.last_round_percent == 0.0, "sin tocar no dio 0%% (%.2f)" % _duel.last_round_percent)
	_check(_duel.round_multiplier == 0.5, "sin tocar no dio x0.5 (%.2f)" % _duel.round_multiplier)
	_check(_duel.stats.hit - hits0 == _duel.round_kinds.count(&"strike"), "solo los golpes debían pegar (%d)" % (_duel.stats.hit - hits0))
	_check(_duel.hp < Duel.PLAYER_MAX_HP, "los golpes sin bloquear no hicieron daño")
	await _hit_and_check(roundi(Duel.HIT_DAMAGE * 0.5))

	# e) La ventana de la apertura.
	print("Paso 5: tocar en la ventana acierta; tocar antes de la ventana no.")
	_duel._step = 0
	_duel.hp = Duel.PLAYER_MAX_HP
	var hit0: int = _duel.stats.openings_hit
	_send(&"end", 0)
	await _until(func() -> bool: return _duel.phase == &"opening", 6.0)
	_check(_duel.phase == &"opening", "no llegó la primera apertura (fase %s)" % _duel.phase)
	_send(&"cell", 3 + _duel.telegraph_side)  # al inicio: fuera de la ventana
	await _until(func() -> bool: return _duel.phase != &"opening", 3.0)
	_check(_duel.stats.openings_hit == hit0, "tocar antes de la ventana no debía acertar")
	var seen: float = _duel.impact_at
	await _until(func() -> bool: return _duel.phase == &"opening" and _duel.impact_at > seen, 6.0)
	_check(_duel.phase == &"opening", "no llegó la segunda apertura (fase %s)" % _duel.phase)
	var wait: float = _duel.impact_at - Duel.OPENING_WINDOW * 0.5 - _now()
	if wait > 0.0:
		await _seconds(wait)
	_check(_duel.impact_at - _now() > 0.0, "no quedó tiempo en la ventana (la prueba va muy lenta)")
	_send(&"cell", 3 + _duel.telegraph_side)
	await _until(func() -> bool: return _duel.phase != &"opening", 3.0)
	_check(_duel.stats.openings_hit == hit0 + 1, "tocar en la ventana debía acertar (%s)" % _duel.stats)
	await _until(func() -> bool: return _duel.phase == &"menu", 15.0)
	_check(_duel.round_points.count(Duel.POINTS_OPENING) == 1, "solo la apertura acertada debía puntuar (%s)" % str(_duel.round_points))

	# f) El multiplicador dura solo tu turno.
	print("Paso 6: al terminar tu turno el multiplicador vuelve a 1.0.")
	_check(_duel.round_multiplier != 1.0, "esta ronda debía dejar un multiplicador distinto de 1.0")
	_send(&"end", 0)
	_check(_duel.round_multiplier == 1.0, "al terminar el turno el multiplicador no volvió a 1.0 (%.2f)" % _duel.round_multiplier)
	await _until(func() -> bool: return _duel.phase == &"menu", 15.0)
	# Rematar al carroñero y pasar al gólem.
	_enemy.hp = 1
	_send(&"menu", 0)
	await _until(func() -> bool: return _duel.phase == &"melee", 2.0)
	_send(&"cell", 3)
	await _until(func() -> bool: return not _duel.is_active(), 15.0)

	# g) Gólem: la carga convierte el resto de la ronda en aperturas.
	print("Paso 7: gólem: tras la carga, el resto de la ronda son aperturas y sigue cargando.")
	var golem: Enemy = _world.zone.get_node("Enemies/SlagGolem")
	_enemy = golem
	_player.global_position = golem.global_position + Vector3(0, 0, 2.0)
	_world._on_enemy_engaged(golem, &"player")
	await _until(func() -> bool: return _duel.phase == &"menu", 8.0)
	_duel._step = 0  # Puñetazo y luego Aplastar (cargado)
	_send(&"end", 0)
	await _play_round(false)
	_check(_duel.charging, "el gólem no quedó cargando")
	var kinds: Array[StringName] = _duel.round_kinds
	_check(kinds.size() == golem.data.round_beats, "la ronda del gólem no tiene %d beats (%s)" % [golem.data.round_beats, str(kinds)])
	_check(kinds[0] == &"strike", "el primer beat del gólem debía ser un golpe (%s)" % str(kinds))
	var strikes: int = kinds.count(&"strike")
	_check(strikes == 1, "antes de la carga solo cabía el Puñetazo (%s)" % str(kinds))
	for i: int in range(1, kinds.size()):
		_check(kinds[i] == &"opening", "tras la carga, el beat %d debía ser apertura (%s)" % [i, str(kinds)])
	_check(_duel.last_move.kind == EnemyMove.Kind.CHARGED, "el último movimiento debía ser el cargado")


## Juega la ronda del enemigo hasta que vuelve tu menú. perfect = bloquea cada
## golpe y acierta cada apertura; si no, no toca nada.
func _play_round(perfect: bool) -> void:
	await _until(func() -> bool: return _duel.phase in [&"rival", &"block", &"opening"], 3.0)
	var last_impact: float = -1.0
	var end: float = _now() + 20.0
	while _duel.phase != &"menu" and _duel.is_active() and _now() < end:
		var ph: StringName = _duel.phase
		if ph in [&"block", &"opening"] and _duel.impact_at != last_impact:
			last_impact = _duel.impact_at
			if perfect:
				var side: int = _duel.telegraph_side
				var lead: float = 0.1 if ph == &"block" else Duel.OPENING_WINDOW * 0.5
				var w: float = _duel.impact_at - lead - _now()
				if w > 0.0:
					await _seconds(w)
				_send(&"cell", side if ph == &"block" else side + 3)
			elif ph == &"opening":
				var hp_before: int = _duel.hp
				await _until(func() -> bool: return _duel.phase != &"opening", 2.0)
				_check(_duel.hp == hp_before, "una apertura fallada quitó vida (%d -> %d)" % [hp_before, _duel.hp])
		await _frames(1)


## Un golpe cuerpo a cuerpo en tu turno: debe quitar `expected` de vida.
func _hit_and_check(expected: int) -> void:
	_enemy.hp = _enemy.max_hp
	_send(&"menu", 0)
	await _until(func() -> bool: return _duel.phase == &"melee", 2.0)
	var before: int = _enemy.hp
	_send(&"cell", 4)
	await _until(func() -> bool: return _duel.phase == &"melee", 3.0)
	_check(before - _enemy.hp == expected, "el golpe debía hacer %d (hizo %d)" % [expected, before - _enemy.hp])
	_send(&"end", 0)
	await _until(func() -> bool: return _duel.phase in [&"rival", &"block", &"opening"], 3.0)
	_check(_duel.round_multiplier == 1.0, "al terminar tu turno el multiplicador no volvió a 1.0")
	await _until(func() -> bool: return _duel.phase == &"menu", 15.0)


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
