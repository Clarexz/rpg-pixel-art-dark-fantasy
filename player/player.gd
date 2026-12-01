class_name Player
extends CharacterBody3D
## Jugador en primera persona. No sabe nada de pantallas táctiles: recibe
## órdenes ("call down") desde quien lo controla (TouchControls o el teclado)
## y avisa lo que pasó con señales ("signal up").
##
## Analogía web: un componente "tonto" que recibe props/métodos y emite eventos.
## Así el mismo Player sirve con joystick táctil, teclado o un gamepad.

signal attacked(hit_something: bool)
signal scanned(target: Node3D)

@export var settings: ControlSettings

@export_group("Movimiento")
@export var walk_speed: float = 4.5
## Velocidad al correr (m/s). 6.5 = un 45% más que caminar, sin sentirse como un salto.
@export var sprint_speed: float = 6.5
## Segundos que hay que mantener el stick al fondo para empezar a correr
## (así no corres por accidente al empujar fuerte un momento).
@export var sprint_hold_time: float = 0.3
## Aceleración de caminar a correr (m/s²). 4 = de walk_speed a sprint_speed en ~0.5 s.
@export var run_accel_rate: float = 4.0
## Aceleración al caminar (m/s²). 18 = de 0 a walk_speed en ~0.25 s.
@export var accel_rate: float = 18.0
## Frenado (m/s²), también al cambiar de dirección de golpe. 30 = de walk_speed a 0 en ~0.15 s.
@export var decel_rate: float = 30.0
## Qué fracción de la aceleración/frenado queda en el aire.
@export var air_control: float = 0.35
@export var jump_velocity: float = 4.8

## Tamaño de una casilla en el modo "por casillas" (metros).
@export var grid_size: float = 2.0
## Segundos que tarda un paso / un giro en el modo por casillas.
@export var grid_step_time: float = 0.2
@export var grid_turn_time: float = 0.16

@export_group("Sensación de movimiento")
## Segundos para que el giro del stick de tanque llegue a su velocidad máxima.
@export var turn_accel_time: float = 0.12
## Segundos para que el giro del stick de tanque se detenga.
@export var turn_decel_time: float = 0.08
## Amplitud vertical del balanceo al caminar a walk_speed (metros). Al correr crece con la velocidad.
@export var bob_amplitude: float = 0.03
## Amplitud lateral del balanceo, relativa a la vertical (va a la mitad de la frecuencia).
@export var bob_side_ratio: float = 0.5
## Pasos por metro recorrido (0.8 = un paso cada 1.25 m).
@export var steps_per_meter: float = 0.8
## Velocidad horizontal mínima (m/s) para considerar que camina.
@export var bob_min_speed: float = 0.5
## Segundos que tarda el balanceo en aparecer / volver a su sitio al parar.
@export var bob_fade_in: float = 0.1
@export var bob_fade_out: float = 0.15
## Inclinación máxima de la cámara al girar con el stick de tanque (grados).
@export var turn_roll_degrees: float = 1.5
## Caída mínima (m/s) para que el aterrizaje se note.
@export var land_min_speed: float = 2.0
## Hundimiento de la cámara al aterrizar: con caída suave y con caída fuerte (metros).
@export var land_dip_min: float = 0.06
@export var land_dip_max: float = 0.10
## Velocidad de caída (m/s) a la que el hundimiento llega a land_dip_max.
@export var land_full_speed: float = 10.0
## Segundos que dura el hundimiento (baja y regresa).
@export var land_time: float = 0.2
## El arma se balancea esta vez más que la cámara.
@export var weapon_bob_scale: float = 1.4
## Qué tan rápido (1/s) alcanza el arma al balanceo de la cámara; menor = más retraso.
@export var weapon_follow_rate: float = 12.0
## Cuánto se queda atrás el arma al girar (metros, a giro máximo).
@export var weapon_turn_sway: float = 0.03
## Qué tan rápido (1/s) reacciona ese retraso del arma al giro.
@export var weapon_sway_rate: float = 8.0
## Volumen de los pasos y del aterrizaje (dB).
@export var step_volume_db: float = -14.0
@export var land_volume_db: float = -6.0

@export_group("Ataque")
@export var attack_range: float = 2.6
@export var attack_cooldown: float = 0.45
@export var scan_range: float = 25.0

## Dirección de movimiento pedida, en coordenadas del joystick:
## x = derecha, y = abajo (como la pantalla). Largo 0..1.
var move_input: Vector2 = Vector2.ZERO
var sprinting: bool = false
## Mientras sea true, ataca cada vez que termina el cooldown (mantener presionado).
var attack_held: bool = false
## Giro pedido por el stick de una mano (-1 izquierda .. 1 derecha).
var turn_input: float = 0.0
## true = moverse por casillas (pasos y giros de 90°) en vez de libre.
var grid_mode: bool = false
## false mientras hay un duelo: el jugador no camina ni ataca por su cuenta.
var controls_enabled: bool = true
## Dónde reaparece si pierde un duelo.
var spawn_transform: Transform3D

## Pasos dados al caminar (uno por cada punto bajo del balanceo).
var steps_taken: int = 0

var _grid_busy: bool = false
## Segundos seguidos que lleva pedido el sprint (ver sprint_hold_time).
var _sprint_held: float = 0.0
## Giro del stick de tanque suavizado (-1..1), con inercia.
var _turn_smooth: float = 0.0
## Avance del paso en "pasos" (la parte entera cuenta los pasos dados).
var _step_phase: float = 0.0
## 0..1: cuánto del balanceo se aplica (sube al caminar, baja al parar).
var _bob_weight: float = 0.0
## Velocidad horizontal relativa a walk_speed, para escalar la amplitud.
var _bob_speed_ratio: float = 0.0
var _land_timer: float = 0.0
var _land_dip: float = 0.0
var _was_airborne: bool = false
var _last_fall_speed: float = 0.0
var _weapon_bob: Vector2 = Vector2.ZERO
var _weapon_turn: float = 0.0
## Nodo intermedio que mece el arma sin pelear con los tweens de WeaponPivot.
var _weapon_sway: Node3D

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _pitch: float = 0.0
## Inclinación de la vista durante un duelo (radianes, negativo = abajo).
var duel_pitch: float = 0.0
var _weapon_home: Vector3
var _attack_timer: float = 0.0
var _jump_queued: bool = false
var _keyboard_was_moving: bool = false

@onready var _head: Node3D = $Head
@onready var _camera: Camera3D = $Head/Camera3D
@onready var _attack_ray: RayCast3D = $Head/Camera3D/AttackRay
@onready var _weapon: Node3D = $Head/Camera3D/WeaponPivot


func _ready() -> void:
	if settings == null:
		settings = ControlSettings.load_or_default()
	_attack_ray.target_position = Vector3(0, 0, -attack_range)
	# El arma cuelga de un nodo intermedio: el balanceo mueve ese nodo y
	# swing()/lower_weapon() siguen moviendo solo el arma.
	_weapon_sway = Node3D.new()
	_weapon_sway.name = "WeaponSway"
	_camera.add_child(_weapon_sway)
	_weapon.reparent(_weapon_sway, false)
	spawn_transform = global_transform
	apply_settings()


## Llamar después de cambiar `settings` (p. ej. desde el panel de ajustes).
func apply_settings() -> void:
	_camera.fov = settings.fov


## Gira la cámara. `drag` es lo que se movió el dedo, en píxeles de UI.
func add_look(drag: Vector2) -> void:
	var sens: float = settings.look_sensitivity
	rotate_y(deg_to_rad(-drag.x * sens))
	var y_sign: float = 1.0 if settings.invert_y else -1.0
	_pitch += deg_to_rad(drag.y * sens * settings.vertical_ratio * y_sign)
	_pitch = clampf(_pitch, deg_to_rad(-85.0), deg_to_rad(85.0))
	_head.rotation.x = _pitch


func jump() -> void:
	_jump_queued = true


func attack() -> void:
	if _attack_timer > 0.0 or not controls_enabled:
		return
	_attack_timer = attack_cooldown
	swing(1)
	_attack_ray.force_raycast_update()
	var hit: bool = false
	var target: Object = null
	if _attack_ray.is_colliding():
		target = _attack_ray.get_collider()
	if target == null or not target.has_method("take_hit"):
		target = _assist_target()
	if target and target.has_method("take_hit"):
		var push_dir: Vector3 = -_camera.global_basis.z
		target.take_hit(push_dir)
		hit = true
	# Golpe que conecta vibra más fuerte que un golpe al aire.
	settings.pulse(2.0 if hit else 0.6)
	attacked.emit(hit)


## Ayuda para una mano: sin poder mirar arriba/abajo es fácil fallar, así
## que si el rayo no pegó, buscamos un objetivo "asistible" cerca y enfrente.
func _assist_target() -> Node3D:
	var forward: Vector3 = -global_basis.z
	for node: Node in get_tree().get_nodes_in_group("assist_target"):
		var target: Node3D = node as Node3D
		var to_target: Vector3 = target.global_position - global_position
		to_target.y = 0.0
		if to_target.length() <= attack_range + 0.6 and forward.dot(to_target.normalized()) > 0.75:
			return target
	return null


## Busca el objetivo "escaneable" más centrado en la mira.
func scan() -> void:
	var forward: Vector3 = -_camera.global_basis.z
	var best: Node3D = null
	var best_dot: float = 0.9  # ~25° alrededor de la mira
	for node: Node in get_tree().get_nodes_in_group("scannable"):
		var target: Node3D = node as Node3D
		var to_target: Vector3 = target.global_position - _camera.global_position
		if to_target.length() > scan_range:
			continue
		var dot: float = forward.dot(to_target.normalized())
		if dot > best_dot:
			best_dot = dot
			best = target
	if best and best.has_method("reveal"):
		best.reveal()
	settings.pulse(1.0 if best else 0.4)
	scanned.emit(best)


# _physics_process corre a ritmo fijo (60/s). Aquí va todo lo que mueve
# cuerpos con colisiones.
func _physics_process(delta: float) -> void:
	_attack_timer = maxf(_attack_timer - delta, 0.0)
	if attack_held:
		attack()

	if not is_on_floor():
		velocity.y -= _gravity * delta
	if _jump_queued and is_on_floor() and controls_enabled:
		velocity.y = jump_velocity
		settings.pulse(0.5)
	_jump_queued = false

	if not controls_enabled:
		# En duelo la vista baja un poco para ver al enemigo de cuerpo entero.
		_pitch = lerpf(_pitch, duel_pitch, clampf(6.0 * delta, 0.0, 1.0))
		_head.rotation.x = _pitch
	elif settings.is_one_hand():
		# Con un pulgar no hay cómo mirar arriba/abajo: la vista se nivela sola.
		_pitch = lerpf(_pitch, 0.0, clampf(6.0 * delta, 0.0, 1.0))
		_head.rotation.x = _pitch

	if not controls_enabled or grid_mode:
		# En duelo o por casillas no caminamos libre: solo gravedad.
		velocity.x = 0.0
		velocity.z = 0.0
		_turn_smooth = 0.0
		_fall_before_slide()
		move_and_slide()
		_after_slide(delta, false)
		return

	# Stick de tanque: a los lados gira el cuerpo en vez de caminar de lado.
	# El giro tiene inercia: sube a la velocidad máxima y baja a 0 poco a poco.
	var turn_time: float = turn_accel_time if turn_input != 0.0 else turn_decel_time
	_turn_smooth = move_toward(_turn_smooth, turn_input, delta / maxf(turn_time, 0.001))
	if _turn_smooth != 0.0:
		rotate_y(deg_to_rad(-settings.tank_turn_speed * _turn_smooth * delta))

	# Joystick (x derecha, y abajo) -> dirección en el mundo relativa a
	# hacia dónde mira el jugador. "Arriba" en el joystick = adelante (-Z).
	var local: Vector3 = Vector3(move_input.x, 0.0, move_input.y)
	var wish: Vector3 = global_basis * local
	_sprint_held = _sprint_held + delta if sprinting else 0.0
	var running: bool = sprinting and _sprint_held >= sprint_hold_time
	var speed: float = sprint_speed if running else walk_speed
	var target_vel: Vector3 = wish * speed
	var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	# Aceleración al empujar, frenado al soltar o al pedir la dirección contraria
	# (así se "planta" antes de ir hacia el otro lado).
	var rate: float = decel_rate
	if wish.length_squared() > 0.0001 and horizontal.dot(target_vel) >= 0.0:
		rate = accel_rate
		# Pasar de caminar a correr es más lento que arrancar: el cuerpo "agarra vuelo".
		if running and horizontal.length() >= walk_speed * 0.98:
			rate = run_accel_rate
	if not is_on_floor():
		rate *= air_control
	horizontal = horizontal.move_toward(target_vel, rate * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	_fall_before_slide()
	move_and_slide()
	_after_slide(delta, true)


## Guarda la velocidad de caída antes de chocar con el suelo.
func _fall_before_slide() -> void:
	_last_fall_speed = -velocity.y
	_was_airborne = _was_airborne or not is_on_floor()


## Después de moverse: aterrizaje, avance de los pasos y balanceo.
func _after_slide(delta: float, free_walk: bool) -> void:
	var on_floor: bool = is_on_floor()
	if on_floor and _was_airborne:
		_was_airborne = false
		if _last_fall_speed > land_min_speed:
			_land(_last_fall_speed)
	elif not on_floor:
		_was_airborne = true

	var speed: float = Vector3(velocity.x, 0.0, velocity.z).length()
	var walking: bool = free_walk and on_floor and speed > bob_min_speed
	_bob_speed_ratio = speed / walk_speed
	if walking:
		var before: int = floori(_step_phase)
		_step_phase += speed * delta * steps_per_meter
		if floori(_step_phase) > before:
			_step()
	var fade: float = bob_fade_in if walking else bob_fade_out
	_bob_weight = move_toward(_bob_weight, 1.0 if walking else 0.0, delta / maxf(fade, 0.001))
	_land_timer = maxf(_land_timer - delta, 0.0)


## Un paso: golpe sordo y vibración leve.
func _step() -> void:
	steps_taken += 1
	Sfx.play(&"step", randf_range(0.9, 1.1), step_volume_db)
	settings.pulse(0.15)


## Aterrizaje: paso más fuerte y la cámara se hunde un poco.
func _land(fall_speed: float) -> void:
	Sfx.play(&"step", 0.8, land_volume_db)
	settings.pulse(0.6)
	_land_dip = remap(clampf(fall_speed, land_min_speed, land_full_speed), land_min_speed, land_full_speed, land_dip_min, land_dip_max)
	_land_timer = land_time


## Aplica el balanceo a la cámara y al arma. Corre cada fotograma (visual).
func _update_feel(delta: float) -> void:
	var enabled: bool = settings.head_bob and controls_enabled
	var cam_pos: Vector3 = Vector3.ZERO
	var roll: float = 0.0
	if enabled:
		var amp: float = bob_amplitude * clampf(_bob_speed_ratio, 0.0, sprint_speed / walk_speed) * _bob_weight
		# Punto bajo en cada número entero de _step_phase (ahí suena el paso).
		cam_pos.y = -amp * cos(TAU * _step_phase)
		cam_pos.x = amp * bob_side_ratio * sin(PI * _step_phase)
		if _land_timer > 0.0:
			cam_pos.y -= _land_dip * sin(PI * (1.0 - _land_timer / land_time))
		roll = -deg_to_rad(turn_roll_degrees) * _turn_smooth
	_camera.position = cam_pos
	_camera.rotation.z = roll

	# Arma: sigue el balanceo con retraso y un poco más amplio; al girar se queda atrás.
	var weapon_target: Vector2 = Vector2(cam_pos.x, cam_pos.y) * weapon_bob_scale
	_weapon_bob = _weapon_bob.lerp(weapon_target, 1.0 - exp(-weapon_follow_rate * delta))
	var turn_target: float = -weapon_turn_sway * _turn_smooth if enabled else 0.0
	_weapon_turn = lerpf(_weapon_turn, turn_target, 1.0 - exp(-weapon_sway_rate * delta))
	_weapon_sway.position = Vector3(_weapon_bob.x - cam_pos.x + _weapon_turn, _weapon_bob.y - cam_pos.y, 0.0)


# Controles de teclado + mouse para probar en la compu (no estorban en móvil).
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		add_look((event as InputEventMouseMotion).relative)
	elif event is InputEventKey and event.is_pressed() and not event.is_echo():
		match (event as InputEventKey).physical_keycode:
			KEY_SPACE:
				jump()
			KEY_F:
				attack()
			KEY_E:
				scan()
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_M:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	_update_feel(delta)
	if OS.has_feature("mobile"):
		return
	var keys: Vector2 = Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)),
	)
	if keys != Vector2.ZERO:
		if settings.is_one_hand():
			# Igual que el stick de una mano: A/D giran, W/S avanzan.
			turn_input = keys.x
			move_input = Vector2(0.0, keys.y)
		else:
			move_input = keys.normalized()
		sprinting = Input.is_physical_key_pressed(KEY_SHIFT)
	elif _keyboard_was_moving:
		move_input = Vector2.ZERO
		turn_input = 0.0
		sprinting = false
	_keyboard_was_moving = keys != Vector2.ZERO



# --- Modo por casillas -------------------------------------------------

func set_grid_mode(on: bool) -> void:
	grid_mode = on
	if on:
		snap_to_grid()


## Centra al jugador en su casilla y lo deja viendo a un punto cardinal.
func snap_to_grid() -> void:
	global_position.x = roundf(global_position.x / grid_size) * grid_size
	global_position.z = roundf(global_position.z / grid_size) * grid_size
	rotation.y = snappedf(rotation.y, PI / 2.0)


## Un paso adelante (1) o atrás (-1). Devuelve false si hay pared o está ocupado.
func grid_step(direction: int) -> bool:
	if _grid_busy or not controls_enabled:
		return false
	var forward: Vector3 = -global_basis.z
	forward.y = 0.0
	var motion: Vector3 = forward.normalized() * grid_size * float(direction)
	# test_move = "¿chocaría si me muevo así?" sin moverse de verdad.
	if test_move(global_transform, motion):
		settings.pulse(0.4)
		return false
	_grid_busy = true
	var tween: Tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(self, "global_position", global_position + motion, grid_step_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_callback(func() -> void: _grid_busy = false)
	settings.pulse(0.3)
	return true


## Giro de 90°: 1 = derecha, -1 = izquierda.
func grid_turn(direction: int) -> bool:
	if _grid_busy or not controls_enabled:
		return false
	_grid_busy = true
	var target: float = snappedf(rotation.y, PI / 2.0) - float(direction) * PI / 2.0
	var tween: Tween = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	tween.tween_property(self, "rotation:y", target, grid_turn_time) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_callback(func() -> void: _grid_busy = false)
	return true


# --- Duelo -----------------------------------------------------------------

## Voltea a ver en esa dirección (horizontal) de golpe.
func face_direction(direction: Vector3) -> void:
	rotation.y = atan2(-direction.x, -direction.z)
	_pitch = 0.0
	_head.rotation.x = 0.0


func camera_position() -> Vector3:
	return _camera.global_position


## Cuántas sacudidas de cámara ha recibido (para las pruebas).
var shakes_received: int = 0


## Sacudida de cámara. strength en metros (0.05 ya se nota).
func shake(strength: float = 0.06, duration: float = 0.18) -> void:
	shakes_received += 1
	var tween: Tween = create_tween()
	tween.tween_method(func(t: float) -> void:
		var amount: float = strength * (1.0 - t)
		_camera.h_offset = randf_range(-amount, amount)
		_camera.v_offset = randf_range(-amount, amount), 0.0, 1.0, duration)
	tween.tween_callback(func() -> void:
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0)


func respawn() -> void:
	global_transform = spawn_transform
	velocity = Vector3.ZERO
	if grid_mode:
		snap_to_grid()


## En duelo el arma se baja a la esquina para no tapar al enemigo (su
## pose de "preparar golpe" es el aviso principal). Al atacar sigue moviéndose.
func lower_weapon(lowered: bool) -> void:
	if _weapon_home == Vector3.ZERO:
		_weapon_home = _weapon.position
	var target: Vector3 = _weapon_home + (Vector3(0.12, -0.12, 0.0) if lowered else Vector3.ZERO)
	create_tween().tween_property(_weapon, "position", target, 0.25)


## Animación del arma. side: 0 = izquierda, 1 = centro, 2 = derecha.
func swing(side: int = 1) -> void:
	# Tween = animación por código, como element.animate() en la web.
	var wind: Vector3 = [Vector3(-20, 70, 40), Vector3(-80, 0, 0), Vector3(-20, -70, -40)][clampi(side, 0, 2)]
	var tween: Tween = create_tween()
	tween.tween_property(_weapon, "rotation_degrees", wind, 0.08)
	tween.tween_property(_weapon, "rotation_degrees", Vector3.ZERO, 0.22) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
