extends Node
## Prueba automática de la Hondonada del plano nuevo (mundo.3):
## 1) la zona carga por World y el PlayerStart queda sobre el suelo,
## 2) el relieve: la Loma más alta que el pueblo, el Otero sobresale, la
##    Fundición plana a +4, el estanque hundido y las paredes altas,
## 3) hay 5 enemigos comunes con bloque rojo (placeholder_block),
## 4) el muro de ceniza (AshWall) tiene colisión y se abre con open(),
## 5) existe la Ciudadela lejana y la paleta de la zona está puesta,
## 6) el jugador se apoya en el suelo y no se hunde caminando al norte.
## Corre en CI con: godot --headless --path . res://tools/tests/hondonada_plano_test.tscn

const WORLD: PackedScene = preload("res://world/world.tscn")
const ZONE: PackedScene = preload("res://world/zones/hondonada_plano/hondonada_plano.tscn")

var _failures: PackedStringArray = []
var _world: World


func _ready() -> void:
	RivalRegistry.save_enabled = false
	Piedra.save_enabled = false
	Inventory.save_enabled = false
	Piedra.use_record(PlayerRecord.new())
	_world = WORLD.instantiate() as World
	_world.start_zone = ZONE
	var t0: int = Time.get_ticks_msec()
	add_child(_world)
	print("  zona armada en %d ms" % (Time.get_ticks_msec() - t0))
	await _run()
	if _failures.is_empty():
		print("HONDONADA PLANO TEST OK")
		get_tree().quit(0)
	else:
		for f: String in _failures:
			printerr("HONDONADA PLANO TEST FAIL: ", f)
		get_tree().quit(1)


func _run() -> void:
	var player: Player = _world.get_node("Player")
	player.settings.haptics_enabled = false
	_check(_world.zone != null and _world.zone.zone_id() == &"hondonada_plano", "la zona inicial debería ser hondonada_plano")
	if _world.zone == null:
		return
	var b: HondonadaBuilder = _world.zone.get_node("Builder")
	var start: Vector3 = (_world.zone.get_node("PlayerStart") as Node3D).global_position

	print("Paso 1: PlayerStart sobre el suelo")
	_check(absf(start.y - b.height_at(start.x, start.z)) < 0.5, "PlayerStart no está sobre el terreno")
	_check(absf(start.x) < 0.01 and absf(start.z + 4.5) < 0.01, "PlayerStart debería estar en (0, -4.5)")

	print("Paso 2: relieve")
	var loma: float = b.height_at(0.0, -12.0)
	var pueblo: float = b.height_at(21.0, -90.0)
	var otero: float = b.height_at(12.0, -159.0)
	var otero_lado: float = b.height_at(12.0, -125.0)
	var fundicion: float = b.height_at(78.0, -201.0)
	var estanque: float = b.height_at(-39.0, -90.0)
	var pared: float = b.height_at(125.0, -132.0)
	print("  loma %.1f pueblo %.1f otero %.1f fundición %.1f estanque %.1f pared %.1f" % [loma, pueblo, otero, fundicion, estanque, pared])
	_check(loma > 11.0, "la Loma debería estar a ~+12 m (%.1f)" % loma)
	_check(loma > pueblo + 8.0, "la Loma debería estar bastante más alta que el pueblo")
	_check(absf(pueblo) < 0.5, "el pueblo debería ser plano ~0 (%.1f)" % pueblo)
	_check(otero > otero_lado + 6.0, "el Otero debería sobresalir (%.1f vs %.1f)" % [otero, otero_lado])
	_check(absf(fundicion - 4.0) < 0.3, "la Fundición debería estar a ~+4 (%.1f)" % fundicion)
	_check(estanque < -1.0, "el estanque debería estar hundido (%.1f)" % estanque)
	_check(pared > 30.0, "la pared del valle debería pasar de +30 m (%.1f)" % pared)
	# Un camino hundido respecto a su orilla (el tramo plano del pueblo).
	var en_camino: float = b.height_at(6.0, -90.0)
	var al_lado: float = b.height_at(12.0, -88.0)
	_check(en_camino < al_lado - 0.2, "el camino debería estar hundido (%.2f vs %.2f)" % [en_camino, al_lado])
	_check(HondonadaBuilder.polyline_distance(Vector2(0, -20), [Vector2(0, 0), Vector2(0, -40)] as Array[Vector2]) < 0.01, "polyline_distance falla")

	print("Paso 3: enemigos con bloque rojo")
	var enemies: Array[Enemy] = _world.zone.enemies()
	_check(enemies.size() == 5, "debería haber 5 enemigos, hay %d" % enemies.size())
	for e: Enemy in enemies:
		_check(e.placeholder_block, "%s no tiene placeholder_block" % e.name)
		_check(e.get_node_or_null("PlaceholderBlock") != null, "%s no tiene su bloque rojo" % e.name)
		_check(not (e.get_node("Sprite") as Sprite3D).visible, "%s muestra el sprite" % e.name)
		_check(not e.is_rival(), "%s es un rival; deberían ser comunes" % e.name)
		_check(e.engaged.get_connections().size() == 1, "%s no está conectado a World" % e.name)
		var diff: float = e.global_position.y - b.height_at(e.global_position.x, e.global_position.z)
		_check(diff > -0.3 and diff < 1.5, "%s no está apoyado en el terreno (dif %.2f)" % [e.name, diff])

	print("Paso 4: muro de ceniza")
	var wall: AshWall = _world.zone.get_node_or_null("Builder/AshWall") as AshWall
	_check(wall != null, "no existe AshWall")
	if wall:
		var shapes: int = 0
		for c: Node in wall.get_children():
			if c is CollisionShape3D and not (c as CollisionShape3D).disabled:
				shapes += 1
		_check(shapes >= 1, "AshWall no tiene colisión")
		_check(wall.visible, "AshWall debería verse cerrado")

	print("Paso 5: Ciudadela y paleta")
	var citadel: Node3D = _world.zone.get_node_or_null("Builder/Citadel") as Node3D
	_check(citadel != null, "no existe la Ciudadela")
	if citadel:
		_check(citadel.global_position.z < -900.0 and citadel.global_position.z > -1200.0, "la Ciudadela debería estar entre Z -900 y -1200")
		_check(citadel.get_node_or_null("CitadelBell") != null, "falta la campana")
	_check(_world.zone.data.palette_lut != null, "la zona no tiene palette_lut")
	_check(Graphics.has_palette(), "Graphics no tiene la paleta puesta")

	print("Paso 6: caminar al norte no hunde al jugador")
	for i: int in 60:
		await get_tree().physics_frame
	var ground: float = b.height_at(player.global_position.x, player.global_position.z)
	_check(absf(player.global_position.y - ground) < 1.5, "el jugador no está sobre el terreno (y=%.2f, terreno=%.2f)" % [player.global_position.y, ground])
	player.sprinting = true
	player.move_input = Vector2(0.0, -1.0)
	var worst: float = INF
	for i: int in 300:
		await get_tree().physics_frame
		var p: Vector3 = player.global_position
		worst = minf(worst, p.y - b.height_at(p.x, p.z))
	player.move_input = Vector2.ZERO
	player.sprinting = false
	var moved: float = player.global_position.distance_to(start)
	print("  avanzó %.1f m; margen mínimo sobre el terreno %.2f m" % [moved, worst])
	_check(moved > 10.0, "el jugador casi no avanzó (%.1f m)" % moved)
	_check(worst > -0.3, "el jugador se hundió bajo el terreno (%.2f m)" % worst)

	print("Paso 7: open() quita el muro")
	if wall:
		wall.open()
		await _frames(2)
		_check(not wall.visible, "AshWall debería esconderse con open()")
		for c: Node in wall.get_children():
			if c is CollisionShape3D:
				_check((c as CollisionShape3D).disabled, "open() debería quitar la colisión")

	Graphics.set_palette_lut(null)


func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame


func _check(ok: bool, message: String) -> void:
	if not ok:
		_failures.append(message)
