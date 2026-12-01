extends Node
## Prueba de la sensación de movimiento: inercia al caminar, balanceo de la
## cámara, pasos y modo por casillas. Corre en CI con:
## godot --headless --path . res://tools/tests/movement_feel_test.tscn

const WORLD: PackedScene = preload("res://world/world.tscn")

var _failures: PackedStringArray = []
var _world: World
var _player: Player


func _ready() -> void:
	RivalRegistry.save_enabled = false
	Piedra.save_enabled = false
	_world = WORLD.instantiate() as World
	_world.start_zone = load(World.PRACTICE_ZONE)
	add_child(_world)
	_player = _world.get_node("Player")
	await _frames(10)
	_player.settings.haptics_enabled = false
	_player.settings.move_mode = ControlSettings.MODE_TWIN
	_world.apply_mode()
	await _frames(30)
	await _run()
	if _failures.is_empty():
		print("MOVEMENT FEEL TEST OK")
		get_tree().quit(0)
	else:
		for f: String in _failures:
			printerr("MOVEMENT FEEL TEST FAIL: ", f)
		get_tree().quit(1)


func _run() -> void:
	var cam: Camera3D = _player.get_node("Head/Camera3D")
	_player.settings.head_bob = true

	# 1) Aceleración: a los 0.1 s aún no llega; a los 0.4 s ya va a velocidad de caminar.
	_player.move_input = Vector2(0, -1)
	await _frames(6)
	var v_early: float = _hspeed()
	_check(v_early < _player.walk_speed * 0.6, "aceleró demasiado rápido (%.2f a 0.1 s)" % v_early)
	var steps_start: int = _player.steps_taken
	var moved_cam: bool = false
	var max_roll: float = 0.0
	for i: int in 18:
		await _frames(1)
		moved_cam = moved_cam or absf(cam.position.y) > 0.0001
	var v_late: float = _hspeed()
	_check(v_late >= _player.walk_speed * 0.95, "no llegó a velocidad de caminar a 0.4 s (%.2f)" % v_late)

	# 2) Balanceo y pasos mientras camina (hasta 1.5 s en total).
	for i: int in 60:
		await _frames(1)
		moved_cam = moved_cam or absf(cam.position.y) > 0.0001
	_check(moved_cam, "la cámara no se movió al caminar")
	_check(_player.steps_taken - steps_start >= 1, "no se contó ningún paso (%d)" % _player.steps_taken)

	# 3) Frenado: a los 0.25 s de soltar, ~0.
	_player.move_input = Vector2.ZERO
	await _frames(15)
	_check(_hspeed() < 0.05, "no frenó a los 0.25 s (%.2f)" % _hspeed())
	await _frames(30)
	_check(absf(cam.position.y) < 0.001 and absf(cam.rotation.z) < 0.001, "la cámara no volvió a su sitio al parar")

	# 3b) Correr: hay que mantener el sprint sprint_hold_time y la velocidad sube poco a poco.
	print("Paso 3b: correr pide mantener el stick al fondo y agarra vuelo suave.")
	_player.move_input = Vector2(0, -1)
	_player.sprinting = true
	await _frames(12)  # 0.2 s: todavía no corre
	_check(_hspeed() <= _player.walk_speed + 0.05, "empezó a correr antes de sprint_hold_time (%.2f)" % _hspeed())
	await _frames(30)  # 0.7 s: ya corre, pero aún no a tope
	_check(_hspeed() > _player.walk_speed + 0.2 and _hspeed() < _player.sprint_speed - 0.2,
			"el paso de caminar a correr no fue gradual (%.2f)" % _hspeed())
	await _frames(25)  # sin esperar de más: corriendo se llega pronto a una pared
	_check(absf(_hspeed() - _player.sprint_speed) < 0.1, "no llegó a sprint_speed (%.2f)" % _hspeed())
	_player.sprinting = false
	_player.move_input = Vector2.ZERO
	await _frames(40)

	# 4) Con head_bob apagado la cámara no se mueve, pero los pasos se cuentan.
	_player.settings.head_bob = false
	var steps_before: int = _player.steps_taken
	var cam_still: bool = true
	_player.move_input = Vector2(0, 1)
	for i: int in 70:
		await _frames(1)
		if cam.position != Vector3.ZERO or absf(cam.rotation.z) > 0.0001:
			cam_still = false
	_check(cam_still, "con head_bob apagado la cámara se movió")
	_check(_player.steps_taken > steps_before, "con head_bob apagado no se contaron pasos")
	_player.move_input = Vector2.ZERO
	_player.settings.head_bob = true
	await _frames(30)

	# 5) Giro con inercia: no llega de golpe a la velocidad máxima.
	_player.settings.move_mode = ControlSettings.MODE_TANK
	_world.apply_mode()
	await _frames(2)
	var yaw0: float = _player.rotation.y
	_player.turn_input = 1.0
	await _frames(3)
	var early_turn: float = absf(_player.rotation.y - yaw0)
	var full_3: float = deg_to_rad(_player.settings.tank_turn_speed) * 3.0 / 60.0
	_check(early_turn < full_3 * 0.7, "el giro no tiene inercia (%.4f vs %.4f)" % [early_turn, full_3])
	await _frames(20)
	_check(cam.rotation.z < -0.005, "la cámara no se inclinó al girar (%.4f)" % cam.rotation.z)
	_player.turn_input = 0.0
	await _frames(30)
	_check(absf(cam.rotation.z) < 0.001, "la cámara no se enderezó tras girar")

	# 6) Modo por casillas: un paso avanza grid_size.
	_player.settings.move_mode = ControlSettings.MODE_GRID
	_world.apply_mode()
	await _frames(5)
	var before: Vector3 = _player.global_position
	var ok: bool = _player.grid_step(1)
	await _frames(30)
	if ok:
		var dist: float = (_player.global_position - before).length()
		_check(absf(dist - _player.grid_size) < 0.05, "el paso por casillas no avanzó grid_size (%.2f)" % dist)
	else:
		# Pared enfrente: probar hacia atrás.
		before = _player.global_position
		_check(_player.grid_step(-1), "el modo por casillas no pudo dar ningún paso")
		await _frames(30)
		var dist2: float = (_player.global_position - before).length()
		_check(absf(dist2 - _player.grid_size) < 0.05, "el paso por casillas no avanzó grid_size (%.2f)" % dist2)


func _hspeed() -> float:
	return Vector3(_player.velocity.x, 0.0, _player.velocity.z).length()


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures.append(message)


func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().physics_frame
