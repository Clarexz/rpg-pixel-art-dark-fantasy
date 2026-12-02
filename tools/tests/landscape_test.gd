extends Node
## Prueba automática de la prueba de paisaje (mundo.1):
## 1) World carga la zona "paisaje" y el jugador queda apoyado sobre el terreno,
## 2) caminar hacia adelante unos segundos no lo deja caer bajo el terreno,
## 3) la zona tiene 4+ enemigos comunes, conectados y sobre el terreno,
## 4) Graphics tiene puesta la paleta de la zona,
## 5) al pasar a la Hondonada la paleta se quita (y al volver, se pone).
## Corre en CI con: godot --headless --path . res://tools/tests/landscape_test.tscn

const WORLD: PackedScene = preload("res://world/world.tscn")
const LANDSCAPE: PackedScene = preload("res://world/zones/paisaje/paisaje.tscn")

var _failures: PackedStringArray = []
var _world: World


func _ready() -> void:
	RivalRegistry.save_enabled = false
	Piedra.save_enabled = false
	Inventory.save_enabled = false
	Piedra.use_record(PlayerRecord.new())
	_world = WORLD.instantiate() as World
	_world.start_zone = LANDSCAPE
	var t0: int = Time.get_ticks_msec()
	add_child(_world)
	print("  zona armada en %d ms" % (Time.get_ticks_msec() - t0))
	await _run()
	if _failures.is_empty():
		print("LANDSCAPE TEST OK")
		get_tree().quit(0)
	else:
		for f: String in _failures:
			printerr("LANDSCAPE TEST FAIL: ", f)
		get_tree().quit(1)


func _run() -> void:
	var player: Player = _world.get_node("Player")
	player.settings.haptics_enabled = false
	_check(_world.zone != null and _world.zone.zone_id() == &"paisaje", "la zona inicial debería ser paisaje")
	if _world.zone == null:
		return
	var builder: PaisajeBuilder = _world.zone.get_node("Builder")
	var start: Vector3 = (_world.zone.get_node("PlayerStart") as Node3D).global_position
	_check(absf(start.y - builder.height_at(start.x, start.z)) < 0.5, "PlayerStart no está sobre el terreno")

	print("Paso 1: el jugador se apoya en el terreno")
	for i: int in 60:
		await get_tree().physics_frame
	var ground: float = builder.height_at(player.global_position.x, player.global_position.z)
	_check(absf(player.global_position.y - ground) < 1.5, "el jugador no está sobre el terreno (y=%.2f, terreno=%.2f)" % [player.global_position.y, ground])

	print("Paso 2: caminar hacia adelante no lo hunde")
	player.sprinting = true
	player.move_input = Vector2(0.0, -1.0)
	var worst: float = INF
	for i: int in 300:  # ~5 s
		await get_tree().physics_frame
		var p: Vector3 = player.global_position
		worst = minf(worst, p.y - builder.height_at(p.x, p.z))
	player.move_input = Vector2.ZERO
	player.sprinting = false
	var moved: float = player.global_position.distance_to(start)
	print("  avanzó %.1f m; margen mínimo sobre el terreno %.2f m" % [moved, worst])
	_check(moved > 10.0, "el jugador casi no avanzó (%.1f m)" % moved)
	_check(worst > -0.3, "el jugador se hundió bajo el terreno (%.2f m)" % worst)

	print("Paso 3: enemigos sueltos")
	var enemies: Array[Enemy] = _world.zone.enemies()
	_check(enemies.size() >= 4, "la zona debería tener 4+ enemigos, tiene %d" % enemies.size())
	for e: Enemy in enemies:
		_check(e.engaged.get_connections().size() == 1, "%s no está conectado a World" % e.name)
		_check(not e.is_rival(), "%s es un rival; deberían ser comunes" % e.name)
		var p: Vector3 = e.global_position
		_check(p.distance_to(start) > 25.0, "%s está a menos de 25 m del inicio" % e.name)
		var diff: float = p.y - builder.height_at(p.x, p.z)
		_check(diff > -0.3 and diff < 1.5, "%s no está apoyado en el terreno (dif %.2f)" % [e.name, diff])

	print("Paso 4: paleta puesta")
	_check(_world.zone.data.palette_lut != null, "la zona no tiene palette_lut")
	_check(Graphics.is_pixelated(), "el 3D debería estar pixelado en la prueba")
	_check(Graphics.has_palette(), "Graphics no tiene la paleta puesta")

	print("Paso 5: la Hondonada quita la paleta")
	_world.load_zone(load(World.MAIN_ZONE) as PackedScene)
	await _frames(3)
	_check(_world.zone.zone_id() == &"hondonada", "no se cargó la Hondonada")
	_check(not Graphics.has_palette(), "la paleta debería quitarse en la Hondonada")
	_world.load_zone(load(World.LANDSCAPE_ZONE) as PackedScene)
	await _frames(3)
	_check(Graphics.has_palette(), "al volver al paisaje la paleta debería ponerse")
	Graphics.set_palette_lut(null)


func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures.append(message)
