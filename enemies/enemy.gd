class_name Enemy
extends CharacterBody3D
## Un enemigo en el mundo: un sprite pixel art (billboard) que patrulla, te
## nota, te persigue y, al alcanzarte, empieza el duelo. Sirve igual para
## enemigos comunes y para rivales: lo que cambia es su `data`
## (EnemyData o RivalData). Las reglas del duelo viven en combat/duel.gd;
## aquí solo hay movimiento y animaciones.
##
## Máquina de estados (como un useReducer con estos estados):
##   PATROL -> (te ve) NOTICE -> (se llena el "!") CHASE -> (te alcanza) duelo
##   Si le pegas primero en cualquier momento: duelo con ventaja tuya.

signal engaged(enemy: Enemy, advantage: StringName)  # &"player" o &"rival"

enum State { PATROL, NOTICE, CHASE, COMBAT, DEAD }

## Cuadros de la tira del sprite (ver tools/art/make_enemy_sprites.py).
const F_IDLE_A: int = 0
const F_IDLE_B: int = 1
const F_WINDUP: int = 2
const F_STRIKE: int = 3
const F_HURT: int = 4
const F_DOWN: int = 5
const GRAVITY: float = 18.0

@export var data: EnemyData
## A esta distancia (m) la piedra empieza a vibrar.
@export var sense_radius: float = 10.0
## A esta distancia te ve y empieza a llenarse su "!".
@export var sight_radius: float = 6.5
## Segundos viéndote antes de perseguirte.
@export var notice_time: float = 0.9
## Si te alejas más que esto mientras te persigue, se rinde.
@export var give_up_radius: float = 13.0
## A esta distancia te alcanza y empieza el duelo (emboscada).
@export var catch_radius: float = 1.5
## Qué tan lejos de su casa pasea.
@export var patrol_radius: float = 3.0
@export var walk_speed: float = 1.0
## Segundos para reaparecer después de vencerlo (prototipo).
@export var respawn_time: float = 15.0
## Regla "nada de arte": en vez del sprite, se ve un bloque rojo simple (1 x 1.8 x 1 m
## para un carroñero; más grande si el sprite es más grande). Solo cambia lo que ves.
@export var placeholder_block: bool = false
@export_group("Peso")
## A esta distancia (m) todavía se oye su paso; más lejos, silencio.
@export var step_hear_radius: float = 12.0
## Segundos que tarda el sprite en recuperarse del aplastón de un paso.
@export var squash_time: float = 0.12
## Partículas de polvo por paso.
@export var dust_amount: int = 6
## Segundos de vida del polvo.
@export var dust_lifetime: float = 0.4
## Duración (s) del temblor de cámara de un pisotón.
@export var stomp_shake_time: float = 0.15
## Vibración (multiplicador de Settings.pulse) de un pisotón pegado a ti.
@export var stomp_pulse: float = 0.8
## Qué tan rápido (por segundo) se apaga el rebote al detenerse.
@export var bounce_fade: float = 8.0
## Metros que sale empujado al recibir tu primer golpe.
@export var knock_distance: float = 0.5
## Segundos que dura ese empujón.
@export var knock_time: float = 0.15
## Segundos reales de hitstop (tiempo casi detenido) al recibir tu primer golpe.
@export var hitstop_time: float = 0.06

var state: State = State.PATROL
var display_name: String = ""
var max_hp: int = 90
var hp: int = 90
## Mientras sea > 0 no te persigue ni inicia duelos (después de huir o pelear).
var cooldown: float = 0.0
## Hacia dónde es "derecha" desde los ojos del jugador durante el duelo.
var view_right: Vector3 = Vector3.RIGHT

var _home: Transform3D
var _target: Vector3
var _wait: float = 0.0
var _notice: float = 0.0
var _anim: float = 0.0
var _pose_lock: float = 0.0
var _charging: bool = false
var _sprite_base: Vector3
var _tween: Tween
## Velocidad horizontal propia (rapidez y dirección), con inercia.
var current_speed: float = 0.0
var move_dir: Vector3 = Vector3.ZERO
## Pasos dados (para las pruebas).
var steps_taken: int = 0
var _ref_speed: float = 1.0
var _step_phase: float = 0.0
var _last_pos: Vector3
var _squash: float = 0.0
var _bounce_amp: float = 0.0
var _knock_left: float = 0.0
var _knock_dir: Vector3 = Vector3.ZERO
var _dust: CPUParticles3D
## Material del bloque rojo (solo si placeholder_block).
var _block_mat: StandardMaterial3D

@onready var _sprite: Sprite3D = $Sprite
@onready var _guard: MeshInstance3D = $Guard
@onready var _label: Label3D = $Label
@onready var _shape: CollisionShape3D = $CollisionShape3D
## Busca caminos alrededor de paredes si la zona tiene mapa de navegación.
@onready var _agent: NavigationAgent3D = $NavigationAgent3D


func _ready() -> void:
	add_to_group("enemy")
	add_to_group("assist_target")
	_home = global_transform
	_target = global_position
	display_name = data.display_name
	max_hp = data.max_hp
	hp = max_hp
	_sprite.texture = data.sprite
	_sprite.hframes = 6
	_sprite.pixel_size = data.pixel_size
	# Los pies (fila 47 de 48) quedan en el piso.
	_sprite.position.y = 24.0 * data.pixel_size
	_sprite_base = _sprite.position
	_label.position.y = 48.0 * data.pixel_size + 0.3
	_guard.position.y = 24.0 * data.pixel_size
	_guard.hide()
	_label.text = ""
	_last_pos = global_position
	_make_dust()
	if placeholder_block:
		_show_placeholder_block()


## El bloque copia cada cuadro el color (modulate) del sprite oculto, así que
## también muestra los destellos del golpe y la alarma.
func _process(_delta: float) -> void:
	if _block_mat:
		_block_mat.albedo_color = Color(0.85, 0.1, 0.08) * _sprite.modulate


## Esconde el sprite y pone un bloque rojo sin luz del tamaño del sprite.
func _show_placeholder_block() -> void:
	_sprite.hide()
	var height: float = 48.0 * data.pixel_size
	var width: float = height * 0.55
	var block: MeshInstance3D = MeshInstance3D.new()
	block.name = "PlaceholderBlock"
	var box: BoxMesh = BoxMesh.new()
	box.size = Vector3(width, height, width)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.85, 0.1, 0.08)
	box.material = mat
	_block_mat = mat
	block.mesh = box
	block.position.y = height * 0.5
	block.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(block)


func is_rival() -> bool:
	return data.is_rival()


func _physics_process(delta: float) -> void:
	_anim += delta
	_pose_lock = maxf(_pose_lock - delta, 0.0)
	if state == State.COMBAT or state == State.DEAD:
		current_speed = 0.0
		_last_pos = global_position
		_idle_frame(delta)
		return
	if _knock_left > 0.0:
		_knock_step(delta)
		return
	cooldown = maxf(cooldown - delta, 0.0)
	var player: Node3D = get_tree().get_first_node_in_group("player") as Node3D
	var to_player: Vector3 = Vector3.ZERO
	var dist: float = INF
	if player:
		to_player = player.global_position - global_position
		to_player.y = 0.0
		dist = to_player.length()
	var can_hunt: bool = cooldown <= 0.0 and player != null and player.get("controls_enabled") != false

	var move: Vector3 = Vector3.ZERO
	match state:
		State.PATROL:
			move = _patrol(delta)
			if can_hunt and dist < sight_radius:
				state = State.NOTICE
		State.NOTICE:
			if not can_hunt or dist > sight_radius + 1.0:
				state = State.PATROL
			else:
				_notice += delta
				if _notice >= notice_time:
					state = State.CHASE
					Sfx.play(&"windup", 0.8)
		State.CHASE:
			if not can_hunt or dist > give_up_radius:
				state = State.PATROL
				_target = _home.origin
			elif dist < catch_radius:
				_notice = 0.0
				engaged.emit(self, &"rival")
				return
			else:
				move = _steer_to(player.global_position) * data.chase_speed
	if state != State.NOTICE and state != State.CHASE:
		_notice = maxf(_notice - delta * 2.0, 0.0)
	_update_alarm()

	_update_velocity(move, delta)
	velocity.x = move_dir.x * current_speed
	velocity.z = move_dir.z * current_speed
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	_walk_frame(current_speed > 0.1)
	_track_steps(delta, player)


## Velocidad con inercia: la dirección gira hacia la deseada a lo más
## turn_rate_deg por segundo, y la rapidez acelera en accel_time y frena en
## la mitad de ese tiempo. La navegación solo dice a dónde quiere ir.
func _update_velocity(move: Vector3, delta: float) -> void:
	var want: float = move.length()
	if want > 0.01:
		_ref_speed = want
		var want_dir: Vector3 = move / want
		if current_speed < 0.05 or move_dir == Vector3.ZERO:
			move_dir = want_dir
		else:
			var max_turn: float = deg_to_rad(data.turn_rate_deg) * delta
			var angle: float = move_dir.signed_angle_to(want_dir, Vector3.UP)
			move_dir = move_dir.rotated(Vector3.UP, clampf(angle, -max_turn, max_turn))
	var accel: float = _ref_speed / maxf(data.accel_time, 0.001)
	var rate: float = accel if want > current_speed else accel * 2.0
	current_speed = move_toward(current_speed, want, rate * delta)


## Cuenta pasos por distancia recorrida; en cada paso entero: aplastón,
## polvo, sonido y pisotón. También anima el rebote del sprite.
func _track_steps(delta: float, player: Node3D) -> void:
	var moved: Vector3 = global_position - _last_pos
	moved.y = 0.0
	_last_pos = global_position
	var walking: bool = current_speed > 0.1
	if walking:
		var before: int = int(floor(_step_phase))
		_step_phase += moved.length() * data.steps_per_meter
		if int(floor(_step_phase)) > before:
			_on_step(player)
	_bounce_amp = 1.0 if walking else maxf(_bounce_amp - bounce_fade * delta, 0.0)
	_squash = maxf(_squash - delta / maxf(squash_time, 0.001), 0.0)
	# Rebote y aplastón solo fuera del duelo y sin tween de pose activo.
	if _pose_lock > 0.0 or (_tween != null and _tween.is_valid() and _tween.is_running()):
		return
	var bounce: float = absf(sin(PI * _step_phase)) * data.step_bounce * _bounce_amp
	_sprite.position = _sprite_base + Vector3(0.0, bounce, 0.0)
	var squash: float = data.step_squash * _squash
	_sprite.scale = Vector3(1.0 + squash, 1.0 - squash, 1.0)


func _on_step(player: Node3D) -> void:
	steps_taken += 1
	_squash = 1.0
	if _dust != null:
		_dust.restart()
	var dist: float = INF
	if player != null:
		dist = Vector2(player.global_position.x - global_position.x,
				player.global_position.z - global_position.z).length()
	# Sfx no es 3D: el volumen baja con la distancia (0 dB pegado, silencio lejos).
	if dist < step_hear_radius:
		var volume: float = maxf(linear_to_db(1.0 - dist / step_hear_radius), -40.0)
		Sfx.play(&"step", data.step_pitch * randf_range(0.95, 1.05), volume)
	if data.stomp_radius > 0.0 and dist < data.stomp_radius:
		var p: Player = player as Player
		if p != null and p.settings != null and p.settings.screen_shake:
			var near: float = 1.0 - dist / data.stomp_radius
			p.shake(data.stomp_shake * near, stomp_shake_time)
			p.settings.pulse(stomp_pulse * near)


## Una sola ráfaga de polvo ceniza por enemigo, reutilizada con restart().
func _make_dust() -> void:
	_dust = CPUParticles3D.new()
	_dust.emitting = false
	_dust.one_shot = true
	_dust.amount = dust_amount
	_dust.lifetime = dust_lifetime
	_dust.explosiveness = 1.0
	_dust.local_coords = false
	_dust.direction = Vector3.UP
	_dust.spread = 70.0
	_dust.initial_velocity_min = 0.5
	_dust.initial_velocity_max = 1.1
	_dust.gravity = Vector3(0.0, -1.5, 0.0)
	_dust.position = Vector3(0.0, 0.05, 0.0)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.vertex_color_use_as_albedo = true
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.14, 0.14)
	quad.material = mat
	_dust.mesh = quad
	var fade: Gradient = Gradient.new()
	fade.set_color(0, Color(0.6, 0.55, 0.5, 0.8))  # gris cálido, ceniza
	fade.set_color(1, Color(0.6, 0.55, 0.5, 0.0))
	_dust.color_ramp = fade
	add_child(_dust)


## Empujón de primer golpe: avanza knock_distance en knock_time y luego
## empieza el duelo.
func _knock_step(delta: float) -> void:
	_knock_left -= delta
	velocity.x = _knock_dir.x * knock_distance / knock_time
	velocity.z = _knock_dir.z * knock_distance / knock_time
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	_last_pos = global_position
	if _knock_left <= 0.0:
		_knock_left = 0.0
		velocity = Vector3.ZERO
		engaged.emit(self, &"player")


func _hitstop() -> void:
	Engine.time_scale = 0.05
	await get_tree().create_timer(hitstop_time, false, false, true).timeout
	Engine.time_scale = 1.0


func _patrol(delta: float) -> Vector3:
	var to: Vector3 = _target - global_position
	to.y = 0.0
	# Llegó, o el punto quedó dentro de una pared y ya está lo más cerca posible.
	var stuck: bool = _has_navigation() and _agent.target_position.is_equal_approx(_target) \
			and _agent.is_navigation_finished()
	if to.length() < 0.3 or stuck:
		_wait -= delta
		if _wait <= 0.0:
			var a: float = randf() * TAU
			_target = _home.origin + Vector3(cos(a), 0.0, sin(a)) * randf_range(0.5, patrol_radius)
			_wait = randf_range(1.0, 2.5)
		return Vector3.ZERO
	return _steer_to(_target) * walk_speed


## Dirección (horizontal, de largo 1) para llegar a `point`. Si la zona tiene
## mapa de navegación, sigue el camino que rodea paredes; si no, va derecho.
func _steer_to(point: Vector3) -> Vector3:
	var straight: Vector3 = point - global_position
	straight.y = 0.0
	if _has_navigation():
		_agent.target_position = point
		var next: Vector3 = _agent.get_next_path_position() - global_position
		next.y = 0.0
		if next.length() > 0.05:
			return next.normalized()
	return straight.normalized() if straight.length() > 0.001 else Vector3.ZERO


func _has_navigation() -> bool:
	var map: RID = _agent.get_navigation_map()
	return map.is_valid() and NavigationServer3D.map_get_iteration_id(map) > 0 \
			and not NavigationServer3D.map_get_regions(map).is_empty()


func _update_alarm() -> void:
	var alarm: float = 1.0 if state == State.CHASE else clampf(_notice / notice_time, 0.0, 1.0)
	_label.text = "!" if alarm > 0.05 else ""
	_label.modulate.a = alarm
	if _pose_lock <= 0.0:
		_sprite.modulate = Color.WHITE.lerp(Color(1.0, 0.75, 0.7), alarm * 0.5)


func _walk_frame(walking: bool) -> void:
	if _pose_lock > 0.0:
		return
	var speed: float = 6.0 if walking else 2.0
	_sprite.frame = F_IDLE_A if int(_anim * speed) % 2 == 0 else F_IDLE_B


func _idle_frame(_delta: float) -> void:
	if state == State.DEAD or _pose_lock > 0.0 or _charging:
		return
	_sprite.frame = F_IDLE_A if int(_anim * 2.0) % 2 == 0 else F_IDLE_B


## Qué tan cerca está el jugador: 0 = fuera del radio, 1 = encima.
func closeness_to(point: Vector3) -> float:
	if state == State.DEAD or state == State.COMBAT or cooldown > 0.0:
		return 0.0
	var d: float = Vector3(point.x - global_position.x, 0.0, point.z - global_position.z).length()
	return clampf(1.0 - d / sense_radius, 0.0, 1.0)


## Golpe en exploración (lo llama Player.attack): ¡primer golpe!
func take_hit(push_dir: Vector3) -> void:
	if state == State.COMBAT or state == State.DEAD or cooldown > 0.0 or _knock_left > 0.0:
		return
	_notice = 0.0
	var flat: Vector3 = Vector3(push_dir.x, 0.0, push_dir.z)
	_knock_dir = flat.normalized() if flat.length() > 0.001 else Vector3.ZERO
	_knock_left = knock_time
	current_speed = 0.0
	_label.text = ""
	_reset_pose()
	_pose(F_HURT, knock_time + 0.05)
	_flash(Color(3, 3, 3), 0.2)
	_hitstop()


# --- Animaciones del duelo ------------------------------------------------

func enter_duel(spot: Vector3, look_at_point: Vector3) -> void:
	state = State.COMBAT
	_notice = 0.0
	_charging = false
	_label.text = ""
	_sprite.modulate = Color.WHITE
	velocity = Vector3.ZERO
	current_speed = 0.0
	_knock_left = 0.0
	global_position = spot
	var look: Vector3 = Vector3(look_at_point.x, spot.y, look_at_point.z)
	if spot.distance_to(look) > 0.01:
		look_at(look, Vector3.UP, true)


func leave_duel(result: StringName) -> void:
	_charging = false
	_reset_pose()
	global_transform = _home
	_last_pos = global_position
	current_speed = 0.0
	_target = _home.origin
	match result:
		&"win":
			state = State.DEAD
			visible = false
			_shape.disabled = true
			get_tree().create_timer(respawn_time, false).timeout.connect(_respawn)
		&"fled":
			state = State.PATROL
			cooldown = 6.0
		_:
			state = State.PATROL
			cooldown = 3.0


func _respawn() -> void:
	hp = max_hp
	state = State.PATROL
	visible = true
	_shape.disabled = false
	cooldown = 2.0


## Aviso antes de un golpe: pose de "preparando" inclinado hacia ese lado.
func telegraph(side: int, windup: float) -> void:
	_pose(F_WINDUP, windup)
	_lean(side, 0.35, windup * 0.6)
	_tint(Color(1.0, 0.6, 0.4), windup)


## Finta: cambia de lado a medio aviso.
func feint_switch(side: int, remaining: float) -> void:
	_pose(F_WINDUP, remaining)
	_lean(side, 0.45, minf(0.12, remaining))
	_tint(Color(0.8, 0.55, 1.0), remaining)


## Se prepara para el golpe cargado (dura hasta que lo suelta o se lo cortas).
func charge_up() -> void:
	_charging = true
	_sprite.frame = F_WINDUP
	_tint(Color(1.0, 0.85, 0.3), 1.0)
	_kill_tween()
	_tween = create_tween().set_loops(4)
	_tween.tween_property(_sprite, "scale", Vector3.ONE * 1.08, 0.15)
	_tween.tween_property(_sprite, "scale", Vector3.ONE, 0.15)


func cancel_charge() -> void:
	_charging = false
	_reset_pose()
	_pose(F_HURT, 0.4)


func strike() -> void:
	_charging = false
	_pose(F_STRIKE, 0.3)
	var forward: Vector3 = global_basis.inverse() * (global_basis.z * 0.6)
	_kill_tween()
	_tween = create_tween()
	_tween.tween_property(_sprite, "position", _sprite_base + forward, 0.06)
	_tween.tween_property(_sprite, "position", _sprite_base, 0.25).set_trans(Tween.TRANS_BACK)


## Recibe un golpe del jugador desde ese lado.
func hurt(side: int) -> void:
	_pose(F_HURT, 0.3)
	_flash(Color(3, 3, 3), 0.2)
	var push: Vector3 = -_local_side(side) * 0.25
	_kill_tween()
	_tween = create_tween()
	_tween.tween_property(_sprite, "position", _sprite_base + push, 0.04)
	_tween.tween_property(_sprite, "position", _sprite_base, 0.3).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## Bloquea tu golpe: aparece un escudo de ese lado.
func show_guard(side: int) -> void:
	_guard.position = Vector3(0, _sprite_base.y, 0) + _local_side(side) * 0.6 + Vector3(0, 0, 0.35)
	_guard.show()
	_guard.scale = Vector3.ONE * 1.25
	var tween: Tween = create_tween()
	tween.tween_property(_guard, "scale", Vector3.ONE, 0.08)
	tween.tween_interval(0.25)
	tween.tween_callback(_guard.hide)


func die() -> void:
	_charging = false
	_kill_tween()
	_sprite.frame = F_DOWN
	_pose_lock = 99.0
	_flash(Color(3, 3, 3), 0.5)


# --- Utilidades ---------------------------------------------------------------

func _pose(frame: int, hold: float) -> void:
	_sprite.frame = frame
	_pose_lock = hold


func _lean(side: int, amount: float, time: float) -> void:
	_kill_tween()
	_tween = create_tween()
	_tween.tween_property(_sprite, "position", _sprite_base + _local_side(side) * amount, time)


func _reset_pose() -> void:
	_kill_tween()
	_pose_lock = 0.0
	_sprite.position = _sprite_base
	_sprite.scale = Vector3.ONE
	_sprite.modulate = Color.WHITE


func _kill_tween() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	_sprite.scale = Vector3.ONE


## Lado 0/1/2 (izq/centro/der desde el jugador) en coordenadas locales.
func _local_side(side: int) -> Vector3:
	var world: Vector3 = view_right * float(side - 1)
	return global_basis.inverse() * world


func _tint(color: Color, duration: float) -> void:
	_sprite.modulate = color
	create_tween().tween_property(_sprite, "modulate", Color.WHITE, duration).set_ease(Tween.EASE_IN)


func _flash(color: Color, duration: float) -> void:
	_sprite.modulate = color
	create_tween().tween_property(_sprite, "modulate", Color.WHITE, duration)
