extends Node
## Prueba de "enemigos que pisan" (peso en el mundo):
## 1) el gólem acelera más lento que el lobo, 2) la dirección no gira en seco,
## 3) se cuentan pasos, 4) el pisotón del gólem sacude la cámara (y no si
## screen_shake está apagado), 5) un golpe primero empuja al enemigo antes de
## que empiece el duelo.
## Corre en CI con: godot --headless --path . res://tools/tests/enemy_weight_test.tscn

const WORLD: PackedScene = preload("res://world/world.tscn")

var _failures: PackedStringArray = []
var _world: World
var _player: Player
var _duel: Duel
var _golem: Enemy
var _wolf: Enemy
var _scav: Enemy


func _ready() -> void:
	RivalRegistry.save_enabled = false
	Piedra.save_enabled = false
	Inventory.save_enabled = false
	Piedra.use_record(PlayerRecord.new())
	_world = WORLD.instantiate() as World
	_world.start_zone = load(World.PRACTICE_ZONE)
	add_child(_world)
	_player = _world.get_node("Player")
	_duel = _world.get_node("Duel")
	_golem = _world.zone.get_node("Enemies/SlagGolem")
	_wolf = _world.zone.get_node("Enemies/AshWolf")
	_scav = _world.zone.get_node("Enemies/Scavenger")
	await _frames(10)
	_player.settings.haptics_enabled = false
	await test_acceleration()
	await test_turning()
	await test_steps_and_stomp()
	await test_knockback()
	if _failures.is_empty():
		print("ENEMY WEIGHT TEST OK")
		get_tree().quit(0)
	else:
		for f: String in _failures:
			printerr("ENEMY WEIGHT TEST FAIL: ", f)
		get_tree().quit(1)


## Deja a todos quietos e inofensivos (cooldown largo) menos a los que se prueban.
func _calm_all() -> void:
	for e: Enemy in [_golem, _wolf, _scav]:
		e.cooldown = 999.0
		e.current_speed = 0.0
		e.move_dir = Vector3.ZERO


func _chase(e: Enemy, player_offset: Vector3) -> void:
	_calm_all()
	e.cooldown = 0.0
	_player.global_position = e.global_position + player_offset
	e.state = Enemy.State.CHASE


func _time_to_90(e: Enemy) -> float:
	_chase(e, Vector3(0, 0, 9))
	var target: float = e.data.chase_speed * 0.9
	var t: float = 0.0
	while e.current_speed < target and t < 3.0 and e.state == Enemy.State.CHASE:
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
	e.state = Enemy.State.PATROL
	return t if e.current_speed >= target else INF


func test_acceleration() -> void:
	print("Paso 1: el gólem acelera más lento que el lobo")
	var t_wolf: float = await _time_to_90(_wolf)
	var t_golem: float = await _time_to_90(_golem)
	print("  lobo %.2f s, gólem %.2f s" % [t_wolf, t_golem])
	_check(t_wolf < INF and t_golem < INF, "alguno no llegó al 90%% de su velocidad (lobo %s, gólem %s)" % [t_wolf, t_golem])
	_check(t_golem > t_wolf, "el gólem debería tardar más que el lobo en llegar al 90%% (%.2f vs %.2f)" % [t_golem, t_wolf])


func test_turning() -> void:
	print("Paso 2: no gira en seco")
	_chase(_golem, Vector3(-9, 0, 0))
	_golem.current_speed = _golem.data.chase_speed
	_golem.move_dir = Vector3.RIGHT  # va hacia +X, el jugador quedó en -X: 180 grados
	var max_rate: float = deg_to_rad(_golem.data.turn_rate_deg)
	var t: float = 0.0
	var worst_excess: float = 0.0
	var turned: float = 0.0
	for i: int in 30:
		await get_tree().physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		turned = absf(Vector3.RIGHT.signed_angle_to(_golem.move_dir, Vector3.UP))
		worst_excess = maxf(worst_excess, turned - max_rate * t)
	print("  giró %.1f grados en %.2f s (tope %.1f)" % [rad_to_deg(turned), t, rad_to_deg(max_rate * t)])
	_check(worst_excess < deg_to_rad(5.0), "el gólem giró más rápido que su turn_rate_deg (exceso %.1f grados)" % rad_to_deg(worst_excess))
	_check(turned > deg_to_rad(10.0), "el gólem ni siquiera empezó a girar")
	_golem.state = Enemy.State.PATROL


func test_steps_and_stomp() -> void:
	print("Paso 3: pasos y pisotón")
	_player.settings.screen_shake = true
	_chase(_golem, Vector3(0, 0, 6))
	_golem.current_speed = 0.0
	var steps0: int = _golem.steps_taken
	var shakes0: int = _player.shakes_received
	await _until(func() -> bool: return _golem.steps_taken - steps0 >= 2 or _duel.is_active(), 6.0)
	_check(_golem.steps_taken - steps0 >= 1, "el gólem no dio pasos al caminar")
	_check(_player.shakes_received > shakes0, "con el jugador dentro del radio el pisotón no sacudió la cámara")
	_check(not _duel.is_active(), "el gólem alcanzó al jugador (la prueba no es válida)")
	# Con screen_shake apagado no hay sacudida.
	_golem.state = Enemy.State.PATROL
	_player.settings.screen_shake = false
	_chase(_golem, Vector3(0, 0, 6))
	_golem.current_speed = 0.0
	steps0 = _golem.steps_taken
	shakes0 = _player.shakes_received
	await _until(func() -> bool: return _golem.steps_taken - steps0 >= 2 or _duel.is_active(), 6.0)
	_check(_golem.steps_taken - steps0 >= 1, "el gólem no dio pasos (segunda vuelta)")
	_check(_player.shakes_received == shakes0, "con screen_shake apagado no debería haber sacudida")
	_golem.state = Enemy.State.PATROL
	_player.settings.screen_shake = true


func test_knockback() -> void:
	print("Paso 4: el primer golpe empuja antes del duelo")
	_calm_all()
	_scav.cooldown = 0.0
	_scav.state = Enemy.State.PATROL
	var start: Vector3 = _scav.global_position
	_player.global_position = start + Vector3(0, 0, 3.0)
	var engaged_at: Array[bool] = [false]
	var pos_at_engage: Array[Vector3] = [Vector3.ZERO]
	_scav.engaged.connect(func(e: Enemy, _adv: StringName) -> void:
		engaged_at[0] = true
		pos_at_engage[0] = e.global_position)
	var dir: Vector3 = Vector3(1, 0, 0)
	_scav.take_hit(dir)
	_scav.take_hit(dir)  # el segundo no debe disparar nada
	await _frames(3)
	_check(not engaged_at[0], "el duelo empezó antes de terminar el empujón")
	_check((_scav.global_position - start).dot(dir) > 0.0, "el enemigo no se movió en la dirección del golpe")
	await _until(func() -> bool: return engaged_at[0], 2.0)
	_check(engaged_at[0], "el duelo nunca empezó tras el golpe")
	var pushed: float = (pos_at_engage[0] - start).dot(dir)
	print("  empujado %.2f m" % pushed)
	_check(pushed > 0.25, "el empujón fue muy corto (%.2f m)" % pushed)
	await _until(func() -> bool: return _duel.is_active(), 2.0)
	_check(_duel.is_active(), "el duelo no arrancó después del empujón")
	await _until(func() -> bool: return is_equal_approx(Engine.time_scale, 1.0), 1.0)
	_check(is_equal_approx(Engine.time_scale, 1.0), "el hitstop no devolvió el tiempo normal")


# --- Ayudantes -------------------------------------------------------------------

func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures.append(message)


func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame


func _until(condition: Callable, timeout: float) -> void:
	var end: float = Time.get_ticks_msec() + timeout * 1000.0
	while not condition.call() and Time.get_ticks_msec() < end:
		await get_tree().physics_frame
