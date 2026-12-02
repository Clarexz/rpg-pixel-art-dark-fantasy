extends Node
## Prueba automática de las reglas de turno y bloqueo del duelo:
## a) terminar el turno sin actuar conserva PA/PM (y la recarga normal),
## b) terminar el turno desde Cuerpo a cuerpo sin atacar, c) corregir un
## toque equivocado después de BLOCK_RETRY_LOCK cuenta como bloqueo normal,
## d) machacar (dos toques seguidos) rechaza el segundo, e) un solo toque
## justo es perfecto, f) cada golpe de un combo se resuelve por separado,
## g) el daño de un hechizo llega SPELL_TRAVEL después de la última nota.
## Los toques se mandan emitiendo la señal de la UI (no dependen de cómo se
## ven los botones). Corre en CI con:
## godot --headless --path . res://tools/tests/turn_rules_test.tscn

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
	# La postura no es lo que prueba este archivo: que no corte las rondas ni los turnos.
	for e: Enemy in _world.zone.get_node("Enemies").get_children():
		e.data.posture_max = 9999
	_duel.rng.seed = 5
	await _run()
	if _failures.is_empty():
		print("TURN RULES TEST OK")
		get_tree().quit(0)
	else:
		for f: String in _failures:
			printerr("TURN RULES TEST FAIL: ", f)
		get_tree().quit(1)


func _run() -> void:
	# El carroñero: golpe simple (paso 0) y combo de 2 (paso 1).
	_enemy = _world.zone.get_node("Enemies/Scavenger")
	_player.global_position = _enemy.global_position + Vector3(0, 0, 2.0)
	_world._on_enemy_engaged(_enemy, &"player")
	await _until(func() -> bool: return _duel.phase == &"menu", 8.0)
	_check(_duel.phase == &"menu", "el duelo no llegó al menú (fase %s)" % _duel.phase)

	# a) Terminar el turno sin hacer nada.
	print("Paso 1: terminar el turno sin actuar conserva PA y PM, y la recarga sigue igual.")
	_duel._step = 0
	var pa0: int = _duel.pa
	var pm0: int = _duel.pm
	_send(&"end", 0)
	await _until(func() -> bool: return _duel.phase in [&"rival", &"round_show", &"block"], 3.0)
	_check(_duel.phase in [&"rival", &"round_show", &"block"], "terminar el turno no pasó al rival (fase %s)" % _duel.phase)
	_check(_duel.pa == pa0 and _duel.pm == pm0, "terminar el turno gastó PA/PM (%d/%d -> %d/%d)" % [pa0, pm0, _duel.pa, _duel.pm])
	await _until(func() -> bool: return _duel.phase == &"menu", 10.0)
	_check(_duel.pa == mini(pa0 + Duel.PA_PER_TURN, Duel.PA_MAX), "los PA del siguiente turno no son los esperados (%d)" % _duel.pa)
	_check(_duel.pm == mini(pm0 + Duel.PM_PER_TURN, Duel.PM_MAX), "los PM del siguiente turno no son los esperados (%d)" % _duel.pm)

	# b) Cuerpo a cuerpo y terminar sin atacar.
	print("Paso 2: Cuerpo a cuerpo y terminar sin atacar termina el turno.")
	_duel._step = 0
	var attacks0: int = _duel.stats.attacks
	_send(&"menu", 0)
	await _until(func() -> bool: return _duel.phase == &"melee", 2.0)
	_check(_duel.phase == &"melee", "no se entró a Cuerpo a cuerpo (fase %s)" % _duel.phase)
	_send(&"end", 0)
	await _until(func() -> bool: return _duel.phase in [&"rival", &"round_show", &"block"], 3.0)
	_check(_duel.phase in [&"rival", &"round_show", &"block"], "terminar sin atacar no pasó el turno (fase %s)" % _duel.phase)
	_check(_duel.stats.attacks == attacks0, "terminar sin atacar contó un ataque")
	await _block_none()

	# c) Toque equivocado y corrección después del candado.
	print("Paso 3: toque equivocado temprano y luego el correcto = bloqueo normal.")
	_duel._step = 0
	await _to_enemy_turn()
	await _until(func() -> bool: return _duel.phase == &"block", 8.0)
	var blocked0: int = _duel.stats.blocked
	var perfect0: int = _duel.stats.perfect
	var side: int = _duel.telegraph_side
	_send(&"cell", (side + 1) % 3)
	await _seconds(Duel.BLOCK_RETRY_LOCK + 0.08)
	_check(_duel.impact_at - _now() > 0.05, "no quedó tiempo para corregir (la prueba va muy lenta)")
	_send(&"cell", side)
	_check(_duel.block_presses == 2, "el toque corregido no se aceptó (%d)" % _duel.block_presses)
	await _until(func() -> bool: return _duel.phase == &"menu", 10.0)
	_check(_duel.stats.blocked == blocked0 + 1, "corregir a tiempo no contó como bloqueo")
	_check(_duel.stats.perfect == perfect0, "corregir no debería ser perfecto")

	# d) Machacar: el segundo toque se rechaza.
	print("Paso 4: dos toques seguidos, el segundo se rechaza.")
	_duel._step = 0
	await _to_enemy_turn()
	await _until(func() -> bool: return _duel.phase == &"block", 8.0)
	blocked0 = _duel.stats.blocked
	perfect0 = _duel.stats.perfect
	side = _duel.telegraph_side
	_send(&"cell", side)
	await _frames(2)
	_send(&"cell", (side + 1) % 3)
	await _frames(2)
	_check(_duel.block_presses == 1, "el segundo toque seguido no se rechazó (%d)" % _duel.block_presses)
	await _until(func() -> bool: return _duel.phase == &"menu", 10.0)
	_check(_duel.stats.blocked + _duel.stats.perfect > blocked0 + perfect0, "el primer toque (correcto) debía contar")

	# e) Un solo toque justo = perfecto.
	print("Paso 5: un solo toque correcto dentro de la ventana = perfecto.")
	_duel._step = 0
	perfect0 = _duel.stats.perfect
	await _to_enemy_turn()
	await _block_perfect_now()
	await _until(func() -> bool: return _duel.phase == &"menu", 10.0)
	_check(_duel.stats.perfect == perfect0 + 1, "no salió el bloqueo perfecto (%s)" % _duel.stats)

	# f) Combo de 2 golpes (Doble tajo): cada golpe se resuelve por separado.
	print("Paso 6: combo: no tocar el primer golpe (recibido) y bloquear el segundo.")
	_duel._step = 1
	var hit0: int = _duel.stats.hit
	blocked0 = _duel.stats.blocked
	perfect0 = _duel.stats.perfect
	await _to_enemy_turn()
	await _until(func() -> bool: return _duel.phase == &"block", 8.0)
	var first_impact: float = _duel.impact_at
	await _until(func() -> bool: return _duel.stats.hit == hit0 + 1, 4.0)
	_check(_duel.stats.hit == hit0 + 1, "el primer golpe del combo no contó como recibido")
	await _until(func() -> bool: return _duel.phase == &"block" and _duel.impact_at > first_impact, 6.0)
	_check(_duel.block_presses == 0, "los toques de un golpe pasaron al siguiente (%d)" % _duel.block_presses)
	await _block_perfect_now()
	await _until(func() -> bool: return _duel.phase == &"menu", 10.0)
	_check(_duel.stats.hit == hit0 + 1, "el segundo golpe del combo no debía pegar (%d)" % (_duel.stats.hit - hit0))
	_check(_duel.stats.blocked + _duel.stats.perfect == blocked0 + perfect0 + 1, "el segundo golpe del combo no contó como bloqueo")

	# g) Fuego: el daño llega SPELL_TRAVEL después de la última nota.
	print("Paso 7: Fuego: el daño llega después del viaje de las runas.")
	_duel._step = 0
	_duel.pm = Duel.PM_MAX
	_send(&"menu", 1)
	await _until(func() -> bool: return _duel.phase == &"spell_pick", 2.0)
	_send(&"spell", 0)
	await _until(func() -> bool: return _duel.phase == &"song", 2.0)
	var song: Array = Duel.SPELLS[0].song
	for n: int in song:
		await _seconds(0.2)
		_send(&"cell", n)
	var t_last: float = _now()
	var hp0: int = _enemy.hp
	await _seconds(Duel.SPELL_TRAVEL * 0.5)
	_check(_enemy.hp == hp0, "el daño del hechizo llegó antes de las runas (%d -> %d)" % [hp0, _enemy.hp])
	await _seconds(maxf(Duel.SPELL_TRAVEL + 0.4 - (_now() - t_last), 0.0))
	_check(_enemy.hp < hp0, "el hechizo no hizo daño después del viaje (%d)" % _enemy.hp)


## Manda un toque directo a la UI (como si se hubiera pulsado el botón).
func _send(kind: StringName, value: int) -> void:
	_ui.event.emit(kind, value)


## Termina el turno sin actuar (para llegar al turno del enemigo).
func _to_enemy_turn() -> void:
	_send(&"end", 0)
	await _until(func() -> bool: return _duel.phase in [&"rival", &"round_show", &"block"], 3.0)


## Deja pasar el turno del enemigo sin bloquear hasta volver al menú.
func _block_none() -> void:
	await _until(func() -> bool: return _duel.phase == &"menu", 12.0)


## En la fase de bloqueo: tocar el lado correcto justo antes del impacto.
func _block_perfect_now() -> void:
	await _until(func() -> bool: return _duel.phase == &"block", 8.0)
	var side: int = _duel.telegraph_side
	var wait: float = _duel.impact_at - 0.1 - _now()
	if wait > 0.0:
		await _seconds(wait)
	_send(&"cell", side)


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
